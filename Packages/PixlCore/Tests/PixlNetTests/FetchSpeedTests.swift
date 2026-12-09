import Foundation
import Testing
import PixlFoundation
@testable import PixlNet

/// Fetch speed (2026-12-09): the ports of Android PR #82's `SpotiFLACAudioRefusedTest`, `PreferredSourceRaceTest`,
/// `UpstreamPiecePolicyTest`, `AudioDownloadResumeTest` (the decision half) and `StreamUrlCacheTest`'s refresh case,
/// plus the visitorData backoff and the report's timings. All with fakes: no network.
@Suite("Fetch speed")
struct FetchSpeedTests {
    // MARK: FLAC source refusing its audio

    static let query = SpotiFLACTrackQuery(spotifyId: "0DiWol3AO6WpXZgp0goxAV", title: "One More Time",
                                           artist: "Daft Punk", album: "Discovery", durationMs: 320_357,
                                           isrc: "GBDUW0000053")
    static let row = """
    {"id":"155102871061270528","trackId":"155102871061270528","title":"One More Time",\
    "artistNames":["Daft Punk"],"playable":true,"duration":320357,"isrc":"GBDUW0000053"}
    """

    @Test("A refused FLAC audio request skips every lookup for 30 minutes")
    func audioRefusedSkipsLookups() async throws {
        let now = Box<Int64>(1_000_000)
        let http = FixtureHTTPClient { _ in
            HTTPResponse(statusCode: 200, text: "{\"tracks\":[\(Self.row)],\"releases\":[],\"artists\":[],\"users\":[],\"playlists\":[]}")
        }
        let client = SpotiFLACClient(http: http, clock: { now.value })
        #expect(await client.resolve(Self.query) != nil)
        #expect(http.requests.count == 1)
        #expect(SpotiFLACClient.isAudioRefusal(status: 401))
        #expect(SpotiFLACClient.isAudioRefusal(status: 403))
        #expect(!SpotiFLACClient.isAudioRefusal(status: 404))
        #expect(!SpotiFLACClient.isAudioRefusal(status: 503))

        await client.markAudioRefused()
        #expect(await client.isAudioRefused)
        // Even the cached answer is skipped: its audio would be refused too.
        #expect(await client.resolve(Self.query) == nil)
        var other = Self.query
        other.spotifyId = "1hgdNibNvgUq9gfV4Ivz1x"
        other.isrc = nil
        #expect(await client.resolve(other) == nil)
        #expect(http.requests.count == 1)

        now.value += SpotiFLACClient.audioRefusedCooldownMs - 1
        #expect(await client.resolve(Self.query) == nil)
        now.value += 1
        #expect(await client.isAudioRefused == false)
        #expect(await client.resolve(Self.query) != nil)
    }

    // MARK: The preferred-source race

    /// A lookup that answers when the test says so.
    final class Pending<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: T??
        private var waiters: [CheckedContinuation<T?, Never>] = []
        private(set) var started = false
        private(set) var wasCancelled = false

        private func markStarted() {
            lock.lock()
            started = true
            lock.unlock()
        }

