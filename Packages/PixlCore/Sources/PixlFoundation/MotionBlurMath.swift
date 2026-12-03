// Motion blur and the other motion of the Library batch (Android `MotionBlurMath.kt`, `FirstAppearanceStagger.kt`,
// the mini player's `miniArtLean`; branch library-motion, owner item 3), the pure part: a directional blur
// proportional to speed, zero at rest, quantised into a few radius buckets so the effect is swapped only when the
// bucket changes (never per frame); the staggered first rows; the mini cover's rubber-banded lean.

import Foundation

public enum MotionBlurMath {
    /// Radius buckets above zero; bucket k blurs k × `radiusStep` pt.
    public static let buckets = 4
    public static let radiusStep = 2.0

    /// Default thresholds (pager, cover art): no blur below `minSpeed`, the top bucket from `fullSpeed` (pt/s).
    public static let minSpeed = 900.0
    public static let fullSpeed = 5000.0

    /// The player sheet moves faster and is bigger: it starts later and stops at bucket 3.
    public static let sheetMinSpeed = 1800.0
    public static let sheetFullSpeed = 7000.0
    public static let sheetMaxBucket = 3

    /// The pill: from a brisk tap-travel up, at most 6 pt.
    public static let pillMinSpeed = 1100.0
    public static let pillFullSpeed = 3600.0
    public static let pillMaxBucket = 3

    /// Velocity smoothing per frame (exponential moving average weight of the new sample).
    public static let smoothing = 0.45

    /// Frames without movement before the blur drops to zero and the sampler sleeps.
    public static let stillFrames = 2

    /// Movement under this (pt) in a frame counts as still.
    public static let stillDistance = 0.5

    /// Bucket (0 = no blur) for `speed` (pt/s). Linear from `minSpeed` (bucket 1 just above it) to `fullSpeed`
    /// (bucket `maxBucket`).
    public static func bucket(for speed: Double, minSpeed: Double = minSpeed, fullSpeed: Double = fullSpeed,
                              maxBucket: Int = buckets) -> Int {
        let s = abs(speed)
        if s <= minSpeed || maxBucket <= 0 { return 0 }
        let t = min(max((s - minSpeed) / (fullSpeed - minSpeed), 0), 1)
        return min(max(Int((t * Double(maxBucket)).rounded(.up)), 1), maxBucket)
    }

    /// Blur radius of `bucket` in pt.
    public static func radius(bucket: Int) -> Double { Double(min(max(bucket, 0), buckets)) * radiusStep }

    /// One smoothing step of the velocity estimate.
    public static func smooth(_ previous: Double, _ sample: Double) -> Double { previous + (sample - previous) * smoothing }
}

/// One target's thresholds (Android's `rememberMotionBlur` arguments).
public struct MotionBlurProfile: Sendable, Hashable {
    public var minSpeed: Double
    public var fullSpeed: Double
    public var maxBucket: Int

    public init(minSpeed: Double, fullSpeed: Double, maxBucket: Int) {
        self.minSpeed = minSpeed
        self.fullSpeed = fullSpeed
        self.maxBucket = maxBucket
    }

    /// Library pager, the full player's cover swipe, the mini cover lean: 900 → 5000 pt/s, up to 8 pt.
    public static let standard = MotionBlurProfile(minSpeed: MotionBlurMath.minSpeed, fullSpeed: MotionBlurMath.fullSpeed,
                                                   maxBucket: MotionBlurMath.buckets)
    /// The player sheet flung open / closed (vertical): 1800 → 7000 pt/s, up to 6 pt.
    public static let sheet = MotionBlurProfile(minSpeed: MotionBlurMath.sheetMinSpeed,
                                                fullSpeed: MotionBlurMath.sheetFullSpeed,
                                                maxBucket: MotionBlurMath.sheetMaxBucket)
    /// The pill (sideways): 1100 → 3600 pt/s, up to 6 pt.
    public static let pill = MotionBlurProfile(minSpeed: MotionBlurMath.pillMinSpeed,
                                               fullSpeed: MotionBlurMath.pillFullSpeed,
                                               maxBucket: MotionBlurMath.pillMaxBucket)

