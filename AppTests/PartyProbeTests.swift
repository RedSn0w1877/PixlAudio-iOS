import AVFoundation
import PixlLibrary
import Synchronization
import XCTest
@testable import PixlAudio

/// Temporary: numbers this repo has no other way to get. How long AVPlayer needs for one correction on a song that is still
/// arriving, what AVAssetReader makes of an AAC file without an edit list (YouTube's), and the clock of a render block.
@MainActor
final class PartyProbeTests: XCTestCase {
    private func song(_ ext: String, seconds: Int, noise: Float) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(UUID().uuidString).\(ext)")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let settings: [String: Any] = ext == "flac"
            ? [AVFormatIDKey: kAudioFormatFLAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]
            : [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 44_100))
        buffer.frameLength = 44_100
        var state: UInt64 = 1
        for _ in 0..<seconds {
            for c in 0..<2 {
                let lane = try XCTUnwrap(buffer.floatChannelData)[c]
                for i in 0..<44_100 {
                    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                    lane[i] = noise * (Float(state >> 40) / Float(1 << 24) - 0.5) + (i < 220 ? 0.8 * sin(Float(i) * 0.3) : 0)
                }
            }
            try file.write(from: buffer)
        }
        return url
    }

    /// The host's file at the speed the host gets it itself.
    private nonisolated struct SlowAudio: PartyAudioSource {
        let file: PartyFileAudio
        let startedUs = PartyClock.nowUs()
        let bytesPerSecond: Int64
        private func arrived() -> Int64 { (PartyClock.nowUs() - startedUs) * bytesPerSecond / 1_000_000 }
        @concurrent func info() async throws -> (length: Int64, mime: String) { try await file.info() }
        @concurrent func read(from offset: Int64, upTo end: Int64) async throws -> Data {
            while arrived() <= offset { try await Task.sleep(for: .milliseconds(20)) }
            return try await file.read(from: offset, upTo: min(end, arrived()))
        }
    }

    private nonisolated final class Box: Sendable { let port = Mutex<UInt16?>(nil) }

    func testProbeAJumpOnAVPlayer() async throws {
        try AVAudioSession.sharedInstance().setCategory(.playback)
        try AVAudioSession.sharedInstance().setActive(true)
        var said: [String] = []
        for (ext, mime, speed) in [("flac", PartyMime.flac, 900_000), ("flac", PartyMime.flac, 1_000_000_000), ("m4a", PartyMime.mp4, 1_000_000_000)] as [(String, String, Int64)] {
            let slow = SlowAudio(file: PartyFileAudio(url: try song(ext, seconds: 240, noise: 0.05)), bytesPerSecond: speed)
            let host = PartyHost(partyId: "p", hostName: "H", hostPlatform: "ios", inviteCode: "invite42", newToken: { PartyNetwork.secret(32) })
            let box = Box()
            let server = PartyServer(host: host, advertisedName: nil, clockUs: PartyClock.nowUs, audio: { _ in slow },
                                     onEvent: { event in if case .ready(let number) = event { box.port.withLock { $0 = number } } })
            server.start()
            defer { server.close() }
            _ = await waitUntil(timeout: 10) { box.port.withLock { $0 } != nil }
            let track = PartyTrack(key: "a", title: "A", artist: "", album: "", artURL: "", durationMs: 240_000, mime: mime)
            server.run { $0.setTracks(track, next: nil) }
            let port = try XCTUnwrap(box.port.withLock { $0 })
            let client = PartyClient(endpoint: .hostPort(host: .ipv4(.loopback), port: .init(rawValue: port) ?? .any),
                                     guest: PartyGuest(guestId: "g", name: "G", platform: "ios", inviteCode: "invite42"), onChanged: {})
            client.start()
            defer { client.leave() }
            _ = await waitUntil(timeout: 10) { client.snapshot.track != nil }
            let url = try XCTUnwrap(client.snapshot.url(for: track))
            let player = AVPlayer(playerItem: AVPlayerItem(asset: AVURLAsset(url: url)))
            player.automaticallyWaitsToMinimizeStalling = false
            defer { player.replaceCurrentItem(with: nil) }
            let began = PartyClock.nowUs()
            _ = await waitUntil(timeout: 30) { player.currentItem?.status != .unknown }
            var line = "\(ext) at \(speed / 1_000) kB/s: item \(player.currentItem?.status.rawValue ?? -1) after \((PartyClock.nowUs() - began) / 1_000) ms; jumps"
            for jump in 0..<6 {
                let at = PartyClock.nowUs()
                player.pause()
                let target = CMTime(value: CMTimeValue(30_000 + (at - began) / 1_000 + Int64(jump) * 50), timescale: 1_000)
                let isThere = await player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
                let sought = PartyClock.nowUs()
                player.play()
                let from = player.currentTime().seconds
                let plays = await waitUntil(timeout: 20) { player.timeControlStatus == .playing && player.currentTime().seconds > from + 0.02 }
                line += " [seek \(isThere) \((sought - at) / 1_000) ms, sound \(plays) \((PartyClock.nowUs() - at) / 1_000) ms]"
                try await Task.sleep(for: .milliseconds(1_500))
            }
            said.append(line)
        }
        XCTFail(said.joined(separator: "\n"))
    }

    func testProbeAACWithoutAnEditList() async throws {
        let marked = try song("m4a", seconds: 20, noise: 0)
        var bytes = try Data(contentsOf: marked)
        var said: [String] = []
        for patched in [false, true] {
            if patched {
                for (name, other) in [("edts", "free"), ("iTunSMPB", "iTunXXXX")] {
                    while let place = bytes.range(of: Data(name.utf8)) {
                        bytes.replaceSubrange(place, with: Data(other.utf8))
                        said.append("cut \(name)")
                    }
                }
            }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(UUID().uuidString).m4a")
            defer { try? FileManager.default.removeItem(at: file) }
            try bytes.write(to: file)
            let asset = AVURLAsset(url: file, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            let tracks = try await asset.loadTracks(withMediaType: .audio)
            let track = try XCTUnwrap(tracks.first)
            let range = try await track.load(.timeRange)
            for from in [0.0, 5.3] {
                let reader = try AVAssetReader(asset: asset)
                let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
                    AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false,
                    AVLinearPCMIsNonInterleaved: false, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
                ])
                reader.add(output)
                reader.timeRange = CMTimeRange(start: CMTime(seconds: from, preferredTimescale: 48_000), duration: .positiveInfinity)
                reader.startReading()
                var first: Double?, tick: Double?
                while tick == nil, let buffer = output.copyNextSampleBuffer() {
                    let at = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
                    if first == nil { first = at }
                    guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
                    var samples = [Float](repeating: 0, count: CMBlockBufferGetDataLength(block) / 4)
                    let size = samples.count * 4
                    _ = samples.withUnsafeMutableBytes { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: size, destination: $0.baseAddress!) }
                    if let i = samples.firstIndex(where: { abs($0) > 0.25 }) { tick = at + Double(i / 2) / 48_000 }
                }
                said.append("edit list \(!patched), from \(from): track \(range.start.seconds)+\(range.duration.seconds), first buffer \(first ?? -1), first tick \(tick ?? -1)")
            }
        }
        XCTFail(said.joined(separator: "\n"))
    }

    func testProbeTheRenderClock() async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        try session.setActive(true)
        let engine = AVAudioEngine()
        nonisolated final class Log: Sendable { let lines = Mutex<[String]>([]) }
        let log = Log()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let node = AVAudioSourceNode(format: format) { @Sendable silent, stamp, frames, _ in
            let ahead = PartyClock.uptimeUs(ticks: stamp.pointee.mHostTime) - PartyClock.uptimeUs()
            let sample = stamp.pointee.mSampleTime
            let flags = stamp.pointee.mFlags.rawValue
            log.lines.withLock { if $0.count < 30 { $0.append("frames \(frames) flags \(flags) sample \(sample) leaves in \(ahead) us") } }
            silent.pointee = true
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.start()
        try await Task.sleep(for: .seconds(1))
        XCTFail("latency \(session.outputLatency) io \(session.ioBufferDuration) rate \(session.sampleRate) node \(engine.outputNode.presentationLatency)\n"
            + log.lines.withLock { $0.joined(separator: "\n") })
        engine.stop()
    }
}
