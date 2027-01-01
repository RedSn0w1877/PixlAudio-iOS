import Foundation
import PixlAudioCore
import PixlModel
import PixlNet

// The seams of Cloud Studio's orchestrator (design §7.1, §7.6 "AppTests for the orchestrator with fakes"): the
// background transfer session, the upload preparer, file checks, and the app (library, lyrics store, Stems/). The live
// implementations are below; AppTests and UI tests use fakes, so nothing here ever touches the network in a test.

/// The background transfer session (`CloudTransfers`).
nonisolated protocol CloudTransferring: AnyObject, Sendable {
    var onEvent: (@Sendable (CloudTransferEvent) -> Void)? { get set }
    var onProgress: (@Sendable (_ jobKey: String, _ slot: String, _ fraction: Double) -> Void)? { get set }
    var allowsCellular: Bool { get set }
    func upload(fileURL: URL, to url: URL, jobKey: String, contentType: String)
    /// The same upload with a `URLSessionTask.priority` (0…1): the priority job's goes first, auto work's last.
    func upload(fileURL: URL, to url: URL, jobKey: String, contentType: String, priority: Float)
    func download(from url: URL, jobKey: String, slot: String)
    func cancel(jobKey: String) async
    /// `"<jobKey>|<slot>"` of every transfer still running or waiting.
    func pendingTaskDescriptions() async -> [String]
}

nonisolated extension CloudTransferring {
    /// A transfer layer with no notion of priority (the demo's) uploads as it always did.
    func upload(fileURL: URL, to url: URL, jobKey: String, contentType: String, priority: Float) {
        upload(fileURL: fileURL, to: url, jobKey: jobKey, contentType: contentType)
    }
}

nonisolated extension CloudTransfers: CloudTransferring {}

/// Prepares a song's audio for upload (`CloudAudioPreparer`).
nonisolated protocol CloudAudioPreparing: Sendable {
    /// `forceDecode`: decode to FLAC even when the source could go up as it is (streamed songs, design §7.3).
    func prepare(source: URL, jobKey: String, forceDecode: Bool) async throws -> CloudPreparedAudio
    /// `paced: false` skips the heavy-work duty cycle: a song somebody is waiting for (Sing) is decoded at full speed.
    func prepare(source: URL, jobKey: String, forceDecode: Bool, paced: Bool) async throws -> CloudPreparedAudio
    /// Only `clip` of the song (Sing's preview piece), decoded to FLAC; nil is the whole song.
    func prepare(source: URL, jobKey: String, forceDecode: Bool, paced: Bool,
                 clip: CloudClipRange?) async throws -> CloudPreparedAudio
    func removeUpload(jobKey: String)
    /// The prepared file of a job, if it is still on disk (an upload restarted after a relaunch).
    func uploadFile(jobKey: String, ext: String) -> URL?
}

nonisolated extension CloudAudioPreparing {
    func prepare(source: URL, jobKey: String, forceDecode: Bool, paced: Bool) async throws -> CloudPreparedAudio {
        try await prepare(source: source, jobKey: jobKey, forceDecode: forceDecode)
    }

    /// A preparer that can't cut (the demo's) prepares the whole song.
    func prepare(source: URL, jobKey: String, forceDecode: Bool, paced: Bool,
                 clip: CloudClipRange?) async throws -> CloudPreparedAudio {
        try await prepare(source: source, jobKey: jobKey, forceDecode: forceDecode, paced: paced)
    }
}

nonisolated struct LiveCloudAudioPreparer: CloudAudioPreparing {
    func prepare(source: URL, jobKey: String, forceDecode: Bool) async throws -> CloudPreparedAudio {
        try await CloudAudioPreparer.prepare(source: source, jobKey: jobKey, forceDecode: forceDecode)
    }

    func prepare(source: URL, jobKey: String, forceDecode: Bool, paced: Bool) async throws -> CloudPreparedAudio {
        try await CloudAudioPreparer.prepare(source: source, jobKey: jobKey, forceDecode: forceDecode, paced: paced)
    }

    func prepare(source: URL, jobKey: String, forceDecode: Bool, paced: Bool,
                 clip: CloudClipRange?) async throws -> CloudPreparedAudio {
        try await CloudAudioPreparer.prepare(source: source, jobKey: jobKey, forceDecode: forceDecode, paced: paced,
                                             clip: clip)
    }

    func removeUpload(jobKey: String) { CloudAudioPreparer.removeUpload(jobKey: jobKey) }

    func uploadFile(jobKey: String, ext: String) -> URL? {
        guard let url = try? CloudAudioPreparer.uploadURL(jobKey: jobKey, ext: ext),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }
}

