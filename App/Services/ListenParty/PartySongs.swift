import Foundation
import PixlLibrary
import PixlModel

/// What the host hands out: the song that plays and the one that follows it, each with where its bytes come from.
@MainActor
final class PartySongs {
    struct Prepared {
        let songId: String
        let track: PartyTrack
        let source: any PartyAudioSource
    }

    private(set) var current: Prepared?
    private(set) var next: Prepared?
    /// What is wanted by now: a song skipped away from may still finish preparing, and must not take the place of the one after it.
    private var wantedId: String?
    private var wantedNextId: String?
    private var preparing: Set<String> = []
    /// Songs whose bytes could not be had, and when: asked for again after a while, not ten times a second.
    private var failed: [String: Date] = [:]
    private static let retryAfter: TimeInterval = 10
    private let fetcher: StreamFetcher?

    init(fetcher: StreamFetcher?) { self.fetcher = fetcher }

    func source(for key: String) -> (any PartyAudioSource)? {
        if current?.track.key == key { return current?.source }
        if next?.track.key == key { return next?.source }
        return nil
    }

    func clear() {
        current = nil
        next = nil
        wantedId = nil
        wantedNextId = nil
    }

    /// The song that plays now. `url` is asked only when it was not the next one already.
    func play(_ song: Song, durationMs: Int64, url: @escaping () async -> URL?) {
        wantedId = song.id
        guard current?.songId != song.id else { return }
        if let next, next.songId == song.id {
            current = next
            self.next = nil
            return
        }
        prepare(song, durationMs: durationMs, url: url) { [weak self] prepared in
            if let self, wantedId == prepared.songId { current = prepared }
        }
    }

    /// The song after it, or none (the end of the queue, or the same song again: the guests have that one).
    func follow(with song: Song?, url: @escaping (Song) async -> URL?) {
        wantedNextId = song?.id
        guard let song, song.id != current?.songId else {
            next = nil
            return
        }
        guard next?.songId != song.id else { return }
        next = nil
        prepare(song, durationMs: song.duration, url: { await url(song) }) { [weak self] prepared in
            // Two songs can be the same video: one key cannot name both.
            guard let self, wantedNextId == prepared.songId, prepared.track.key != current?.track.key else { return }
            next = prepared
        }
    }

    private func prepare(_ song: Song, durationMs: Int64, url: @escaping () async -> URL?, done: @escaping (Prepared) -> Void) {
        guard !preparing.contains(song.id) else { return }
        if let at = failed[song.id], Date().timeIntervalSince(at) < Self.retryAfter { return }
        preparing.insert(song.id)
        Task {
            defer { preparing.remove(song.id) }
            guard let address = await url(), let source = source(at: address), let info = try? await source.info() else {
                failed[song.id] = Date()
                return
            }
            failed[song.id] = nil
            done(Prepared(songId: song.id, track: Self.track(song, address: address, durationMs: durationMs, mime: info.mime), source: source))
        }
    }

    private func source(at url: URL) -> (any PartyAudioSource)? {
        if url.isFileURL { return PartyFileAudio(url: url) }
        if let videoId = YouTubeSongIdentity.videoId(from: url), let fetcher { return PartyStreamAudio(videoId: videoId, fetcher: fetcher) }
        return nil
    }

    static func track(_ song: Song, address: URL, durationMs: Int64, mime: String) -> PartyTrack {
        PartyTrack(key: key(song, address: address), title: PartyText.clean(song.title, max: PartyRules.maxText),
                   artist: PartyText.clean(song.displayArtist, max: PartyRules.maxText),
                   album: PartyText.clean(song.album, max: PartyRules.maxText), artURL: PartyText.artURL(song.albumArtUriString),
                   durationMs: max(durationMs, 0), mime: mime)
    }

    /// The video the audio is of; for any other file a fingerprint of the song's id (the id itself may hold a path).
    static func key(_ song: Song, address: URL) -> String {
        if let videoId = DeckItemFactory.ownAudioVideoId(address), PartyText.isKey(videoId) { return videoId }
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in song.id.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
        return "s" + String(hash, radix: 16)
    }
}
