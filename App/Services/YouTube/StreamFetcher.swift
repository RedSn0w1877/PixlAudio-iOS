import AVFoundation
import Foundation
import PixlNet

/// The network half of the streaming loader: ranged GETs against the resolved googlevideo (or Piped) URL with
/// exactly the User-Agent of the client that obtained it (Origin/Referer would get a 403), written into the sparse
/// `StreamCache`. GET sizes follow PixlNet's `StreamChunkPolicy` (streaming speed R2): the first GET reads 128 KiB
/// ahead of AVFoundation's 2-byte request, and each loading request's fetches grow 128 KiB → 512 KiB → 2 MiB.
/// Failures follow `StreamRetryPolicy` (R5a, Android oct3's rules): a 401/403/404/410 drops the URL and resolves
/// again with the same client first (the IP may have changed), then past it (only while nothing of the file is
/// cached); 429/5xx back off 250 ms × attempt; four attempts at most (Piped is the last strategy). Every response is
/// checked like Android's `CloudStreamSecurity` (safe host, audio content type, sane length).
nonisolated struct StreamFetcher: Sendable {
    nonisolated enum Failure: Error, LocalizedError, Equatable {
        case unresolvable
        case unsafeURL
        case http(Int)
        case badResponse(String)
        /// The re-resolved URL serves a different file (another itag) than the cached bytes.
        case formatChanged
        /// SpotiFLAC's file is bigger than the quality setting takes (Pro: over 48 kHz); YouTube plays instead.
        case aboveQualitySetting

        var errorDescription: String? {
            switch self {
            case .unresolvable: "No YouTube client could provide this song's audio."
            case .unsafeURL: "The stream address was refused."
            case .http(let code): "The audio server answered HTTP \(code)."
            case .badResponse(let why): why
            case .formatChanged: "The audio changed on the server; try again."
            case .aboveQualitySetting: "This song's file is above the quality setting."
            }
        }
    }

    /// Size and type of a stream.
    nonisolated struct Info: Sendable, Equatable {
        var contentLength: Int64
        var contentType: String

        /// The UTI the resource loader reports (`AVFileType`): FLAC (`org.xiph.flac`), muxed itag 18 (`public.mpeg-4`),
        /// or M4A audio (`com.apple.m4a-audio`).
        var uniformTypeIdentifier: String {
            let lower = contentType.lowercased()
            if lower.contains("flac") { return "org.xiph.flac" }
            return lower.hasPrefix("video/") ? AVFileType.mp4.rawValue : AVFileType.m4a.rawValue
        }
    }

    let service: InnerTubeService
    let cache: StreamCache
    let session: URLSession

    // MARK: Info

    /// `allowsConstrained: false` keeps a speculative fetch off Low Data Mode paths (the prefetcher's head bytes).
    func info(videoId: String, allowsConstrained: Bool = true) async throws -> Info {
        if let meta = await cache.meta(videoId), meta.contentLength > 0 {
            return Info(contentLength: meta.contentLength, contentType: meta.contentType)
        }
        // AVFoundation's first request wants the content information and bytes 0-1: one GET of the first 128 KiB
        // answers both, and the following request's first bytes come from disk (the size is Content-Range's total).
        _ = try await fetch(videoId: videoId, range: 0..<2, readAhead: StreamChunkPolicy.startFetchBytes,
                            allowsConstrained: allowsConstrained)
        guard let meta = await cache.meta(videoId) else { throw Failure.badResponse("No size for the stream.") }
        return Info(contentLength: meta.contentLength, contentType: meta.contentType)
    }

    // MARK: Data

    /// The next bytes from `offset` (before `end`): cached bytes when there are some there (up to 2 MiB at once),
    /// else one network fetch of at most `fetchSize`, stopping where cached bytes resume. `fromNetwork` tells the
    /// loader's ramp that a GET was made.
    func read(videoId: String, from offset: Int64, upTo end: Int64, fetchSize: Int64 = StreamChunkPolicy.maxFetchBytes,
              allowsConstrained: Bool = true) async throws -> (data: Data, fromNetwork: Bool) {
        guard end > offset else { return (Data(), false) }
        let cacheLimit = min(max(fetchSize, StreamChunkPolicy.maxFetchBytes), end - offset)
        let cached = await cache.contiguousLength(videoId, from: offset, limit: cacheLimit)
        if cached > 0, let data = await cache.read(videoId, offset..<(offset + cached)) { return (data, false) }
        let next = await cache.nextCachedStart(videoId, after: offset)
        let stop = StreamChunkPolicy.fetchEnd(offset: offset, end: end, fetchSize: fetchSize, nextCachedStart: next)
        return (try await fetch(videoId: videoId, range: offset..<stop, allowsConstrained: allowsConstrained), true)
    }

    /// Fetches the first `bytes` into the cache (prefetch before the track starts). Never on the caller's actor
    /// (`@concurrent`: the prefetcher calls it from the main actor). `allowsConstrained: false` for speculative
    /// prefetches, which then fail fast in Low Data Mode.
    @concurrent
    func prefetch(videoId: String, bytes: Int64 = 1 << 20, allowsConstrained: Bool = true) async {
        guard let info = try? await info(videoId: videoId, allowsConstrained: allowsConstrained) else { return }
        var offset: Int64 = 0
        let end = min(bytes, info.contentLength)
        while offset < end, !Task.isCancelled {
            guard let data = try? await read(videoId: videoId, from: offset, upTo: end,
                                             allowsConstrained: allowsConstrained).data,
                  !data.isEmpty else { return }
            offset += Int64(data.count)
        }
    }

    /// Downloads every missing byte (offline downloads; Android `UpstreamPiecePolicy`'s download pieces): 1 MiB ranged
    /// GETs, four at a time (`DownloadPiecePolicy`), of only the bytes the cache doesn't hold yet, so a download that
    /// stopped resumes where it was. The bytes join the cached ones only when they are the same file (`store`: same
    /// length, container and itag), else the cache starts the file over. Fetch speed 2026-12-09: was one 2 MiB GET
    /// after another (Android's live check: ~2.1 → ~5.6 MB/s).
    func fillCache(videoId: String, progress: (@Sendable (Int64, Int64) async -> Void)? = nil) async throws {
        let info = try await info(videoId: videoId)
        let cached = await cache.meta(videoId)?.ranges ?? ByteRangeSet()
        let pieces = DownloadPiecePolicy.pieces(contentLength: info.contentLength, cached: cached)
        var done = info.contentLength - pieces.reduce(Int64(0)) { $0 + Int64($1.count) }
        await progress?(done, info.contentLength)
        let fetcher = self
        let work: @Sendable (Range<Int64>) async throws -> Int64 = { range in
            try Task.checkCancellation()
            let data = try await fetcher.fetch(videoId: videoId, range: range)
            guard !data.isEmpty else { throw Failure.badResponse("The stream ended early.") }
            return Int64(range.count)
        }
        try await withThrowingTaskGroup(of: Int64.self) { group in
            var queue = pieces.makeIterator()
            for _ in 0..<DownloadPiecePolicy.parallelism {
                guard let range = queue.next() else { break }
                group.addTask { try await work(range) }
            }
            while let bytes = try await group.next() {
                done += bytes
                await progress?(done, info.contentLength)
                if let range = queue.next() { group.addTask { try await work(range) } }
            }
        }
        guard await cache.isComplete(videoId) else { throw Failure.badResponse("The stream ended early.") }
    }

    // MARK: Network

    /// One ranged GET (with re-resolution on 403) whose bytes go into the cache. Returns the bytes of `range`; the GET
    /// itself reads up to `readAhead` bytes from `range.lowerBound` (never into cached bytes or past the end).
    @discardableResult
    func fetch(videoId: String, range: Range<Int64>, readAhead: Int64 = 0, allowsConstrained: Bool = true) async throws -> Data {
        let requested = StreamChunkPolicy.requestRange(
            for: range, readAhead: readAhead,
            nextCachedStart: await cache.nextCachedStart(videoId, after: range.lowerBound),
            contentLength: await cache.meta(videoId)?.contentLength)
        var excluded: Set<String> = []
        for attempt in 0..<StreamRetryPolicy.maxAttempts {
            try Task.checkCancellation()
            guard let stream = await service.resolve(videoId: videoId, excluding: excluded) else { throw Failure.unresolvable }
            let allowed = await service.allowedHosts()
            guard CloudStreamSecurity.isSafeRemoteStreamURL(stream.url, allowedHostSuffixes: allowed),
                  let url = URL(string: stream.url) else { throw Failure.unsafeURL }
            var request = URLRequest(url: url)
            request.allowsConstrainedNetworkAccess = allowsConstrained
            // Streaming speed R6: googlevideo speaks HTTP/3. Racing QUIC without Alt-Svc discovery saves a round trip
            // on each song's new rrN---sn-… host; where UDP is blocked the request falls back to TCP.
            if URLCoding.host(stream.url)?.lowercased().hasSuffix(".googlevideo.com") == true {
                request.assumesHTTP3Capable = true
            }
            request.setValue(stream.userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue(ContentRange.requestHeader(requested), forHTTPHeaderField: "Range")
            let (body, response) = try await session.data(for: request)
            PlaybackStartTimings.shared.networkFetched(key: YouTubeSongIdentity.timingKey(videoId: videoId), bytes: body.count)
            guard let http = response as? HTTPURLResponse else { throw Failure.badResponse("No HTTP response.") }
            if http.statusCode == 206 || http.statusCode == 200 {
                do {
                    return try await store(videoId: videoId, range: range, body: body, response: http, stream: stream)
                } catch {
                    // A SpotiFLAC file that isn't usable audio, or is above the quality setting, before anything was
                    // cached: switch to YouTube (`InnerTube`).
                    if stream.strategyName == InnerTubeService.spotiFLACStrategyName,
                       await cache.meta(videoId) == nil {
                        await service.invalidate(videoId: videoId)
                        excluded.insert(InnerTubeService.spotiFLACStrategyName)
                        continue
                    }
                    throw error
                }
            }
            let hasCachedBytes = await cache.meta(videoId) != nil
            // Fetch speed: the FLAC source refusing its file (Monochrome's `401 SESSION_REQUIRED`) holds for every song;
            // its URLs aren't signed, so asking again can't help. Lookups stop for 30 min (this song moves to YouTube
            // below, on this first refusal).
            if stream.strategyName == InnerTubeService.spotiFLACStrategyName,
               SpotiFLACClient.isAudioRefusal(status: http.statusCode) {
                await service.spotiFLACAudioRefused()
            }
            switch StreamRetryPolicy.decide(status: http.statusCode, attempt: attempt, hasCachedBytes: hasCachedBytes) {
            case .fail:
                if stream.strategyName == InnerTubeService.spotiFLACStrategyName && !hasCachedBytes {
                    await service.invalidate(videoId: videoId)
                    excluded.insert(InnerTubeService.spotiFLACStrategyName)
                    continue
                }
                throw Failure.http(http.statusCode)
            case .retry(let switchClient, let delayMs):
                await service.invalidate(videoId: videoId)
                if switchClient || stream.strategyName == InnerTubeService.spotiFLACStrategyName {
                    excluded.insert(stream.strategyName ?? InnerTubeService.pipedStrategyName)
                }
                if delayMs > 0 { try await Task.sleep(for: .milliseconds(delayMs)) }
            }
        }
        throw Failure.http(403)
    }

    private func store(videoId: String, range: Range<Int64>, body: Data, response: HTTPURLResponse,
                       stream: ResolvedStream) async throws -> Data {
        let streamURL = stream.url
        let contentType = response.value(forHTTPHeaderField: "Content-Type")
        guard CloudStreamSecurity.isSupportedAudioContentType(contentType) else {
            throw Failure.badResponse("The server sent \(contentType ?? "?"), not audio.")
        }
        let headerType = contentType.map { String($0.split(separator: ";").first ?? "") }
        let start: Int64
        let total: Int64
        if response.statusCode == 206 {
            guard let contentRange = ContentRange.parse(response.value(forHTTPHeaderField: "Content-Range")),
                  let length = contentRange.total else { throw Failure.badResponse("No Content-Range.") }
            start = contentRange.start
            total = length
        } else {
            // A 200 to a range request: the whole file.
            start = 0
            total = Int64(body.count)
        }
        var type = headerType ?? "audio/mp4"
        var itag = URLCoding.androidQueryParameter(streamURL, "itag")
        if stream.strategyName == InnerTubeService.spotiFLACStrategyName {
            // Monochrome sends every file as application/octet-stream and mixes FLAC (16-bit, or 24-bit up to 192 kHz)
            // with the odd AAC-in-MP4 file, so the first bytes say what it is (Android reads the same bytes in its
            // proxy). Later ranges keep what the first one found.
            let cachedType = await cache.meta(videoId)?.contentType
            if start == 0 {
                let facts = SpotiFLACParsing.audioFileFacts(body)
                guard facts.format == .flac || facts.format == .mp4, let mimeType = facts.format.mimeType else {
                    throw Failure.badResponse("SpotiFLAC sent a \(facts.format.rawValue) file this player can't keep.")
                }
                SpotiFLACTrackRegistry.shared.record(facts, forVideoId: videoId)
                // Pro: a file over 48 kHz goes to YouTube, unless YouTube had nothing or bytes are already cached.
                if cachedType == nil, !SpotiFLACTrackRegistry.shared.isLastResort(videoId),
                   !StreamingAudioQuality.current().allowsFlacFirst(sampleRate: facts.flacSampleRate) {
                    throw Failure.aboveQualitySetting
                }
                type = mimeType
            } else {
                type = cachedType ?? SpotiFLACTrackRegistry.shared.facts(forVideoId: videoId)?.format.mimeType
                    ?? stream.mimeType ?? "audio/flac"
            }
            itag = type.lowercased().contains("flac") ? "flac" : "spotiflac"
        }
        guard total > 0, total <= CloudStreamSecurity.maxStreamContentLengthBytes else {
            throw Failure.badResponse("Unexpected stream size.")
        }
        if let meta = await cache.meta(videoId), meta.contentLength > 0,
           !DownloadPiecePolicy.continuesCachedFile(cachedLength: meta.contentLength, cachedType: meta.contentType,
                                                    cachedItag: meta.itag, length: total, type: type, itag: itag) {
            // Another file than the cached one: start over (the player gets an error and reloads).
            await cache.remove(videoId)
            throw Failure.formatChanged
        }
        await cache.setInfo(videoId, contentLength: total, contentType: type, itag: itag)
        await cache.write(videoId, offset: start, data: body)
        // The part of the body that covers `range`.
        let bodyEnd = start + Int64(body.count)
        let lower = max(range.lowerBound, start)
        let upper = min(range.upperBound, bodyEnd)
        guard upper > lower else { throw Failure.badResponse("The server sent the wrong range.") }
        return body.subdata(in: Int(lower - start)..<Int(upper - start))
    }

    /// The playback test's last step: the loader's own first request (the same resolution, headers and checks).
    func probe(videoId: String) async -> StreamProbe {
        do {
            let data = try await fetch(videoId: videoId, range: 0..<2)
            let meta = await cache.meta(videoId)
            return StreamProbe(ok: !data.isEmpty, httpStatus: 206, contentType: meta?.contentType)
        } catch Failure.http(let code) {
            return StreamProbe(ok: false, httpStatus: code)
        } catch {
            return StreamProbe(ok: false, error: error.localizedDescription)
        }
    }
}