/// Size, SHA-256 and decoded length of a downloaded result (the import checks, design §7.5 step 1).
nonisolated protocol CloudFileInspecting: Sendable {
    func digest(_ url: URL) throws -> (sha256: String, bytes: Int64)
    /// Decoded sample frames per channel at 44.1 kHz (the worker's rate).
    func frames(_ url: URL) async throws -> Int64
}

nonisolated struct LiveCloudFileInspector: CloudFileInspecting {
    func digest(_ url: URL) throws -> (sha256: String, bytes: Int64) { try CloudPlatform.fileDigest(url) }

    func frames(_ url: URL) async throws -> Int64 { try await CloudAudioPreparer.countFrames(of: url) }
}

/// The audio a Spatial audio library job uploads (cloud audio spec 6.2 step 3), and the stream it came from
/// (`library.source`: the itag and codec of what the phone streams, not of the FLAC that goes up).
nonisolated struct CloudLibraryAudioSource: Sendable, Equatable {
    var url: URL
    var itag: Int?
    var codec: String?
}

/// Spatial audio's local store as Cloud Studio sees it (cloud audio spec 6.2): whether a render is already on the
/// phone (a library job then has nothing left to fetch for it), and where a downloaded, verified render goes. The
/// Spatial audio library (`SpatialCloudLibrary`) is it; nil until that side is built, and in the demo.
@MainActor
protocol CloudRenderInstalling: AnyObject {
    func hasRender(_ key: RenditionKey) -> Bool
    /// Moves `staged` (bytes and SHA-256 already checked against `manifest`) into the store with the manifest beside it,
    /// and tells whoever listens that it is there.
    func installRender(staged: URL, manifest: CloudLibraryManifest) async throws
}

/// The app around the orchestrator: songs, their audio and `Stems/`.
@MainActor
protocol CloudStudioHost: AnyObject {
    func song(id: String) -> Song?
    /// The playing song (the queue's "Add › Current song").
    var currentSong: Song? { get }
    /// Every song in the library (the queue's "Add" filters).
    var librarySongs: [Song] { get }
    /// A decodable URL for the song: a local file or library item; a streamed song is downloaded permanently first.
    func audioSource(for song: Song) async throws -> URL
    /// The audio of `videoId` for a Spatial audio library job: a download already on the phone, else the stream cache's
    /// complete file (filled first when it is not complete). Unlike `audioSource`, it never leaves a permanent download
    /// behind: a render asked for because a song merely played must not add to Offline storage.
    func libraryAudioSource(for song: Song, videoId: String) async throws -> CloudLibraryAudioSource
    /// The YouTube video a streamed song plays (a Spotify song's match), nil for local songs. Re-checked on import.
    func streamIdentity(for song: Song) async -> String?
    func hasInstrumental(songId: String) async -> Bool
    /// Which of `songIds` have an instrumental, in one look (Prepare songs ahead asks about the whole library).
    func songIdsWithInstrumental(among songIds: [String]) async -> Set<String>
    /// Moves a verified result into `Stems/` atomically (and drops the other cloud variant).
    func installInstrumental(from staged: URL, songId: String, flac: Bool) throws
    /// Moves a verified Sing preview piece into the caches folder (never `Stems/`: it is not the song's instrumental)
    /// and returns where it is.
    func installClip(from staged: URL, songId: String, startMs: Int64, flac: Bool) throws -> URL
    /// Deletes a song's preview pieces (every song's when nil).
    func removeClips(songId: String?)
    func instrumentalImported(songId: String)
}

extension CloudStudioHost {
    /// A host without a stream cache (the demo's, the tests' by default) takes the song's ordinary audio source, and
    /// knows nothing of the stream.
    func libraryAudioSource(for song: Song, videoId: String) async throws -> CloudLibraryAudioSource {
        CloudLibraryAudioSource(url: try await audioSource(for: song), itag: nil, codec: nil)
    }

    /// A host with nowhere to keep them (the demo's) takes no preview pieces.
    func installClip(from staged: URL, songId: String, startMs: Int64, flac: Bool) throws -> URL {
        throw CloudStudio.Failure("No storage for preview pieces")
    }

