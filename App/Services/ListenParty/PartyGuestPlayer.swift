import AVFoundation
import Foundation
import PixlLibrary
import PixlNet
import Synchronization

/// The player a guest hears the party through, apart from PixlAudio's decks (their queue stays as it was).
///
/// It is not an `AVPlayer`: one of those has to stop, throw away what it has loaded and start again to change its place, and
/// drops out for a moment when its speed changes, so every correction was a hole in the music and the next reason for one.
/// Here the song is decoded into memory (`PartySongFeed`) and `PartyMixer` hands the speaker the sample that belongs to each
/// moment. Being early or late is corrected inside the sound.
@MainActor
final class PartyGuestPlayer {
    /// One song of the party on this phone.
    private struct Entry {
        let id: Int
        let key: String
        /// Nil when the host does not have the song any more.
        let feed: PartySongFeed?
        /// Where it waits before its first start.
        var restUs: Int64 = 0
    }

    /// For the details screen.
    struct Details: Equatable {
        var kind = ""
        var fetchedPercent = 0
        var aheadMs: Int64 = 0
        var latencyMs = 0.0
        var dryRuns = 0
        var jumps = 0
        var failure: String?
    }

    private let mixer = PartyMixer()
    private let output: PartyOutput
    private var current: Entry?
    private var queued: Entry?
    private var nextId = 1
    /// Told to play and not told to stop: the engine has to run.
    private var wantsSound = false
    private var line: PartyLocalLine?

    init() { output = PartyOutput(mixer: mixer) }

    // MARK: What it is doing

    /// The state for the controller and the moment it was read.
    func snapshot() -> (player: PartyPlayerSnapshot, nowUs: Int64) {
        followQueue()
        if wantsSound { output.keepRunning() }
        let nowUs = PartyClock.nowUs()
        let report = mixer.report
        let isMine = report.id == current?.id
        let playing = isMine && report.isSounding && output.isRunning
        return (PartyPlayerSnapshot(key: current?.key, nextKey: queued?.key, ready: isReady(nowUs), playing: playing,
                                    posUs: isMine ? report.position(at: nowUs) : current?.restUs ?? 0,
                                    failed: current.map { $0.feed == nil || $0.feed?.failure != nil } ?? false), nowUs)
    }

    /// Enough of the song around the place it would start from.
    private func isReady(_ nowUs: Int64) -> Bool {
        guard let current, let feed = current.feed else { return false }
        return feed.isReady(at: mixer.wantedFrame(current.id, nowUs: nowUs) ?? 0)
    }

    var details: Details {
        let report = mixer.report
        var details = Details(latencyMs: output.latencyMs, dryRuns: report.dryRuns, jumps: report.jumps)
        guard let feed = current?.feed else { return details }
        let progress = feed.fetch.progress
        details.kind = feed.kind
        details.failure = feed.failure
        if let total = progress.total, total > 0 { details.fetchedPercent = Int(progress.received * 100 / total) }
        let here = report.position(at: PartyClock.nowUs()) * 48 / 1_000
        details.aheadMs = max(0, feed.reel.window.to - here) / 48
        return details
    }

    /// The mixer went on to the next song by itself.
    private func followQueue() {
        guard let queued, mixer.report.id == queued.id else { return }
        current?.feed?.close()
        current = queued
        self.queued = nil
    }

    // MARK: What it is told

    /// - Parameter source: the song's address on the host and its type; nil when the host does not have it any more
    func carryOut(_ command: PartyPlayerCommand, source: (String) -> (url: URL, mime: String)?) {
        switch command {
        case .load(let key, let posUs):
            current?.feed?.close()
            queued?.feed?.close()
            queued = nil
            wantsSound = false
            var entry = makeEntry(key, source)
            entry.restUs = max(posUs, 0)
            current = entry
            if let feed = entry.feed { mixer.load(feed.reel, id: entry.id, posUs: posUs) }
        case .start(let key, let line):
            guard goTo(key) else { return }
            wantsSound = true
            output.keepRunning()
            mixer.start(line)
        case .pause(let key, let posUs):
            wantsSound = false
            guard goTo(key) else { return }
            mixer.pause(at: posUs)
        case .rate(let ppm):
            mixer.setRate(ppm: ppm)
        case .audible(let on):
            mixer.setAudible(on)
        }
    }

    /// The song after this one: fetched ahead, and played on into without a gap.
    func setNext(_ key: String?, source: (String) -> (url: URL, mime: String)?) {
        guard queued?.key != key else { return }
        // The mixer may be on it by now.
        followQueue()
        guard queued?.key != key, current?.key != key else { return }
        mixer.follow(nil, id: 0)
        queued?.feed?.close()
        queued = nil
        guard let key, current != nil else { return }
        let entry = makeEntry(key, source)
        guard let feed = entry.feed else { return }
        queued = entry
        mixer.follow(feed.reel, id: entry.id)
    }

    /// Paused on this phone, whatever the party does.
    func hold() {
        wantsSound = false
        mixer.pause(at: nil)
        // The rules start over from here and take it that nothing was muted.
        mixer.setAudible(true)
    }

