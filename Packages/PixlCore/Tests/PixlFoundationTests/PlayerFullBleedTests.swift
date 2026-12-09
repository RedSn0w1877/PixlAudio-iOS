import Testing
@testable import PixlFoundation

/// Port of Android `PlayerFullBleedTest` (branch `player-fullbleed`, 2026-12-04; extended cover, PR #84, 2026-12-09):
/// the top picture's size, the continuation's reflection and ramps, scrim stops, alphas and the gesture band.
@Suite struct PlayerFullBleedTests {
    @Test func theCoverIsAFullWidthSquareAndATallVideoIsFullWidthAt3By4() {
        #expect(PlayerFullBleed.topAreaHeight(width: 1080, contentAspect: 1) == 1080)
        #expect(PlayerFullBleed.topAreaHeight(width: 1080, contentAspect: 3.0 / 4.0) == 1440)
        // A bad aspect falls back to the square; no width, no area.
        #expect(PlayerFullBleed.topAreaHeight(width: 1080, contentAspect: 0) == 1080)
        #expect(PlayerFullBleed.topAreaHeight(width: 1080, contentAspect: .nan) == 1080)
        #expect(PlayerFullBleed.topAreaHeight(width: 0, contentAspect: 1) == 0)
    }

    @Test func theCopiesReflectFor30PercentOfThePictureThenRunStraightDown() {
        #expect(PlayerFullBleed.reflectRows(128) == 38)
        #expect(PlayerFullBleed.reflectRows(1) == 1)
        #expect(PlayerFullBleed.reflectRows(0) == 1)
        // The deep copy is opaque before the reflection runs out, so the straight run is all deep blur.
        #expect(PlayerFullBleed.still.deepEnd <= 1 + PlayerFullBleed.reflectFraction)
        #expect(PlayerFullBleed.video.deepEnd <= 1 + PlayerFullBleed.reflectFraction)
    }

    @Test func theReflectedCopyIsThePictureThenItsLastRowsUpsideDown() {
        // 3 x 3, rows 1 / 2 / 3; two reflected rows: 3 then 2.
        let pixels: [UInt32] = [1, 1, 1, 2, 2, 2, 3, 3, 3]
        let out = PlayerFullBleed.reflected(pixels, size: 3, reflect: 2)
        #expect(out == [1, 1, 1, 2, 2, 2, 3, 3, 3, 3, 3, 3, 2, 2, 2])
    }

    @Test func theRampIsClearAboveItsStartOpaqueBelowItsEndAndRisesBetween() {
        let c = PlayerFullBleed.still
        #expect(PlayerFullBleed.rampAlpha(0.5, start: c.softStart, end: c.softEnd) == 0)
        #expect(PlayerFullBleed.rampAlpha(1.0, start: c.softStart, end: c.softEnd) == 1)
        var last = 0.0
        for i in 0...100 {
            let a = PlayerFullBleed.rampAlpha(Double(i) / 50, start: c.deepStart, end: c.deepEnd)
            #expect(a >= last)
            last = a
        }
        #expect(abs(PlayerFullBleed.rampAlpha((c.softStart + c.softEnd) / 2, start: c.softStart, end: c.softEnd) - 0.5) < 1e-9)
    }

    @Test func theRenditionOnlyNeedsTheDrawnShortSideTheScreenWidth() {
        #expect(PlayerFullBleed.videoShortSidePx(width: 1080, height: 2400, contentAspect: 0.75) == 1080)
        #expect(PlayerFullBleed.videoShortSidePx(width: 1080, height: 2400, contentAspect: 1) == 1080)
        #expect(PlayerFullBleed.videoShortSidePx(width: 0, height: 0, contentAspect: 1) == 1)
    }

    @Test func theContinuationMeltsThePicturesLowerPartThenTheDeepBlurTakesOverBelowIt() {
        for c in [PlayerFullBleed.still, PlayerFullBleed.video] {
            #expect(c.softStart < c.softEnd && c.deepStart < c.deepEnd, "\(c)")
            // The soft copy starts on the picture and is opaque by its bottom edge.
            #expect((0.5...1).contains(c.softStart) && c.softEnd <= 1, "\(c)")
            // The deep one starts after the soft one and finishes below the picture.
            #expect(c.deepStart > c.softStart && c.deepEnd > 1, "\(c)")
        }
        // A moving video melts over less of its height than the still.
        #expect(PlayerFullBleed.video.softStart > PlayerFullBleed.still.softStart)
        #expect(PlayerFullBleed.softSigmaFraction < PlayerFullBleed.deepSigmaFraction)
    }

    @Test func bottomScrimClearAtItsTopTitleAlphaAtTheTitleRowDarkestAtTheBottom() throws {
        let alphas = PlayerFullBleed.dark
        let stops = PlayerFullBleed.bottomScrimStops(height: 1000, lead: 300, alphas: alphas)
        #expect(stops.first == PlayerFullBleed.Stop(0, 0))
        let atTitle = try #require(stops.first { $0.location == 0.3 })
        #expect(abs(atTitle.alpha - alphas.title) < 1e-6)
        #expect(stops.last == PlayerFullBleed.Stop(1, alphas.end))
        // Locations and alphas both rise, so the gradient never steps back.
        for (a, b) in zip(stops, stops.dropFirst()) {
            #expect(b.location >= a.location && b.alpha >= a.alpha, "\(a) -> \(b)")
        }
    }

    @Test func bottomScrimWithNoRoomBelowTheTitleEndsAtTheTitleAlpha() throws {
        let stops = PlayerFullBleed.bottomScrimStops(height: 100, lead: 300, alphas: PlayerFullBleed.light)
        let last = try #require(stops.last)
        #expect(last.location == 1)
        #expect(abs(last.alpha - PlayerFullBleed.light.title) < 1e-6)
    }

    @Test func topScrimFadesFromItsTopAlphaToClear() throws {
        let stops = PlayerFullBleed.topScrimStops(alphas: PlayerFullBleed.dark)
        #expect(stops.first == PlayerFullBleed.Stop(0, PlayerFullBleed.dark.top))
        let last = try #require(stops.last)
        #expect(last.location == 1)
        #expect(abs(last.alpha) < 1e-6)
        for (a, b) in zip(stops, stops.dropFirst()) { #expect(b.location > a.location && b.alpha <= a.alpha) }
    }

    @Test func theScrimIsBlackAtLowAlphaAndABitDeeperInDarkTheme() {
        let dark = PlayerFullBleed.scrimAlphas(darkTheme: true)
        let light = PlayerFullBleed.scrimAlphas(darkTheme: false)
        #expect(dark.title >= light.title && dark.end >= light.end && dark.top >= light.top)
        // Mild: the continuation is real colours, the darkening only carries the light text.
        for a in [dark, light] { #expect(a.top <= 0.3 && a.title <= 0.4 && a.end <= 0.6, "\(a)") }
    }

    @Test func gesturesCoverThePictureBetweenTheTopBarAndTheTitle() {
        #expect(PlayerFullBleed.gestureBand(topInset: 200, contentTop: 1500) == 200..<1500)
        #expect(PlayerFullBleed.gestureBand(topInset: 900, contentTop: 800).isEmpty)
    }
}
