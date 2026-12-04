// Where the Cover Flow shuffle lands, the pure part. A port of Android's `presentation/screens/coverflow/CoverFlowPick.kt`
// (branch cover-flow) and of the stats half of its `CoverFlowViewModel.brainStats`.
//
// The brain's two lanes (docs/brain-spec.md 5.10): with probability nu (the listener's novelty appetite, the session's
// starting share) the discovery lane, else the familiar lane; an empty lane falls through to the other. Inside a lane the
// item is drawn weighted by a score, never uniformly. With no brain state at all (or the legacy engine) the draw is
// weighted by sqrt(song count) so big albums come up a bit more often than singles. Tested by `CoverFlowPickTests`.

import Foundation
import PixlModel

public enum CoverFlowPick {
    /// An item's decayed play weight (roughly plays) at or above this counts as heard: the familiar lane.
    public static let heardMin = 1.0
    /// "Hasn't come up lately": 1 - exp(-days since its last play / this).
    public static let staleDays = 14.0
    /// Familiar score = aff² × (staleFloor + (1 - staleFloor) × stale) × (1 + likedBonus × min(liked, 5)).
    public static let staleFloor = 0.35
    public static let likedBonus = 0.10
    /// Discovery score = (0.5 + artist aff, or 0.5 when the artist is unheard) × (1 + newLikedBonus × min(liked, 3)).
    public static let newLikedBonus = 0.15
    /// A familiar pick reads "hasn't come up in a while" from this stale value up.
    public static let awayStale = 0.6
    /// A discovery pick names the artist when the artist's affinity is at least this.
    public static let artistLikedAff = 0.6

    /// What the brain knows about one item (an album, artist or playlist), from its tracks.
    public struct Stats: Sendable, Hashable {
        public var index: Int
        /// Sum of its tracks' decayed play weights.
        public var heard: Double
        /// Play-weighted mean affinity of its heard tracks, 0…1 (0 when unheard).
        public var aff: Double
        /// Newest play of any of its tracks (epoch ms), 0 when never.
        public var lastMs: Int64
        /// Liked tracks in it.
        public var liked: Int
        /// Best affinity of its artists, 0…1; negative when none of them was ever played.
        public var artistAff: Double
        public var songCount: Int

        public init(index: Int, heard: Double, aff: Double, lastMs: Int64, liked: Int, artistAff: Double, songCount: Int) {
            self.index = index
            self.heard = heard
            self.aff = aff
            self.lastMs = lastMs
            self.liked = liked
            self.artistAff = artistAff
            self.songCount = songCount
        }
    }

    public enum Lane: Sendable, Hashable { case familiar, discovery, random }

    /// The one-line note under the title after a landing.
    public enum Reason: Sendable, Hashable { case favouriteAway, favourite, newFromArtist, new, none }

    public struct Choice: Sendable, Hashable {
        public var index: Int
        public var lane: Lane
        public var reason: Reason

        public init(index: Int, lane: Lane, reason: Reason) {
            self.index = index
            self.lane = lane
            self.reason = reason
        }
    }

    public static func stale(lastMs: Int64, nowMs: Int64) -> Double {
        if lastMs <= 0 { return 1 }
        let days = Double(max(0, nowMs - lastMs)) / 86_400_000.0
        return 1 - exp(-days / staleDays)
    }

    public static func familiarScore(_ s: Stats, nowMs: Int64) -> Double {
        let a = min(max(s.aff, 0), 1)
        return a * a * (staleFloor + (1 - staleFloor) * stale(lastMs: s.lastMs, nowMs: nowMs))
            * (1 + likedBonus * Double(min(s.liked, 5)))
    }

    public static func discoveryScore(_ s: Stats) -> Double {
        let artist = s.artistAff < 0 ? 0.5 : min(max(s.artistAff, 0), 1)
        return (0.5 + artist) * (1 + newLikedBonus * Double(min(s.liked, 3)))
    }

    public static func randomWeight(_ songCount: Int) -> Double { Double(max(songCount, 1)).squareRoot() }

    /// Index into `weights` drawn proportionally; -1 when they are all zero.
    public static func weighted(_ weights: [Double], using random: inout some RandomNumberGenerator) -> Int {
        var total = 0.0
        for w in weights where w > 0 { total += w }
        if total <= 0 { return -1 }
        var r = Double.random(in: 0..<1, using: &random) * total
        var lastPositive = -1
        for (i, w) in weights.enumerated() where w > 0 {
            lastPositive = i
            r -= w
            if r < 0 { return i }
        }
        return lastPositive
    }

