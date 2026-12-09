// Streaming speed (2026-10-07; iOS first, Android later): the pure rules behind the app's streaming loader, kept
// here so they are unit-tested on every platform. The app's `StreamFetcher`, `YouTubeResourceLoader` and
// `YouTubePrefetcher` apply them.

import Foundation

/// R2: how many bytes each ranged GET asks for. AVFoundation's first loading request wants the content information
/// and bytes 0–1; the GET that answers it reads `startFetchBytes` ahead, so the next request's first bytes come from
/// disk. Within one loading request the network fetches then grow 128 KiB → 512 KiB → 2 MiB (capped), so the first
/// audio reaches the player after a small download instead of a whole megabyte, and a cancelled request loses less.
public enum StreamChunkPolicy {
    /// The first GET of a stream (and of every loading request's first network fetch).
    public static let startFetchBytes: Int64 = 128 << 10
    /// The largest single GET (googlevideo throttles very large single ranges; yt-dlp asks for 10 MiB).
    public static let maxFetchBytes: Int64 = 2 << 20
    public static let growthFactor: Int64 = 4

    /// The next network fetch size within one loading request: 128 KiB → 512 KiB → 2 MiB → 2 MiB ….
    public static func nextFetchSize(after size: Int64) -> Int64 {
        min(max(size, startFetchBytes) * growthFactor, maxFetchBytes)
    }

    /// The bytes a GET asks for: at least `range`, read ahead to `range.lowerBound + readAhead`, but never into bytes
    /// already cached (`nextCachedStart`: where the next cached span begins) or past the file's end.
    public static func requestRange(for range: Range<Int64>, readAhead: Int64, nextCachedStart: Int64?,
                                    contentLength: Int64?) -> Range<Int64> {
        var upper = range.lowerBound + max(readAhead, 0)
        if let nextCachedStart, nextCachedStart > range.lowerBound { upper = min(upper, nextCachedStart) }
        if let contentLength, contentLength > 0 { upper = min(upper, contentLength) }
        return range.lowerBound..<max(range.upperBound, upper)
    }

    /// Where one network fetch from `offset` stops: after `fetchSize` bytes, at `end`, or where cached bytes resume
    /// (always at least one byte).
    public static func fetchEnd(offset: Int64, end: Int64, fetchSize: Int64, nextCachedStart: Int64?) -> Int64 {
        var stop = min(offset + max(fetchSize, 1), end)
        if let nextCachedStart, nextCachedStart > offset { stop = min(stop, nextCachedStart) }
        return max(stop, offset + 1)
    }
}

/// R3: how far ahead the app prepares upcoming streamed songs while music plays (owner decision 2026-10-07: the next
/// 1 song on cellular, the next 2 on Wi-Fi, 512 KB each, none in Low Data Mode, only while playing). Preparing means
/// matching a Spotify song to its video, resolving the stream URL and caching the first 512 KiB.
public enum StreamPrefetchPolicy {
    /// The network the phone is on (the app maps `NWPath` to this).
    public enum Network: Sendable, Hashable {
        case wifi, wired, cellular, other, offline
        /// No path reported yet.
        case unknown
    }

    public struct Conditions: Sendable, Hashable {
        public var network: Network
        /// Low Data Mode.
        public var isConstrained: Bool
        /// A metered path (cellular, or a Wi-Fi personal hotspot).
        public var isExpensive: Bool

        public init(network: Network, isConstrained: Bool = false, isExpensive: Bool = false) {
            self.network = network
            self.isConstrained = isConstrained
            self.isExpensive = isExpensive
        }

        public static let unknown = Conditions(network: .unknown)
    }

    /// The most songs prepared ahead.
    public static let maxDepth = 2
    /// Head bytes cached early for each prepared song.
    public static let headBytes: Int64 = 512 << 10
    /// The next song's first MiB is cached this long before the current one ends (the gapless hand-over's bytes).
    public static let topUpBytes: Int64 = 1 << 20
    public static let topUpLeadMs: Int64 = 30_000
    /// Matching and resolution start this long after playback starts or the queue changes. It was Android's 1.5 s
    /// settle; shorter now (a quick skip lands on a prepared song), still long enough that a song which is skipped
    /// straight away costs nothing: the plan is cancelled with the queue change.
    public static let prepareDelayMs: Int64 = 500
    /// Head bytes are fetched once the current song has played this far (its own first bytes are in by then).
    public static let headStartPositionMs: Int64 = 1_000

    /// Whether the early preparation (match, resolve, head bytes of the next songs) may run now. Only a foreground app
    /// on a phone that is not saving power or short of memory prepares ahead; the gapless hand-over's own top-up
    /// (30 s before the end) is separate and not subject to this.
    public static func allowsEarlyPreparation(isForeground: Bool, lowPowerMode: Bool, recentMemoryPressure: Bool,
                                              launchWorkAllowed: Bool) -> Bool {
        isForeground && !lowPowerMode && !recentMemoryPressure && launchWorkAllowed
    }

    /// How many upcoming songs to prepare early: none while paused, offline or in Low Data Mode; two on Wi-Fi or
    /// Ethernet (unless the path is metered, e.g. a personal hotspot); one on cellular and anything else.
    public static func depth(_ conditions: Conditions, isPlaying: Bool) -> Int {
        guard isPlaying, !conditions.isConstrained else { return 0 }
        switch conditions.network {
        case .offline: return 0
        case .wifi, .wired: return conditions.isExpensive ? 1 : maxDepth
        case .cellular, .other, .unknown: return 1
        }
    }

