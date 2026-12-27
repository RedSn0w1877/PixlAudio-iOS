import AVFoundation
import Foundation
import MediaPlayer
import Observation
import PixlLibrary
import PixlModel
import UIKit

/// The system Now Playing surface (Lock Screen, Control Center, Dynamic Island, AirPlay, headphones, the watch):
/// `MPNowPlayingInfoCenter` metadata + artwork, and `MPRemoteCommandCenter` play / pause / toggle / next / previous /
/// seek / shuffle / repeat / like routed to the engine. Elapsed time is published only on changes (play, pause, seek,
/// rate, song) — the system extrapolates from the rate, so nothing ticks.
@MainActor
final class NowPlayingController {
    private let engine: DualDeckEngine
    private let artwork: ArtworkPipeline
    private var commandTargets: [(command: MPRemoteCommand, token: Any)] = []
    private var artworkTask: Task<Void, Never>?
    private var currentSongId: String?
    private var currentArtwork: MPMediaItemArtwork?

    /// Toggles the favourite state of a song (the library owns favourites; nil hides "like").
    var onLike: ((Song) -> Void)?
    /// Whether a song is a favourite (for the like command's state).
    var isFavorite: ((Song) -> Bool)?
    /// Read under observation tracking by `followFavorites(revision:)`: a change re-reads the like state.
    private var favoritesRevision: (() -> Int)?
    /// Spotify Connect while it drives playback: the transport commands go there and the published position, rate
    /// and duration are the remote device's.
    weak var remote: (any RemotePlaybackOutput)?

    /// What a Listen Party guest hears: it is the host's song, not one of this phone's queue. While it is set the Lock Screen
    /// shows it, `remote` takes play and pause (this phone only), and the buttons that would change the music are off.
    struct Party {
        /// Nil until the host has said what plays.
        var track: PartyTrack?
        var hostName: String
        var positionSeconds: Double
        var isPlaying: Bool
    }

    var party: Party? {
        didSet {
            if (oldValue == nil) != (party == nil) {
                let center = MPRemoteCommandCenter.shared()
                for command in [center.nextTrackCommand, center.previousTrackCommand, center.changePlaybackPositionCommand,
                                center.changeShuffleModeCommand, center.changeRepeatModeCommand] {
                    command.isEnabled = party == nil
                }
                currentSongId = nil
                currentArtwork = nil
            }
            update()
        }
    }

    init(engine: DualDeckEngine, artwork: ArtworkPipeline = .shared) {
        self.engine = engine
        self.artwork = artwork
    }

    /// Registers the remote commands. Call once at launch.
    func install() {
        uninstall()
        let center = MPRemoteCommandCenter.shared()
        add(center.playCommand) { [weak self] engine, _ in
            if let remote = self?.remote { remote.remotePlay() } else { engine.play() }
        }
        add(center.pauseCommand) { [weak self] engine, _ in
            if let remote = self?.remote { remote.remotePause() } else { engine.pause() }
        }
        add(center.togglePlayPauseCommand) { [weak self] engine, _ in
            if let remote = self?.remote {
                remote.remoteIsPlaying ? remote.remotePause() : remote.remotePlay()
            } else {
                engine.playWhenReady ? engine.pause() : engine.play()
            }
        }
        add(center.nextTrackCommand) { [weak self] engine, _ in
            if let remote = self?.remote { remote.remoteSkipToNext() } else { engine.skipToNext() }
        }
        add(center.previousTrackCommand) { [weak self] engine, _ in
            if let remote = self?.remote { remote.remoteSkipToPrevious() } else { engine.skipToPrevious() }
        }
        add(center.changePlaybackPositionCommand) { [weak self] engine, value in
            guard case .position(let seconds) = value else { return }
            if let remote = self?.remote { remote.remoteSeek(toMs: Int64(seconds * 1000)) } else { engine.seek(toMs: Int64(seconds * 1000)) }
        }
        add(center.changeShuffleModeCommand) { engine, value in
            if case .shuffle(let type) = value { engine.setShuffleEnabled(type != .off) }
        }
        add(center.changeRepeatModeCommand) { engine, value in
            guard case .repeatMode(let type) = value else { return }
            switch type {
            case .one: engine.setRepeatMode(.one)
            case .all: engine.setRepeatMode(.all)
            default: engine.setRepeatMode(.off)
            }
        }
        add(center.likeCommand) { [weak self] engine, _ in
            guard let self, let song = engine.queue.current?.song else { return }
            self.onLike?(song)
            self.refreshCommandStates()
        }
        center.likeCommand.localizedTitle = String(localized: "Like")
        // Seek-by-interval and rating commands are not PixlAudio features.
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.dislikeCommand.isEnabled = false
        center.bookmarkCommand.isEnabled = false
        refreshCommandStates()
    }

    func uninstall() {
        for target in commandTargets { target.command.removeTarget(target.token) }
        commandTargets = []
    }

    /// Keeps the like command's state in step with favourite edits made anywhere else (the full player's heart, the
    /// song sheet, a restore, a Spotify like): `revision` (the library's) is read under observation tracking, and each
    /// change re-reads the current song's state. Nothing runs between changes.
    func followFavorites(revision: @escaping () -> Int) {
        favoritesRevision = revision
        trackFavorites()
    }

