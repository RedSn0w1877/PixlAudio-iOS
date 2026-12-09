import AVFoundation
import CoreMedia
import Foundation
import PixlAudioCore
import PixlFoundation
import PixlModel

/// One playable queue entry on a deck: the `AVPlayerItem` with its processing tap and the tap's parameters.
@MainActor
final class DeckItem {
    let entry: QueueEntry
    let playerItem: AVPlayerItem
    let asset: AVURLAsset
    let tap: TapItemParameters
    /// The playable portion of this rendition, also used by the transition scheduler and Now Playing.
    let durationSeconds: Double
    /// Untrimmed length for checking whether two renditions of the song line up.
    let assetDurationSeconds: Double
    /// True for local files (ReplayGain tags can be read).
    let isLocalFile: Bool
    /// What the item plays as Spatial audio sees it: the song's own audio (and of which video), a spatial render, or
    /// Sing's audio. Decided when the item is built, for its whole life.
    let audio: SpatialItemAudio
    /// The ReplayGain volume read from the file's tags (nil until read / when off).
    var replayGainVolume: Float?
    /// A seek requested before the item was ready to play (applied when it is).
    var pendingSeekSeconds: Double?
    /// The target of a seek still in flight (the timebase only moves once it completes).
    var seekTargetSeconds: Double?
    /// A completed accurate seek can leave the presentation clock briefly behind its destination while audio prerolls.
    private var completedSeekFloor: Double?
    /// Distinguishes seeks so an older completion never clears a newer target.
    var seekGeneration = 0

    var song: Song { entry.song }

    init(entry: QueueEntry, playerItem: AVPlayerItem, asset: AVURLAsset, tap: TapItemParameters,
         durationSeconds: Double, isLocalFile: Bool, audio: SpatialItemAudio = .other) {
        self.entry = entry
        self.playerItem = playerItem
        self.asset = asset
        self.tap = tap
        self.isLocalFile = isLocalFile
        self.audio = audio
        let hintMs = entry.song.duration
        assetDurationSeconds = durationSeconds > 0 ? durationSeconds : Double(max(hintMs, 0)) / 1000
        // A matched stream can report twice the catalog song's length, even after it is cached as a file.
        // Use the scrubber's duration for both the scheduled join and AVFoundation's natural end notification.
        // Imported files keep their actual duration, even when their library metadata is stale.
        let isCatalogSong = SpotifyUnifiedLibrary.isSpotifySongId(entry.song.id)
            || YouTubeSongIdentity.videoId(for: entry.song) != nil
        let reportedMs = Int64((max(durationSeconds, 0) * 1000).rounded())
        let endMs = PlaybackProgress.displayDuration(reportedMs: reportedMs, hintMs: hintMs)
        if isCatalogSong, endMs > 0, reportedMs == 0 || endMs < reportedMs {
            self.durationSeconds = Double(endMs) / 1000
            playerItem.forwardPlaybackEndTime = CMTime(value: endMs, timescale: 1000)
        } else {
            self.durationSeconds = assetDurationSeconds
        }
        tap.mediaDuration.store(self.durationSeconds)
    }

    /// Position from the item's timebase (cheap; no observation).
    var positionSeconds: Double {
        if let pendingSeekSeconds { return pendingSeekSeconds }
        if let seekTargetSeconds { return seekTargetSeconds }
        let timebaseTime = playerItem.timebase.map { CMTimebaseGetTime($0) } ?? .invalid
        let time = timebaseTime.isNumeric ? timebaseTime : playerItem.currentTime()
        let seconds = time.isNumeric ? max(0, time.seconds) : 0
        if let floor = completedSeekFloor {
            if seconds < floor { return floor }
            completedSeekFloor = nil
        }
        return seconds
    }

    func seekTarget(_ seconds: Double) -> Double {
        max(0, durationSeconds > 0 ? min(seconds, durationSeconds) : seconds)
    }

    func completeSeek(generation: Int, finished: Bool) {
        guard generation == seekGeneration else { return }
        completedSeekFloor = finished ? seekTargetSeconds : nil
        seekTargetSeconds = nil
    }