    func stop() {
        wantsSound = false
        mixer.pause(at: nil)
        output.stop()
        current?.feed?.close()
        queued?.feed?.close()
        current = nil
        queued = nil
    }

    /// Files an earlier party left behind (the app was closed in the middle of it).
    @concurrent
    nonisolated static func removeLeftovers() async {
        try? FileManager.default.removeItem(at: PartyFetch.folder)
    }

    private func makeEntry(_ key: String, _ source: (String) -> (url: URL, mime: String)?) -> Entry {
        let id = nextId
        nextId += 1
        guard let (url, mime) = source(key) else { return Entry(id: id, key: key, feed: nil) }
        let mixer = mixer
        let feed = try? PartySongFeed(id: id, url: url, mime: mime) { mixer.wantedFrame(id, nowUs: PartyClock.nowUs()) }
        return Entry(id: id, key: key, feed: feed)
    }

    /// Makes `key` the song the player is on; false when it is neither this one nor the queued one.
    private func goTo(_ key: String) -> Bool {
        if current?.key == key { return true }
        followQueue()
        if current?.key == key { return true }
        guard let next = queued, next.key == key, mixer.skip() else { return false }
        current?.feed?.close()
        current = next
        queued = nil
        return true
    }
}

/// The way from the mixer to the speaker: an `AVAudioEngine` with one source node.
///
/// Every buffer comes with the moment its first frame leaves for the speaker; what the hardware needs after that is the
/// session's output latency, read again now and then because it changes with the route.
@MainActor
final class PartyOutput {
    /// What the audio thread reads: written here, a few times a minute.
    private nonisolated final class Clock: Sendable {
        /// `PartyClock` minus the uptime clock the audio system stamps buffers with, and the output latency; µs.
        let aheadUs = Atomic<Int64>(0)
        let latencyUs = Atomic<Int64>(0)
        let renderedAtUs = Atomic<Int64>(0)
    }

    private let mixer: PartyMixer
    private let clock = Clock()
    private var engine: AVAudioEngine?
    private var observer: (any NSObjectProtocol)?
    private var checkedAtUs: Int64 = 0
    private var triedAtUs = Int64.min

    init(mixer: PartyMixer) { self.mixer = mixer }

    /// Buffers are being asked for right now.
    var isRunning: Bool {
        guard let engine, engine.isRunning else { return false }
        return PartyClock.nowUs() - clock.renderedAtUs.load(ordering: .relaxed) < 400_000
    }

    var latencyMs: Double { Double(clock.latencyUs.load(ordering: .relaxed)) / 1_000 }

    /// Starts the engine, or starts it again after a call or another route; cheap when it runs.
    func keepRunning() {
        let nowUs = PartyClock.nowUs()
        if nowUs - checkedAtUs > 1_000_000 {
            checkedAtUs = nowUs
            measure()
        }
        if engine?.isRunning == true { return }
        guard triedAtUs == .min || nowUs - triedAtUs > 500_000 else { return }
        triedAtUs = nowUs
        measure()
        let engine = engine ?? makeEngine()
        do {
            try engine.start()
        } catch {
            // Another app has the sound; asked again in half a second.
        }
    }

    func stop() {
        engine?.stop()
        engine = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    private func measure() {
        clock.aheadUs.store(PartyClock.aheadOfUptimeUs(), ordering: .relaxed)
        clock.latencyUs.store(Int64(AVAudioSession.sharedInstance().outputLatency * 1_000_000), ordering: .relaxed)
    }

    private func makeEngine() -> AVAudioEngine {
        let engine = AVAudioEngine()
        let node = Self.sourceNode(mixer, clock)
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: Self.format)
        engine.prepare()
        // Another route (headphones, a speaker) stops the engine: `keepRunning` starts it again at the next look.
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) {
            @Sendable [weak self] _ in
            MainActor.assumeIsolated {
                self?.triedAtUs = .min
                self?.keepRunning()
            }
        }
        self.engine = engine
        return engine
    }

    private nonisolated static var format: AVAudioFormat { AVAudioFormat(standardFormatWithSampleRate: PartyMixer.sampleRate, channels: 2)! }

    /// Made off the main actor: its block runs on the audio thread.
    private nonisolated static func sourceNode(_ mixer: PartyMixer, _ clock: Clock) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { isSilence, stamp, frames, list in
            let nowUs = PartyClock.uptimeUs()
            let leavesUs = stamp.pointee.mFlags.contains(.hostTimeValid) && stamp.pointee.mHostTime > 0
                ? PartyClock.uptimeUs(ticks: stamp.pointee.mHostTime) : nowUs
            let aheadUs = clock.aheadUs.load(ordering: .relaxed)
            clock.renderedAtUs.store(nowUs + aheadUs, ordering: .relaxed)
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            guard buffers.count == 2, let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let isHeard = mixer.render(left: left, right: right, frames: Int(frames),
                                       heardAtUs: leavesUs + aheadUs + clock.latencyUs.load(ordering: .relaxed))
            isSilence.pointee = ObjCBool(!isHeard)
            return noErr
        }
    }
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
