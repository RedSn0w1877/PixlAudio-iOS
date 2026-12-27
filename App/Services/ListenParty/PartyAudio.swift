import Foundation
import PixlLibrary

/// The bytes of one song of the party, as its host plays them. Read by every guest, each wherever it is.
nonisolated protocol PartyAudioSource: Sendable {
    /// How long the file is and what it is (`PartyMime`).
    func info() async throws -> (length: Int64, mime: String)
    /// Some bytes from `offset`, at least one, never past `end`; empty only at the end of the file.
    func read(from offset: Int64, upTo end: Int64) async throws -> Data
}

/// A file on this phone: a download, the stream cache's finished file, a repackaged Opus file.
nonisolated struct PartyFileAudio: PartyAudioSource {
    let url: URL

    @concurrent
    func info() async throws -> (length: Int64, mime: String) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let head = try handle.read(upToCount: 16) ?? Data()
        let length = Int64(try handle.seekToEnd())
        guard length > 0 else { throw CocoaError(.fileReadCorruptFile) }
        return (length, PartyMime.sniff(Array(head)))
    }

    @concurrent
    func read(from offset: Int64, upTo end: Int64) async throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(offset))
        return try handle.read(upToCount: Int(min(end - offset, 512 << 10))) ?? Data()
    }
}

/// A streamed song (`pixlstream://<videoId>`): through the same fetcher and cache the host's own player reads, so the guests
/// get the same file and most of it is on this phone already.
nonisolated struct PartyStreamAudio: PartyAudioSource {
    let videoId: String
    let fetcher: StreamFetcher

    @concurrent
    func info() async throws -> (length: Int64, mime: String) {
        let info = try await fetcher.info(videoId: videoId)
        var mime = PartyMime.clean(info.contentType)
        if mime == PartyMime.unknown {
            mime = PartyMime.sniff(Array(try await read(from: 0, upTo: min(16, info.contentLength))))
        }
        return (info.contentLength, mime)
    }

    @concurrent
    func read(from offset: Int64, upTo end: Int64) async throws -> Data {
        try await fetcher.read(videoId: videoId, from: offset, upTo: end).data
    }
}