    /// The brain's pick among `stats` (nil when it has nothing to go on), never `avoid` (the cover already in the
    /// middle) unless it is the only one.
    public static func choose(_ stats: [Stats], nu: Double, nowMs: Int64, using random: inout some RandomNumberGenerator,
                              avoid: Int = -1) -> Choice? {
        let pool = stats.count > 1 ? stats.filter { $0.index != avoid } : stats
        if pool.isEmpty { return nil }
        let familiar = pool.filter { $0.heard >= heardMin }
        let discovery = pool.filter { $0.heard < heardMin }
        if familiar.isEmpty { return nil } // the brain has heard none of it: no lanes to choose between
        let discover = !discovery.isEmpty && Double.random(in: 0..<1, using: &random) < min(max(nu, 0), 1)
        if discover {
            let i = weighted(discovery.map(discoveryScore), using: &random)
            if i >= 0 {
                let s = discovery[i]
                return Choice(index: s.index, lane: .discovery, reason: s.artistAff >= artistLikedAff ? .newFromArtist : .new)
            }
        }
        let i = weighted(familiar.map { familiarScore($0, nowMs: nowMs) }, using: &random)
        let s = i >= 0 ? familiar[i] : familiar[max(weighted(familiar.map { randomWeight($0.songCount) }, using: &random), 0)]
        let reason: Reason = stale(lastMs: s.lastMs, nowMs: nowMs) >= awayStale ? .favouriteAway : .favourite
        return Choice(index: s.index, lane: .familiar, reason: reason)
    }

    /// The fallback: weighted by sqrt(song count), no reason given.
    public static func chooseRandom(_ songCounts: [Int], using random: inout some RandomNumberGenerator,
                                    avoid: Int = -1) -> Choice? {
        if songCounts.isEmpty { return nil }
        if songCounts.count == 1 { return Choice(index: 0, lane: .random, reason: .none) }
        let weights = songCounts.indices.map { $0 == avoid ? 0 : randomWeight(songCounts[$0]) }
        let i = weighted(weights, using: &random)
        return i < 0 ? nil : Choice(index: i, lane: .random, reason: .none)
    }

    // MARK: The brain's view of the items

    /// The brain's view of `itemCount` items from the library's tracks: their play weights, affinities and last plays,
    /// and their artists' affinity. `trackItems[k]` names the items track `k` belongs to (its album's or artist's index,
    /// or every playlist holding the song). Android `CoverFlowViewModel.brainStats` after its engine and state checks.
    public static func stats(affinity: Affinity.State, tracks: [LibraryTrack], trackItems: [[Int]], itemCount: Int,
                             songCounts: [Int], nowMs: Int64) -> [Stats] {
        let p0 = Affinity.p0(affinity, nowMs: nowMs)
        var heard = [Double](repeating: 0, count: itemCount)
        var affSum = [Double](repeating: 0, count: itemCount)
        var last = [Int64](repeating: 0, count: itemCount)
        var liked = [Int](repeating: 0, count: itemCount)
        var artistAff = [Double](repeating: -1, count: itemCount)
        var artistCache: [Int64: Double] = [:]
        for (k, t) in tracks.enumerated() {
            let items = k < trackItems.count ? trackItems[k] : []
            if items.isEmpty { continue }
            let weight = Affinity.weight(affinity, family: Family.track, key: t.rid, nowMs: nowMs)
            let aff = weight > 0 ? Affinity.aff(affinity, family: Family.track, key: t.rid, nowMs: nowMs, p0: p0) : 0
            let lastMs = weight > 0 ? Affinity.lastMs(affinity, family: Family.track, key: t.rid) : 0
            var trackArtistAff: Double?
            if t.aid != 0 {
                if let cached = artistCache[t.aid] {
                    trackArtistAff = cached.isNaN ? nil : cached
                } else if Affinity.isHeard(affinity, family: Family.artist, key: t.aid) {
                    let a = Affinity.aff(affinity, family: Family.artist, key: t.aid, nowMs: nowMs, p0: p0)
                    artistCache[t.aid] = a
                    trackArtistAff = a
                } else {
                    artistCache[t.aid] = .nan
                }
            }
            for i in items where i >= 0 && i < itemCount {
                if weight > 0 {
                    heard[i] += weight
                    affSum[i] += aff * weight
                    if lastMs > last[i] { last[i] = lastMs }
                }
                if t.liked { liked[i] += 1 }
                if let a = trackArtistAff, a > artistAff[i] { artistAff[i] = a }
            }
        }
        return (0..<itemCount).map { i in
            Stats(index: i, heard: heard[i], aff: heard[i] > 0 ? affSum[i] / heard[i] : 0, lastMs: last[i],
                  liked: liked[i], artistAff: artistAff[i], songCount: i < songCounts.count ? songCounts[i] : 0)
        }
    }
}

extension BrainEngine {
    /// Cover Flow's shuffle (Android `CoverFlowViewModel.brainStats`): the brain's view of each item and the session's
    /// starting novelty share, or nil when the brain has too little to go on (under `BrainEngineChoice.minHeardTracks`
    /// tracks heard): then the shuffle is weighted random.
    public func coverFlowStats(tracks: [LibraryTrack], trackItems: [[Int]], itemCount: Int, songCounts: [Int],
                               nowMs: Int64) -> (stats: [CoverFlowPick.Stats], nu: Double)? {
        if itemCount == 0 { return nil }
        return withState { loaded in
            if !BrainEngineChoice.hasState(heardTracks: loaded.affinity.size(Family.track)) { return nil }
            let nu = loaded.sessionNu(nowMs: nowMs)
            let stats = CoverFlowPick.stats(affinity: loaded.affinity, tracks: tracks, trackItems: trackItems,
                                            itemCount: itemCount, songCounts: songCounts, nowMs: nowMs)
            return (stats, nu)
        }
    }
}
