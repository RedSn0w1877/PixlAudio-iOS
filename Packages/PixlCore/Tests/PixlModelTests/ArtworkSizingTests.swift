import Testing
@testable import PixlModel

/// The crispest cover (owner 2026-12-09): Android's `ArtworkSizingTest` and `RemoteThumbnailUpgradeTest`, case for case.
@Suite("Artwork sizing")
struct ArtworkSizingTests {
    @Test func originalAsksForTheScreensLongestSide() {
        #expect(ArtworkSizing.playerRequestPixels(qualityMaxPixels: nil, screenLongestPixels: 1600) == 1600)
        #expect(ArtworkSizing.playerRequestPixels(qualityMaxPixels: 0, screenLongestPixels: 1080) == 1080)
    }

    @Test func neverMoreThanTheSafeCap() {
        #expect(ArtworkSizing.playerRequestPixels(qualityMaxPixels: nil, screenLongestPixels: 3200) == 2048)
        #expect(ArtworkSizing.playerRequestPixels(qualityMaxPixels: 4000, screenLongestPixels: 3200) == 2048)
    }

    @Test func aPickedCapWinsWhenSmallerThanTheScreen() {
        #expect(ArtworkSizing.playerRequestPixels(qualityMaxPixels: 800, screenLongestPixels: 2400) == 800)
        #expect(ArtworkSizing.playerRequestPixels(qualityMaxPixels: 256, screenLongestPixels: 2400) == 256)
        #expect(ArtworkSizing.playerRequestPixels(qualityMaxPixels: 800, screenLongestPixels: 700) == 700)
    }

    @Test func anUnknownScreenUsesTheFallback() {
        #expect(ArtworkSizing.playerRequestPixels(qualityMaxPixels: nil, screenLongestPixels: 0)
            == ArtworkSizing.fallbackPlayerPixels)
        #expect(ArtworkSizing.playerRequestPixels(qualityMaxPixels: 512, screenLongestPixels: -1) == 512)
    }
}

@Suite("Remote cover upgrades")
struct ArtworkURLUpgradeTests {
    @Test func googleSquareUpgradesToTheSmallestBucketCoveringTheTarget() {
        #expect(ArtworkURLUpgrade.upgrade("https://lh3.googleusercontent.com/abc=w544-h544-l90-rj", targetPixels: 1400)
            == "https://lh3.googleusercontent.com/abc=w1440-h1440-l90-rj")
        #expect(ArtworkURLUpgrade.upgrade("https://lh3.googleusercontent.com/abc=w60-h60-l90-rj", targetPixels: 700)
            == "https://lh3.googleusercontent.com/abc=w768-h768-l90-rj")
        #expect(ArtworkURLUpgrade.upgrade("https://yt3.ggpht.com/abc=s176-c-k", targetPixels: 3000)
            == "https://yt3.ggpht.com/abc=s2048-c-k")
    }

    @Test func googleNeverUpgradesAURLAlreadyLargeEnoughOrNotSquare() {
        #expect(ArtworkURLUpgrade.upgrade("https://lh3.googleusercontent.com/abc=w544-h544-l90-rj", targetPixels: 400) == nil)
        #expect(ArtworkURLUpgrade.upgrade("https://lh3.googleusercontent.com/abc=w2048-h2048", targetPixels: 3000) == nil)
        #expect(ArtworkURLUpgrade.upgrade("https://lh3.googleusercontent.com/abc=w640-h360", targetPixels: 1200) == nil)
    }

    @Test func youTubeThumbnailsGoToMaxresWithoutTheSignedQuery() {
        #expect(ArtworkURLUpgrade.upgrade("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg?sqp=-oaymwEj&rs=AOn4CL",
                                          targetPixels: 1080)
            == "https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg")
        #expect(ArtworkURLUpgrade.upgrade("https://i.ytimg.com/vi_webp/dQw4w9WgXcQ/sddefault.webp", targetPixels: 800)
            == "https://i.ytimg.com/vi_webp/dQw4w9WgXcQ/maxresdefault.webp")
    }

    @Test func youTubeSmallTargetsAndMaxresStayAsTheyAre() {
        #expect(ArtworkURLUpgrade.upgrade("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg", targetPixels: 300) == nil)
        #expect(ArtworkURLUpgrade.upgrade("https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg", targetPixels: 2000) == nil)
        #expect(ArtworkURLUpgrade.upgrade("https://i.ytimg.com/vi/dQw4w9WgXcQ/hq720.jpg", targetPixels: 2000) == nil)
    }

    @Test func spotifyCoversGoToTheUploadedSizeOnlyWhenTheTargetNeedsIt() {
        let cover640 = "https://i.scdn.co/image/ab67616d0000b2731234567890abcdef12345678"
        #expect(ArtworkURLUpgrade.upgrade(cover640, targetPixels: 1200)
            == "https://i.scdn.co/image/ab67616d000082c11234567890abcdef12345678")
        #expect(ArtworkURLUpgrade.upgrade(cover640, targetPixels: 640) == nil)
        #expect(ArtworkURLUpgrade.upgrade("https://i.scdn.co/image/ab67616d00001e021234567890abcdef12345678", targetPixels: 400)
            == "https://i.scdn.co/image/ab67616d000082c11234567890abcdef12345678")
        // Artist images and already-original covers are left alone.
        #expect(ArtworkURLUpgrade.upgrade("https://i.scdn.co/image/ab6761610000e5eb1234567890abcdef12345678",
                                          targetPixels: 1200) == nil)
        #expect(ArtworkURLUpgrade.upgrade("https://i.scdn.co/image/ab67616d000082c11234567890abcdef12345678",
                                          targetPixels: 3000) == nil)
    }

    @Test func otherHostsAndBadInput() {
        #expect(ArtworkURLUpgrade.upgrade("https://e-cdns-images.dzcdn.net/images/cover/ff/250x250-000000-80-0-0.jpg",
                                          targetPixels: 1000) == nil)
        #expect(ArtworkURLUpgrade.upgrade("content://media/external/audio/albumart/1", targetPixels: 1000) == nil)
        #expect(ArtworkURLUpgrade.upgrade("https://i.ytimg.com/vi/x/hqdefault.jpg", targetPixels: 0) == nil)
    }
}
