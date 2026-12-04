import Testing
@testable import PixlFoundation

/// Port of Android `PlayerCoverLayoutTest` (branch `live-canvas`, 2026-12-03), plus the card's drag and swipe rules.
@Suite struct PlayerCoverLayoutTests {
    @Test func theCardFillsTheWidthMinusTheGuttersAndIsCentredInTheFreeSpace() {
        // 1080 wide, free space from 300 (under the top bar) to 1500 (the title).
        let p = PlayerCoverLayout.place(width: 1080, top: 300, bottom: 1500, gutter: 66, minGap: 44)
        #expect(p.size == 1080 - 2 * 66)
        #expect(p.x == 66)
        let above = p.y - 300
        let below = 1500 - (p.y + p.size)
        #expect(abs(above - below) <= 1, "above \(above), below \(below)")
    }

    @Test func itNoLongerTouchesTheTopEdge() {
        let p = PlayerCoverLayout.place(width: 1080, top: 300, bottom: 1500, gutter: 66, minGap: 44)
        #expect(p.y >= 300 + 44)
    }

    @Test func aShortFreeSpaceShrinksTheCardAndKeepsTheGaps() {
        let p = PlayerCoverLayout.place(width: 1080, top: 200, bottom: 900, gutter: 66, minGap: 40)
        #expect(p.size == 900 - 200 - 80)
        #expect(p.y == 240)
        #expect(p.x == (1080 - p.size) / 2)
    }

    @Test func theBiasMovesTheCardBetweenTheTopBarAndTheTitle() {
        let top = PlayerCoverLayout.place(width: 1080, top: 300, bottom: 1500, gutter: 66, minGap: 44, bias: 0)
        let bottom = PlayerCoverLayout.place(width: 1080, top: 300, bottom: 1500, gutter: 66, minGap: 44, bias: 1)
        #expect(top.y == 344)
        #expect(bottom.y == 1500 - 44 - bottom.size)
        #expect(PlayerCoverLayout.verticalBias == 0.5)
    }

    @Test func noRoomGivesAnEmptyCardNeverANegativeOne() {
        let p = PlayerCoverLayout.place(width: 1080, top: 900, bottom: 800, gutter: 66, minGap: 44)
        #expect(p.size == 0)
    }

    /// Android `PlayerHeroMath.dragOffset` and the card's fade while dragged.
    @Test func theCardFollowsADragAtAThirdUpToAQuarterWidth() {
        #expect(PlayerCoverLayout.dragOffset(90, width: 400) == 30)
        #expect(PlayerCoverLayout.dragOffset(-900, width: 400) == -100)
        #expect(PlayerCoverLayout.dragOffset(50, width: 0) == 0)
        #expect(PlayerCoverLayout.dragAlpha(offset: 0, width: 400) == 1)
        #expect(abs(PlayerCoverLayout.dragAlpha(offset: -100, width: 400) - 0.85) < 1e-9)
    }

    /// Android `SwipeIntent.commitDirection` with the card's 64 dp threshold.
    @Test func aSwipeCommitsPast64Points() {
        #expect(PlayerCoverLayout.commitDirection(64) == 1)
        #expect(PlayerCoverLayout.commitDirection(-64) == -1)
        #expect(PlayerCoverLayout.commitDirection(63.9) == 0)
        #expect(PlayerCoverLayout.commitDirection(-10) == 0)
    }

    /// The rendition must be as sharp as the card: screen short side minus the gutters, in pixels.
    @Test func targetShortSideIsTheCardWidthInPixels() {
        #expect(PlayerCoverLayout.targetShortSidePx(screenWidth: 402, screenHeight: 874, scale: 3) == (402 - 48) * 3)
        #expect(PlayerCoverLayout.targetShortSidePx(screenWidth: 0, screenHeight: 0, scale: 3) == 1)
    }
}
