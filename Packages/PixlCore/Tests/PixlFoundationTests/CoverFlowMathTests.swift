import Testing
@testable import PixlFoundation

/// Android `CoverFlowMathTest` (PR #78, coverflow-albums), test for test: same inputs and tolerances, positions in
/// Double.
@Suite struct CoverFlowMathTests {
    private typealias M = CoverFlowMath

    private func close(_ a: Double, _ b: Double, _ eps: Double = 1e-5) -> Bool { abs(a - b) <= eps }

    @Test func theCentreCoverIsFlatFullSizeAndOnTop() {
        #expect(close(M.rotationY(0), 0))
        #expect(close(M.offsetX(0), 0))
        #expect(close(M.scale(0), 1))
        #expect(close(M.alpha(0), 1))
        #expect(M.zIndex(0) == 0)
        #expect(M.zIndex(1) < M.zIndex(0))
        #expect(M.zIndex(-1) < M.zIndex(0))
    }

    /// Android's sign: positive pushes a layer's right edge away; a right-hand cover faces the middle when its left edge
    /// recedes, so it turns negative. The app's `CoverFlowFacingTests` checks the look on rendered pixels.
    @Test func stackCoversFaceTheMiddleTheRightStackTurnsNegativeTheLeftPositive() {
        #expect(close(M.rotationY(1), -M.sideAngle, 1e-4))
        #expect(close(M.rotationY(-1), M.sideAngle, 1e-4))
        #expect(close(M.rotationY(3), -M.sideAngle, 1e-4))
        #expect(close(M.rotationY(-4.2), M.sideAngle, 1e-4))
    }

    @Test func aCoverOnlyTurnsWithinTheLastSlotBeforeTheMiddleEasingInAndOut() {
        #expect(M.turn(0) == 0)
        #expect(close(M.turn(0.5), 0.5))
        #expect(M.turn(1) == 1)
        #expect(M.turn(2.5) == 1)
        // Smoothstep: flat-ish at both ends of the slot.
        #expect(M.turn(0.1) < 0.05)
        #expect(M.turn(0.9) > 0.95)
        var last = -1.0
        var a = 0.0
        while a <= 1.5 {
            let t = M.turn(a)
            #expect(t >= last)
            last = t
            a += 0.02
        }
        // Beyond one slot every stack cover holds the same angle and depth.
        #expect(close(M.rotationY(1), M.rotationY(2.6)))
        #expect(close(M.scale(1), M.sideScale, 1e-4))
        #expect(close(M.scale(3.7), M.sideScale, 1e-4))
    }

    @Test func aWideCentreGapThenTightStacks() {
        #expect(close(M.offsetX(1), M.firstOffset, 1e-4))
        #expect(close(M.offsetX(3), M.firstOffset + 2 * M.stackStep, 1e-4))
        #expect(close(M.offsetX(-2), -M.offsetX(2)))
        // Side spacing 22-30 % of a cover; the centre gap at least twice that.
        #expect((0.22...0.30).contains(M.stackStep))
        #expect(M.firstOffset >= 2 * M.stackStep)
        // The first neighbour clears the middle cover (its half, plus a little).
        #expect(M.firstOffset > 0.5 + 0.1)
        // Linear (an even glide) across the gap, monotonic everywhere.
        #expect(close(M.offsetX(0.5), M.firstOffset * 0.5))
        var last = -1.0
        var d = 0.0
        while d <= 5 {
            let x = M.offsetX(d)
            #expect(x >= last)
            last = x
            d += 0.05
        }
    }

    @Test func nearerTheMiddleDrawsInFrontInBothStacks() {
        #expect(M.zIndex(1) > M.zIndex(2))
        #expect(M.zIndex(-1) > M.zIndex(-2))
        #expect(M.zIndex(-2.25) > M.zIndex(-3.25))
        // A cover passing the middle: the one arriving goes on top at the halfway point.
        #expect(M.zIndex(0.4) > M.zIndex(-0.6))
        #expect(M.zIndex(0.6) < M.zIndex(-0.4))
    }

