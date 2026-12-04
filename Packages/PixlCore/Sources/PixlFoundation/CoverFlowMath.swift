// Cover Flow (owner item 5, "iPod style carousel / shuffling screen"), the pure part. A port of Android's
// `presentation/screens/coverflow/CoverFlowMath.kt` (PR #78, coverflow-albums), every constant unchanged.
//
// Positions are fractional cover indexes: 0 = the first cover centred, 2.5 = halfway between the third and the fourth.
// Every cover is drawn from d = index - position alone, so the carousel needs one number of state and no view update
// per frame beyond the layers that read it. Sizes are fractions of the cover size S, so the same numbers serve the
// inline Albums page and the full-screen landscape view. Tested by `CoverFlowMathTests` (Android's `CoverFlowMathTest`,
// test for test).
//
// The iPod motion (owner, 2026-12-04: "when it comes it should turn towards the middle, then move itself, hide itself,
// making a stack to the left"): covers waiting on the right sit in a tight stack, each turned so its face points at
// the middle; a cover only turns flat (and comes forward) within the last slot of travel before the centre, then turns
// the other way and tucks into a tight left stack, mostly hidden behind its neighbours. The centre gap is wide, the
// stacks are tight, the covers nearer the centre are drawn in front.
//
// Sign convention: d > 0 is right of centre. `rotationY` keeps Android's (Compose / RenderNode) sign: a positive angle
// pushes a layer's RIGHT edge away from the viewer. A right-hand cover faces the middle when its inner (left) edge
// recedes, so it gets a negative angle: `rotationY` returns -sign(d) x angle. Core Animation's positive turn about +y
// also sends the right edge away, so the app uses the angle as it is (checked on rendered pixels by the app's
// `CoverFlowFacingTests`, as Android's `CoverFlowFacingTest` does).

import Foundation

public enum CoverFlowMath {
    // MARK: Geometry (fractions of the cover size S)

    /// Side covers turn this far about Y (degrees), their faces towards the middle.
    public static let sideAngle = 66.0
    /// The first neighbour's centre sits this far from the middle (× S): the wide centre gap.
    public static let firstOffset = 0.80
    /// Every further cover in a stack sits this much further out (× S): the tight stack (22-30 % of a cover).
    public static let stackStep = 0.22
    /// Side covers sit back at this scale (all of a stack at the same depth, like the iPod).
    public static let sideScale = 0.84
    /// Camera distance of the 3D layers in cover sizes (× S): close enough that a turned cover reads as a trapezoid
    /// (its near edge taller), far enough that the near edge of a stack does not loom.
    public static let cameraCovers = 2.6
    /// Covers fade out between these distances from the centre.
    public static let fadeStart = 4.5
    public static let fadeEnd = 5.5
    /// Covers built each side of the centre (2 × 5 + 1 = 11 at once).
    public static let window = 5
    /// Reflection under a cover: its height (× S), its gap (× S) and its top alpha.
    public static let reflectionHeight = 0.30
    public static let reflectionGap = 0.02
    public static let reflectionAlpha = 0.32
    /// Cover corner radius (× S).
    public static let corner = 0.07
    /// Reduce Motion: flat covers side by side, one every `flatStep` × S, neighbours at `flatSideScale`.
    public static let flatStep = 0.92
    public static let flatSideScale = 0.80

    // MARK: Feel

