import AVFoundation
import CoreMedia
import Foundation
import PixlLibrary
import PixlNet

/// The player a guest hears the party through: its own `AVQueuePlayer`, apart from PixlAudio's decks (their queue stays as it
/// was). It carries out `PartySyncController`'s commands: songs come from the host's media route, starts are scheduled on the
/// host clock (`setRate(_:time:atHostTime:)`), and small differences are walked off with a rate a listener can't hear.
@MainActor
final class PartyGuestPlayer {
    /// One song of the party on this phone.
    private final class Entry {
        let key: String
        var item: AVPlayerItem?
        /// Fetching and repackaging a WebM file (AVFoundation plays Opus only out of MP4).
        var preparing: Task<Void, Never>?
        var file: URL?
        var failed = false
        /// Where to be once the item can seek.
        var wantedUs: Int64?
        var seeking = false

        init(key: String) { self.key = key }
    }

    /// How far ahead of the line a start aims: time for the seek and for the first samples. Longer when the first try was late.
    private static let leadsUs: [Int64] = [280_000, 550_000, 1_100_000]

    private var player = PartyGuestPlayer.makePlayer()
    private var current: Entry?
    private var queued: Entry?
    private var startTask: Task<Void, Never>?
    /// The sound of the last start begins at this moment.
    private var soundFromUs = Int64.max
    private var generation = 0
    private var audible = true

    private static func makePlayer() -> AVQueuePlayer {
        let player = AVQueuePlayer()
        // A scheduled start needs this off; a stall then stops the player and the controller starts it again in the right place.
        player.automaticallyWaitsToMinimizeStalling = false
        player.allowsExternalPlayback = false
        player.actionAtItemEnd = .pause
        return player
    }

    // MARK: What it is doing

    /// The state for the controller and the moment it was read.
    func snapshot() -> (player: PartyPlayerSnapshot, nowUs: Int64) {
        followQueue()
        settle()
        let before = PartyClock.nowUs()
        let position = positionUs
        let nowUs = before + (PartyClock.nowUs() - before) / 2
        let moving = player.rate != 0 && player.timeControlStatus == .playing && nowUs >= soundFromUs
        return (PartyPlayerSnapshot(key: current?.key, nextKey: queued?.item == nil ? nil : queued?.key, ready: isReady,
                                    playing: moving, posUs: position, failed: hasFailed), nowUs)
    }

    private var positionUs: Int64 {
        guard let current else { return 0 }
        if let wanted = current.wantedUs { return wanted }
        guard let item = current.item else { return 0 }
        let timebase = item.timebase.map { CMTimebaseGetTime($0) } ?? .invalid
        let time = timebase.isNumeric ? timebase : item.currentTime()
        return time.isNumeric ? max(0, Int64(time.seconds * 1_000_000)) : 0
    }

    private var hasFailed: Bool {
        guard let current else { return false }
        return current.failed || current.item?.status == .failed || player.status == .failed
    }

    /// Enough of the song around the place it stands to start at once.
    private var isReady: Bool {
        guard let current, let item = current.item, item.status == .readyToPlay, !current.seeking, current.wantedUs == nil else {
            return false
        }
        if item.isPlaybackLikelyToKeepUp || item.isPlaybackBufferFull { return true }
        let now = item.currentTime()
        let duration = item.duration
        if duration.isNumeric, CMTimeSubtract(duration, now).seconds < 0.5 { return true }
        return item.loadedTimeRanges.contains { value in
            let range = value.timeRangeValue
            guard CMTimeRangeContainsTime(range, time: now) else { return false }
            return CMTimeSubtract(range.end, now).seconds >= 2 || (duration.isNumeric && CMTimeSubtract(duration, range.end).seconds < 0.5)
        }
    }

    /// The queue went on to the next song by itself.
    private func followQueue() {
        guard let queued, let item = queued.item, player.currentItem === item else { return }
        discard(current)
        current = queued
        self.queued = nil
        player.actionAtItemEnd = .pause
    }

