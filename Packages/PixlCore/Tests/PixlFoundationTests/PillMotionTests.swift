import Testing
@testable import PixlFoundation

/// Android `PillMotionTest` (branch library-motion), test for test, plus the slot-width rule.
@Suite struct PillMotionTests {
    private let lefts: [Double] = [4, 104, 254]
    private let widths: [Double] = [100, 150, 80]

    private func close(_ a: Double, _ b: Double, _ eps: Double = 1e-4) -> Bool { abs(a - b) <= eps }

    @Test func pillSitsOnATabAtWholePositionsAndBlendsBetweenThem() {
        var slot = PillMotion.interpolateSlot(1, lefts: lefts, widths: widths)
        #expect(close(slot.left, 104) && close(slot.width, 150))
        slot = PillMotion.interpolateSlot(0.5, lefts: lefts, widths: widths)
        #expect(close(slot.left, 54) && close(slot.width, 125))
        // Clamped outside the row.
        #expect(close(PillMotion.interpolateSlot(7, lefts: lefts, widths: widths).left, 254))
        #expect(close(PillMotion.interpolateSlot(-1, lefts: lefts, widths: widths).left, 4))
    }

    @Test func rightToLeftSlotsInterpolateTheSameWay() {
        let slot = PillMotion.interpolateSlot(1.5, lefts: [300, 150, 0], widths: [100, 100, 100])
        #expect(close(slot.left, 75))
    }

    @Test func stretchGrowsWithSpeedAndCaps() {
        #expect(close(PillMotion.stretchFraction(0), 0, 1e-6))
        let slow = PillMotion.stretchFraction(300)
        let fast = PillMotion.stretchFraction(1800)
        #expect(slow > 0 && slow < fast)
        #expect(close(PillMotion.stretchFraction(10_000), PillMotion.stretchMax, 1e-6))
        #expect(close(PillMotion.stretchFraction(-900), PillMotion.stretchFraction(900), 1e-6))
    }

    @Test func stretchWidensAndFlattensSquashFlattensMore() {
        let s = PillMotion.stretchMax
        #expect(close(PillMotion.widthScale(stretch: s, squash: 0), 1 + s, 1e-6))
        #expect(close(PillMotion.heightScale(stretch: s, squash: 0), 1 - s * PillMotion.heightPerStretch, 1e-6))
        #expect(PillMotion.heightScale(stretch: 0, squash: 0.1) < 1)
        #expect(PillMotion.widthScale(stretch: 0, squash: 0.1) > 1)
        #expect(close(PillMotion.heightScale(stretch: 0, squash: 0), 1, 1e-6))
    }

    @Test func slowReleaseGoesToTheNearestTab() {
        #expect(PillMotion.snapTarget(position: 2.4, velocity: 0, count: 5) == 2)
        #expect(PillMotion.snapTarget(position: 2.6, velocity: 1, count: 5) == 3)
        #expect(PillMotion.snapTarget(position: 2.4, velocity: -2, count: 5) == 2)
    }

    @Test func flingGoesOneTabInItsDirection() {
        #expect(PillMotion.snapTarget(position: 2.0, velocity: 6, count: 5) == 3)
        #expect(PillMotion.snapTarget(position: 2.9, velocity: 6, count: 5) == 3)
        #expect(PillMotion.snapTarget(position: 2.1, velocity: 6, count: 5) == 3)
        #expect(PillMotion.snapTarget(position: 2.0, velocity: -6, count: 5) == 1)
        #expect(PillMotion.snapTarget(position: 2.9, velocity: -6, count: 5) == 2)
        // Clamped at the ends.
        #expect(PillMotion.snapTarget(position: 4, velocity: 20, count: 5) == 4)
        #expect(PillMotion.snapTarget(position: 0, velocity: -20, count: 5) == 0)
        #expect(PillMotion.snapTarget(position: 0.3, velocity: 9, count: 1) == 0)
    }

