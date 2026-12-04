import Foundation
import Observation
import PixlFoundation
import PixlLibrary
import PixlModel

/// What Cover Flow can show (Android `CoverFlowKind`). Since 2026-12-04 it is a view mode of Library > Albums and shows
/// albums only (the Albums / Playlists / Artists chips are gone, as on Android); the other kinds stay for the model.
nonisolated enum CoverFlowKind: String, CaseIterable, Hashable, Sendable {
    case albums, playlists, artists

    var title: String {
        switch self {
        case .albums: "Albums"
        case .playlists: "Playlists"
        case .artists: "Artists"
        }
    }

    var emptyText: String {
        switch self {
        case .albums: "No albums yet"
        case .playlists: "No playlists yet"
        case .artists: "No artists yet"
        }
    }

    /// The missing-art symbol (Android Album / QueueMusic / Person).
    var systemImage: String {
        switch self {
        case .albums: "opticaldisc"
        case .playlists: "music.note.list"
        case .artists: "person.fill"
        }
    }
}

/// One cover (Android `CoverFlowItem`). `id` is the album / artist id as text, or the playlist id.
nonisolated struct CoverFlowItem: Hashable, Sendable, Identifiable {
    var key: String
    var kind: CoverFlowKind
    var id: String
    var title: String
    var subtitle: String
    var art: ArtworkSource?
    var songCount: Int
    var letter: String

    /// The subtitle under the title: the album artist, or "N songs" (Android `cover_flow_song_count`).
    var displaySubtitle: String { subtitle.isEmpty ? CoverFlowStrings.songCount(songCount) : subtitle }
}

/// Where the shuffle landed and why (shown while that cover is in the middle).
nonisolated struct CoverFlowLandingNote: Hashable, Sendable {
    var index: Int
    var reason: CoverFlowPick.Reason
}

/// Cover Flow's copy (Android `strings_cover_flow.xml`): casual, sentence case.
nonisolated enum CoverFlowStrings {
    static let title = "Cover Flow"
    /// Library > Albums view mode, next to List and Grid (Android `library_view_mode_cover_flow`).
    static let viewMode = "Cover Flow"
    static let back = "Back"
    static let shuffle = "Shuffle"
    static let shuffleHint = "Shuffle: spin to something and play it"
    static let play = "Play"
    static let playPause = "Play or pause"
    static let loading = "Loading…"
    static let noSongs = "Nothing to play here"
    static let flipBack = "Flip back"
    static let showTracks = "Show tracks"
    static let moveHere = "Move here"
    static let next = "Next cover"
    static let previous = "Previous cover"
    static let scrubber = "Scrub through covers"

    static func position(_ index: Int, of count: Int) -> String { "\(index) of \(count)" }
    static func songCount(_ count: Int) -> String { count == 1 ? "1 song" : "\(count) songs" }

    static func note(_ reason: CoverFlowPick.Reason) -> String {
        switch reason {
        case .favouriteAway: "One you love that hasn't come up in a while"
        case .favourite: "One you keep coming back to"
        case .newFromArtist: "New to you, from an artist you play a lot"
        case .new, .none: "Something you haven't played yet"
        }
    }
}

/// Cover Flow's data (Android `CoverFlowViewModel`): the albums (or playlists / artists) as covers (sorted A to Z, a
/// leading "The", "A" or "An" ignored, so the scrubber's letters mean something), the track list behind a flipped
/// cover, and where the shuffle lands (the brain's two lanes, `CoverFlowPick`). Sorting and the brain's stats run off
/// the main actor; the view reads `items` once per list.
@Observable
final class CoverFlowModel {
    private(set) var kind: CoverFlowKind = .albums
    private(set) var items: [CoverFlowItem] = []
    private(set) var loading = true
    /// Bumped whenever `items` is replaced (the view repositions on a new kind, clamps on a shorter list).
    private(set) var itemsRevision = 0
    /// The flipped cover's songs: its key and the list (nil while loading).
    private(set) var backKey: String?
    private(set) var backSongs: [Song]?

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var statsTask: Task<Void, Never>?
    @ObservationIgnored private var statsFor = -1
    @ObservationIgnored private var stats: [CoverFlowPick.Stats]?
    /// The stats task of the current list has finished (with or without stats).
    @ObservationIgnored private var statsDone = true
    @ObservationIgnored private var nu = 0.25
    @ObservationIgnored private var libraryRevision = -1

