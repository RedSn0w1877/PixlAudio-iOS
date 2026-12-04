import Testing
@testable import PixlLibrary
import PixlModel

/// Android `CoverFlowPickTest` (branch cover-flow), test for test. Kotlin's `Random(seed)` becomes a seeded SplitMix64:
/// the tests check lanes, exclusions and proportions, never one exact draw, so any uniform generator serves.
@Suite struct CoverFlowPickTests {
    private struct SeededRandom: RandomNumberGenerator {
        private var state: UInt64
        init(_ seed: Int) { state = UInt64(bitPattern: Int64(seed)) &+ 0x9E37_79B9_7F4A_7C15 }

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private let now: Int64 = 1_800_000_000_000
    private let day: Int64 = 86_400_000

    private func stats(_ index: Int, heard: Double = 0, aff: Double = 0, lastDaysAgo: Int = -1, liked: Int = 0,
                       artistAff: Double = -1, songs: Int = 10) -> CoverFlowPick.Stats {
        CoverFlowPick.Stats(index: index, heard: heard, aff: aff,
                            lastMs: lastDaysAgo < 0 ? 0 : now - Int64(lastDaysAgo) * day, liked: liked,
                            artistAff: artistAff, songCount: songs)
    }

    @Test func nothingHeardMeansTheBrainHasNoOpinion() {
        var random = SeededRandom(1)
        #expect(CoverFlowPick.choose([stats(0), stats(1)], nu: 0.25, nowMs: now, using: &random) == nil)
    }

    @Test func nuZeroAlwaysTakesTheFamiliarLaneNuOneTheDiscoveryLane() throws {
        let list = [stats(0, heard: 5, aff: 0.9, lastDaysAgo: 30), stats(1), stats(2)]
        for seed in 0..<50 {
            var random = SeededRandom(seed)
            let familiar = try #require(CoverFlowPick.choose(list, nu: 0, nowMs: now, using: &random))
            #expect(familiar.lane == .familiar)
            #expect(familiar.index == 0)
            random = SeededRandom(seed)
            let discovery = try #require(CoverFlowPick.choose(list, nu: 1, nowMs: now, using: &random))
            #expect(discovery.lane == .discovery)
            #expect((1...2).contains(discovery.index))
        }
    }

    @Test func anEmptyDiscoveryLaneFallsThroughToTheFamiliarOne() throws {
        let list = [stats(0, heard: 2, aff: 0.5), stats(1, heard: 3, aff: 0.7)]
        var random = SeededRandom(3)
        let c = try #require(CoverFlowPick.choose(list, nu: 1, nowMs: now, using: &random))
        #expect(c.lane == .familiar)
    }

    @Test func neverLandsWhereItAlreadyIs() throws {
        let list = [stats(0, heard: 5, aff: 0.9), stats(1, heard: 5, aff: 0.1)]
        for seed in 0..<50 {
            var random = SeededRandom(seed)
            let c = try #require(CoverFlowPick.choose(list, nu: 0, nowMs: now, using: &random, avoid: 0))
            #expect(c.index == 1)
        }
        for seed in 0..<50 {
            var random = SeededRandom(seed)
            let c = try #require(CoverFlowPick.chooseRandom([3, 3, 3], using: &random, avoid: 1))
            #expect(c.index != 1)
        }
    }

    @Test func theFamiliarLaneFavoursLovedAlbumsThatHaveNotComeUpLately() throws {
        let loved = stats(0, heard: 5, aff: 0.9, lastDaysAgo: 60)
        let recent = stats(1, heard: 5, aff: 0.9, lastDaysAgo: 0)
        let meh = stats(2, heard: 5, aff: 0.3, lastDaysAgo: 60)
        #expect(CoverFlowPick.familiarScore(loved, nowMs: now) > CoverFlowPick.familiarScore(recent, nowMs: now))
        #expect(CoverFlowPick.familiarScore(loved, nowMs: now) > CoverFlowPick.familiarScore(meh, nowMs: now))
        var counts = [0, 0, 0]
        var random = SeededRandom(7)
        for _ in 0..<2000 {
            let c = try #require(CoverFlowPick.choose([loved, recent, meh], nu: 0, nowMs: now, using: &random))
            counts[c.index] += 1
        }
        #expect(counts[0] > counts[1])
        #expect(counts[1] > counts[2])
    }

    @Test func reasonsFollowTheLaneAndTheEvidence() throws {
        var random = SeededRandom(1)
        let away = try #require(CoverFlowPick.choose([stats(0, heard: 5, aff: 0.9, lastDaysAgo: 60)], nu: 0, nowMs: now,
                                                     using: &random))
        #expect(away.reason == .favouriteAway)
        random = SeededRandom(1)
        let fresh = try #require(CoverFlowPick.choose([stats(0, heard: 5, aff: 0.9, lastDaysAgo: 1)], nu: 0, nowMs: now,
                                                      using: &random))
        #expect(fresh.reason == .favourite)
        random = SeededRandom(1)
        let fromArtist = try #require(CoverFlowPick.choose([stats(0, heard: 5, aff: 0.9), stats(1, artistAff: 0.8)], nu: 1,
                                                           nowMs: now, using: &random))
        #expect(fromArtist.reason == .newFromArtist)
        random = SeededRandom(1)
        let brandNew = try #require(CoverFlowPick.choose([stats(0, heard: 5, aff: 0.9), stats(1)], nu: 1, nowMs: now,
                                                         using: &random))
        #expect(brandNew.reason == .new)
    }

    @Test func theFallbackIsWeightedBySongCountNotUniform() throws {
        var counts = [0, 0]
        var random = SeededRandom(11)
        for _ in 0..<4000 {
            let c = try #require(CoverFlowPick.chooseRandom([1, 16], using: &random))
            counts[c.index] += 1
        }
        // sqrt(16) = 4 × sqrt(1): about 80 / 20.
        #expect(counts[1] > counts[0] * 3)
        #expect(CoverFlowPick.chooseRandom([], using: &random) == nil)
        #expect(CoverFlowPick.chooseRandom([5], using: &random)?.index == 0)
    }

    @Test func weightedDrawSkipsZeroWeights() {
        for seed in 0..<100 {
            var random = SeededRandom(seed)
            #expect(CoverFlowPick.weighted([0, 0, 1], using: &random) == 2)
        }
        var random = SeededRandom(1)
        #expect(CoverFlowPick.weighted([0, 0], using: &random) == -1)
    }

    // iOS: the stats half of Android's `CoverFlowViewModel.brainStats`.
    @Test func statsSumTheTracksOfEachItem() {
        let state = Affinity.State()
        let song = Song(id: "s1", title: "One", artist: "A", artistId: 1, album: "X", albumId: 1, path: "", contentUriString: "",
                        albumArtUriString: nil, duration: 1000, mimeType: nil, bitrate: nil, sampleRate: nil)
        let tracks = [LibraryTrack(song: song, rid: 11, aid: 0, liked: true),
                      LibraryTrack(song: song, rid: 12, aid: 0, liked: false)]
        let out = CoverFlowPick.stats(affinity: state, tracks: tracks, trackItems: [[0], [0, 1]], itemCount: 2,
                                      songCounts: [2, 1], nowMs: now)
        #expect(out.count == 2)
        #expect(out[0].liked == 1 && out[1].liked == 0)
        #expect(out[0].heard == 0 && out[0].aff == 0 && out[0].artistAff < 0)
        #expect(out[0].songCount == 2 && out[1].songCount == 1)
    }
}