    @Test func fingerXMapsToAFractionalTabInBothDirections() {
        let ltr: [Double] = [50, 150, 250]
        #expect(close(PillMotion.indexAt(x: 10, centers: ltr), 0, 1e-5))
        #expect(close(PillMotion.indexAt(x: 100, centers: ltr), 0.5, 1e-5))
        #expect(close(PillMotion.indexAt(x: 225, centers: ltr), 1.75, 1e-5))
        #expect(close(PillMotion.indexAt(x: 900, centers: ltr), 2, 1e-5))
        let rtl: [Double] = [250, 150, 50]
        #expect(close(PillMotion.indexAt(x: 200, centers: rtl), 0.5, 1e-5))
        #expect(close(PillMotion.indexAt(x: 0, centers: rtl), 2, 1e-5))
        #expect(close(PillMotion.indexAt(x: 400, centers: rtl), 0, 1e-5))
    }

    @Test func coverageIsOneOnTheTabAndFadesToZeroATabAway() {
        #expect(close(PillMotion.coverage(2, index: 2), 1, 1e-6))
        #expect(close(PillMotion.coverage(2.5, index: 2), 0.5, 1e-6))
        #expect(close(PillMotion.coverage(3.5, index: 2), 0, 1e-6))
    }

    @Test func arrivalIsTheCrossingOfTheLandingTab() {
        #expect(PillMotion.arrived(previous: 1.8, current: 2.05, landing: 2))
        #expect(PillMotion.arrived(previous: 2.3, current: 1.95, landing: 2))
        #expect(!PillMotion.arrived(previous: 1.2, current: 1.5, landing: 2))
        #expect(PillMotion.arrived(previous: 1.99, current: 1.999, landing: 2))
    }

    @Test func squashKickGrowsWithArrivalSpeedAndCaps() {
        #expect(close(PillMotion.arrivalSquashKick(0), 0, 1e-6))
        #expect(PillMotion.arrivalSquashKick(500) < PillMotion.arrivalSquashKick(1000))
        #expect(close(PillMotion.arrivalSquashKick(1e6), PillMotion.squashKickMax, 1e-6))
    }

    @Test func followerSettlesOnItsTargetWithASmallOvershoot() {
        var f = SpringFollower()
        f.snap(to: 0)
        var maxPos = 0.0
        var t = 0.0
        while t < 1 {
            f.step(toward: 1, dt: 1.0 / 120)
            maxPos = max(maxPos, f.position)
            t += 1.0 / 120
        }
        #expect(f.isSettled(at: 1), "settled after 1 s, at \(f.position)")
        #expect(maxPos > 1, "overshoots a touch")
        #expect(maxPos < 1.08, "but only a touch: \(maxPos)")
    }

    @Test func followerIsFrameRateIndependentAndSurvivesADroppedFrame() {
        var a = SpringFollower()
        var b = SpringFollower()
        for _ in 0 ..< 12 { a.step(toward: 3, dt: 1.0 / 120) }
        for _ in 0 ..< 6 { b.step(toward: 3, dt: 1.0 / 60) }
        #expect(abs(a.position - b.position) < 0.01)
        var c = SpringFollower()
        c.step(toward: 3, dt: 2) // a 2 s hitch is capped, so it cannot explode
        #expect(c.position >= -1 && c.position <= 4)
    }

    /// iOS only: the slot rule of Android's measure pass (equal share, natural + leftover, or overflow).
    @Test func slotsShareTheTrackOrOverflow() {
        // Equal: 3 labels of 40 + 2 × 16 = 72 each fit 352 / 3 → all 117.33.
        let equal = PillMotion.slotWidths(labelWidths: [40, 40, 30], padding: 16, viewport: 360)
        #expect(equal.widths.allSatisfy { close($0, 352.0 / 3) })
        #expect(close(equal.contentWidth, 360))
        // Natural + leftover: one long label (180 + 32) beats the 117 share but all fit 352 (336, 16 left over).
        let grown = PillMotion.slotWidths(labelWidths: [180, 30, 30], padding: 16, viewport: 360)
        #expect(close(grown.widths[0], 212 + 16.0 / 3) && close(grown.widths[1], 62 + 16.0 / 3))
        // Overflow: natural widths, the content is wider than the viewport.
        let over = PillMotion.slotWidths(labelWidths: [200, 200], padding: 16, viewport: 300)
        #expect(close(over.widths[0], 232) && close(over.contentWidth, 472))
    }
}
