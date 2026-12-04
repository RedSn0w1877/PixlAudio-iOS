import Observation
import PixlFoundation
import QuartzCore
import UIKit

/// The carousel's one number of state (`position`, in covers) and the motions that move it (Android
/// `CoverFlowController`): drag, fling (an exponential decay that lands exactly on a cover, then a spring), tap / scrub /
/// settle springs and the shuffle spin. Every number is in `CoverFlowMath`. Only one motion runs at a time; a new one (or
/// a touch) cancels the old.
///
/// Performance: the motions run on one `DisplayLinkTicker` that ticks only while something moves; the springs are
/// Compose's (`FloatSpringSpec`), so the feel is Android's to the millisecond. Only the cover layers and the scrubber
/// read `position`; the carousel's window reads `centre`, published only when the middle cover changes, and the blur
/// reads `blurBucket`, published only when the bucket changes.
@Observable
final class CoverFlowController {
    /// Fractional cover index in the middle.
    private(set) var position: Double = 0
    /// The cover nearest the middle (`CoverFlowMath.centreIndex`), stored so views that need only it don't follow
    /// every frame.
    private(set) var centre = 0
    /// True while the shuffle spin runs (a touch cancels it).
    private(set) var spinning = false
    /// The carousel's motion blur bucket (0 = none).
    private(set) var blurBucket = 0

    /// Reduce Motion: plain slides, no spin, no bounce, no blur.
    let reduceMotion: Bool

    @ObservationIgnored var count = 0 {
        didSet { if count != oldValue { setPosition(position, tick: false) } }
    }

    /// Points per cover of travel for the blur (S × first offset), set by the carousel from its layout.
    @ObservationIgnored var blurPointsPerCover: Double = 0

    /// Last known velocity (covers/s) of the running motion.
    @ObservationIgnored private var velocity: Double = 0
    @ObservationIgnored private var segment: Segment?
    @ObservationIgnored private var nextSteps: [(CoverFlowController) -> Segment?] = []
    @ObservationIgnored private var segmentStart: CFTimeInterval?
    @ObservationIgnored private var ticker: DisplayLinkTicker!
    @ObservationIgnored private var dragging = false
    @ObservationIgnored private var lastTick: CFTimeInterval = 0
    @ObservationIgnored private var blurProbe = MotionBlurProbe(profile: MotionBlurProfile(
        minSpeed: CoverFlowMath.blurMinSpeed, fullSpeed: CoverFlowMath.blurFullSpeed, maxBucket: CoverFlowMath.blurMaxBucket))
    private let haptics = CoverFlowHaptics.shared

    init(reduceMotion: Bool) {
        self.reduceMotion = reduceMotion
        ticker = DisplayLinkTicker { [weak self] link in self?.frame(link) }
    }

    /// A motion is running (a touch that lands now catches it rather than tapping).
    var isAnimating: Bool { segment != nil }

    // MARK: Commands

    func stop() {
        segment = nil
        nextSteps.removeAll()
        velocity = 0
        if spinning { spinning = false }
        if !dragging { sleep() }
    }

    func snapTo(_ index: Int) {
        stop()
        setPosition(Double(min(max(index, 0), max(count - 1, 0))), tick: true)
    }

    /// A finger started moving the carousel: the ticker samples the blur while it drags.
    func beginDrag() {
        stop()
        dragging = true
        if !reduceMotion { ticker.start() }
    }

    func dragBy(_ deltaCovers: Double) {
        setPosition(CoverFlowMath.dragTo(position, deltaCovers: deltaCovers, count: count), tick: true)
    }

    func endDrag() { dragging = false }

    func settleNearest() { settleTo(CoverFlowMath.centreIndex(position, count: count)) }

    /// Springs to `target` (a tap on a side cover, VoiceOver, the settle after a touch).
    func settleTo(_ target: Int, initialVelocity: Double? = nil) {
        let v0 = initialVelocity ?? velocity
        run([{ c in c.springSegment(to: Double(target), v0: v0, damping: CoverFlowMath.snapDamping,
                                    stiffness: CoverFlowMath.snapStiffness) }])
    }