    /// A freshly loaded song goes to its place as soon as it can.
    private func settle() {
        guard let entry = current, let wanted = entry.wantedUs, !entry.seeking, let item = entry.item, item.status == .readyToPlay,
              startTask == nil else { return }
        entry.seeking = true
        Task {
            _ = await player.seek(to: Self.time(wanted), toleranceBefore: .zero, toleranceAfter: .zero)
            entry.seeking = false
            if entry.wantedUs == wanted { entry.wantedUs = nil }
        }
    }

    // MARK: What it is told

    /// - Parameter source: the song's address on the host and its type; nil when the host does not have it any more
    func carryOut(_ command: PartyPlayerCommand, source: (String) -> (url: URL, mime: String)?) {
        switch command {
        case .load(let key, let posUs):
            cancelStart()
            if player.status == .failed { player = Self.makePlayer() }
            player.pause()
            player.removeAllItems()
            player.actionAtItemEnd = .pause
            discard(current)
            discard(queued)
            queued = nil
            let entry = Entry(key: key)
            entry.wantedUs = posUs
            current = entry
            applyVolume()
            guard let source = source(key) else {
                entry.failed = true
                return
            }
            prepare(entry, source)
        case .start(let key, let line):
            start(key, line)
        case .pause(let key, let posUs):
            cancelStart()
            player.pause()
            guard goTo(key), let current else { return }
            current.wantedUs = posUs
        case .rate(let ppm):
            let rate = Self.rate(ppm)
            player.defaultRate = rate
            if player.rate != 0, startTask == nil { player.rate = rate }
        case .audible(let on):
            audible = on
            applyVolume()
        }
    }

    /// The song after this one: fetched ahead, and played on into without a gap.
    func setNext(_ key: String?, source: (String) -> (url: URL, mime: String)?) {
        guard queued?.key != key else { return }
        if let item = queued?.item { player.remove(item) }
        discard(queued)
        queued = nil
        player.actionAtItemEnd = .pause
        guard let key, let current, current.key != key, let source = source(key) else { return }
        let entry = Entry(key: key)
        queued = entry
        prepare(entry, source)
    }

    /// Paused on this phone, whatever the party does.
    func hold() {
        cancelStart()
        player.pause()
    }

    func stop() {
        cancelStart()
        player.pause()
        player.removeAllItems()
        discard(current)
        discard(queued)
        current = nil
        queued = nil
    }

    // MARK: Loading

    private func prepare(_ entry: Entry, _ source: (url: URL, mime: String)) {
        guard source.mime == PartyMime.webm else {
            var options: [String: Any] = [:]
            // The host said what it is; the address alone may not (`.bin`).
            if source.mime != PartyMime.unknown { options[AVURLAssetOverrideMIMETypeKey] = source.mime }
            if source.mime == PartyMime.mpeg { options[AVURLAssetPreferPreciseDurationAndTimingKey] = true }
            install(AVURLAsset(url: source.url, options: options), in: entry)
            return
        }
        entry.preparing = Task { [weak self] in
            do {
                let file = try await Self.repackage(source.url)
                guard !Task.isCancelled, let self else {
                    try? FileManager.default.removeItem(at: file)
                    return
                }
                entry.file = file
                install(AVURLAsset(url: file), in: entry)
            } catch {
                if !Task.isCancelled { entry.failed = true }
            }
        }
    }

    private func install(_ asset: AVURLAsset, in entry: Entry) {
        let item = AVPlayerItem(asset: asset)
        // Rate changes of a percent or less by resampling: no artefacts, and the pitch moves less than anyone hears.
        item.audioTimePitchAlgorithm = .varispeed
        item.preferredForwardBufferDuration = 60
        entry.item = item
        if entry === current {
            player.insert(item, after: nil)
        } else if entry === queued, let playing = current?.item, player.canInsert(item, after: playing) {
            player.insert(item, after: playing)
            player.actionAtItemEnd = .advance
        }
    }

