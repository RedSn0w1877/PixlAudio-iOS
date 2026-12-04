import Testing
@testable import PixlFoundation

/// Port of Android `PlayerFullBleedTest` (branch `player-fullbleed`, 2026-12-04): fill maths, scrim stops, alphas and
/// the gesture band.
@Suite struct PlayerFullBleedTests {
    @Test func aTall3By4VideoFillsAPortraitPhoneByItsHeightAndLosesALittleOfEachSide() {
        // 1080 x 2400 player, 3:4 video: 1800 x 2400, 360 px cut off each side.
        let f = PlayerFullBleed.aspectFill(width: 1080, height: 2400, contentAspect: 3.0 / 4.0)
        #expect(f.height == 2400)
        #expect(f.width == 1800)
        #expect(f.x == -360)
        #expect(f.y == 0)
    }

    @Test func aSquareStillIsScaledToTheHeightAndCentreCropped() {
        let f = PlayerFullBleed.aspectFill(width: 1080, height: 2400, contentAspect: 1)
        #expect(f.width == 2400)
        #expect(f.height == 2400)
        #expect(f.x == (1080 - 2400) / 2)
        #expect(f.y == 0)
    }

    @Test func aBoxWiderThanThePictureFitsTheWidthAndCropsTopAndBottom() {
        // Landscape-ish box, square picture.
        let f = PlayerFullBleed.aspectFill(width: 2400, height: 1080, contentAspect: 1)
        #expect(f.width == 2400)
        #expect(f.height == 2400)
        #expect(f.x == 0)
        #expect(f.y == (1080 - 2400) / 2)
    }

    @Test func theFillAlwaysCoversTheBox() {
        for w in [1, 7, 360, 1080, 1440] {
            for h in [1, 9, 800, 2400, 3120] {
                for a in [0.5, 0.75, 1, 1.7778] {
                    let f = PlayerFullBleed.aspectFill(width: w, height: h, contentAspect: a)
                    #expect(f.width >= w && f.height >= h, "\(w) x \(h) @ \(a) -> \(f)")
                    #expect(f.x <= 0 && f.y <= 0 && f.x + f.width >= w && f.y + f.height >= h, "\(w) x \(h) @ \(a) -> \(f)")
                }
            }
        }
    }

    @Test func badInputGivesTheBoxItself() {
        #expect(PlayerFullBleed.aspectFill(width: 0, height: 0, contentAspect: 1) == .init(x: 0, y: 0, width: 0, height: 0))
        #expect(PlayerFullBleed.aspectFill(width: 100, height: 200, contentAspect: 0)
            == .init(x: 0, y: 0, width: 100, height: 200))
        #expect(PlayerFullBleed.aspectFill(width: 100, height: 200, contentAspect: .nan)
            == .init(x: 0, y: 0, width: 100, height: 200))
    }

    @Test func theRenditionOnlyNeedsTheDrawnShortSide() {
        #expect(PlayerFullBleed.videoShortSidePx(width: 1080, height: 2400, contentAspect: 0.75) == 1800)
        #expect(PlayerFullBleed.videoShortSidePx(width: 1080, height: 2400, contentAspect: 1) == 2400)
        #expect(PlayerFullBleed.videoShortSidePx(width: 0, height: 0, contentAspect: 1) == 1)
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
        for a in [dark, light] { #expect(a.top < 0.5 && a.title < 0.6 && a.end <= 0.8, "\(a)") }
    }

    @Test func gesturesCoverThePictureBetweenTheTopBarAndTheTitle() {
        #expect(PlayerFullBleed.gestureBand(topInset: 200, contentTop: 1500) == 200..<1500)
        #expect(PlayerFullBleed.gestureBand(topInset: 900, contentTop: 800).isEmpty)
    }
}