    /// A finger travelling this far (× S) moves the carousel one cover.
    public static let dragStep = 0.50
    /// Past either end the carousel follows the finger at this rate, up to `edgeLimit` covers.
    public static let edgeResistance = 0.35
    public static let edgeLimit = 0.45
    /// Decay time constant of a fling (s): an undisturbed fling travels velocity × `flingTau` covers.
    public static let flingTau = 0.32
    /// Below this (covers/s) a release just settles on the nearest cover.
    public static let flingMinVelocity = 1.2
    /// A decay hands over to the settle spring this close (covers) to its target.
    public static let flingHandoff = 0.30
    /// The settle spring after a fling or a tap: a little bounce, quick.
    public static let snapDamping = 0.62
    public static let snapStiffness = 420.0
    /// Scrubbing chases the scrubbed cover with a stiff, non-bouncy spring.
    public static let scrubDamping = 1.0
    public static let scrubStiffness = 1400.0
    /// The shuffle spin: at least this many covers of travel (a wind-up first when the target is closer).
    public static let spinMinTravel = 14.0
    /// The wind-up before a short spin: an ease-in-out of this length (ms), plus `windupMsPerCover` per cover, capped.
    public static let windupBaseMs = 240
    public static let windupMsPerCover = 8
    public static let windupMaxMs = 420
    /// The spin's length (s): base + perLn × ln(1 + covers), clamped to min…max. Quartic ease-out.
    public static let spinBaseS = 0.70
    public static let spinPerLnS = 0.12
    public static let spinMinS = 0.80
    public static let spinMaxS = 1.60
    /// The spin hands over to the landing spring this close (covers) to its target; that spring bounces.
    public static let spinHandoff = 0.50
    public static let landDamping = 0.38
    public static let landStiffness = 260.0
    /// The flip (tap the centre cover): 180 degrees on a spring; the card grows to the back's size.
    public static let flipDamping = 0.78
    public static let flipStiffness = 260.0
    public static let flipMaxScale = 1.22
    /// Neighbours and the title fade to this while the centre cover shows its back.
    public static let flippedDimAlpha = 0.18
    /// At most one per-cover haptic tick per this many ms (a spin passes several covers a frame).
    public static let tickMinIntervalMs = 28.0
    /// Motion blur on the whole carousel: none below min, the top bucket from full (pt/s at the first-neighbour step).
    public static let blurMinSpeed = 2600.0
    public static let blurFullSpeed = 8000.0
    public static let blurMaxBucket = 3
    /// Reduce Motion: plain tweens (FastOutSlowIn) instead of springs, the spin's slide, the flip's cross-fade (ms).
    public static let reducedSettleMs = 260.0
    public static let reducedSpinMs = 320.0
    public static let reducedFlipMs = 220.0

    // MARK: The cover transform

    @inline(__always) static func clamp01(_ x: Double) -> Double { min(max(x, 0), 1) }

    /// Kotlin's `sign`: -1, 0 or 1.
    @inline(__always) static func sgn(_ x: Double) -> Double { x > 0 ? 1 : (x < 0 ? -1 : 0) }

    /// Kotlin's `roundToInt` (half up).
    @inline(__always) static func roundHalfUp(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }

    /// How far a cover `a` = |d| covers from the middle has turned and sat back (0 flat, 1 a stack cover): smoothstep
    /// over the last slot, so it turns only on its final approach and eases in and out of both ends.
    public static func turn(_ a: Double) -> Double {
        let c = clamp01(a)
        return c * c * (3 - 2 * c)
    }

    /// Rotation about Y (degrees, Android's sign: positive pushes the right edge away) of a cover `d` covers from the
    /// centre: its face towards the middle.
    public static func rotationY(_ d: Double, flat: Bool = false) -> Double {
        if flat { return 0 }
        return -sideAngle * turn(abs(d)) * sgn(d)
    }

    /// Horizontal offset of a cover's centre from the middle, in units of S: linear across the wide centre gap (so a
    /// cover glides through it at an even pace), then `stackStep` per cover in the stacks.
    public static func offsetX(_ d: Double, flat: Bool = false) -> Double {
        if flat { return d * flatStep }
        let a = abs(d)
        let out = a <= 1 ? firstOffset * a : firstOffset + stackStep * (a - 1)
        return out * sgn(d)
    }

    /// Scale of a cover `d` covers from the centre (it comes forward as it turns flat).
    public static func scale(_ d: Double, flat: Bool = false) -> Double {
        let a = abs(d)
        if flat { return 1 - (1 - flatSideScale) * clamp01(a) }
        return 1 - (1 - sideScale) * turn(a)
    }

    /// Opacity: 1 inside the window, fading to 0 at its edge.
    public static func alpha(_ d: Double) -> Double { clamp01(1 - (abs(d) - fadeStart) / (fadeEnd - fadeStart)) }

    /// Draw order from d: the centre on top, and in each stack the covers nearer the centre in front (so every stack
    /// cover hides most of the one behind it). Continuous, so a cover passing the middle swaps over smoothly.
    public static func zIndex(_ d: Double) -> Double { -abs(d) }