    /// Scrubber: chase `index` with a stiff spring; repeated calls keep the velocity.
    func scrubTo(_ index: Int) {
        let v0 = velocity
        run([{ c in c.springSegment(to: Double(index), v0: v0, damping: CoverFlowMath.scrubDamping,
                                    stiffness: CoverFlowMath.scrubStiffness) }])
    }

    /// A release moving `releaseVelocity` covers/s.
    func fling(_ releaseVelocity: Double) {
        let start = position
        let target = CoverFlowMath.snapTarget(start, velocity: releaseVelocity, count: count)
        let tau = CoverFlowMath.decayTau(start, velocity: releaseVelocity, target: Double(target))
        guard !reduceMotion, let tau else {
            let v0 = reduceMotion ? 0 : releaseVelocity
            run([{ c in c.springSegment(to: Double(target), v0: v0, damping: CoverFlowMath.snapDamping,
                                        stiffness: CoverFlowMath.snapStiffness) }])
            return
        }
        let handoff = CoverFlowMath.decayHandoffTime(start: start, velocity: releaseVelocity, tau: tau)
        let decay = Segment(duration: handoff) { t in
            (CoverFlowMath.decayPosition(start: start, velocity: releaseVelocity, tau: tau, t: t),
             CoverFlowMath.decayVelocity(releaseVelocity, tau: tau, t: t))
        }
        run([{ _ in decay },
             { c in c.springSegment(to: Double(target), v0: c.velocity, damping: CoverFlowMath.snapDamping,
                                    stiffness: CoverFlowMath.snapStiffness) }])
    }

    /// The shuffle: a wind-up when `target` is close, a fast quartic ease-out run, then a bouncy landing spring.
    /// `onLand` runs once, the first time the carousel reaches the target (the bounce's first touch).
    func spinTo(_ target: Int, onLand: @escaping () -> Void) {
        let goal = Double(target)
        var landed = false
        let land = {
            if !landed {
                landed = true
                onLand()
            }
        }
        if reduceMotion {
            run([{ c in c.tweenSegment(to: goal, ms: CoverFlowMath.reducedSpinMs) },
                 { _ in land(); return nil }])
            spinning = true
            return
        }
        let via = CoverFlowMath.spinVia(position, target: target, count: count)
        var steps: [(CoverFlowController) -> Segment?] = []
        if abs(via - position) > 0.01 {
            let ms = Double(CoverFlowMath.windupMs(via - position))
            steps.append { c in c.tweenSegment(to: via, ms: ms) }
        }
        steps.append { c in
            let from = c.position
            let duration = CoverFlowMath.spinDuration(goal - from)
            let handoff = CoverFlowMath.spinHandoffTime(from: from, to: goal, duration: duration)
            return Segment(duration: handoff) { t in
                (CoverFlowMath.spinPosition(from: from, to: goal, duration: duration, t: t),
                 CoverFlowMath.spinVelocity(from: from, to: goal, duration: duration, t: t))
            }
        }
        steps.append { c in
            let side = sign(goal - c.position)
            var spring = c.springSegment(to: goal, v0: c.velocity, damping: CoverFlowMath.landDamping,
                                         stiffness: CoverFlowMath.landStiffness)
            spring.onFrame = { value in
                if side == 0 || sign(goal - value) != side { land() }
            }
            return spring
        }
        steps.append { _ in land(); return nil }
        run(steps)
        spinning = true
    }

    // MARK: Segments

    /// One stretch of a motion: position and velocity at `t` seconds into it, for `duration` seconds.
    private struct Segment {
        var duration: Double
        var sample: (Double) -> (Double, Double)
        var onFrame: ((Double) -> Void)?
    }

    private func springSegment(to target: Double, v0: Double, damping: Double, stiffness: Double) -> Segment {
        if reduceMotion { return tweenSegment(to: target, ms: CoverFlowMath.reducedSettleMs) }
        let spec = FloatSpringSpec(dampingRatio: Float(damping), stiffness: Float(stiffness))
        // Relative to the start, so Float keeps its precision far into a long list.
        let from = position
        let delta = Float(target - from)
        let nanos = spec.durationNanos(initialValue: 0, targetValue: delta, initialVelocity: Float(v0))
        return Segment(duration: Double(nanos) / 1e9) { t in
            let m = spec.motion(atMillis: Int64(t * 1000), initialValue: 0, targetValue: delta, initialVelocity: Float(v0))
            return (from + Double(m.value), Double(m.velocity))
        }
    }

