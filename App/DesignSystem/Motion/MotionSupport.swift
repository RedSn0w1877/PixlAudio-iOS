import PixlFoundation
import QuartzCore
import SwiftUI
import UIKit

// Small motion pieces of the Library batch (Android branch library-motion, owner items 2 and 3): the frame ticker the
// pill and the row entrance run on, the springy press of header buttons, the staggered first rows.

/// A `CADisplayLink` (up to 120 Hz) that runs only between `start()` and `stop()`; the owner stops it as soon as its
/// animation settles, so nothing ticks while idle.
final class DisplayLinkTicker: NSObject {
    private var link: CADisplayLink?
    private let onFrame: (CADisplayLink) -> Void

    init(onFrame: @escaping (CADisplayLink) -> Void) {
        self.onFrame = onFrame
    }

    var isRunning: Bool { link != nil }

    func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        onFrame(link)
    }
}

// MARK: - Springy press

/// Android `springyPress` (header square buttons, the tab row's Edit button): the whole button — its glass included —
/// shrinks to 0.88 while pressed and springs back with a little overshoot (damping 0.45, stiffness 800).
struct SpringyPressButtonStyle: ButtonStyle {
    var pressedScale = CGFloat(SpringyPress.scale)

    static let spring = Animation.spring(response: ComposeSpring.response(stiffness: SpringyPress.stiffness),
                                         dampingFraction: SpringyPress.damping)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .animation(Self.spring, value: configuration.isPressed)
    }
}

// MARK: - First appearance stagger

/// One tab's row entrance (Android `FirstAppearanceStagger`): the first `StaggerMotion.maxItems` rows rise 20 pt and
/// fade in, 32 ms apart, 280 ms each, the first time the tab shows content while its page is on screen. One clock per
/// tab, read in each row's modifier (only the modifier re-runs, never the row); once played it never plays again in
/// this process. Reduce Motion: no entrance.
///
/// Rows are hidden only while an entrance is really running, and a running one ends by itself after its own length even
/// when no frame ever arrives. A library full of songs once showed an empty page (owner's phone, 2026-12-30), so nothing
/// that can fail to happen (a page reported as visible, a display link) may decide whether songs can be seen.
@Observable
final class StaggerClock {
    /// Milliseconds into the entrance; rows read it while `isActive`.
    private(set) var ms: Double = 0
    /// False once played (or with Reduce Motion): rows then sit at rest.
    private(set) var isActive: Bool
    /// The entrance is under way: only then may a row be anything but fully visible.
    private(set) var isRunning = false

    @ObservationIgnored private var hasContent = false
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var startTime: CFTimeInterval?
    @ObservationIgnored private var ticker: DisplayLinkTicker!
    @ObservationIgnored private var deadline: Task<Void, Never>?
    /// Past the entrance's own length: a slow first frame still plays it, a missing one can't hide anything for long.
    static let deadlineMs = StaggerMotion.totalMs + 400

    init(skip: Bool = UIAccessibility.isReduceMotionEnabled) {
        isActive = !skip
        if skip { ms = StaggerMotion.totalMs }
        ticker = DisplayLinkTicker { [weak self] link in self?.frame(link) }
    }

    /// The real rows are showing (not an empty or loading state).
    func setHasContent(_ value: Bool) {
        hasContent = value
        startIfReady()
    }

    /// The tab's page is on screen (a neighbour starts as it slides in).
    func setVisible(_ value: Bool) {
        isVisible = value
        startIfReady()
    }

    private func startIfReady() {
        guard isActive, hasContent, isVisible, !isRunning else { return }
        startTime = nil
        isRunning = true
        ticker.start()
        deadline = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(Self.deadlineMs))
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    /// Row `index`'s progress (0…1): 1 for every row that has no entrance to play right now.
    func progress(index: Int?) -> Double {
        guard isRunning, let index, index < StaggerMotion.maxItems else { return 1 }
        return StaggerMotion.progress(ms, index: index)
    }

    private func finish() {
        guard isActive else { return }
        ticker.stop()
        deadline?.cancel()
        deadline = nil
        ms = StaggerMotion.totalMs
        isRunning = false
        isActive = false
    }

    private func frame(_ link: CADisplayLink) {
        let start = startTime ?? link.timestamp
        startTime = start
        let elapsed = (link.timestamp - start) * 1000
        if elapsed >= StaggerMotion.totalMs {
            finish()
        } else {
            ms = elapsed
        }
    }
}

/// Row `index`'s entrance on `clock` (a no-op past the first rows, once played, or without a clock). Always the same
/// modifiers, so a row keeps its identity when the entrance ends.
private struct StaggerIn: ViewModifier {
    let clock: StaggerClock?
    let index: Int?

    func body(content: Content) -> some View {
        let progress = clock?.progress(index: index) ?? 1
        content
            .opacity(progress)
            .offset(y: CGFloat((1 - progress) * StaggerMotion.offset))
    }
}

extension View {
    /// Android `Modifier.staggerIn(stagger, index)`.
    func staggerIn(_ clock: StaggerClock?, index: Int?) -> some View {
        modifier(StaggerIn(clock: clock, index: index))
    }
}

// MARK: - Haptics of the pill

/// The pill's haptics at Android's moments: `SegmentTick` (pressing the pill or a tab), `SegmentFrequentTick` (each
/// tab crossed while engaged), `Confirm` (landing). Prepared generators; silent while Haptic feedback is off.
final class PillHaptics {
    static let shared = PillHaptics()

    private let tick = UIImpactFeedbackGenerator(style: .light)
    private let crossing = UISelectionFeedbackGenerator()
    private let confirm = UIImpactFeedbackGenerator(style: .medium)

    func segmentTick() {
        guard HapticsPreference.isEnabled else { return }
        tick.impactOccurred(intensity: 0.7)
        crossing.prepare()
    }

    func crossingTick() {
        guard HapticsPreference.isEnabled else { return }
        crossing.selectionChanged()
        crossing.prepare()
    }

    func landed() {
        guard HapticsPreference.isEnabled else { return }
        confirm.impactOccurred()
    }
}