        func wait() async -> T? {
            markStarted()
            return await withTaskCancellationHandler {
                await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
                    lock.lock()
                    if let value {
                        lock.unlock()
                        continuation.resume(returning: value)
                    } else {
                        waiters.append(continuation)
                        lock.unlock()
                    }
                }
            } onCancel: {
                lock.lock()
                wasCancelled = true
                lock.unlock()
                answer(nil)
            }
        }

        func answer(_ result: T?) {
            lock.lock()
            guard value == nil else {
                lock.unlock()
                return
            }
            value = .some(result)
            let woken = waiters
            waiters = []
            lock.unlock()
            for waiter in woken { waiter.resume(returning: result) }
        }

        var hasStarted: Bool {
            lock.lock()
            defer { lock.unlock() }
            return started
        }

        var cancelled: Bool {
            lock.lock()
            defer { lock.unlock() }
            return wasCancelled
        }
    }

    static func until(_ condition: () -> Bool) async {
        for _ in 0..<500 where !condition() { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    @Test("A quick preferred answer wins and the fallback never starts")
    func preferredAnswersFirst() async {
        let calls = Box(0)
        let outcome = await PreferredSourceRace.run(
            fallbackHeadStartMs: 200,
            preferred: { "flac" },
            fallback: { calls.mutate { $0 += 1 }; return "youtube" })
        #expect(outcome.value == "flac")
        #expect(outcome.fromPreferred)
        #expect(outcome.spareFallback == nil)
        try? await Task.sleep(nanoseconds: 400_000_000)
        #expect(calls.value == 0)
    }

    @Test("A preferred miss before the head start starts the fallback at once")
    func preferredMissStartsFallbackAtOnce() async {
        let started = ContinuousClock.now
        let outcome = await PreferredSourceRace.run(
            fallbackHeadStartMs: 60_000,
            preferred: { nil as String? },
            fallback: { "youtube" })
        #expect(outcome.value == "youtube")
        #expect(!outcome.fromPreferred)
        #expect(ContinuousClock.now - started < .seconds(10))
    }

    @Test("A slow preferred lookup has the fallback running beside it; its miss uses the fallback's answer")
    func fallbackRunsBesideSlowPreferred() async {
        let preferred = Pending<String>()
        let fallbackDone = Box(false)
        async let outcome = PreferredSourceRace.run(
            fallbackHeadStartMs: 50,
            preferred: { await preferred.wait() },
            fallback: { fallbackDone.value = true; return "youtube" })
        await Self.until { fallbackDone.value }
        #expect(fallbackDone.value)
        preferred.answer(nil)
        let result = await outcome
        #expect(result.value == "youtube")
        #expect(!result.fromPreferred)
    }

    @Test("A late preferred answer still wins; the fallback's answer is kept as the spare")
    func latePreferredWinsWithSpare() async {
        let preferred = Pending<String>()
        let fallbackDone = Box(false)
        async let outcome = PreferredSourceRace.run(
            fallbackHeadStartMs: 50,
            preferred: { await preferred.wait() },
            fallback: { fallbackDone.value = true; return "youtube" })
        await Self.until { fallbackDone.value }
        try? await Task.sleep(nanoseconds: 20_000_000)
        preferred.answer("flac")
        let result = await outcome
        #expect(result.value == "flac")
        #expect(result.fromPreferred)
        #expect(result.spareFallback == "youtube")
    }

    @Test("A preferred answer while the fallback is still out cancels the fallback")
    func preferredWinCancelsFallback() async {
        let preferred = Pending<String>()
        let fallback = Pending<String>()
        async let outcome = PreferredSourceRace.run(
            fallbackHeadStartMs: 50,
            preferred: { await preferred.wait() },
            fallback: { await fallback.wait() })
        await Self.until { fallback.hasStarted }
        #expect(fallback.hasStarted)
        preferred.answer("flac")
        let result = await outcome
        #expect(result.value == "flac")
        #expect(result.spareFallback == nil)
        await Self.until { fallback.cancelled }
        #expect(fallback.cancelled)
    }

    @Test("Both missing gives nothing")
    func bothMiss() async {
        let outcome = await PreferredSourceRace.run(fallbackHeadStartMs: 10,
                                                    preferred: { nil as String? }, fallback: { nil })
        #expect(outcome.value == nil)
        #expect(!outcome.fromPreferred)
    }

    // MARK: Download pieces and safe resume

    @Test("A download asks for 1 MiB pieces of only the missing bytes")
    func downloadPieces() {
        let mib = DownloadPiecePolicy.pieceBytes
        #expect(mib == 1_048_576)
        #expect(DownloadPiecePolicy.parallelism == 4)
        #expect(DownloadPiecePolicy.pieces(contentLength: 0, cached: ByteRangeSet()).isEmpty)
        let whole = DownloadPiecePolicy.pieces(contentLength: 3 * mib + 10, cached: ByteRangeSet())
        #expect(whole == [0..<mib, mib..<(2 * mib), (2 * mib)..<(3 * mib), (3 * mib)..<(3 * mib + 10)])
        // The prefetched head and a span in the middle are not fetched again.
        let cached = ByteRangeSet([0..<(128 << 10), (2 * mib)..<(2 * mib + 500)])
        let rest = DownloadPiecePolicy.pieces(contentLength: 3 * mib, cached: cached)
        #expect(rest == [(128 << 10)..<((128 << 10) + mib), ((128 << 10) + mib)..<(2 * mib),
                         (2 * mib + 500)..<(3 * mib)])
        #expect(DownloadPiecePolicy.pieces(contentLength: 3 * mib, cached: ByteRangeSet([0..<(3 * mib)])).isEmpty)
    }

    @Test("Bytes join a stopped download only when they are provably the same file")
    func resumeOnlyTheSameFile() {
        func ok(_ length: Int64, _ type: String, _ itag: String?) -> Bool {
            DownloadPiecePolicy.continuesCachedFile(cachedLength: 4_000_000, cachedType: "audio/mp4", cachedItag: "140",
                                                    length: length, type: type, itag: itag)
        }
        #expect(ok(4_000_000, "audio/mp4", "140"))
        #expect(ok(4_000_000, "audio/mp4; codecs=\"mp4a.40.2\"", "140"))
        #expect(ok(4_000_000, "AUDIO/MP4", nil))
        #expect(ok(4_000_000, "application/octet-stream", "140"))
        #expect(!ok(4_000_001, "audio/mp4", "140"))
        #expect(!ok(4_000_000, "audio/flac", "140"))
        #expect(!ok(4_000_000, "audio/mp4", "251"))
        #expect(!DownloadPiecePolicy.continuesCachedFile(cachedLength: 0, cachedType: "audio/mp4", cachedItag: nil,
                                                         length: 0, type: "audio/mp4", itag: nil))
    }

    // MARK: Up-next refresh

    @Test("The warm-up resolves again a URL with under two minutes left")
    func upNextRefresh() {
        let within = UpNextRefreshPolicy.refreshWithinMs
        #expect(within == 120_000)
        #expect(UpNextRefreshPolicy.isFresh(expiresAtMs: 1_000_000, nowMs: 1_000_000 - within - 1, withinMs: within))
        #expect(!UpNextRefreshPolicy.isFresh(expiresAtMs: 1_000_000, nowMs: 1_000_000 - within, withinMs: within))
        // The player's own request takes anything not yet expired.
        #expect(UpNextRefreshPolicy.isFresh(expiresAtMs: 1_000_000, nowMs: 999_999, withinMs: 0))
        #expect(!UpNextRefreshPolicy.isFresh(expiresAtMs: 1_000_000, nowMs: 1_000_000, withinMs: 0))
    }

    // MARK: visitorData

    @Test("A failed visitorData fetch is not retried by every request for 30 s")
    func visitorDataBackoff() async {
        let now = Box<Int64>(5_000_000)
        let failing = Box(true)
        let http = FixtureHTTPClient { _ in
            failing.value ? HTTPResponse(statusCode: 500)
                : HTTPResponse(statusCode: 200, text: #"{"responseContext":{"visitorData":"CgtFRESH"}}"#)
        }
        let provider = VisitorDataProvider(http: http, clock: { now.value })
        #expect(await provider.visitorData() == nil)
        #expect(http.requests.count == 1)
        failing.value = false
        #expect(await provider.visitorData() == nil)
        await provider.warmUp()
        #expect(http.requests.count == 1)
        now.value += VisitorDataProvider.retryAfterFailureMs
        #expect(await provider.visitorData() == "CgtFRESH")
        #expect(http.requests.count == 2)
        await provider.warmUp()
        #expect(http.requests.count == 2)
    }

    // MARK: Report timings

    @Test("The report's fetch timings aggregate without track ids")
    func fetchMetrics() {
        var summary = TimingSummary()
        #expect(summary.average == 0)
        summary.record(300)
        summary.record(100)
        summary.record(800)
        #expect(summary.count == 3 && summary.min == 100 && summary.max == 800 && summary.average == 400)
        #expect(summary.line == "n=3 min 100 avg 400 max 800")

        let metrics = FetchMetrics()
        #expect(metrics.reportLines().isEmpty)
        metrics.record(FetchMetrics.streamFlacLookup, 560)
        metrics.recordDownload(bytes: 3_000_000, ms: 500)
        metrics.recordDownload(bytes: 0, ms: 0)
        #expect(metrics.reportLines() == [
            "stream_flac_lookup (ms): n=1 min 560 avg 560 max 560",
            "song_download (ms): n=2 min 0 avg 250 max 500",
            "song_download_kb_per_s (KB/s): n=1 min 6000 avg 6000 max 6000"
        ])
        metrics.reset()
        #expect(metrics.reportLines().isEmpty)
    }
}
