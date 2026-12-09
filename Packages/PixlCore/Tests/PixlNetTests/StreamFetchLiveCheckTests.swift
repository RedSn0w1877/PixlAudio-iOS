import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
import PixlFoundation
@testable import PixlNet

/// Fetch speed (2026-12-09): the iOS counterpart of Android's `StreamFetchLiveCheck`. Off unless `PIXL_LIVE_FETCH=1`.
/// It runs the real PixlNet pieces the app's start path is built from — `VisitorDataProvider`, `InnerTubeClient`
/// search, the VISIONOS-first `ChainedYouTubeStreamResolver`, `SpotiFLACClient` (Monochrome) — against the live services
/// for ten famous songs, and times the same orchestration the app runs before and after this batch (the app's
/// `InnerTubeService` / `StreamFetcher` / `DownloadManager` only compile on a Mac, so the orchestration is re-stated
/// here step for step). Anonymous: no cookie, no account; only public song titles leave the machine.
///
/// - "tap": a Pro start of a matched song up to its first 128 KiB (the loader's first GET): FLAC lookup, the FLAC
///   audio request, YouTube's resolve, the googlevideo GET.
/// - "download": a whole song, as one `bytes=0-` GET (the background download task), as 2 MiB pieces one after another
///   (the old foreground fill), and as 1 MiB pieces four at a time (`DownloadPiecePolicy`).
///
/// Run: `PIXL_LIVE_FETCH=1 swift test --package-path Packages/PixlCore --filter StreamFetchLiveCheck`. The lines are
/// printed (prefix `fetch:`) and written to `$PIXL_LIVE_FETCH_OUT` when set.
@Suite("StreamFetchLiveCheck", .enabled(if: ProcessInfo.processInfo.environment["PIXL_LIVE_FETCH"] == "1"),
       .serialized)
struct StreamFetchLiveCheckTests {
    struct NoJavaScript: JavaScriptEvaluating {
        func evaluate(_ script: String) async -> String? { nil }
    }

    static let songs: [(artist: String, title: String)] = [
        ("Daft Punk", "Get Lucky"), ("The Weeknd", "Blinding Lights"), ("Queen", "Bohemian Rhapsody"),
        ("Adele", "Rolling in the Deep"), ("Dua Lipa", "Levitating"), ("Michael Jackson", "Billie Jean"),
        ("Ed Sheeran", "Shape of You"), ("Coldplay", "Viva La Vida"), ("Billie Eilish", "bad guy"),
        ("Fleetwood Mac", "Dreams")
    ]