    /// Android's layer camera distance for a cover of `sizePx` (Compose's `cameraDistance` is in 72-per-inch units).
    public static func cameraDistance(_ sizePx: Double) -> Double { cameraCovers * sizePx / 72 }

    /// The same camera on iOS: its distance from the layer in points (`m34 = -1 / perspectiveDistance`), 2.6 S, so the
    /// perspective is the same at every cover size.
    public static func perspectiveDistance(_ size: Double) -> Double { cameraCovers * size }

    /// The cover nearest the centre at `position`.
    public static func centreIndex(_ position: Double, count: Int) -> Int {
        if count <= 0 { return 0 }
        let i = Int((position + 0.5).rounded(.down))
        return min(max(i, 0), count - 1)
    }

    /// First and last index built around `centre` (inclusive).
    public static func windowStart(_ centre: Int) -> Int { max(0, centre - window) }
    public static func windowEnd(_ centre: Int, count: Int) -> Int { min(count - 1, centre + window) }

    /// Which cover a tap `dxOverS` (tap x minus the carousel's middle, over S) lands on, at `position`. The centre
    /// cover wins inside its own width; otherwise the nearest cover on the tapped side (the inner ones are on top).
    public static func hitIndex(_ dxOverS: Double, position: Double, count: Int, flat: Bool = false) -> Int {
        if count <= 0 { return -1 }
        let centre = centreIndex(position, count: count)
        let dCentre = Double(centre) - position
        let half = 0.5 * scale(dCentre, flat: flat)
        if abs(dxOverS - offsetX(dCentre, flat: flat)) <= half { return centre }
        var best = centre
        var bestDistance = Double.greatestFiniteMagnitude
        let from = windowStart(centre)
        let to = windowEnd(centre, count: count)
        guard from <= to else { return best }
        for i in from...to where i != centre {
            let x = offsetX(Double(i) - position, flat: flat)
            if sgn(x) != sgn(dxOverS) { continue }
            let distance = abs(x - dxOverS)
            if distance < bestDistance {
                bestDistance = distance
                best = i
            }
        }
        return best
    }

    // MARK: Dragging

    /// The position after moving by `deltaCovers` from `position`, with resistance past the ends.
    public static func dragTo(_ position: Double, deltaCovers: Double, count: Int) -> Double {
        if count <= 0 { return 0 }
        let last = Double(count - 1)
        let outside = position < 0 || position > last
        let next = position + (outside ? deltaCovers * edgeResistance : deltaCovers)
        return min(max(next, -edgeLimit), last + edgeLimit)
    }

    // MARK: Fling: exponential decay that lands exactly on a cover, then a spring

    /// Where a release at `position` moving `velocity` covers/s settles.
    public static func snapTarget(_ position: Double, velocity: Double, count: Int) -> Int {
        if count <= 0 { return 0 }
        let last = count - 1
        let here = min(max(roundHalfUp(position), 0), last)
        if abs(velocity) < flingMinVelocity { return here }
        var target = roundHalfUp(position + velocity * flingTau)
        // A flick always moves at least one cover the way it was thrown (counted from where it is).
        let ahead = velocity > 0 ? Int(position.rounded(.down)) + 1 : Int(position.rounded(.up)) - 1
        if velocity > 0 && target < ahead { target = ahead }
        if velocity < 0 && target > ahead { target = ahead }
        return min(max(target, 0), last)
    }

    /// The decay's time constant so a release at `position` with `velocity` glides exactly onto `target`; nil when it
    /// cannot (target behind the motion, too close, or too slow): then the spring alone settles it. (Android: NaN.)
    public static func decayTau(_ position: Double, velocity: Double, target: Double) -> Double? {
        let distance = target - position
        if abs(distance) <= flingHandoff || abs(velocity) < flingMinVelocity { return nil }
        if sgn(distance) != sgn(velocity) { return nil }
        return min(distance / velocity, 1.2)
    }

    /// Position on the decay `t` seconds after the release.
    public static func decayPosition(start: Double, velocity: Double, tau: Double, t: Double) -> Double {
        start + velocity * tau * (1 - exp(-t / tau))
    }