    /// The Shuffle press waits this long for the brain's stats (Android `STATS_WAIT_MS`).
    private static let statsWaitMs = 1200

    // MARK: Items

    /// Builds the covers of `kind` from the library (again when the library changed).
    func load(_ kind: CoverFlowKind, library: LibraryStore, brain: BrainService, brainEngine: Int, force: Bool = false) {
        if kind == self.kind && library.revision == libraryRevision && !force && loadTask != nil { return }
        let kindChanged = kind != self.kind
        self.kind = kind
        libraryRevision = library.revision
        if kindChanged {
            items = []
            loading = true
            backKey = nil
            backSongs = nil
        }
        let albums = library.albums, artists = library.artists, playlists = library.playlists
        var firstArt: [String: String] = [:]
        if kind == .playlists {
            // A playlist without a cover of its own shows its first song's art.
            for p in playlists where p.coverImageUri == nil {
                if let art = p.songIds.prefix(4).lazy.compactMap({ library.song(id: $0)?.albumArtUriString }).first {
                    firstArt[p.id] = art
                }
            }
        }
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            let built = await Self.build(kind: kind, albums: albums, artists: artists, playlists: playlists,
                                         firstArt: firstArt)
            guard let self, !Task.isCancelled, self.kind == kind else { return }
            self.items = built
            self.loading = false
            self.itemsRevision &+= 1
            self.prepareStats(library: library, brain: brain, brainEngine: brainEngine)
        }
    }

    @concurrent
    private static func build(kind: CoverFlowKind, albums: [Album], artists: [Artist], playlists: [Playlist],
                              firstArt: [String: String]) async -> [CoverFlowItem] {
        switch kind {
        case .albums:
            return albums.map { a in (CoverFlowMath.sortKey(a.title), a) }
                .sorted { $0.0 < $1.0 }
                .map { _, a in
                    let artist = a.albumArtist.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } ?? a.artist
                    return CoverFlowItem(key: "al:\(a.id)", kind: kind, id: String(a.id), title: a.title, subtitle: artist,
                                         art: ArtworkSource(uriString: a.albumArtUriString), songCount: a.songCount,
                                         letter: CoverFlowMath.indexLetter(a.title))
                }
        case .artists:
            return artists.map { a in (CoverFlowMath.sortKey(a.name), a) }
                .sorted { $0.0 < $1.0 }
                .map { _, a in
                    CoverFlowItem(key: "ar:\(a.id)", kind: kind, id: String(a.id), title: a.name, subtitle: "",
                                  art: ArtworkSource(uriString: a.effectiveImageUrl), songCount: a.songCount,
                                  letter: CoverFlowMath.indexLetter(a.name))
                }
        case .playlists:
            return playlists.map { p in (CoverFlowMath.sortKey(p.name), p) }
                .sorted { $0.0 < $1.0 }
                .map { _, p in
                    CoverFlowItem(key: "pl:\(p.id)", kind: kind, id: p.id, title: p.name, subtitle: "",
                                  art: ArtworkSource(uriString: p.coverImageUri ?? firstArt[p.id]), songCount: p.songIds.count,
                                  letter: CoverFlowMath.indexLetter(p.name))
                }
        }
    }

    // MARK: The back of a flipped cover

    /// Loads the track list for the flipped `item`.
    func openBack(_ item: CoverFlowItem, library: LibraryStore) {
        guard backKey != item.key else { return }
        backKey = item.key
        backSongs = songs(of: item, library: library)
    }

    func closeBack() {
        backKey = nil
        backSongs = nil
    }

    /// The item's songs in their natural order (album track order, playlist order).
    func songs(of item: CoverFlowItem, library: LibraryStore) -> [Song] {
        switch item.kind {
        case .albums:
            guard let id = Int64(item.id) else { return [] }
            return LibrarySorting.albumPlaybackOrder(library.songs(ofAlbum: id))
        case .artists:
            guard let id = Int64(item.id) else { return [] }
            return library.songs(ofArtist: id)
        case .playlists:
            guard let playlist = library.playlist(id: item.id) else { return [] }
            return playlist.songIds.compactMap { library.song(id: $0) }
        }
    }

    // MARK: Shuffle: where it lands

    /// The brain's view of the items on screen, computed in the background once per list. Nil (weighted random) with
    /// the legacy engine, with no brain (UI tests) or before its library ids exist.
    private func prepareStats(library: LibraryStore, brain: BrainService, brainEngine: Int) {
        let revision = itemsRevision
        guard statsFor != revision else { return }
        statsFor = revision
        stats = nil
        statsDone = true
        statsTask?.cancel()
        guard BrainEngineChoice.clamp(brainEngine) == BrainEngineChoice.brain, let engine = brain.engine,
              let libraryRids = brain.stage2b?.parts.libraryRids, !items.isEmpty else {
            statsTask = nil
            return
        }
        let items = self.items
        let kind = self.kind
        // Song id → item indexes (a playlist can hold a song another one holds too).
        var playlistIndexes: [String: [Int]] = [:]
        if kind == .playlists {
            var indexOf: [String: Int] = [:]
            for (i, item) in items.enumerated() { indexOf[item.id] = i }
            for p in library.playlists {
                guard let i = indexOf[p.id] else { continue }
                for songId in p.songIds { playlistIndexes[songId, default: []].append(i) }
            }
        }
        statsDone = false
        statsTask = Task { [weak self] in
            let now = currentTimeMillis()
            let tracks = await libraryRids.all(nowMs: now)
            let trackItems = await Self.trackItems(kind: kind, items: items, tracks: tracks, playlistIndexes: playlistIndexes)
            let result = await engine.coverFlowStats(tracks: tracks, trackItems: trackItems, itemCount: items.count,
                                                     songCounts: items.map(\.songCount), nowMs: now)
            guard let self, !Task.isCancelled, self.statsFor == revision else { return }
            self.statsDone = true
            if let result {
                self.stats = result.stats
                self.nu = result.nu
            }
        }
    }

    @concurrent
    private static func trackItems(kind: CoverFlowKind, items: [CoverFlowItem], tracks: [LibraryTrack],
                                   playlistIndexes: [String: [Int]]) async -> [[Int]] {
        var indexOf: [String: Int] = [:]
        indexOf.reserveCapacity(items.count)
        for (i, item) in items.enumerated() { indexOf[item.id] = i }
        return tracks.map { t in
            switch kind {
            case .albums: indexOf[String(t.song.albumId)].map { [$0] } ?? []
            case .artists: indexOf[String(t.song.artistId)].map { [$0] } ?? []
            case .playlists: playlistIndexes[t.song.id] ?? []
            }
        }
    }

    /// Where the shuffle lands among the items, never on `current` when there is another: the brain's lane pick when it
    /// has something to go on (waiting up to 1.2 s for its stats), else weighted by sqrt(song count).
    func pickShuffle(current: Int) async -> CoverFlowPick.Choice? {
        let revision = itemsRevision
        var waitedMs = 0
        while stats == nil && !statsDone && waitedMs < Self.statsWaitMs {
            try? await Task.sleep(for: .milliseconds(40))
            waitedMs += 40
        }
        guard revision == itemsRevision else { return nil }
        var random = SystemRandomNumberGenerator()
        if let ready = stats, ready.count == items.count,
           let choice = CoverFlowPick.choose(ready, nu: nu, nowMs: currentTimeMillis(), using: &random, avoid: current) {
            return choice
        }
        return CoverFlowPick.chooseRandom(items.map(\.songCount), using: &random, avoid: current)
    }
}
