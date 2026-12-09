import Testing
@testable import PixlNet

/// The largest Spotify image (owner 2026-12-09): Android's `SpotifyImagesTest`, case for case.
@Suite("Spotify images")
struct SpotifyImagesTests {
    @Test func largestByAreaWhateverTheOrder() {
        let images = [SpotifyImage(url: "small", width: 64, height: 64), SpotifyImage(url: "big", width: 640, height: 640),
                      SpotifyImage(url: "medium", width: 300, height: 300)]
        #expect(images.largestImageURL == "big")
    }

    @Test func areaNotWidthDecides() {
        let images = [SpotifyImage(url: "wide", width: 1000, height: 100), SpotifyImage(url: "square", width: 500, height: 500)]
        #expect(images.largestImageURL == "square")
    }

    @Test func noSizesKeepsTheFirstUsableEntry() {
        let images = [SpotifyImage(url: nil, width: 900, height: 900), SpotifyImage(url: "", width: 800, height: 800),
                      SpotifyImage(url: "first"), SpotifyImage(url: "second")]
        #expect(images.largestImageURL == "first")
    }

    @Test func tiesKeepTheEarlierEntryAndSizedBeatsUnsized() {
        #expect([SpotifyImage(url: "a", width: 640, height: 640), SpotifyImage(url: "b", width: 640, height: 640)]
            .largestImageURL == "a")
        #expect([SpotifyImage(url: "unsized"), SpotifyImage(url: "sized", width: 64, height: 64)].largestImageURL == "sized")
    }

    @Test func emptyOrNil() {
        #expect([SpotifyImage]().largestImageURL == nil)
        let none: [SpotifyImage]? = nil
        #expect(none?.largestImageURL == nil)
    }
}