    /// Velocity on the decay `t` seconds after the release.
    public static func decayVelocity(_ velocity: Double, tau: Double, t: Double) -> Double { velocity * exp(-t / tau) }

    /// Time (s) the decay reaches `flingHandoff` covers from its target (0 when it already is).
    public static func decayHandoffTime(start: Double, velocity: Double, tau: Double) -> Double {
        let reach = abs(velocity * tau)
        if reach <= flingHandoff { return 0 }
        return tau * log(reach / flingHandoff)
    }

    // MARK: Shuffle spin

    /// Where a spin from `start` to `target` begins its final run: `start` itself when the target is at least
    /// `spinMinTravel` covers away, otherwise a wind-up point that far on the far side of the target (the side the
    /// carousel is already on when it has room, else the other). Never outside 0…count-1.
    public static func spinVia(_ start: Double, target: Int, count: Int) -> Double {
        if count <= 1 { return start }
        let last = Double(count - 1)
        let t = Double(target)
        if abs(t - start) >= spinMinTravel { return start }
        let fromLeft = t - spinMinTravel
        let fromRight = t + spinMinTravel
        let preferLeft = start <= t
        let first = preferLeft ? fromLeft : fromRight
        let second = preferLeft ? fromRight : fromLeft
        if (0...last).contains(first) { return first }
        if (0...last).contains(second) { return second }
        // A short library: the far end with the most room.
        return t - 0 >= last - t ? 0 : last
    }

    /// Wind-up duration (ms) for a move of `covers`.
    public static func windupMs(_ covers: Double) -> Int {
        min(Int(Double(windupBaseMs) + Double(windupMsPerCover) * abs(covers)), windupMaxMs)
    }

    /// The final run's length (s) over `covers`.
    public static func spinDuration(_ covers: Double) -> Double {
        min(max(spinBaseS + spinPerLnS * log(1 + abs(covers)), spinMinS), spinMaxS)
    }

    /// Quartic ease-out position of the final run at time `t` of `duration`.
    public static func spinPosition(from: Double, to: Double, duration: Double, t: Double) -> Double {
        let u = clamp01(t / duration)
        return from + (to - from) * (1 - pow(1 - u, 4))
    }

    /// Its velocity (covers/s).
    public static func spinVelocity(from: Double, to: Double, duration: Double, t: Double) -> Double {
        let u = clamp01(t / duration)
        return (to - from) * 4 * pow(1 - u, 3) / duration
    }

    /// Time (s) the run reaches `spinHandoff` covers from its end (0 when the run is shorter than that).
    public static func spinHandoffTime(from: Double, to: Double, duration: Double) -> Double {
        let distance = abs(to - from)
        if distance <= spinHandoff { return 0 }
        return duration * (1 - pow(spinHandoff / distance, 0.25))
    }

    // MARK: Scrubber

    /// The cover a scrubber touch at `x` on a track `width` wide points at.
    public static func scrubberIndex(_ x: Double, width: Double, count: Int) -> Int {
        if count <= 1 || width <= 0 { return 0 }
        let f = clamp01(x / width)
        return min(max(roundHalfUp(f * Double(count - 1)), 0), count - 1)
    }

    /// The scrubber thumb's fraction along the track at `position`.
    public static func scrubberFraction(_ position: Double, count: Int) -> Double {
        count <= 1 ? 0 : clamp01(position / Double(count - 1))
    }

    // MARK: Sorting and the scrub letter

    private static let articles = ["the ", "a ", "an "]

    /// Sort key: case-folded, trimmed, a leading "The", "A" or "An" dropped.
    public static func sortKey(_ title: String) -> String {
        var s = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for a in articles where s.count > a.count && s.hasPrefix(a) {
            s = String(s.dropFirst(a.count).drop(while: { $0.isWhitespace }))
            break
        }
        return s
    }

    /// The letter shown while scrubbing: the sort key's first letter, upper case; "#" for digits and symbols.
    public static func indexLetter(_ title: String) -> String {
        guard let c = sortKey(title).first else { return "#" }
        return c.isLetter ? c.uppercased() : "#"
    }
}