    /// The queue indices to prepare, in skip order: the entries after `current` (wrapping to the start under
    /// repeat-all), at most `depth`, never the current one.
    public static func upcomingIndices(current: Int, count: Int, wraps: Bool, depth: Int) -> [Int] {
        guard count > 0, current >= 0, current < count, depth > 0 else { return [] }
        var indices: [Int] = []
        for step in 1...depth {
            var index = current + step
            if index >= count {
                guard wraps else { break }
                index %= count
            }
            if index == current || indices.contains(index) { break }
            indices.append(index)
        }
        return indices
    }
}

/// R5a: Android oct3's retry rules for one ranged GET (`CloudStreamProxy.fetch`, `MAX_UPSTREAM_ATTEMPTS = 4`). A
/// 401/403/404/410 usually means the URL expired or the phone's IP changed (Wi-Fi ↔ cellular), so the first retry
/// resolves again with the same client; only a further failure moves past that client — and only while no bytes of
/// the file are cached, because another client may serve another format (`formatChanged` would skip the song).
/// 429 and 5xx back off 250 ms × attempt first. Every retry drops the cached URL.
public enum StreamRetryPolicy {
    /// Attempts per GET (the first one included).
    public static let maxAttempts = 4
    public static let retryableStatuses: Set<Int> = [401, 403, 404, 410, 429, 500, 502, 503, 504]

    public enum Decision: Sendable, Hashable {
        /// Not a retry status, or the budget is spent: the GET fails with this status.
        case fail
        /// Drop the URL and resolve again after `delayMs` — past the failing client when `switchClient`.
        case retry(switchClient: Bool, delayMs: Int)
    }

    /// What to do after a GET answered `status` (`attempt` is 0-based; `hasCachedBytes`: bytes of this file are
    /// already on disk).
    public static func decide(status: Int, attempt: Int, hasCachedBytes: Bool) -> Decision {
        guard retryableStatuses.contains(status), attempt >= 0, attempt < maxAttempts - 1 else { return .fail }
        let delayMs = status == 429 || status >= 500 ? 250 * (attempt + 1) : 0
        return .retry(switchClient: attempt > 0 && !hasCachedBytes, delayMs: delayMs)
    }
}

// MARK: - Fetch speed (2026-12-09, Android PR #82)

/// How a whole-song download (Settings' offline downloads) cuts the file into ranged GETs (Android
/// `UpstreamPiecePolicy`'s download pieces). The player's own stream keeps `StreamChunkPolicy`'s small first GET; a
/// download has no first byte to protect and only wants the file soon, so it takes 1 MiB pieces, four at a time
/// (Android's live check: a YouTube download went from ~2.1 MB/s with one piece after another to ~5.6 MB/s).
/// Only the bytes the cache doesn't hold yet are asked for, so a download that stopped resumes where it was.
public enum DownloadPiecePolicy {
    public static let pieceBytes: Int64 = 1 << 20
    public static let parallelism = 4

    /// The ranges still to fetch of a `contentLength`-byte file whose `cached` bytes are on disk, in file order, each at
    /// most `pieceBytes` long.
    public static func pieces(contentLength: Int64, cached: ByteRangeSet, pieceBytes: Int64 = pieceBytes) -> [Range<Int64>] {
        guard contentLength > 0 else { return [] }
        let size = max(pieceBytes, 1)
        var out: [Range<Int64>] = []
        for gap in cached.gaps(in: 0..<contentLength) {
            var start = gap.lowerBound
            while start < gap.upperBound {
                let end = min(start + size, gap.upperBound)
                out.append(start..<end)
                start = end
            }
        }
        return out
    }

    /// Whether bytes fetched now may join the `cached` ones of a stopped download (Android `AudioDownloadTransfer.decide`):
    /// only when the answer is provably the same file — same total length, same container (FLAC or MP4, the cache
    /// file's own split: a server's loose `Content-Type` spelling doesn't count) and, when both sides know it, the same
    /// itag. Anything else starts the file over.
    public static func continuesCachedFile(cachedLength: Int64, cachedType: String, cachedItag: String?,
                                           length: Int64, type: String, itag: String?) -> Bool {
        func isFLAC(_ type: String) -> Bool { type.lowercased().contains("flac") }
        return cachedLength > 0 && cachedLength == length && isFLAC(cachedType) == isFLAC(type)
            && (cachedItag == nil || itag == nil || cachedItag == itag)
    }
}

/// The next-song warm-up re-resolves a URL that has less than two minutes left (Android
/// `CloudStreamProxy.SPECULATIVE_REFRESH_WITHIN_MS`), so a transition never lands on one that lapsed in between and
/// pays a fresh resolve (or a 403 and a retry) at the hand-over. The player's own request passes 0.
public enum UpNextRefreshPolicy {
    public static let refreshWithinMs: Int64 = 2 * 60_000

    /// Whether a cached URL valid until `expiresAtMs` still counts at `nowMs` for a caller that wants `withinMs` left.
    public static func isFresh(expiresAtMs: Int64, nowMs: Int64, withinMs: Int64) -> Bool {
        expiresAtMs - max(withinMs, 0) > nowMs
    }
}
