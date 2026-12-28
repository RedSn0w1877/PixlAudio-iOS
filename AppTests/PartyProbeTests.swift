import AudioToolbox
import AVFoundation
import Network
import PixlLibrary
import Synchronization
import XCTest
@testable import PixlAudio

/// Temporary: what the shipped guest player and Core Audio really do with a song that is still arriving.
@MainActor
final class PartyProbeTests: XCTestCase {
    /// A file that arrives at `bytesPerSecond` from the moment it was made, as the host's own download does.
    private nonisolated struct SlowAudio: PartyAudioSource {
        let file: PartyFileAudio
        let startedUs: Int64
        let bytesPerSecond: Int64
        func arrived() -> Int64 { (PartyClock.nowUs() - startedUs) * bytesPerSecond / 1_000_000 }
        @concurrent func info() async throws -> (length: Int64, mime: String) { try await file.info() }
        @concurrent func read(from offset: Int64, upTo end: Int64) async throws -> Data {
            while arrived() <= offset { try await Task.sleep(for: .milliseconds(20)) }
            return try await file.read(from: offset, upTo: min(end, arrived()))
        }
    }

    private func song(_ ext: String, seconds: Int) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(UUID().uuidString).\(ext)")
        let settings: [String: Any] = ext == "flac"
            ? [AVFormatIDKey: kAudioFormatFLAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]
            : [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 44_100))
        buffer.frameLength = 44_100
        var state: UInt64 = 1
        for second in 0..<seconds {
            for c in 0..<2 {
                let lane = try XCTUnwrap(buffer.floatChannelData)[c]
                for i in 0..<44_100 {
                    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                    let noise = Float(state >> 40) / Float(1 << 24) - 0.5
                    lane[i] = 0.3 * sin(Float(i) * 0.06 + Float(second)) + 0.03 * noise
                }
            }
            try file.write(from: buffer)
        }
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func run(_ name: String, _ url: URL, mime: String, bytesPerSecond: Int64, seconds: Int) async throws -> String {
        try AVAudioSession.sharedInstance().setCategory(.playback)
        try AVAudioSession.sharedInstance().setActive(true)
        let source = SlowAudio(file: PartyFileAudio(url: url), startedUs: PartyClock.nowUs(), bytesPerSecond: bytesPerSecond)
        let ready = expectation(description: "port")
        let host = PartyHost(partyId: "p", hostName: "Host", hostPlatform: "ios", inviteCode: "invite42", newToken: { PartyNetwork.secret(32) })
        nonisolated final class Box: Sendable { let port = Mutex<UInt16?>(nil) }
        let box = Box()
        let server = PartyServer(host: host, advertisedName: nil, clockUs: PartyClock.nowUs, audio: { _ in source }, onEvent: { event in
            if case .ready(let p) = event { box.port.withLock { $0 = p }; ready.fulfill() }
        })
        server.start()
        await fulfillment(of: [ready], timeout: 10)
        defer { server.close() }
        let track = PartyTrack(key: "a", title: "A", artist: "", album: "", artURL: "", durationMs: 240_000, mime: mime)
        let startUs = PartyClock.nowUs()
        server.run { $0.setTracks(track, next: nil) }
        server.run { $0.setTimeline(PartyTimeline(seq: 1, key: "a", playing: true, posUs: 60_000_000, atUs: startUs, ratePpm: 1_000_000)) }
        let portNumber = try XCTUnwrap(box.port.withLock { $0 })
        let client = PartyClient(endpoint: .hostPort(host: .ipv4(.loopback), port: try XCTUnwrap(NWEndpoint.Port(rawValue: portNumber))),
                                 guest: PartyGuest(guestId: "g", name: "G", platform: "ios", inviteCode: "invite42"), onChanged: {})
        client.start()
        let player = PartyGuestPlayer()
        defer { player.stop(); client.leave() }
        var sync = PartySyncController()
        var history: [String] = []
        var last = ""
        var ticks = 0, sounding = 0, synced = 0, starts = 0, rates = 0
        while PartyClock.nowUs() - startUs < Int64(seconds) * 1_000_000 {
            let now = client.snapshot
            let (state, nowUs) = player.snapshot()
            let commands = sync.tick(nowUs: nowUs, offsetUs: now.offsetUs, timeline: now.timeline, durationMs: 240_000, nudgeUs: 0, player: state)
            for command in commands {
                if case .start = command { starts += 1 }
                if case .rate = command { rates += 1 }
                player.carryOut(command, source: { _ in now.url(for: track).map { ($0, mime) } })
            }
            ticks += 1
            if state.playing { sounding += 1 }
            if sync.status == .inSync { synced += 1 }
            let line = "\(state.ready ? "ready" : "-") \(state.playing ? "PLAY" : "-") \(sync.status)"
            if line != last {
                history.append("\((PartyClock.nowUs() - startUs) / 1_000) \(line) \(sync.driftUs.map(String.init) ?? "")")
                last = line
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        return "== \(name): sounding \(sounding * 100 / ticks) %, in sync \(synced * 100 / ticks) %, starts \(starts), rates \(rates)\n" + history.prefix(60).joined(separator: "\n")
    }

    func testProbeTheShippedPlayer() async throws {
        let flac = try song("flac", seconds: 240), m4a = try song("m4a", seconds: 240)
        let size = try FileManager.default.attributesOfItem(atPath: flac.path)[.size] as? Int64 ?? 0
        var said = ["flac is \(size) bytes"]
        said.append(try await run("flac, all there", flac, mime: PartyMime.flac, bytesPerSecond: 1_000_000_000, seconds: 25))
        said.append(try await run("flac, arriving at 900 kB/s", flac, mime: PartyMime.flac, bytesPerSecond: 900_000, seconds: 60))
        said.append(try await run("m4a, all there", m4a, mime: PartyMime.mp4, bytesPerSecond: 1_000_000_000, seconds: 25))
        XCTFail(said.joined(separator: "\n"))
    }

    /// Core Audio reading a FLAC file that is still arriving, through callbacks that wait.
    func testProbeReadingAGrowingFile() async throws {
        for (ext, hint) in [("flac", kAudioFileFLACType), ("m4a", kAudioFileM4AType)] {
            let url = try song(ext, seconds: 240)
            let report = await Task.detached { Self.readGrowing(url, hint) }.value
            XCTFail(report)
        }
    }

    private nonisolated final class Growing: Sendable {
        let data: Data
        let startedUs = PartyClock.nowUs()
        let log = Mutex<[String]>([])
        init(_ data: Data) { self.data = data }
        func note(_ text: String) { log.withLock { if $0.count < 60 { $0.append("\((PartyClock.nowUs() - startedUs) / 1_000) \(text)") } } }
        var arrived: Int64 { min((PartyClock.nowUs() - startedUs) * 2, Int64(data.count)) }
    }

    private nonisolated static func readGrowing(_ url: URL, _ hint: AudioFileTypeID) -> String {
        guard let data = try? Data(contentsOf: url) else { return "no data" }
        let growing = Growing(data)
        let box = Unmanaged.passUnretained(growing).toOpaque()
        var file: AudioFileID?
        let opened = AudioFileOpenWithCallbacks(box, { context, position, wanted, buffer, actual in
            let growing = Unmanaged<Growing>.fromOpaque(context).takeUnretainedValue()
            let end = min(position + Int64(wanted), Int64(growing.data.count))
            if position + Int64(wanted) > growing.arrived { growing.note("waits for \(position)+\(wanted)") }
            while growing.arrived < end { usleep(5_000) }
            let count = max(0, Int(end - position))
            growing.data.withUnsafeBytes { raw in
                if count > 0, let base = raw.baseAddress { memcpy(buffer, base + Int(position), count) }
            }
            actual.pointee = UInt32(count)
            return noErr
        }, nil, { context in Int64(Unmanaged<Growing>.fromOpaque(context).takeUnretainedValue().data.count) }, nil, hint, &file)
        growing.note("opened \(opened)")
        guard let file else { return growing.log.withLock { $0.joined(separator: "\n") } }
        defer { AudioFileClose(file) }
        var ext: ExtAudioFileRef?
        growing.note("wrapped \(ExtAudioFileWrapAudioFileID(file, false, &ext))")
        guard let ext else { return growing.log.withLock { $0.joined(separator: "\n") } }
        defer { ExtAudioFileDispose(ext) }
        var native = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        growing.note("format \(ExtAudioFileGetProperty(ext, kExtAudioFileProperty_FileDataFormat, &size, &native)) rate \(native.mSampleRate)")
        var client = AudioStreamBasicDescription(mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM,
                                                 mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 8,
                                                 mFramesPerPacket: 1, mBytesPerFrame: 8, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
        growing.note("client \(ExtAudioFileSetProperty(ext, kExtAudioFileProperty_ClientDataFormat, size, &client))")
        var samples = [Float](repeating: 0, count: 2 * 4_096)
        func read(_ name: String) {
            var frames = UInt32(4_096)
            let status = samples.withUnsafeMutableBytes { raw in
                var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: UInt32(raw.count), mData: raw.baseAddress))
                return ExtAudioFileRead(ext, &frames, &list)
            }
            growing.note("\(name): \(status), \(frames) frames, first \(samples[0]) \(samples[200])")
        }
        read("start")
        growing.note("seek \(ExtAudioFileSeek(ext, 60 * 44_100))")
        read("at 60 s")
        read("on")
        growing.note("seek back \(ExtAudioFileSeek(ext, 30 * 44_100))")
        read("at 30 s")
        var length: Int64 = 0
        size = 8
        growing.note("length \(ExtAudioFileGetProperty(ext, kExtAudioFileProperty_FileLengthFrames, &size, &length)) \(length)")
        return "\(url.pathExtension), \(data.count) bytes at 2 MB/s\n" + growing.log.withLock { $0.joined(separator: "\n") }
    }

    /// The clock a source node's render block is given.
    func testProbeTheRenderClock() async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        try session.setActive(true)
        let engine = AVAudioEngine()
        nonisolated final class Box: Sendable { let log = Mutex<[String]>([]) }
        let box = Box()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let node = AVAudioSourceNode(format: format) { @Sendable silent, stamp, frames, _ in
            let now = mach_absolute_time()
            let host = stamp.pointee.mHostTime
            let flags = stamp.pointee.mFlags.rawValue
            let sample = stamp.pointee.mSampleTime
            box.log.withLock { if $0.count < 40 { $0.append("frames \(frames) flags \(flags) sample \(sample) host-now \(Int64(bitPattern: host &- now))") } }
            silent.pointee = true
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.start()
        try await Task.sleep(for: .seconds(1))
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        XCTFail("timebase \(base.numer)/\(base.denom) out latency \(session.outputLatency) io \(session.ioBufferDuration) rate \(session.sampleRate) node \(engine.outputNode.presentationLatency)\n"
            + box.log.withLock { $0.joined(separator: "\n") })
        engine.stop()
    }
}
