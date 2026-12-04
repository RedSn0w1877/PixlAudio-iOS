import Foundation
import PixlLyrics
import PixlModel
import PixlTags

/// A song's ISRC (Android `SongIsrcResolver`): a Spotify track's (from its synced record), else a local file's tag
/// (ID3 `TSRC`, MP4 `----:com.apple.iTunes:ISRC` or Vorbis `ISRC`, all mapped to `ISRC`). Normalized (upper case, no
/// dashes), nil when the song has none. Shared by the lyrics lookup and animated covers.
nonisolated enum SongISRC {
    static func isrc(for song: Song, persistence: PersistenceActor?) async -> String? {
        if let spotifyId = song.spotifyId, let record = try? await persistence?.spotifySong(spotifyId: spotifyId),
           let isrc = BiniLyricsMatching.normalizedISRC(record.isrc) {
            return isrc
        }
        guard let url = LyricsService.fileURL(for: song), let region = TagRegionReader.read(url: url),
              let tags = try? AudioTagReader.read(region) else { return nil }
        return tags.properties.dictionary["ISRC"]?.lazy.compactMap(BiniLyricsMatching.normalizedISRC).first
    }
}