    public func bucket(for speed: Double) -> Int {
        MotionBlurMath.bucket(for: speed, minSpeed: minSpeed, fullSpeed: fullSpeed, maxBucket: maxBucket)
    }
}

/// Android's blur sampler loop, fed one position (pt) per frame: smooths the velocity, maps it to a bucket and drops
/// to 0 after `stillFrames` frames without movement. A jump with a long gap before it (the first sample after a rest,
/// a change made without animation) restarts it rather than counting as speed.
public struct MotionBlurSampler: Sendable, Hashable {
    public var profile: MotionBlurProfile
    public private(set) var bucket = 0
    public private(set) var velocity = 0.0
    private var last: Double?
    private var lastTime = 0.0
    private var still = 0

    /// Samples further apart than this restart the estimate (the sampler was asleep).
    public static let restartGap = 0.1

    public init(profile: MotionBlurProfile = .standard) {
        self.profile = profile
    }

    /// Feeds `position` at `time` (seconds); returns the bucket.
    @discardableResult
    public mutating func sample(_ position: Double, at time: Double) -> Int {
        guard let previous = last, time - lastTime <= Self.restartGap else {
            reset(at: position, time: time)
            return bucket
        }
        let dt = max(time - lastTime, 1e-3)
        let delta = position - previous
        last = position
        lastTime = time
        velocity = MotionBlurMath.smooth(velocity, delta / dt)
        still = abs(delta) < MotionBlurMath.stillDistance ? still + 1 : 0
        bucket = still >= MotionBlurMath.stillFrames ? 0 : profile.bucket(for: velocity)
        return bucket
    }

    /// At rest at `position` (no blur).
    public mutating func reset(at position: Double? = nil, time: Double = 0) {
        last = position
        lastTime = time
        velocity = 0
        still = 0
        bucket = 0
    }
}

/// Frame check for the motion work (pill, blur samplers): a frame interval longer than 1.5 refresh periods is a
/// dropped frame.
public enum FrameCheck {
    /// True when `interval` (seconds) missed at least one vsync at `refreshHz`.
    public static func isLongFrame(_ interval: Double, refreshHz: Double) -> Bool {
        if interval <= 0 || refreshHz <= 0 { return false }
        return interval > (1 / refreshHz) * 1.5
    }
}

/// Library rows entering: the first rows of a tab rise 20 pt and fade in, 32 ms apart, 280 ms each (cubic ease-out),
/// the first time the tab shows content.
public enum StaggerMotion {
    public static let maxItems = 12
    public static let stepMs = 32.0
    public static let durationMs = 280.0
    public static let offset = 20.0

    /// Length of the whole entrance (the last staggered row finishing).
    public static let totalMs = Double(maxItems - 1) * stepMs + durationMs

    /// Eased progress (0…1, cubic ease-out) of row `index` at `clockMs`.
    public static func progress(_ clockMs: Double, index: Int) -> Double {
        let t = min(max((clockMs - Double(index) * stepMs) / durationMs, 0), 1)
        let inv = 1 - t
        return 1 - inv * inv * inv
    }
}

/// The mini player's cover leaning with a swipe-to-skip drag (Android `miniArtLean`).
public enum MiniArtLean {
    /// Furthest the cover leans (pt).
    public static let maxLean = 28.0
    /// The spring back on release / commit.
    public static let springStiffness = 500.0
    public static let springDamping = 0.6

    /// Rubber-banded lean for a drag of `dx`: 35 % of the drag, easing to `max`.
    public static func lean(_ dx: Double, max: Double = maxLean) -> Double {
        if max <= 0 { return 0 }
        return max * tanh(dx * 0.35 / max)
    }
}

/// Springy press of header buttons and the tab row's Edit button (Android `SpringyPress.kt`).
public enum SpringyPress {
    public static let scale = 0.88
    public static let damping = 0.45
    public static let stiffness = 800.0
}

/// SwiftUI's `spring(response:dampingFraction:)` for a Compose spring (unit mass): response = 2π / √stiffness.
public enum ComposeSpring {
    public static func response(stiffness: Double) -> Double { 2 * Double.pi / stiffness.squareRoot() }
}
