// Port of Android `data/canvas/CanvasIsrcFinder.kt` (branch `player-fullbleed`, 2026-12-04).

import Foundation
import PixlModel

/// Where a song's ISRC comes from for animated covers: the library first (the Spotify row's `external_ids.isrc`, or the
/// file's tag), else a strict catalog search (`CatalogIsrcSearch`).
///
/// Found on 2026-12-04 chasing "no album cover movement": many library songs carry no ISRC at all (tracks imported from
/// an album page, whose Spotify objects have no `external_ids`; YouTube Music picks; local files without the tag), and
/// without one there was never a lookup. Search answers are remembered for the process (hits and misses, 512 at most,
/// least recently used out first), and a hit is handed to `remember` (which stores it on the Spotify rows, so lyrics
/// and the brain get it too).
public actor CanvasIsrcFinder {
    public enum Origin: Sendable, Hashable {
        case library, search
    }

    public enum Answer: Sendable, Hashable {
        case found(isrc: String, origin: Origin)
        /// No ISRC: `why` says which step said no. `waitingForNetwork`: the library has none and the search was not
        /// allowed to run (the network rule), so it may still turn up later.
        case missing(why: String, waitingForNetwork: Bool)
        /// The search couldn't run (token, network); try again later.
        case failed(why: String)
    }

    /// The search, as the finder needs it (a `CatalogIsrcSearch` in the app; a stub in tests).
    public typealias Search = @Sendable (_ title: String, _ artist: String, _ durationMs: Int64) async
        -> CatalogIsrcSearch.Result

    static let maxRemembered = 512
    private static let miss = ""

    private let fromLibrary: @Sendable (Song) async -> String?
    private let search: Search
    private let remember: @Sendable (Song, String) async -> Void
    /// Search answers by song key ("" = a miss), and the keys from least to most recently used.
    private var searched: [String: String] = [:]
    private var order: [String] = []

    public init(fromLibrary: @escaping @Sendable (Song) async -> String?, search: @escaping Search,
                remember: @escaping @Sendable (Song, String) async -> Void = { _, _ in }) {
        self.fromLibrary = fromLibrary
        self.search = search
        self.remember = remember
    }

    public init(fromLibrary: @escaping @Sendable (Song) async -> String?, search: CatalogIsrcSearch,
                remember: @escaping @Sendable (Song, String) async -> Void = { _, _ in }) {
        self.init(fromLibrary: fromLibrary,
                  search: { title, artist, duration in await search.find(title: title, artist: artist, durationMs: duration) },
                  remember: remember)
    }

    /// From the library only (no network).
    public func local(_ song: Song) async -> String? {
        await fromLibrary(song)
    }

    /// The song's ISRC; searches the catalog only when `mayUseNetwork` and the library has none.
    public func find(_ song: Song, mayUseNetwork: Bool) async -> Answer {
        if let isrc = await local(song) { return .found(isrc: isrc, origin: .library) }
        guard let key = Self.key(of: song) else { return .missing(why: "no title or artist to search", waitingForNetwork: false) }
        if let known = recall(key) {
            return known == Self.miss ? .missing(why: "search: no strict match", waitingForNetwork: false)
                : .found(isrc: known, origin: .search)
        }
        guard mayUseNetwork else {
            return .missing(why: "none in library, search not allowed now", waitingForNetwork: true)
        }
        switch await search(song.title, song.displayArtist, song.duration) {
        case .found(let isrc):
            store(key, isrc)
            await remember(song, isrc)
            return .found(isrc: isrc, origin: .search)
        case .noMatch(let candidates):
            store(key, Self.miss)
            return .missing(why: "search: no strict match in \(candidates)", waitingForNetwork: false)
        case .failed(let message):
            return .failed(why: message)
        }
    }

    private func recall(_ key: String) -> String? {
        guard let value = searched[key] else { return nil }
        if let index = order.firstIndex(of: key) { order.remove(at: index) }
        order.append(key)
        return value
    }

    private func store(_ key: String, _ value: String) {
        if searched.updateValue(value, forKey: key) != nil, let index = order.firstIndex(of: key) {
            order.remove(at: index)
        }
        order.append(key)
        while order.count > Self.maxRemembered { searched[order.removeFirst()] = nil }
    }

    static func key(of song: Song) -> String? {
        let title = CatalogIsrcSearch.normalizedTitle(song.title)
        guard !title.isEmpty, let artist = CatalogIsrcSearch.mainArtist(song.displayArtist) else { return nil }
        return "\(CatalogIsrcSearch.normalize(artist))\u{0}\(title)\u{0}\(song.duration / 1000)"
    }
}