    /// Fetches a whole WebM file from the host and writes its Opus audio into an MP4 file, bit for bit (`OpusRemuxer`).
    @concurrent
    nonisolated private static func repackage(_ url: URL) async throws -> URL {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let output = try OpusRemuxer.remux(webm: data)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("listen-party", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
        try output.mp4.write(to: file)
        return file
    }

    /// Files an earlier party left behind (the app was closed in the middle of it).
    @concurrent
    nonisolated static func removeLeftovers() async {
        try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent("listen-party"))
    }

    private func discard(_ entry: Entry?) {
        entry?.preparing?.cancel()
        if let file = entry?.file { try? FileManager.default.removeItem(at: file) }
    }

    // MARK: Starting

    private func cancelStart() {
        generation += 1
        startTask?.cancel()
        startTask = nil
        soundFromUs = .max
        player.cancelPendingPrerolls()
    }

    /// Makes `key` the song the player is on; false when it is neither this one nor the queued one.
    private func goTo(_ key: String) -> Bool {
        if current?.key == key { return true }
        guard let next = queued, next.key == key, next.item != nil else { return false }
        player.advanceToNextItem()
        discard(current)
        current = next
        queued = nil
        player.actionAtItemEnd = .pause
        return true
    }

    private func start(_ key: String, _ line: PartyLocalLine) {
        cancelStart()
        player.pause()
        guard goTo(key), let entry = current, let item = entry.item else { return }
        entry.wantedUs = nil
        let mine = generation
        let rate = Self.rate(line.ratePpm)
        startTask = Task { [weak self] in
            for lead in Self.leadsUs {
                guard let self, mine == generation, item.status == .readyToPlay else { break }
                let aimUs = PartyClock.nowUs() + lead
                let time = Self.time(max(line.position(at: aimUs), 0))
                _ = await player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
                guard mine == generation else { return }
                if player.rate == 0, player.status == .readyToPlay, player.currentItem === item, item.status == .readyToPlay {
                    _ = await player.preroll(atRate: rate)
                }
                guard mine == generation else { return }
                // Late: the line has passed the place that was prepared. Once more, aiming further ahead.
                guard PartyClock.nowUs() < aimUs - 15_000 || lead == Self.leadsUs.last else { continue }
                player.defaultRate = rate
                player.setRate(rate, time: time, atHostTime: PartyClock.hostTime(at: aimUs))
                soundFromUs = aimUs
                break
            }
            if let self, mine == generation { startTask = nil }
        }
    }

    private func applyVolume() { player.isMuted = !audible }

    private static func time(_ us: Int64) -> CMTime { CMTime(value: us, timescale: 1_000_000) }
    private static func rate(_ ppm: Int64) -> Float { Float(Double(ppm) / 1_000_000) }
}

/// Keeps PixlAudio running in the background for as long as a party is open: iOS suspends an app that plays nothing, and a
/// party has silent stretches (the host paused, a guest is loading). One second of silence, looped.
@MainActor
final class PartyKeepAlive {
    private var player: AVAudioPlayer?

    func start() {
        if player == nil {
            player = try? AVAudioPlayer(data: Self.silence)
            player?.numberOfLoops = -1
            player?.volume = 0
        }
        player?.play()
    }

    func stop() {
        player?.stop()
        player = nil
    }

    /// A mono 8 kHz 16-bit WAV of zeros.
    private static let silence: Data = {
        let bytes: UInt32 = 16_000
        var data = Data("RIFF".utf8)
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        add(36 + bytes)
        data.append(Data("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(8_000)); add(UInt32(16_000)); add(UInt16(2)); add(UInt16(16))
        data.append(Data("data".utf8))
        add(bytes)
        data.append(Data(count: Int(bytes)))
        return data
    }()
}
