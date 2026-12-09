// Which album covers a mix card or a mix page shows (owner 2026-12-09: "the daily mix covers need to have album covers"):
// a port of Android's `data/image/MixCoverPick.kt` (PR #83), the same rule on both apps.
//
// - Walk the mix in order and keep the first `collageSize` covers that are new by album AND by artwork URI (two songs of
//   one album, or two albums sharing one image, give one cover).
// - A song without artwork (nil / blank URI) is skipped. An unknown album id (0, −1) only counts by its URI.
// - `layout(for:)`: 4 covers make a 2 × 2 collage, 1 to 3 show the first one full size, none falls back to the mix's
//   shape art.

import Foundation

public enum MixCoverPick {
    /// Covers in a collage (2 × 2).
    public static let collageSize = 4

    public enum Layout: Sendable, Hashable {
        case none, single, collage
    }

    /// Up to `max` artwork URIs from `items`, distinct by album and by URI, in the mix's order.
    public static func pick<T>(_ items: [T], max: Int = collageSize, albumId: (T) -> Int64,
                               artUri: (T) -> String?) -> [String] {
        guard max > 0, !items.isEmpty else { return [] }
        var out: [String] = []
        out.reserveCapacity(max)
        var seenAlbums = Set<Int64>(), seenUris = Set<String>()
        for item in items {
            guard let raw = artUri(item) else { continue }
            let uri = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if uri.isEmpty || seenUris.contains(uri) { continue }
            let album = albumId(item)
            let known = isKnownAlbum(album)
            if known && seenAlbums.contains(album) { continue }
            seenUris.insert(uri)
            if known { seenAlbums.insert(album) }
            out.append(uri)
            if out.count >= max { break }
        }
        return out
    }

    /// The rule over songs (album id, artwork URI).
    public static func pick(songs: [Song], max: Int = collageSize) -> [String] {
        pick(songs, max: max, albumId: { $0.albumId }, artUri: { $0.albumArtUriString })
    }

    /// The same rule over bare URIs (a saved plan keeps only the URIs).
    public static func pickUris(_ uris: [String], max: Int = collageSize) -> [String] {
        pick(uris, max: max, albumId: { _ in 0 }, artUri: { $0 })
    }

    public static func layout(for count: Int) -> Layout {
        if count >= collageSize { return .collage }
        return count >= 1 ? .single : .none
    }

    /// Album ids that mean "not known" are MediaStore's 0 and the app's −1 sentinel; the unified library's negative ids
    /// are real albums.
    public static func isKnownAlbum(_ albumId: Int64) -> Bool { albumId != 0 && albumId != -1 }

    /// The pixels one cell asks for: `(view − gap) / 2` for a collage, the whole view for one cover (Android's
    /// `ArtworkSizing.collageCellPx`).
    public static func cellPixels(viewPixels: Int, cells: Int, gapPixels: Int) -> Int {
        guard cells > 1 else { return Swift.max(viewPixels, 1) }
        return Swift.max((viewPixels - gapPixels * (cells - 1)) / cells, 1)
    }
}
