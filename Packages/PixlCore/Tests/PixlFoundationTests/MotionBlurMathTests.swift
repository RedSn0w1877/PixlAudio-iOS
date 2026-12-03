import Foundation
import Testing
@testable import PixlFoundation

/// Android `MotionBlurMathTest` (branch library-motion), test for test, plus the sampler and the mini cover lean.
@Suite struct MotionBlurMathTests {
    private func close(_ a: Double, _ b: Double, _ eps: Double = 1e-6) -> Bool { abs(a - b) <= eps }

    @Test func noBlurAtRestOrBelowTheThreshold() {
        #expect(MotionBlurMath.bucket(for: 0) == 0)
        #expect(MotionBlurMath.bucket(for: MotionBlurMath.minSpeed) == 0)
        #expect(MotionBlurMath.bucket(for: -500) == 0)
    }

    @Test func bucketsClimbWithSpeedInEitherDirectionAndCap() {
        #expect(MotionBlurMath.bucket(for: MotionBlurMath.minSpeed + 1) == 1)
        let mid = MotionBlurMath.bucket(for: 3000)
        #expect((2 ... 3).contains(mid), "mid speed = \(mid)")
        #expect(MotionBlurMath.bucket(for: MotionBlurMath.fullSpeed) == MotionBlurMath.buckets)
        #expect(MotionBlurMath.bucket(for: -50_000) == MotionBlurMath.buckets)
    }

    @Test func sheetAndPillThresholds() {
        #expect(MotionBlurProfile.sheet.bucket(for: 1500) == 0)
        #expect(MotionBlurProfile.sheet.bucket(for: 20_000) == MotionBlurMath.sheetMaxBucket)
        #expect(MotionBlurProfile.pill.bucket(for: 9_000) == MotionBlurMath.pillMaxBucket)
    }

    @Test func radiusIsTwoPointsPerBucket() {
        #expect(MotionBlurMath.radius(bucket: 0) == 0)
        #expect(MotionBlurMath.radius(bucket: 1) == 2)
        #expect(MotionBlurMath.radius(bucket: 4) == 8)
        #expect(MotionBlurMath.radius(bucket: 9) == 8)
    }

    @Test func smoothingMovesPartWayToTheSample() {
        #expect(close(MotionBlurMath.smooth(0, 1000), 1000 * MotionBlurMath.smoothing, 1e-3))
    }

    @Test func aFrameIsLongPastOneAndAHalfRefreshPeriods() {
        #expect(!FrameCheck.isLongFrame(0.008_333_333, refreshHz: 120))
        #expect(!FrameCheck.isLongFrame(0.012, refreshHz: 120))
        #expect(FrameCheck.isLongFrame(0.0167, refreshHz: 120))
        #expect(!FrameCheck.isLongFrame(0.0167, refreshHz: 60))
        #expect(!FrameCheck.isLongFrame(0, refreshHz: 120))
    }

    @Test func staggerRowsStartOneStepApartAndFinishEased() {
        #expect(close(StaggerMotion.progress(0, index: 0), 0))
        #expect(close(StaggerMotion.progress(StaggerMotion.durationMs, index: 0), 1))
        #expect(close(StaggerMotion.progress(StaggerMotion.stepMs * 3, index: 3), 0))
        let half = StaggerMotion.progress(StaggerMotion.durationMs / 2, index: 0)
        #expect(half > 0.5, "ease-out is past half at half time: \(half)")
        #expect(close(StaggerMotion.progress(StaggerMotion.totalMs, index: StaggerMotion.maxItems - 1), 1))
    }

    /// iOS only: the per-frame sampler (Android's `rememberMotionBlur` loop) blurs a fast move and clears at rest.
    @Test func samplerBlursFastMovesAndClearsAfterTwoStillFrames() {
        var sampler = MotionBlurSampler(profile: .standard)
        let frame = 1.0 / 120
        var t = 0.0
        #expect(sampler.sample(0, at: t) == 0) // first sample: at rest
        var x = 0.0
        for _ in 0 ..< 12 { // 60 pt a frame = 7200 pt/s
            t += frame; x += 60
            sampler.sample(x, at: t)
        }
        #expect(sampler.bucket == MotionBlurMath.buckets)
        t += frame
        sampler.sample(x, at: t)
        t += frame
        #expect(sampler.sample(x, at: t) == 0, "two still frames drop it")
        // A jump after a long gap (asleep, or a change without animation) is a restart, not speed.
        #expect(sampler.sample(x + 900, at: t + 1) == 0)
    }

    /// iOS only: Android `miniArtLean` (28 pt × tanh(0.35 dx / 28 pt)).
    @Test func miniCoverLeanFollowsThenRubberBands() {
        #expect(close(MiniArtLean.lean(0), 0))
        #expect(close(MiniArtLean.lean(10), 28 * tanh(0.35 * 10 / 28)))
        #expect(MiniArtLean.lean(1000) < 28 && MiniArtLean.lean(1000) > 27.9)
        #expect(close(MiniArtLean.lean(-40), -MiniArtLean.lean(40)))
        #expect(MiniArtLean.lean(5, max: 0) == 0)
    }
}
