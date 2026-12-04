import Foundation
import PixlNet

/// The video side of animated covers (Android `CanvasVideoCache`): variant selection (one small master-playlist fetch
/// per cover, memoised), the on-disk video cache (`Caches/animated_covers`, its own folder, never the music cache,
/// `maxBytes` LRU) and fetching a whole variant for the cover player or the next song's prefetch.
///
/// Android reads the HLS segments through a Media3 `SimpleCache`. AVFoundation can't put HLS segments through an app
/// cache (a resource loader only sees playlists and keys), so iOS keeps one file per variant instead: the catalog's
/// renditions are a single fragmented MP4 addressed by byte ranges (`HlsMediaPlaylist`), fetched in one request and
/// played as a local file by the looping player. Nothing is fetched until the player wants to play the cover (or the
/// next song's prefetch is allowed), so the bytes are the same as Android's stream-through cache; a cover then loops
/// with no network at all. A variant that is not one fragmented MP4 is streamed as HLS and not cached.
actor CanvasVideoCache {
    nonisolated static let directoryName = "animated_covers"
    /// Video cache cap (LRU by last use). A tall cover is ~3-12 MB at the size the card uses.
    nonisolated static let maxBytes: Int64 = 150 * 1024 * 1024
    /// One video is never larger than this (a guard against an unexpected reply).
    nonisolated static let maxFileBytes: Int64 = 40 * 1024 * 1024
    nonisolated static let requestTimeoutSeconds: Double = 30

    /// What `download` produced.
    nonisolated enum Fetched: Sendable, Equatable {
        /// The whole video, on disk.
        case file(URL)
        /// The variant can't be kept as one file: stream this HLS playlist instead.
        case streamOnly
        /// The network or the reply failed; `sourceGone` when the host said the video is not there (4xx).
        case failed(sourceGone: Bool)
    }

    private let http: any HTTPClient
    private let directory: URL?
    private var variants: [String: [HlsVariantPicker.Variant]] = [:]
    private var downloads: [String: Task<Fetched, Never>] = [:]

    /// `directory` nil keeps nothing on disk (UI tests).
    init(http: any HTTPClient, directory: URL?) {
        self.http = http
        self.directory = directory
    }

    static func defaultDirectory() -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(directoryName, isDirectory: true)
            .appendingPathComponent("videos", isDirectory: true)
    }

    /// The cover's best variant for a card `targetShortSidePx` wide, or nil.
    func variant(for cover: AnimatedCover, targetShortSidePx: Int) async -> HlsVariantPicker.Variant? {
        var list = variants[cover.videoUrl]
        if list == nil {
            guard let response = try? await http.send(HTTPRequest(url: cover.videoUrl,
                                                                   timeout: Self.requestTimeoutSeconds)),
                  response.isSuccessful else { return nil }
            let parsed = HlsVariantPicker.parse(response.text, masterUrl: cover.videoUrl)
                .filter { CatalogCanvasSource.isAllowedMediaUrl($0.url) }
            if !parsed.isEmpty { variants[cover.videoUrl] = parsed }
            list = parsed
        }
        return HlsVariantPicker.pick(list ?? [], targetShortSidePx: targetShortSidePx)
    }

    /// The variant's video file when it is on disk (and marks it used, for the LRU).
    func cachedFile(for variantUrl: String) -> URL? {
        guard let url = fileURL(for: variantUrl), FileManager.default.fileExists(atPath: url.path) else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return url
    }

    /// Fetches the whole variant to disk (or says to stream it). Concurrent calls for one variant share one fetch.
    func download(_ variantUrl: String) async -> Fetched {
        if let file = cachedFile(for: variantUrl) { return .file(file) }
        if let running = downloads[variantUrl] { return await running.value }
        let task = Task { await self.fetch(variantUrl) }
        downloads[variantUrl] = task
        let result = await task.value
        downloads[variantUrl] = nil
        return result
    }

    /// Forgets a video file (it failed to play).
    func remove(_ variantUrl: String) {
        guard let url = fileURL(for: variantUrl) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private func fetch(_ variantUrl: String) async -> Fetched {
        guard let target = fileURL(for: variantUrl), let directory else { return .streamOnly }
        let playlistResponse: HTTPResponse
        do {
            playlistResponse = try await http.send(HTTPRequest(url: variantUrl, timeout: Self.requestTimeoutSeconds))
        } catch {
            return .failed(sourceGone: false)
        }
        guard playlistResponse.isSuccessful else {
            return .failed(sourceGone: (400...499).contains(playlistResponse.statusCode))
        }
        guard let playlist = HlsMediaPlaylist.parse(playlistResponse.text, playlistUrl: variantUrl),
              playlist.pieces.allSatisfy({ CatalogCanvasSource.isAllowedMediaUrl($0.url) }) else { return .streamOnly }

        var body = Data()
        if let single = playlist.singleFile {
            guard single.length <= Self.maxFileBytes else { return .streamOnly }
            switch await get(single.url, range: "bytes=0-\(single.length - 1)", expected: single.length) {
            case .success(let data): body = data
            case .failure(let failure): return .failed(sourceGone: failure.gone)
            }
        } else {
            for piece in playlist.pieces {
                if Task.isCancelled { return .failed(sourceGone: false) }
                switch await get(piece.url, range: piece.rangeHeader, expected: piece.length) {
                case .success(let data): body.append(data)
                case .failure(let failure): return .failed(sourceGone: failure.gone)
                }
                if Int64(body.count) > Self.maxFileBytes { return .streamOnly }
            }
        }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let temp = directory.appendingPathComponent(UUID().uuidString + ".part")
            try body.write(to: temp)
            if FileManager.default.fileExists(atPath: target.path) { try? FileManager.default.removeItem(at: target) }
            try FileManager.default.moveItem(at: temp, to: target)
        } catch {
            return .failed(sourceGone: false)
        }
        prune(keeping: target)
        return .file(target)
    }

    private nonisolated struct Gone: Error { let gone: Bool }

    /// One GET (with a byte range when given). A 200 for a ranged request is cut to the range's length.
    private func get(_ url: String, range: String?, expected: Int64?) async -> Result<Data, Gone> {
        var request = HTTPRequest(url: url, timeout: Self.requestTimeoutSeconds)
        if let range { request.setHeader("Range", range) }
        guard let response = try? await http.send(request) else { return .failure(Gone(gone: false)) }
        guard response.isSuccessful else {
            return .failure(Gone(gone: (400...499).contains(response.statusCode) && response.statusCode != 416))
        }
        var data = response.body
        if let expected {
            if response.statusCode == 200, range != nil, Int64(data.count) > expected {
                data = data.prefix(Int(expected))
            }
            guard Int64(data.count) == expected else { return .failure(Gone(gone: false)) }
        }
        return .success(data)
    }

    /// Keeps the folder under `maxBytes`, dropping the least recently used files (never `keeping`).
    private func prune(keeping: URL) {
        guard let directory,
              let files = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]) else { return }
        var entries: [(url: URL, size: Int64, used: Date)] = []
        var total: Int64 = 0
        for file in files {
            let values = try? file.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = Int64(values?.fileSize ?? 0)
            total += size
            entries.append((file, size, values?.contentModificationDate ?? .distantPast))
        }
        guard total > Self.maxBytes else { return }
        for entry in entries.sorted(by: { $0.used < $1.used }) where entry.url != keeping {
            try? FileManager.default.removeItem(at: entry.url)
            total -= entry.size
            if total <= Self.maxBytes { break }
        }
    }

    /// `videos/<FNV-1a 64 of the variant URL>.mp4`.
    private func fileURL(for variantUrl: String) -> URL? {
        guard let directory else { return nil }
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in variantUrl.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return directory.appendingPathComponent(String(hash, radix: 16) + ".mp4")
    }
}