    private func trackFavorites() {
        guard let favoritesRevision else { return }
        withObservationTracking {
            _ = favoritesRevision()
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshCommandStates()
                self?.trackFavorites()
            }
        }
    }

    /// The parts of a command event the handlers need (events are not Sendable; values are extracted first).
    private enum CommandValue: Sendable {
        case none
        case position(Double)
        case shuffle(MPShuffleType)
        case repeatMode(MPRepeatType)
    }

    private func add(_ command: MPRemoteCommand, _ action: @escaping @MainActor (DualDeckEngine, CommandValue) -> Void) {
        command.isEnabled = true
        // Handlers arrive on the main queue (as in DiagnosticsModel); the work is hopped to the main actor.
        let token = command.addTarget { @Sendable [weak self] event -> MPRemoteCommandHandlerStatus in
            let value: CommandValue
            if let e = event as? MPChangePlaybackPositionCommandEvent {
                value = .position(e.positionTime)
            } else if let e = event as? MPChangeShuffleModeCommandEvent {
                value = .shuffle(e.shuffleType)
            } else if let e = event as? MPChangeRepeatModeCommandEvent {
                value = .repeatMode(e.repeatType)
            } else {
                value = .none
            }
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self.engine, value)
            }
            return .success
        }
        commandTargets.append((command, token))
    }

    // MARK: Publishing

    /// Republishes everything (song change, play/pause, seek, rate, queue).
    func update() {
        let center = MPNowPlayingInfoCenter.default()
        if let party {
            publish(party, to: center)
            return
        }
        guard let entry = engine.queue.current else {
            center.nowPlayingInfo = nil
            currentSongId = nil
            currentArtwork = nil
            artworkTask?.cancel()
            return
        }
        let song = entry.song
        // A queue edit or skip publishes the new entry before the old item has been replaced. Publish one
        // entry's clock and title together. Loading or stalled decks have no moving clock to extrapolate.
        let matches = engine.activeItem?.entry.id == entry.id
        var durationMs = matches ? engine.currentDurationMs() : song.duration
        var positionMs = matches ? engine.currentPositionMs() : 0
        var rate = matches && engine.playWhenReady && engine.active.player.timeControlStatus == .playing
            ? Double(engine.active.player.rate) : 0.0
        if let remote {
            let remoteDuration = remote.remoteDurationMs()
            durationMs = remoteDuration > 0 ? remoteDuration : song.duration
            positionMs = remote.remotePositionMs()
            rate = remote.remoteIsPlaying ? 1.0 : 0.0
        }
        let elapsedMs = durationMs > 0 ? min(positionMs, durationMs) : positionMs
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.displayArtist,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: Double(max(0, durationMs)) / 1000,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(max(0, elapsedMs)) / 1000,
            MPNowPlayingInfoPropertyPlaybackRate: rate,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: engine.queue.currentIndex ?? 0,
            MPNowPlayingInfoPropertyPlaybackQueueCount: engine.queue.count,
            MPNowPlayingInfoPropertyExternalContentIdentifier: song.id,
        ]
        if let albumArtist = song.albumArtist { info[MPMediaItemPropertyAlbumArtist] = albumArtist }
        if let genre = song.genre { info[MPMediaItemPropertyGenre] = genre }
        if song.id != currentSongId {
            currentSongId = song.id
            currentArtwork = nil
            loadArtwork(ArtworkSource(song: song), id: song.id)
        }
        if let currentArtwork { info[MPMediaItemPropertyArtwork] = currentArtwork }
        center.nowPlayingInfo = info
        refreshCommandStates()
    }

    private func publish(_ party: Party, to center: MPNowPlayingInfoCenter) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: party.track?.title ?? ListenPartyStrings.title,
            MPMediaItemPropertyArtist: party.track?.artist ?? party.hostName,
            MPMediaItemPropertyAlbumTitle: party.track?.album ?? "",
            MPMediaItemPropertyPlaybackDuration: Double(party.track?.durationMs ?? 0) / 1000,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: party.positionSeconds,
            MPNowPlayingInfoPropertyPlaybackRate: party.isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        let id = "party:" + (party.track?.key ?? "")
        if id != currentSongId {
            currentSongId = id
            currentArtwork = nil
            loadArtwork(ArtworkSource(uriString: party.track?.artURL), id: id)
        }
        if let currentArtwork { info[MPMediaItemPropertyArtwork] = currentArtwork }
        center.nowPlayingInfo = info
        MPRemoteCommandCenter.shared().likeCommand.isEnabled = false
    }

    private func refreshCommandStates() {
        let center = MPRemoteCommandCenter.shared()
        center.changeShuffleModeCommand.currentShuffleType = engine.shuffleEnabled ? .items : .off
        switch engine.queue.repeatMode {
        case .off: center.changeRepeatModeCommand.currentRepeatType = .off
        case .one: center.changeRepeatModeCommand.currentRepeatType = .one
        case .all: center.changeRepeatModeCommand.currentRepeatType = .all
        }
        center.likeCommand.isEnabled = onLike != nil
        if let song = engine.queue.current?.song {
            center.likeCommand.isActive = isFavorite?(song) ?? song.isFavorite
        }
    }

    private func loadArtwork(_ source: ArtworkSource?, id songId: String) {
        artworkTask?.cancel()
        guard let source else { return }
        artworkTask = Task { [weak self] in
            guard let self else { return }
            // 768 px (was 600): the Lock Screen and Control Center cover, iOS's stand-in for Android's widgets, which
            // went from 512 to 768 px on 2026-12-09 (owner: the crispest cover).
            guard let image = await self.artwork.image(source, pixelSize: 768) else { return }
            guard !Task.isCancelled, self.currentSongId == songId else { return }
            self.currentArtwork = Self.makeArtwork(UIImage(cgImage: image.cgImage))
            self.update()
        }
    }

    /// Built outside the main actor: the request handler runs on a system queue.
    nonisolated static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