    private func tweenSegment(to target: Double, ms: Double) -> Segment {
        let from = position
        let duration = ms / 1000
        let easing = CubicBezierEasing.fastOutSlowIn
        return Segment(duration: duration) { t in
            let u = Float(min(max(t / duration, 0), 1))
            let p = from + (target - from) * Double(easing.transform(u))
            // Velocity by a small difference (only a following spring reads it).
            let u2 = Float(min(max((t + 0.004) / duration, 0), 1))
            let p2 = from + (target - from) * Double(easing.transform(u2))
            return (p, (p2 - p) / 0.004)
        }
    }

    private func run(_ steps: [(CoverFlowController) -> Segment?]) {
        segment = nil
        if spinning { spinning = false }
        nextSteps = steps
        segmentStart = nil
        advance()
        if segment != nil { ticker.start() }
    }

    /// Builds the next segment from where the last one left the carousel; steps returning nil are actions.
    private func advance() {
        segment = nil
        while !nextSteps.isEmpty {
            let step = nextSteps.removeFirst()
            if let next = step(self) {
                segment = next
                return
            }
        }
        // Done.
        velocity = 0
        if spinning { spinning = false }
        if !dragging { sleep() }
    }

    private func frame(_ link: CADisplayLink) {
        let now = link.timestamp
        if var current = segment {
            let start = segmentStart ?? now
            segmentStart = start
            var t = now - start
            // A segment may end inside this frame: finish it and start the next from the same instant.
            while t >= current.duration {
                let (p, v) = current.sample(current.duration)
                setPosition(p, tick: true)
                velocity = v
                current.onFrame?(p)
                segmentStart = start + current.duration
                t -= current.duration
                advance()
                guard let next = segment else { break }
                current = next
            }
            if let running = segment {
                let (p, v) = running.sample(max(t, 0))
                setPosition(p, tick: true)
                velocity = v
                running.onFrame?(p)
                segment = running
            }
        }
        sampleBlur(now)
        if segment == nil && !dragging { sleep() }
    }

    private func sleep() {
        ticker.stop()
        blurProbe.reset()
        if blurBucket != 0 { blurBucket = 0 }
    }

    private func sampleBlur(_ now: CFTimeInterval) {
        guard !reduceMotion, blurPointsPerCover > 0 else { return }
        let bucket = blurProbe.sample(CGFloat(position * blurPointsPerCover))
        if bucket != blurBucket { blurBucket = bucket }
    }

    /// Writes the position; when the middle cover changes, publishes `centre` and ticks (at most one per 28 ms).
    private func setPosition(_ value: Double, tick: Bool) {
        if value != position { position = value }
        let c = CoverFlowMath.centreIndex(value, count: count)
        guard c != centre else { return }
        centre = c
        guard tick else { return }
        let now = CACurrentMediaTime()
        if (now - lastTick) * 1000 >= CoverFlowMath.tickMinIntervalMs {
            lastTick = now
            haptics.coverTick()
        }
    }
}

/// Kotlin's `sign`: -1, 0 or 1.
private func sign(_ x: Double) -> Double { x > 0 ? 1 : (x < 0 ? -1 : 0) }

/// Cover Flow's haptics at Android's moments: `SegmentFrequentTick` each time the middle cover changes, `ContextClick`
/// on the flip, `SegmentTick` on the Shuffle press, `Confirm` when the shuffle lands. Prepared generators; silent while
/// Haptic feedback is off.
final class CoverFlowHaptics {
    static let shared = CoverFlowHaptics()

    private let selection = UISelectionFeedbackGenerator()
    private let context = UIImpactFeedbackGenerator(style: .rigid)

    func coverTick() {
        guard HapticsPreference.isEnabled else { return }
        selection.selectionChanged()
        selection.prepare()
    }

    func flip() {
        guard HapticsPreference.isEnabled else { return }
        context.impactOccurred(intensity: 0.6)
    }

    func shufflePressed() {
        PillHaptics.shared.segmentTick()
        selection.prepare()
    }

    func landed() { PillHaptics.shared.landed() }
}