    func clearSeekForScheduledStart() {
        // A host-clock start supplies its own position, independently of the earlier preroll seek.
        seekGeneration += 1
        pendingSeekSeconds = nil
        seekTargetSeconds = nil
        completedSeekFloor = nil
    }
}

nonisolated enum DeckItemError: LocalizedError, Equatable {
    case unresolvable(songId: String)
    case noAudioTrack(songId: String)

    var errorDescription: String? {
        switch self {
        case .unresolvable: "no audio source was found for this song"
        case .noAudioTrack: "the stream has no playable audio"
        }
    }
}

/// Builds `DeckItem`s: resolves the URL, attaches a registered streaming resource loader (stage 11's hook), loads
/// the audio track and duration, and installs the processing tap through an `AVAudioMix`.
@MainActor
final class DeckItemFactory {
    let effects: AudioEffectsParameters
    var resolver: any PlayableURLResolving
    let streaming: StreamingResourceLoaderRegistry
    /// Per-buffer tap log capacity (tests; 0 = off).
    var tapLogCapacity = 0
    /// Spatial audio (cloud audio spec 6.3): the local render a song starts on, and the on-device stage's tables. Nil
    /// (UI tests, or before it is attached): every item is plain stereo. Asked here, never in `resolver`: the resolver
    /// chain also feeds Sing's uploads, which must never get a render as the song.
    weak var spatial: (any DeckSpatialSource)?

    /// Which audio an item for a queue entry plays when no other audio (`overrideURL`) is handed over.
    enum Rendition {
        /// The song's own audio, or its local spatial render when Spatial audio says so: what a song starts on, and
        /// what Sing's "its own audio" means.
        case automatic
        /// The song's own audio, never a render (Spatial audio switching back to it).
        case ownAudio
        /// This local render (Spatial audio switching to it).
        case render(LocalRendition)
    }

    init(effects: AudioEffectsParameters, resolver: any PlayableURLResolving = DefaultPlayableURLResolver(),
         streaming: StreamingResourceLoaderRegistry = .shared) {
        self.effects = effects
        self.resolver = resolver
        self.streaming = streaming
    }

    /// `overrideURL` plays other audio for the same queue entry (stage 14: a rendered instrumental). `timing` is the
    /// start record (`PlaybackStartTimings`) the steps are reported to; nil for items prepared ahead. `rendition`
    /// applies when there is no `overrideURL`.
    func makeItem(for entry: QueueEntry, overrideURL: URL? = nil, timing: Int? = nil,
                  rendition: Rendition = .automatic) async throws -> DeckItem {
        if overrideURL == nil, case .render(let render) = rendition {
            return try await makeRenderItem(for: entry, render: render, timing: timing)
        }
        var resolved = overrideURL
        if resolved == nil { resolved = await resolver.playableURL(for: entry.song) }
        guard let url = resolved else {
            throw DeckItemError.unresolvable(songId: entry.song.id)
        }
        if let timing { PlaybackStartTimings.shared.urlResolved(timing, url: url) }
        // Spec 6.3: with Spatial audio active, a song starts on its local render of the selected profile. The lookup
        // answers from memory, and only while a profile is on.
        if overrideURL == nil, case .automatic = rendition, let spatial, let videoId = Self.ownAudioVideoId(url),
           let render = await spatial.startRendition(videoId: videoId, spotifyId: entry.song.spotifyId) {
            do {
                return try await makeRenderItem(for: entry, render: render, timing: timing)
            } catch {
                // The render could not be opened (removed meanwhile): the song's own audio plays.
            }
        }
        var activeURL = url
        var asset = AVURLAsset(url: activeURL)
        streaming.attach(to: asset)
        let tracks: [AVAssetTrack]
        do {
            tracks = try await asset.loadTracks(withMediaType: .audio)
        } catch {
            streaming.detach(from: asset)
            // A matched video that cannot be streamed is dropped for another candidate, once, instead of the song
            // being skipped for good (never for a rendered override, never when cancelled).
            guard overrideURL == nil, !Task.isCancelled, !(error is CancellationError),
                  let recovered = await resolver.recoverPlayableURL(for: entry.song, afterFailedURL: activeURL),
                  recovered != activeURL else { throw error }
            if let timing { PlaybackStartTimings.shared.urlResolved(timing, url: recovered) }
            activeURL = recovered
            asset = AVURLAsset(url: activeURL)
            streaming.attach(to: asset)
            do {
                tracks = try await asset.loadTracks(withMediaType: .audio)
            } catch {
                streaming.detach(from: asset)
                throw error
            }
        }
        guard let track = tracks.first else {
            streaming.detach(from: asset)
            throw DeckItemError.noAudioTrack(songId: entry.song.id)
        }
        if let timing { PlaybackStartTimings.shared.tracksLoaded(timing) }
        let duration = try? await asset.load(.duration)
        let seconds = duration.map { $0.isValid && $0.isNumeric ? $0.seconds : 0 } ?? 0
        let audio = Self.audio(of: activeURL, isOverride: overrideURL != nil)
        // The song's own audio may run the on-device stage: its tap needs the tables (loaded once, at launch).
        if case .own = audio { await spatial?.tablesReady() }
        let parameters = TapItemParameters(logCapacity: tapLogCapacity)
        Self.configureSpatial(parameters, for: audio)
        let item = AVPlayerItem(asset: asset)
        // Pitch-preserving rate changes (sync editor speeds 0.75 / 0.5).
        item.audioTimePitchAlgorithm = .spectral
        item.audioMix = ProcessingTap.makeAudioMix(for: track, effects: effects, item: parameters)
        if let timing { PlaybackStartTimings.shared.itemBuilt(timing) }
        return DeckItem(entry: entry, playerItem: item, asset: asset, tap: parameters, durationSeconds: seconds,
                        isLocalFile: activeURL.isFileURL, audio: audio)
    }

