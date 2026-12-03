// The springy selection pill of the Library tabs and the Search filters (Android `PillMotion.kt`, branch
// library-motion, owner item 2), as pure maths so every number is tested and matches Android exactly.
//
// Units: positions are fractional tab indexes (2.5 = halfway between the third and fourth tab), velocities are tabs
// per second unless the name says pt, sizes are points (1 dp = 1 pt).
//
// - The pill never moves by itself: it chases a target (the pager's position, the finger while dragging, or the
//   selected tab) through `SpringFollower` with the FOLLOW spring, so it trails the finger a touch and overshoots a
//   touch when it lands.
// - Speed stretches it along the row (`stretchFraction`): wider by up to 32 %, a little shorter, corners always fully
//   round. Landing on a tab adds a short squash (`SpringFollower` with the SQUASH spring, kicked by
//   `arrivalSquashKick`).
// - Letting go picks a tab with `snapTarget`: a fling goes one tab in its direction, a slow release to the nearest.

import Foundation

public enum PillMotion {
    /// The pill chasing its target. ~0.17 s to settle from a tab away, ~3 % overshoot.
    public static let followStiffness = 900.0
    public static let followDamping = 0.72

    /// The pager travelling to a tapped tab or to the tab a drag was released on (page content).
    public static let travelStiffness = 420.0
    public static let travelDamping = 0.78

    /// The landing squash: soft and wobbly, settles in ~0.35 s.
    public static let squashStiffness = 700.0
    public static let squashDamping = 0.42

    /// Speed at which the stretch is full, and the full stretch (fraction of the pill's width).
    public static let stretchFullSpeed = 2400.0
    public static let stretchMax = 0.32

    /// How much of the stretch the height gives back (a 32 % stretch makes it 7 % shorter).
    public static let heightPerStretch = 0.22

    /// Landing squash: kick velocity per pt/s of arrival speed, and its cap (fraction).
    public static let squashKickPerSpeed = 0.0028
    public static let squashKickMax = 4.2
    public static let squashMax = 0.12

    /// A release faster than this (tabs per second) is a fling: one tab in its direction.
    public static let flingMinTabsPerSecond = 2.5

    /// Below these the follower counts as settled.
    public static let settlePosition = 0.0015
    public static let settleVelocity = 0.02

    /// Press: the pill and a pressed tab label shrink to this.
    public static let pressScale = 0.94

    /// Track height, pill inset inside the track, side padding of a tab label (Search uses 10), the margin kept
    /// round the pill's tab when the row scrolls, and how close to the pill a touch grabs it (pt).
    public static let trackHeight = 48.0
    public static let pillInset = 4.0
    public static let slotPadding = 16.0
    public static let searchSlotPadding = 10.0
    public static let scrollMargin = 24.0
    public static let grabReach = 8.0

    /// Reduce Motion: the pill jumps and fades in over this long.
    public static let reducedFadeSeconds = 0.15

    /// Left edge and width of the pill at `position` between the tab slots (`lefts`, `widths`, physical, so right to
    /// left layouts just have decreasing lefts).
    public static func interpolateSlot(_ position: Double, lefts: [Double], widths: [Double]) -> (left: Double, width: Double) {
        let count = min(lefts.count, widths.count)
        guard count > 0 else { return (0, 0) }
        let p = min(max(position, 0), Double(count - 1))
        let i = min(max(Int(p.rounded(.down)), 0), count - 1)
        let j = min(i + 1, count - 1)
        let f = p - Double(i)
        return (lefts[i] + (lefts[j] - lefts[i]) * f, widths[i] + (widths[j] - widths[i]) * f)
    }

    /// Extra width from speed (0…`stretchMax`); eased out so slow drags barely stretch.
    public static func stretchFraction(_ speed: Double) -> Double {
        let x = min(max(abs(speed) / stretchFullSpeed, 0), 1)
        let eased = 1 - (1 - x) * (1 - x)
        return eased * stretchMax
    }

    /// Width multiplier for a stretch and a landing squash (squash > 0 = wider and shorter).
    public static func widthScale(stretch: Double, squash: Double) -> Double { 1 + stretch + squash * 0.6 }

    /// Height multiplier for a stretch and a landing squash.
    public static func heightScale(stretch: Double, squash: Double) -> Double {
        min(max(1 - stretch * heightPerStretch - squash, 0.75), 1.1)
    }

    /// Kick (squash velocity, per second) for landing at `speed` pt/s.
    public static func arrivalSquashKick(_ speed: Double) -> Double { min(abs(speed) * squashKickPerSpeed, squashKickMax) }