    func removeClips(songId: String?) {}

    /// One song at a time (a host with a cheaper way, like the live one's single look at `Stems/`, replaces this).
    func songIdsWithInstrumental(among songIds: [String]) async -> Set<String> {
        var found = Set<String>()
        for songId in songIds {
            let hasOne = await hasInstrumental(songId: songId)
            if hasOne { found.insert(songId) }
        }
        return found
    }
}

/// The live host: the library, TAIS's audio source and `Stems/`.
@MainActor
final class LiveCloudStudioHost: CloudStudioHost {
    private let library: LibraryStore
    private let playback: PlaybackStore
    private let studio: TaisStudio
    private let source: (Song) async throws -> URL
    private let librarySource: ((String) async throws -> CloudLibraryAudioSource)?
    private let videoIdForSpotify: (String) async -> String?

    init(library: LibraryStore, playback: PlaybackStore, studio: TaisStudio,
         audioSource: @escaping (Song) async throws -> URL,
         libraryAudioSource: ((String) async throws -> CloudLibraryAudioSource)? = nil,
         videoIdForSpotify: @escaping (String) async -> String?) {
        self.library = library
        self.playback = playback
        self.studio = studio
        source = audioSource
        librarySource = libraryAudioSource
        self.videoIdForSpotify = videoIdForSpotify
    }

    func song(id: String) -> Song? { library.song(id: id) }
    var currentSong: Song? { playback.current }
    var librarySongs: [Song] { library.songs }

    func audioSource(for song: Song) async throws -> URL { try await source(song) }

    func libraryAudioSource(for song: Song, videoId: String) async throws -> CloudLibraryAudioSource {
        guard let librarySource else {
            return CloudLibraryAudioSource(url: try await source(song), itag: nil, codec: nil)
        }
        return try await librarySource(videoId)
    }

    func streamIdentity(for song: Song) async -> String? {
        if let videoId = YouTubeSongIdentity.videoId(for: song) { return videoId }
        guard let spotifyId = SpotifyPlayableURLResolver.spotifyId(of: song) else { return nil }
        return await videoIdForSpotify(spotifyId)
    }

    func hasInstrumental(songId: String) async -> Bool {
        await Task.detached(priority: .utility) { InstrumentalFiles.bestAvailable(songId: songId) != nil }.value
    }

    /// One listing of `Stems/` for all of them; a file that is there is checked to be complete.
    func songIdsWithInstrumental(among songIds: [String]) async -> Set<String> {
        await Task.detached(priority: .utility) { () -> Set<String> in
            guard let directory = InstrumentalFiles.directory,
                  let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path), !names.isEmpty else {
                return []
            }
            let present = Set(names)
            var found = Set<String>()
            for songId in songIds where StemFiles.candidates(songId: songId).contains(where: present.contains) {
                if InstrumentalFiles.bestAvailable(songId: songId) != nil { found.insert(songId) }
            }
            return found
        }.value
    }

    func installInstrumental(from staged: URL, songId: String, flac: Bool) throws {
        try InstrumentalFiles.prepareDirectory()
        guard let destination = InstrumentalFiles.cloudURL(songId: songId, flac: flac),
              let other = InstrumentalFiles.cloudURL(songId: songId, flac: !flac) else {
            throw CloudStudio.Failure("No storage for instrumentals")
        }
        try CloudStudio.moveAtomically(staged, to: destination)
        try? FileManager.default.removeItem(at: other)
    }

    func installClip(from staged: URL, songId: String, startMs: Int64, flac: Bool) throws -> URL {
        try InstrumentalFiles.prepareClipsDirectory()
        guard let destination = InstrumentalFiles.clipURL(songId: songId, startMs: startMs, flac: flac) else {
            throw CloudStudio.Failure("No storage for preview pieces")
        }
        try CloudStudio.moveAtomically(staged, to: destination)
        return destination
    }

    /// Off the main actor: it can run on a song change.
    func removeClips(songId: String?) {
        Task.detached(priority: .utility) {
            if let songId {
                InstrumentalFiles.removeClips(songId: songId)
            } else {
                InstrumentalFiles.removeAllClips()
            }
        }
    }

    func instrumentalImported(songId: String) { studio.noteInstrumentalImported() }
}