    /// A local spatial render for the entry (spec 6.3): the stage never runs on it and the level rule gives its
    /// headroom back. Lined up with the song by media time (a render may have another rate than the stream).
    private func makeRenderItem(for entry: QueueEntry, render: LocalRendition, timing: Int?) async throws -> DeckItem {
        let asset = AVURLAsset(url: render.fileURL)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw DeckItemError.noAudioTrack(songId: entry.song.id)
        }
        if let timing { PlaybackStartTimings.shared.tracksLoaded(timing) }
        let duration = try? await asset.load(.duration)
        var seconds = duration.map { $0.isValid && $0.isNumeric ? $0.seconds : 0 } ?? 0
        if seconds <= 0, let milliseconds = render.durationMs { seconds = Double(milliseconds) / 1000 }
        let parameters = TapItemParameters(logCapacity: tapLogCapacity)
        parameters.spatialRole.store(SpatialItemRole.render, ordering: .relaxed)
        parameters.spatialHeadroomDb.store(render.headroomDb)
        let item = AVPlayerItem(asset: asset)
        item.audioTimePitchAlgorithm = .spectral
        item.audioMix = ProcessingTap.makeAudioMix(for: track, effects: effects, item: parameters)
        if let timing { PlaybackStartTimings.shared.itemBuilt(timing) }
        return DeckItem(entry: entry, playerItem: item, asset: asset, tap: parameters, durationSeconds: seconds,
                        isLocalFile: true, audio: .render(render.key))
    }

    /// What `url` plays as Spatial audio sees it. A file of the render store is a render whoever asked for it (never
    /// spatialized twice); other audio handed over for the entry is Sing's; anything else is the song's own audio.
    static func audio(of url: URL, isOverride: Bool) -> SpatialItemAudio {
        if let key = CloudAudioLocalLayout.rendition(ofAudioFile: url) { return .render(key) }
        if isOverride { return .other }
        return .own(videoId: ownAudioVideoId(url))
    }

    /// The YouTube video of the song's own audio at `url`: `pixlstream://<videoId>`, a download
    /// (`Downloads/<videoId>.m4a`), the stream cache's complete file (`streams/<videoId>.m4a`) or the repackaged Opus file
    /// (`opus/<videoId>.mp4`); nil for anything else.
    static func ownAudioVideoId(_ url: URL) -> String? {
        if url.isFileURL { return SpatialRenditionRules.ownAudioVideoId(pathComponents: url.pathComponents) }
        return YouTubeSongIdentity.videoId(from: url)
    }

    /// The tap's Spatial audio role, set before the tap exists (it holds for the whole item).
    private static func configureSpatial(_ parameters: TapItemParameters, for audio: SpatialItemAudio) {
        switch audio {
        case .own:
            parameters.spatialRole.store(SpatialItemRole.stage, ordering: .relaxed)
        case .render:
            parameters.spatialRole.store(SpatialItemRole.render, ordering: .relaxed)
            parameters.spatialHeadroomDb.store(SpatialLevel.defaultHeadroomDb)
        case .other:
            break
        }
    }

    /// Sing's preview piece: `clipURL` holds a stretch of the song's instrumental that starts `offsetSeconds` into the
    /// song. It is placed at that point of a composition as long as the song (`songSeconds`), silent before and after,
    /// so the item's timeline IS the song's: the position, seeks, the lyrics clock, Now Playing and the in-sync switch
    /// all work exactly as for a whole instrumental, and nothing else in the engine needs to know about the offset.
    /// The start is placed on the same 44.1 kHz frame the phone cut the clip at.
    func makeClipItem(for entry: QueueEntry, clipURL: URL, offsetSeconds: Double, songSeconds: Double) async throws
        -> DeckItem {
        let asset = AVURLAsset(url: clipURL)
        guard let clipTrack = try await asset.loadTracks(withMediaType: .audio).first else {
            throw DeckItemError.noAudioTrack(songId: entry.song.id)
        }
        let clipRange = try await clipTrack.load(.timeRange)
        let timescale: CMTimeScale = 44_100
        let start = CMTime(value: CMTimeValue((max(offsetSeconds, 0) * Double(timescale)).rounded(.down)),
                           timescale: timescale)
        let composition = AVMutableComposition()
        guard let track = composition.addMutableTrack(withMediaType: .audio,
                                                      preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw DeckItemError.noAudioTrack(songId: entry.song.id)
        }
        if CMTimeCompare(start, .zero) > 0 { track.insertEmptyTimeRange(CMTimeRange(start: .zero, duration: start)) }
        try track.insertTimeRange(clipRange, of: clipTrack, at: start)
        let clipEnd = CMTimeAdd(start, clipRange.duration)
        var seconds = songSeconds > 0 ? songSeconds : Double(entry.song.duration) / 1000
        let songEnd = CMTime(seconds: seconds, preferredTimescale: timescale)
        if CMTimeCompare(songEnd, clipEnd) > 0 { track.insertEmptyTimeRange(CMTimeRange(start: clipEnd, end: songEnd)) }
        seconds = max(seconds, clipEnd.seconds)
        let parameters = TapItemParameters(logCapacity: tapLogCapacity)
        let item = AVPlayerItem(asset: composition)
        item.audioTimePitchAlgorithm = .spectral
        item.audioMix = ProcessingTap.makeAudioMix(for: track, effects: effects, item: parameters)
        return DeckItem(entry: entry, playerItem: item, asset: asset, tap: parameters, durationSeconds: seconds,
                        isLocalFile: true)
    }

    func discard(_ item: DeckItem) {
        streaming.detach(from: item.asset)
    }
}