    @Test func theCameraScalesWithTheCover() {
        #expect(close(2 * M.cameraDistance(300), M.cameraDistance(600), 1e-4))
        #expect(close(M.cameraDistance(720), M.cameraCovers * 720 / 72, 1e-4))
        // iOS: the same camera in points, 2.6 S.
        #expect(close(M.perspectiveDistance(200), 520, 1e-9))
        #expect(close(2 * M.perspectiveDistance(150), M.perspectiveDistance(300), 1e-9))
    }

    @Test func coversFadeOutAtTheWindowEdge() {
        #expect(M.alpha(4) == 1)
        #expect(close(M.alpha(5), 0.5))
        #expect(M.alpha(5.5) == 0)
    }

    @Test func reduceMotionLaysTheCoversFlatSideBySide() {
        #expect(M.rotationY(1, flat: true) == 0)
        #expect(close(M.offsetX(2, flat: true), M.flatStep * 2))
        #expect(close(M.scale(2, flat: true), M.flatSideScale))
    }

    @Test func centreIndexAndWindow() {
        #expect(M.centreIndex(2.49, count: 10) == 2)
        #expect(M.centreIndex(2.5, count: 10) == 3)
        #expect(M.centreIndex(-0.4, count: 10) == 0)
        #expect(M.centreIndex(9.4, count: 10) == 9)
        #expect(M.windowStart(2) == 0)
        #expect(M.windowEnd(2, count: 100) == 7)
        #expect(M.windowEnd(8, count: 10) == 9)
        // At most 11 built.
        #expect(M.windowEnd(50, count: 100) - M.windowStart(50) + 1 == 11)
    }

    @Test func tapsLandOnTheCentreInsideItsWidthElseOnTheNearestSideCover() {
        #expect(M.hitIndex(0.4, position: 5, count: 20) == 5)
        #expect(M.hitIndex(0.7, position: 5, count: 20) == 6)
        #expect(M.hitIndex(-0.7, position: 5, count: 20) == 4)
        #expect(M.hitIndex(M.offsetX(3), position: 5, count: 20) == 8)
        #expect(M.hitIndex(0, position: 0, count: 0) == -1)
    }

    @Test func draggingResistsPastTheEnds() {
        #expect(close(M.dragTo(3, deltaCovers: 0.5, count: 10), 3.5))
        let past = M.dragTo(-0.1, deltaCovers: -0.2, count: 10)
        #expect(close(past, -0.1 - 0.2 * M.edgeResistance))
        #expect(close(M.dragTo(-0.4, deltaCovers: -5, count: 10), -M.edgeLimit))
        #expect(close(M.dragTo(9.4, deltaCovers: 5, count: 10), 9 + M.edgeLimit))
    }

    @Test func aFlingLandsOnAWholeCoverInItsDirection() {
        // Slow: nearest.
        #expect(M.snapTarget(3.3, velocity: 0.5, count: 20) == 3)
        // A flick moves at least one cover the way it was thrown.
        #expect(M.snapTarget(3.1, velocity: 1.5, count: 20) == 4)
        #expect(M.snapTarget(2.9, velocity: -1.5, count: 20) == 2)
        // Fast: velocity × tau.
        #expect(M.snapTarget(3, velocity: 30, count: 100) == Int((3 + 30 * M.flingTau + 0.5).rounded(.down)))
        // Clamped to the ends.
        #expect(M.snapTarget(8, velocity: 100, count: 10) == 9)
        #expect(M.snapTarget(1, velocity: -100, count: 10) == 0)
    }