    static func http() -> URLSessionHTTPClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 25
        configuration.httpMaximumConnectionsPerHost = 12
        return URLSessionHTTPClient(session: URLSession(configuration: configuration))
    }

    static func ms(_ duration: Duration) -> Int {
        let parts = duration.components
        return Int(parts.seconds * 1_000 + parts.attoseconds / 1_000_000_000_000_000)
    }

    static func timed<T>(_ body: () async throws -> T) async rethrows -> (T, Int) {
        let start = ContinuousClock.now
        let value = try await body()
        return (value, ms(ContinuousClock.now - start))
    }

    static func stats(_ values: [Int]) -> String {
        guard !values.isEmpty else { return "-" }
        let sorted = values.sorted()
        let median = sorted[sorted.count / 2]
        let p90 = sorted[min(sorted.count - 1, Int((Double(sorted.count) * 0.9).rounded(.up)) - 1)]
        return "\(median) / \(p90) (n=\(values.count))"
    }

    final class Lines: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: [String] = []
        func add(_ line: String) {
            print("fetch: \(line)")
            lock.lock()
            stored.append(line)
            lock.unlock()
        }
        var all: [String] {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }
    }

    /// One ranged GET with the client's User-Agent; status, body and Content-Range's total.
    static func get(_ http: any HTTPClient, _ url: String, userAgent: String,
                    range: String?) async -> (status: Int, bytes: Int, total: Int64?) {
        var headers = [HTTPHeader("User-Agent", userAgent)]
        if let range { headers.append(HTTPHeader("Range", range)) }
        guard let response = try? await http.send(HTTPRequest(method: .get, url: url, headers: headers, timeout: 25)) else {
            return (0, 0, nil)
        }
        let total = ContentRange.parse(response.header("Content-Range"))?.total
            ?? (response.statusCode == 200 ? Int64(response.body.count) : nil)
        return (response.statusCode, response.body.count, total)
    }

    struct Song: Sendable {
        var index: Int
        var artist: String
        var title: String
        var videoId: String
        var durationMs: Int
        var query: SpotiFLACTrackQuery {
            SpotiFLACTrackQuery(spotifyId: "livecheck\(String(format: "%013d", index))", title: title, artist: artist,
                                durationMs: durationMs)
        }
    }

    @Test func measureStartAndDownload() async throws {
        let out = Lines()
        let http = Self.http()
        let visitor = VisitorDataProvider(http: http)
        let (visitorData, visitorMs) = await Self.timed { await visitor.visitorData() }
        out.add("visitorData (cold, what the first tap of a process paid before the warm-up): \(visitorMs) ms, "
                + (visitorData == nil ? "failed" : "ok"))
        let client = InnerTubeClient(http: http, session: AnonymousYouTubeSession(visitorData: visitor))
        let resolver = ChainedYouTubeStreamResolver(player: client,
                                                    cipher: SignatureCipherSolver(http: http, evaluator: NoJavaScript()),
                                                    validator: nil)

        // Match every song once (the start path below is a matched song's, as after the prefetcher).
        var songs: [Song] = []
        var matchMs: [Int] = []
        for (index, entry) in Self.songs.enumerated() {
            let (results, ms) = await Self.timed { try? await client.searchSongs("\(entry.artist) \(entry.title)", limit: 5) }
            matchMs.append(ms)
            guard let first = results?.first else {
                out.add("match \(entry.title): nothing")
                continue
            }
            songs.append(Song(index: index, artist: entry.artist, title: entry.title, videoId: first.videoId,
                              durationMs: (first.durationSeconds ?? 0) * 1_000))
        }
        out.add("match (search): \(Self.stats(matchMs)) ms")
        try #require(!songs.isEmpty)

        // Single steps.
        var resolveMs: [Int] = []
        var ttfbMs: [Int] = []
        var flacFoundMs: [Int] = []
        var flacMissMs: [Int] = []
        var flacStatuses: [Int: Int] = [:]
        var streams: [String: (url: String, userAgent: String, total: Int64)] = [:]
        let probeFlac = SpotiFLACClient(http: http)
        for song in songs {
            let (stream, ms) = await Self.timed { (try? await resolver.resolveStream(videoId: song.videoId, validate: false)) ?? nil }
            resolveMs.append(ms)
            if let stream {
                let (head, getMs) = await Self.timed {
                    await Self.get(http, stream.url, userAgent: stream.userAgent,
                                   range: ContentRange.requestHeader(0..<StreamChunkPolicy.startFetchBytes))
                }
                ttfbMs.append(getMs)
                if let total = head.total { streams[song.videoId] = (stream.url, stream.userAgent, total) }
                if song.index == songs.first?.index {
                    out.add("first resolve of the run (cold connection): \(ms) ms via \(stream.strategyName ?? "?")")
                }
            } else {
                out.add("resolve \(song.title): nothing (\(await resolver.lastDetail ?? "-"))")
            }
            let (flac, flacMs) = await Self.timed { await probeFlac.resolve(song.query) }
            if let flac {
                flacFoundMs.append(flacMs)
                let audio = await Self.get(http, flac.url.absoluteString, userAgent: flac.userAgent, range: "bytes=0-63")
                flacStatuses[audio.status, default: 0] += 1
            } else {
                flacMissMs.append(flacMs)
            }
        }
        out.add("YouTube resolve (VISIONOS first): \(Self.stats(resolveMs)) ms")
        out.add("googlevideo first 128 KiB: \(Self.stats(ttfbMs)) ms")
        out.add("FLAC lookup found: \(Self.stats(flacFoundMs)) ms; miss: \(Self.stats(flacMissMs)) ms")
        out.add("FLAC audio request statuses: \(flacStatuses.sorted { $0.key < $1.key }.map { "\($0.key)×\($0.value)" }.joined(separator: ", "))")

        // Pro tap, before and after (alternating which runs first, so neither always gets the warmer sockets).
        let beforeFlac = SpotiFLACClient(http: http)
        let afterFlac = SpotiFLACClient(http: http)
        var beforeTap: [Int] = []
        var afterTap: [Int] = []
        for (position, song) in songs.enumerated() {
            let runBefore = {
                let (_, ms) = await Self.timed { await Self.tapBefore(song, flac: beforeFlac, resolver: resolver, http: http) }
                beforeTap.append(ms)
            }
            let runAfter = {
                let (_, ms) = await Self.timed { await Self.tapAfter(song, flac: afterFlac, resolver: resolver, http: http) }
                afterTap.append(ms)
            }
            if position % 2 == 0 { await runBefore(); await runAfter() } else { await runAfter(); await runBefore() }
        }
        out.add("Pro tap, matched song, to the first 128 KiB — before: \(Self.stats(beforeTap)) ms (\(beforeTap.map(String.init).joined(separator: " ")))")
        out.add("Pro tap, matched song, to the first 128 KiB — after: \(Self.stats(afterTap)) ms (\(afterTap.map(String.init).joined(separator: " ")))")
        out.add("FLAC breaker tripped in the after run: \(await afterFlac.isAudioRefused)")

        // Whole-song downloads (5 songs), three ways.
        var single: [(Int, Int64)] = []
        var sequential: [(Int, Int64)] = []
        var parallel: [(Int, Int64)] = []
        for (position, song) in songs.prefix(5).enumerated() {
            guard let stream = streams[song.videoId] else { continue }
            let ways: [() async -> Void] = [
                { let (ok, ms) = await Self.timed { await Self.downloadSingle(http, stream) }
                  if ok { single.append((ms, stream.total)) } },
                { let (ok, ms) = await Self.timed { await Self.downloadPieces(http, stream, piece: StreamChunkPolicy.maxFetchBytes, parallel: 1) }
                  if ok { sequential.append((ms, stream.total)) } },
                { let (ok, ms) = await Self.timed { await Self.downloadPieces(http, stream, piece: DownloadPiecePolicy.pieceBytes, parallel: DownloadPiecePolicy.parallelism) }
                  if ok { parallel.append((ms, stream.total)) } }
            ]
            for offset in 0..<ways.count { await ways[(offset + position) % ways.count]() }
        }
        func speed(_ runs: [(Int, Int64)]) -> String {
            let bytes = runs.reduce(Int64(0)) { $0 + $1.1 }
            let ms = runs.reduce(0) { $0 + $1.0 }
            guard ms > 0 else { return "-" }
            return String(format: "%.1f MB/s", Double(bytes) / Double(ms) / 1_000)
        }
        out.add("download, one bytes=0- GET (background task): \(Self.stats(single.map(\.0))) ms, \(speed(single))")
        out.add("download, 2 MiB pieces one after another (old fill): \(Self.stats(sequential.map(\.0))) ms, \(speed(sequential))")
        out.add("download, 1 MiB pieces four at a time (new): \(Self.stats(parallel.map(\.0))) ms, \(speed(parallel))")

        if let path = ProcessInfo.processInfo.environment["PIXL_LIVE_FETCH_OUT"] {
            try? out.all.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
        }
    }

    // MARK: The orchestrations

    /// main before this batch (`InnerTubeService.resolveFresh` + `StreamFetcher.fetch`): the FLAC lookup alone; its
    /// file's first GET; on a refusal (iOS already moved past the FLAC source on the first one) YouTube's resolve and
    /// googlevideo's first GET. A FLAC miss waits for the lookup before YouTube is asked.
    static func tapBefore(_ song: Song, flac: SpotiFLACClient, resolver: ChainedYouTubeStreamResolver,
                          http: any HTTPClient) async -> Bool {
        if let file = await flac.resolve(song.query) {
            let head = await get(http, file.url.absoluteString, userAgent: file.userAgent,
                                 range: ContentRange.requestHeader(0..<StreamChunkPolicy.startFetchBytes))
            if head.status == 206 || head.status == 200 { return true }
            await flac.invalidate(song.query)
        }
        return await youTubeHead(song, resolver: resolver, http: http)
    }

    /// This batch: `PreferredSourceRace` (YouTube 800 ms into the FLAC lookup, the FLAC file still wins); a refused FLAC
    /// request trips `markAudioRefused` (every later lookup skipped) and plays the spare YouTube URL when the race
    /// already had one.
    static func tapAfter(_ song: Song, flac: SpotiFLACClient, resolver: ChainedYouTubeStreamResolver,
                         http: any HTTPClient) async -> Bool {
        enum Source: Sendable { case flac(SpotiFLACResolvedStream), youTube(ResolvedStream) }
        let query = song.query
        let videoId = song.videoId
        let outcome = await PreferredSourceRace.run(
            fallbackHeadStartMs: PreferredSourceRace.youTubeHeadStartMs,
            preferred: { await flac.resolve(query).map(Source.flac) },
            fallback: { ((try? await resolver.resolveStream(videoId: videoId, validate: false)) ?? nil).map(Source.youTube) })
        switch outcome.value {
        case .flac(let file)?:
            let head = await get(http, file.url.absoluteString, userAgent: file.userAgent,
                                 range: ContentRange.requestHeader(0..<StreamChunkPolicy.startFetchBytes))
            if head.status == 206 || head.status == 200 { return true }
            if SpotiFLACClient.isAudioRefusal(status: head.status) { await flac.markAudioRefused() }
            await flac.invalidate(query)
            if case .youTube(let spare)? = outcome.spareFallback {
                let again = await get(http, spare.url, userAgent: spare.userAgent,
                                      range: ContentRange.requestHeader(0..<StreamChunkPolicy.startFetchBytes))
                if again.status == 206 || again.status == 200 { return true }
            }
            return await youTubeHead(song, resolver: resolver, http: http)
        case .youTube(let stream)?:
            let head = await get(http, stream.url, userAgent: stream.userAgent,
                                 range: ContentRange.requestHeader(0..<StreamChunkPolicy.startFetchBytes))
            return head.status == 206 || head.status == 200
        case nil:
            return false
        }
    }

    static func youTubeHead(_ song: Song, resolver: ChainedYouTubeStreamResolver, http: any HTTPClient) async -> Bool {
        guard let stream = (try? await resolver.resolveStream(videoId: song.videoId, validate: false)) ?? nil else { return false }
        let head = await get(http, stream.url, userAgent: stream.userAgent,
                             range: ContentRange.requestHeader(0..<StreamChunkPolicy.startFetchBytes))
        return head.status == 206 || head.status == 200
    }

    static func downloadSingle(_ http: any HTTPClient, _ stream: (url: String, userAgent: String, total: Int64)) async -> Bool {
        let answer = await get(http, stream.url, userAgent: stream.userAgent, range: "bytes=0-")
        return Int64(answer.bytes) == stream.total
    }

    static func downloadPieces(_ http: any HTTPClient, _ stream: (url: String, userAgent: String, total: Int64),
                               piece: Int64, parallel: Int) async -> Bool {
        let pieces = DownloadPiecePolicy.pieces(contentLength: stream.total, cached: ByteRangeSet(), pieceBytes: piece)
        return await withTaskGroup(of: Int64.self) { group in
            var next = 0
            var received: Int64 = 0
            func add() {
                let range = pieces[next]
                next += 1
                group.addTask {
                    let answer = await get(http, stream.url, userAgent: stream.userAgent,
                                           range: ContentRange.requestHeader(range))
                    return answer.status == 206 ? Int64(answer.bytes) : 0
                }
            }
            while next < pieces.count && next < parallel { add() }
            while let bytes = await group.next() {
                received += bytes
                if next < pieces.count { add() }
            }
            return received == stream.total
        }
    }
}