/// One `AVQueuePlayer` ("deck"). `DualDeckEngine` keeps two: the active one, and the idle one used for crossfades.
/// Gapless joins are host-clock hand-overs between the two decks (`preroll` + `start(rate:atHostTime:)`). Events reach
/// the engine on the main actor in order.
@MainActor
final class Deck {
    enum Event {
        /// The player's current item changed (auto-advance, removal or a new load).
        case currentItemChanged(DeckItem?)
        /// `timeControlStatus` changed.
        case statusChanged(AVPlayer.TimeControlStatus)
        /// The item played to its end.
        case itemEnded(DeckItem)
        /// The item failed (to load or to play to the end).
        case itemFailed(DeckItem, String)
    }

    let name: String
    let player = AVQueuePlayer()
    /// Items handed to the player, in queue order (the current one first).
    private(set) var items: [DeckItem] = []
    var onEvent: ((Deck, Event) -> Void)?

    private var currentItemObservation: NSKeyValueObservation?
    private var statusObservation: NSKeyValueObservation?
    private var itemObservations: [ObjectIdentifier: [any NSObjectProtocol]] = [:]
    private var itemStatusObservations: [ObjectIdentifier: NSKeyValueObservation] = [:]

    init(name: String) {
        self.name = name
        player.actionAtItemEnd = .advance
        // Taps must keep running: AirPlay video routing would bypass them (audio AirPlay still works).
        player.allowsExternalPlayback = false
        player.automaticallyWaitsToMinimizeStalling = true
        currentItemObservation = player.observe(\.currentItem, options: [.new]) { @Sendable [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.currentItemDidChange() } }
        }
        statusObservation = player.observe(\.timeControlStatus, options: [.new]) { @Sendable [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.statusDidChange() } }
        }
    }

    var currentItem: DeckItem? {
        guard let playerItem = player.currentItem else { return nil }
        return items.first { $0.playerItem === playerItem }
    }

    /// Items after the current one.
    var upcoming: [DeckItem] {
        guard let current = currentItem, let i = items.firstIndex(where: { $0 === current }) else { return [] }
        return Array(items[(i + 1)...])
    }

    var isPlaying: Bool { player.timeControlStatus != .paused || player.rate != 0 }

    // MARK: Loading

    /// Replaces everything with `item`, positioned at `seconds`.
    func load(_ item: DeckItem, at seconds: Double = 0) {
        removeAll()
        restoreStallWaiting()
        items = [item]
        observe(item)
        player.insert(item.playerItem, after: nil)
        if seconds > 0 {
            if item.playerItem.status == .readyToPlay { seek(to: seconds) } else { item.pendingSeekSeconds = item.seekTarget(seconds) }
        }
    }

    /// Queues `item` after the last item. Returns false when the player refuses it.
    @discardableResult
    func append(_ item: DeckItem) -> Bool {
        let after = items.last?.playerItem
        guard player.canInsert(item.playerItem, after: after) else { return false }
        items.append(item)
        observe(item)
        player.insert(item.playerItem, after: after)
        return true
    }

    /// Removes the items after the current one.
    func removeUpcoming() -> [DeckItem] {
        let dropped = upcoming
        for item in dropped { remove(item) }
        return dropped
    }

    func remove(_ item: DeckItem) {
        player.remove(item.playerItem)
        forget(item)
    }

    /// Stops and empties the deck. Returns the items it held.
    @discardableResult
    func removeAll() -> [DeckItem] {
        let dropped = items
        player.pause()
        player.removeAllItems()
        for item in dropped { forget(item) }
        items = []
        return dropped
    }

    // MARK: Transport

    func play(rate: Float) {
        player.defaultRate = rate
        player.playImmediately(atRate: rate)
    }

    func pause() { player.pause() }

    // MARK: Scheduled start (gapless hand-over)

    /// True when `item` is this deck's current item and both it and the player are ready to play (preroll would
    /// raise otherwise).
    func isReadyToPreroll(_ item: DeckItem) -> Bool {
        currentItem === item && item.playerItem.status == .readyToPlay && player.status == .readyToPlay
    }

    /// Loads the current item's audio from its current time so a scheduled start is instant.
    func preroll(rate: Float) async -> Bool {
        guard let item = currentItem, isReadyToPreroll(item), player.rate == 0 else { return false }
        return await player.preroll(atRate: rate)
    }

    /// Starts the current item from its beginning at `hostTime` (host clock). Precise starts need stall waiting off.
    func start(rate: Float, atHostTime hostTime: CMTime) {
        currentItem?.clearSeekForScheduledStart()
        player.automaticallyWaitsToMinimizeStalling = false
        player.defaultRate = rate
        player.setRate(rate, time: .zero, atHostTime: hostTime)
    }

    /// Starts the current item at `itemSeconds` (item time) at `hostTime` — stage 14's in-sync switch between a song
    /// and its instrumental. Call after `preroll`.
    func start(rate: Float, at itemSeconds: Double, atHostTime hostTime: CMTime) {
        currentItem?.clearSeekForScheduledStart()
        player.automaticallyWaitsToMinimizeStalling = false
        player.defaultRate = rate
        player.setRate(rate, time: CMTime(seconds: itemSeconds, preferredTimescale: 1_000_000_000), atHostTime: hostTime)
    }

    /// Drops a start scheduled with `start(rate:at:atHostTime:)` that has not fired yet, and leaves the deck paused
    /// with the default stall handling. The pending start is superseded by a rate change of the same kind (rate 0,
    /// now): on CI a plain pause followed by a new rate still ended up at the scheduled start's rate.
    func cancelScheduledStart() {
        if !player.automaticallyWaitsToMinimizeStalling {
            player.setRate(0, time: .invalid, atHostTime: .invalid)
        }
        player.pause()
        restoreStallWaiting()
    }

    /// Back to the default stall handling (for streamed items) once no scheduled start is pending.
    func restoreStallWaiting() {
        if !player.automaticallyWaitsToMinimizeStalling { player.automaticallyWaitsToMinimizeStalling = true }
    }

    func setRate(_ rate: Float) {
        player.defaultRate = rate
        if player.rate != 0 { player.rate = rate }
    }

    /// Accurate seek on the current item (deferred until it is ready to play).
    func seek(to seconds: Double) {
        let seconds = currentItem?.seekTarget(seconds) ?? max(0, seconds)
        if let item = currentItem, item.playerItem.status != .readyToPlay {
            item.pendingSeekSeconds = seconds
            return
        }
        let time = CMTime(seconds: max(seconds, 0), preferredTimescale: 600)
        guard let item = currentItem else {
            player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
            return
        }
        item.seekGeneration += 1
        let generation = item.seekGeneration
        item.seekTargetSeconds = max(seconds, 0)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { @Sendable [weak item] finished in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    item?.completeSeek(generation: generation, finished: finished)
                }
            }
        }
    }

    var positionSeconds: Double { currentItem?.positionSeconds ?? 0 }

    // MARK: Observation

    private func observe(_ item: DeckItem) {
        let id = ObjectIdentifier(item.playerItem)
        let center = NotificationCenter.default
        let ended = center.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item.playerItem,
                                       queue: .main) { @Sendable [weak self] _ in
            MainActor.assumeIsolated { self?.itemDidEnd(id) }
        }
        let failed = center.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification,
                                        object: item.playerItem, queue: .main) { @Sendable [weak self] _ in
            MainActor.assumeIsolated { self?.itemDidFail(id, message: "Playback stopped before the end") }
        }
        itemObservations[id] = [ended, failed]
        itemStatusObservations[id] = item.playerItem.observe(\.status, options: [.new]) { @Sendable [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.itemStatusDidChange(id) } }
        }
    }

    private func forget(_ item: DeckItem) {
        let id = ObjectIdentifier(item.playerItem)
        for token in itemObservations[id] ?? [] { NotificationCenter.default.removeObserver(token) }
        itemObservations[id] = nil
        itemStatusObservations[id]?.invalidate()
        itemStatusObservations[id] = nil
        items.removeAll { $0 === item }
    }

    private func item(for id: ObjectIdentifier) -> DeckItem? {
        items.first { ObjectIdentifier($0.playerItem) == id }
    }

    private func currentItemDidChange() {
        // Drop items the player has already finished with (they precede the current one).
        if let playerItem = player.currentItem, let index = items.firstIndex(where: { $0.playerItem === playerItem }),
           index > 0 {
            for finished in items[..<index] { forget(finished) }
        } else if player.currentItem == nil {
            for finished in items { forget(finished) }
        }
        onEvent?(self, .currentItemChanged(currentItem))
    }

    private func statusDidChange() {
        onEvent?(self, .statusChanged(player.timeControlStatus))
    }

    private func itemDidEnd(_ id: ObjectIdentifier) {
        guard let item = item(for: id) else { return }
        onEvent?(self, .itemEnded(item))
    }

    private func itemDidFail(_ id: ObjectIdentifier, message: String) {
        guard let item = item(for: id) else { return }
        let detail = item.playerItem.error?.localizedDescription ?? message
        onEvent?(self, .itemFailed(item, detail))
    }

    private func itemStatusDidChange(_ id: ObjectIdentifier) {
        guard let item = item(for: id) else { return }
        switch item.playerItem.status {
        case .readyToPlay:
            if let seconds = item.pendingSeekSeconds, item === currentItem {
                item.pendingSeekSeconds = nil
                seek(to: seconds)
            }
        case .failed:
            onEvent?(self, .itemFailed(item, item.playerItem.error?.localizedDescription ?? "The item could not be loaded"))
        default:
            break
        }
    }
}
