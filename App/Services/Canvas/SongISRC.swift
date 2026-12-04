import Foundation
import PixlLyrics
import PixlModel
import PixlTags

/// A song's ISRC (Android `SongIsrcResolver`): a Spotify track's (from any of its synced rows that has one), else a local
/// file's tag (ID3 `TSRC`, MP4 `----:com.apple.iTunes:ISRC` or Vorbis `ISRC`, all mapped to `ISRC`). Normalized (upper
/// case, no dashes), nil when the song has none. Shared by the lyrics lookup and animated covers (whose
/// `CanvasIsrcFinder` falls back to a strict catalog search and stores what it finds with `remember`).
nonisolated enum SongISRC {
    static func isrc(for song: Song, persistence: PersistenceActor?) async -> String? {
        // Any of the track's rows (Android 2026-12-04): a row imported from an album page has no ISRC while its Liked
        // Songs twin does.
        if let spotifyId = song.spotifyId, let isrcs = try? await persistence?.spotifyIsrcs(spotifyId: spotifyId),
           let isrc = isrcs.lazy.compactMap(BiniLyricsMatching.normalizedISRC).first {
            return isrc
        }
        guard let url = LyricsService.fileURL(for: song), let region = TagRegionReader.read(url: url),
              let tags = try? AudioTagReader.read(region) else { return nil }
        return tags.properties.dictionary["ISRC"]?.lazy.compactMap(BiniLyricsMatching.normalizedISRC).first
    }

    /// A searched ISRC goes onto the song's Spotify rows where they have none (real or synthetic YouTube Music ids);
    /// files keep the finder's in-memory answer.
    static func remember(_ isrc: String, for song: Song, persistence: PersistenceActor?) async {
        guard let spotifyId = song.spotifyId, !spotifyId.isEmpty else { return }
        try? await persistence?.setIsrcWhereMissing(spotifyId: spotifyId, isrc: isrc)
    }
}