    /// The tab a release at `position` picks: past `minFling` the next tab in the fling's direction (counted from
    /// where the pill is, so a fling from 2.0 forward is 3 and from 2.9 forward is also 3), otherwise the nearest.
    public static func snapTarget(position: Double, velocity: Double, count: Int,
                                  minFling: Double = flingMinTabsPerSecond) -> Int {
        guard count > 1 else { return 0 }
        let target: Int
        if velocity > minFling {
            target = Int((position + 1e-3).rounded(.down)) + 1
        } else if velocity < -minFling {
            target = Int((position - 1e-3).rounded(.up)) - 1
        } else {
            target = Int(kotlinRound(position))
        }
        return min(max(target, 0), count - 1)
    }

    /// Fractional tab index under `x` (physical pt), piecewise linear between the slot `centers`; works for
    /// increasing (left to right) and decreasing (right to left) centers. Clamped to the first and last tab.
    public static func indexAt(x: Double, centers: [Double]) -> Double {
        let count = centers.count
        guard count > 1 else { return 0 }
        let increasing = centers[count - 1] >= centers[0]
        for i in 0 ..< count - 1 {
            let a = centers[i]
            let b = centers[i + 1]
            let inside = increasing ? x <= b : x >= b
            if inside {
                let span = b - a
                if span == 0 { return Double(i) }
                return min(max(Double(i) + (x - a) / span, 0), Double(count - 1))
            }
        }
        return Double(count - 1)
    }

    /// How much of the pill sits on tab `index` (1 = centred on it, 0 = a tab or more away).
    public static func coverage(_ position: Double, index: Int) -> Double {
        min(max(1 - abs(position - Double(index)), 0), 1)
    }

    /// The tab the pill is over, for the crossing haptic.
    public static func nearestTab(_ position: Double, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(Int(kotlinRound(position)), 0), count - 1)
    }

    /// True when the pill passed or reached `landing` between `previous` and `current` (sign change or arrival
    /// within `settlePosition`): the moment of the landing squash and confirm haptic.
    public static func arrived(previous: Double, current: Double, landing: Int) -> Bool {
        let a = previous - Double(landing)
        let b = current - Double(landing)
        if abs(b) <= settlePosition * 4 { return true }
        return (a < 0 && b >= 0) || (a > 0 && b <= 0)
    }

    /// The tab slots' widths (Android `SegmentedPillTabs` measure pass): each label + `padding` each side; when all
    /// slots fit at an equal share they all take it; when they fit, natural width + an equal share of the leftover;
    /// otherwise natural widths (the row scrolls). Returns the widths and the content width (≥ `viewport`).
    public static func slotWidths(labelWidths: [Double], padding: Double, viewport: Double,
                                  inset: Double = pillInset) -> (widths: [Double], contentWidth: Double) {
        let n = labelWidths.count
        guard n > 0 else { return ([], max(viewport, 0)) }
        var widths = labelWidths.map { $0 + padding * 2 }
        let natural = widths.reduce(0, +)
        let widest = widths.max() ?? 0
        let available = viewport - inset * 2
        if available / Double(n) >= widest {
            widths = Array(repeating: available / Double(n), count: n)
        } else if natural <= available {
            let share = (available - natural) / Double(n)
            widths = widths.map { $0 + share }
        }
        let total = widths.reduce(0, +)
        return (widths, max(viewport, total + inset * 2))
    }

    /// Kotlin's `roundToInt` (half away from zero for positives, half up: `floor(x + 0.5)`).
    private static func kotlinRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }
}

/// A damped spring chasing a moving target, stepped by the frame time (semi-implicit Euler in 4 ms sub-steps, stable
/// for every stiffness used here). A value type: no allocation per step.
public struct SpringFollower: Sendable, Hashable {
    public var stiffness: Double
    public var dampingRatio: Double
    public var position = 0.0
    public var velocity = 0.0

    public init(stiffness: Double = PillMotion.followStiffness, dampingRatio: Double = PillMotion.followDamping) {
        self.stiffness = stiffness
        self.dampingRatio = dampingRatio
    }

    public mutating func snap(to value: Double) {
        position = value
        velocity = 0
    }

    /// Advances `dt` seconds (capped at 64 ms so a dropped frame doesn't fling it) toward `target`.
    public mutating func step(toward target: Double, dt: Double) {
        var remaining = min(max(dt, 0), Self.maxStep)
        let damping = 2 * dampingRatio * stiffness.squareRoot()
        while remaining > 0 {
            let h = remaining < Self.subStep ? remaining : Self.subStep
            let accel = -stiffness * (position - target) - damping * velocity
            velocity += accel * h
            position += velocity * h
            remaining -= h
        }
    }

    public func isSettled(at target: Double, positionEpsilon: Double = PillMotion.settlePosition,
                          velocityEpsilon: Double = PillMotion.settleVelocity) -> Bool {
        abs(position - target) < positionEpsilon && abs(velocity) < velocityEpsilon
    }

    private static let subStep = 0.004
    private static let maxStep = 0.064
}