    @Test func theDecayGlidesExactlyOntoItsTargetAndHandsOverCloseToIt() throws {
        let start = 3.0
        let v = 30.0
        let target = Double(M.snapTarget(start, velocity: v, count: 100))
        let tau = try #require(M.decayTau(start, velocity: v, target: target))
        // Asymptote = target.
        #expect(close(M.decayPosition(start: start, velocity: v, tau: tau, t: 100), target, 1e-3))
        let th = M.decayHandoffTime(start: start, velocity: v, tau: tau)
        let atHandoff = M.decayPosition(start: start, velocity: v, tau: tau, t: th)
        #expect(close(target - atHandoff, M.flingHandoff, 1e-3))
        #expect(close(M.decayVelocity(v, tau: tau, t: 0), v))
        #expect(M.decayVelocity(v, tau: tau, t: th) < v)
        // No decay when the target is behind or too close.
        #expect(M.decayTau(5, velocity: 3, target: 4) == nil)
        #expect(M.decayTau(5, velocity: 3, target: 5.1) == nil)
    }

    @Test func aShortSpinWindsUpSoItAlwaysTravelsFar() {
        // Far enough: straight there.
        #expect(M.spinVia(0, target: 40, count: 100) == 0)
        // Close: starts its run spinMinTravel before the target.
        #expect(close(M.spinVia(20, target: 23, count: 100), 23 - M.spinMinTravel))
        // No room on the left: from the right.
        #expect(close(M.spinVia(2, target: 5, count: 100), 5 + M.spinMinTravel))
        // A tiny library: the far end.
        let tiny = M.spinVia(1, target: 2, count: 6)
        #expect(tiny == 0 || tiny == 5)
        #expect(abs(tiny - 2) >= 2)
        #expect(M.spinVia(3, target: 0, count: 1) == 3)
    }

    @Test func theSpinIsAQuarticEaseOutThatHandsOverToTheLandingSpring() {
        let from = 0.0
        let to = 50.0
        let duration = M.spinDuration(to - from)
        #expect((M.spinMinS...M.spinMaxS).contains(duration))
        #expect(M.spinPosition(from: from, to: to, duration: duration, t: 0) == from)
        #expect(close(M.spinPosition(from: from, to: to, duration: duration, t: duration), to, 1e-4))
        #expect(close(M.spinVelocity(from: from, to: to, duration: duration, t: duration), 0, 1e-4))
        // Fastest at the start.
        #expect(M.spinVelocity(from: from, to: to, duration: duration, t: 0)
            > M.spinVelocity(from: from, to: to, duration: duration, t: duration / 2))
        let th = M.spinHandoffTime(from: from, to: to, duration: duration)
        #expect(close(to - M.spinPosition(from: from, to: to, duration: duration, t: th), M.spinHandoff, 1e-3))
        #expect(M.spinHandoffTime(from: 0, to: 0.3, duration: 1) == 0)
        // Longer runs take longer, within bounds.
        #expect(M.spinDuration(300) >= M.spinDuration(14))
        #expect(M.windupMs(1000) == M.windupMaxMs)
    }

    @Test func scrubberMapsTouchesToCoversAndThePositionBack() {
        #expect(M.scrubberIndex(-10, width: 300, count: 100) == 0)
        #expect(M.scrubberIndex(400, width: 300, count: 100) == 99)
        #expect(M.scrubberIndex(151.5, width: 300, count: 100) == 50)
        #expect(M.scrubberIndex(100, width: 300, count: 1) == 0)
        #expect(close(M.scrubberFraction(49.5, count: 100), 0.5))
        #expect(M.scrubberFraction(120, count: 100) == 1)
        #expect(M.scrubberFraction(3, count: 1) == 0)
    }

    @Test func sortingDropsLeadingArticlesAndTheLetterIsUpperCaseOrAHash() {
        #expect(M.sortKey("The Beatles") == "beatles")
        #expect(M.sortKey("The") == "the")
        #expect(M.sortKey("  Moon Safari ") == "moon safari")
        #expect(M.indexLetter("the Beatles") == "B")
        #expect(M.indexLetter("1989") == "#")
        #expect(M.indexLetter("") == "#")
        #expect(M.indexLetter("été") == "É")
    }
}
