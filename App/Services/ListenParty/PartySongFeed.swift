import AudioToolbox
import AVFoundation
import Foundation
import PixlLibrary
import PixlNet
import Synchronization

/// One song on its way from the host: fetched once, from its first byte to its last, into a file. Whoever reads ahead of it
/// waits. Nothing is ever asked for twice, wherever the music jumps.
nonisolated final class PartyFetch: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private static let tries = 6
    /// Longer than the host needs to find a song before its first byte.
    private static let patience: TimeInterval = 45

    let url: URL
    let file: URL
    private let arrived = NSCondition()
    // Guarded by `arrived`.
    private var received: Int64 = 0
    private var total: Int64?
    private var failure: String?
    private var closed = false
    // Only touched on the session's queue, and before it starts.
    private var writer: FileHandle?
    private var attempt = 0
    private var session: URLSession?

    init(url: URL) throws {
        let folder = PartyFetch.folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(UUID().uuidString)
        FileManager.default.createFile(atPath: file.path, contents: nil)
        self.url = url
        self.file = file
        writer = try FileHandle(forWritingTo: file)
        super.init()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = PartyFetch.patience
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        ask()
    }

    static var folder: URL { FileManager.default.temporaryDirectory.appendingPathComponent("listen-party", isDirectory: true) }

    /// Bytes here so far, all there are (once known), and why it stopped.
    var progress: (received: Int64, total: Int64?, failure: String?) {
        arrived.withLock { (received, total, failure) }
    }

    /// Waits until the bytes before `end` are here, or the file is complete. False when they will not come.
    func wait(until end: Int64) -> Bool {
        arrived.lock()
        defer { arrived.unlock() }
        while true {
            if closed { return false }
            if received >= end { return true }
            if let total, received >= total { return true }
            if failure != nil { return false }
            arrived.wait()
        }
    }

    /// The whole length, once the host has said it.
    func waitForLength() -> Int64? {
        arrived.lock()
        defer { arrived.unlock() }
        while total == nil, failure == nil, !closed { arrived.wait() }
        return closed ? nil : total
    }

    func close() {
        arrived.lock()
        closed = true
        arrived.broadcast()
        arrived.unlock()
        session?.invalidateAndCancel()
        try? FileManager.default.removeItem(at: file)
    }

    private func ask() {
        var request = URLRequest(url: url)
        let have = arrived.withLock { received }
        if have > 0 { request.setValue("bytes=\(have)-", forHTTPHeaderField: "Range") }
        session?.dataTask(with: request).resume()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let have = arrived.withLock { received }
        guard let answer = response as? HTTPURLResponse, answer.statusCode == (have > 0 ? 206 : 200), answer.expectedContentLength > 0 else {
            completionHandler(.cancel)
            return
        }
        arrived.withLock {
            // The rest of another version of the song would be noise.
            if let total, total != have + answer.expectedContentLength { failure = "the song changed on the host" }
            total = have + answer.expectedContentLength
            arrived.broadcast()
        }
        completionHandler(arrived.withLock { failure } == nil ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        do {
            try writer?.write(contentsOf: data)
        } catch {
            arrived.withLock {
                failure = "no room on this iPhone"
                arrived.broadcast()
            }
            dataTask.cancel()
            return
        }
        arrived.withLock {
            received += Int64(data.count)
            arrived.broadcast()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let (isDone, isOver) = arrived.withLock { (total.map { received >= $0 } ?? false, closed || failure != nil) }
        if isDone || isOver {
            try? writer?.close()
            writer = nil
            session.finishTasksAndInvalidate()
            return
        }
        attempt += 1
        guard attempt < Self.tries else {
            let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
            arrived.withLock {
                failure = "the host answered \(status), \((error as NSError?)?.code ?? 0)"
                arrived.broadcast()
            }
            try? writer?.close()
            writer = nil
            session.finishTasksAndInvalidate()
            return
        }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.4 * Double(attempt)) { [weak self] in self?.ask() }
    }
}

/// Decodes one song into its `PartyReel`, always some seconds ahead of where the music is, on a thread of its own.
///
/// FLAC is read while it still arrives. Other files are opened once they are whole (they are small): their index may sit at
/// the end, and Opus in WebM has to be repackaged first (`OpusRemuxer`).
nonisolated final class PartySongFeed: @unchecked Sendable {
    /// How far ahead of the music it decodes, and what stays behind it for a step back.
    private static let aheadFrames: Int64 = 15 * 48_000
    private static let behindFrames: Int64 = 3 * 48_000

    let id: Int
    let reel = PartyReel()
    let fetch: PartyFetch
    private let mime: String
    /// Where the music is, or has to be.
    private let wantedFrame: @Sendable () -> Int64?
    private let state = Mutex(Shared())

    private struct Shared {
        var failure: String?
        var closed = false
        var kind = ""
    }

    init(id: Int, url: URL, mime: String, wantedFrame: @escaping @Sendable () -> Int64?) throws {
        self.id = id
        self.mime = mime
        self.wantedFrame = wantedFrame
        fetch = try PartyFetch(url: url)
        let thread = Thread { [weak self] in self?.run() }
        thread.name = "party-decode"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    var failure: String? { state.withLock { $0.failure } }
    /// How the file is read, for the details.
    var kind: String { state.withLock { $0.kind } }

    func close() {
        state.withLock { $0.closed = true }
        fetch.close()
    }

    /// The samples from `frame` on that a start needs.
    func isReady(at frame: Int64) -> Bool {
        let window = reel.window
        if let end = window.end, frame >= window.from, window.to == end { return true }
        return frame >= window.from && window.to >= frame + 48_000
    }

    private var isClosed: Bool { state.withLock { $0.closed } }

    private func run() {
        do {
            var reader = try open()
            defer { reader.close() }
            var isPlaced = false
            var ended = false
            while !isClosed {
                guard let wanted = wantedFrame() else {
                    // Not asked for just now (between two songs).
                    usleep(20_000)
                    continue
                }
                let window = reel.window
                let isAway = wanted < window.from || wanted > window.to + (ended ? 0 : Self.behindFrames)
                if !isPlaced || (isAway && !(ended && wanted >= window.from)) {
                    let from = max(0, wanted)
                    try reader.seek(to: from)
                    reel.restart(at: from)
                    isPlaced = true
                    ended = false
                    continue
                }
                if ended || window.to - wanted > Self.aheadFrames {
                    usleep(20_000)
                    continue
                }
                var frames = 0
                do {
                    frames = try reader.read { samples, count in
                        var done = 0
                        while done < count, !self.isClosed {
                            let took = self.reel.append(samples + 2 * done, frames: count - done,
                                                        keepFrom: (self.wantedFrame() ?? 0) - Self.behindFrames)
                            done += took
                            if took == 0 { usleep(10_000) }
                        }
                    }
                } catch let error as PartyDecodeFailure where !reader.isWhole && !isClosed {
                    // Read as it arrives it did not work out: once more from the whole file.
                    guard fetch.wait(until: .max), !isClosed else { throw error }
                    reader.close()
                    reader = try PartyWholeFileReader(fetch.file, mime: mime)
                    note(reader)
                    isPlaced = false
                    continue
                }
                if frames == 0 {
                    reel.finish()
                    ended = true
                }
            }
        } catch {
            if !isClosed {
                let why = fetch.progress.failure ?? (error as? PartyDecodeFailure)?.why ?? error.localizedDescription
                state.withLock { $0.failure = why }
            }
        }
    }

    private func note(_ reader: any PartySampleReader) { state.withLock { $0.kind = reader.kind } }

    private func open() throws -> any PartySampleReader {
        if mime == PartyMime.flac, let growing = try? PartyGrowingFileReader(fetch) {
            note(growing)
            return growing
        }
        guard fetch.wait(until: .max) else { throw PartyDecodeFailure(why: "the song did not arrive") }
        let whole = try PartyWholeFileReader(fetch.file, mime: mime)
        note(whole)
        return whole
    }
}

nonisolated struct PartyDecodeFailure: Error { let why: String }

/// Hands out a song's samples as interleaved stereo at 48 kHz.
nonisolated protocol PartySampleReader: AnyObject {
    var kind: String { get }
    var isWhole: Bool { get }
    /// - Parameter frame: at 48 kHz
    func seek(to frame: Int64) throws
    /// Decodes a little and gives it to `take`; returns how many frames, 0 at the end of the song.
    func read(_ take: (UnsafePointer<Float>, Int) -> Void) throws -> Int
    func close()
}

/// Core Audio reading a file that is still being fetched: its reads wait for the bytes.
nonisolated final class PartyGrowingFileReader: PartySampleReader {
    private static let frames = 4_096

    let kind = "flac as it arrives"
    let isWhole = false

    /// What the C callbacks see.
    private final class Source: @unchecked Sendable {
        let fetch: PartyFetch
        let handle: FileHandle
        let length: Int64

        init(_ fetch: PartyFetch, _ length: Int64) throws {
            self.fetch = fetch
            self.length = length
            handle = try FileHandle(forReadingFrom: fetch.file)
        }
    }

    private let source: Source
    private var file: AudioFileID?
    private var reader: ExtAudioFileRef?
    private var fileRate = 48_000.0
    private let buffer = UnsafeMutablePointer<Float>.allocate(capacity: 2 * PartyGrowingFileReader.frames)

    init(_ fetch: PartyFetch) throws {
        guard let length = fetch.waitForLength() else { throw PartyDecodeFailure(why: "the song did not arrive") }
        source = try Source(fetch, length)
        let context = Unmanaged.passUnretained(source).toOpaque()
        try check(AudioFileOpenWithCallbacks(context, { context, position, wanted, into, actual in
            let source = Unmanaged<Source>.fromOpaque(context).takeUnretainedValue()
            let end = min(position + Int64(wanted), source.length)
            actual.pointee = 0
            guard end > position else { return kAudioFileEndOfFileError }
            guard source.fetch.wait(until: end) else { return kAudioFileUnspecifiedError }
            let read = pread(source.handle.fileDescriptor, into, Int(end - position), off_t(position))
            guard read > 0 else { return kAudioFileUnspecifiedError }
            actual.pointee = UInt32(read)
            return noErr
        }, nil, { context in Unmanaged<Source>.fromOpaque(context).takeUnretainedValue().length }, nil, kAudioFileFLACType, &file), "open")
        guard let file else { throw PartyDecodeFailure(why: "open") }
        try check(ExtAudioFileWrapAudioFileID(file, false, &reader), "wrap")
        guard let reader else { throw PartyDecodeFailure(why: "wrap") }
        var native = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try check(ExtAudioFileGetProperty(reader, kExtAudioFileProperty_FileDataFormat, &size, &native), "format")
        guard native.mSampleRate > 0 else { throw PartyDecodeFailure(why: "no sample rate") }
        fileRate = native.mSampleRate
        var client = AudioStreamBasicDescription(
            mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
        try check(ExtAudioFileSetProperty(reader, kExtAudioFileProperty_ClientDataFormat, size, &client), "client format")
    }

    deinit {
        close()
        buffer.deallocate()
    }

    private func check(_ status: OSStatus, _ what: String) throws {
        if status != noErr { throw PartyDecodeFailure(why: "\(what) \(status)") }
    }

    func seek(to frame: Int64) throws {
        guard let reader else { throw PartyDecodeFailure(why: "closed") }
        try check(ExtAudioFileSeek(reader, Int64((Double(frame) * fileRate / 48_000).rounded())), "seek")
    }

    func read(_ take: (UnsafePointer<Float>, Int) -> Void) throws -> Int {
        guard let reader else { throw PartyDecodeFailure(why: "closed") }
        var frames = UInt32(Self.frames)
        var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: UInt32(8 * Self.frames), mData: buffer))
        try check(ExtAudioFileRead(reader, &frames, &list), "read")
        if frames > 0 { take(buffer, Int(frames)) }
        return Int(frames)
    }

    func close() {
        if let reader { ExtAudioFileDispose(reader) }
        reader = nil
        if let file { AudioFileClose(file) }
        file = nil
    }
}

/// A file that is all here, read with `AVAssetReader`: every format AVFoundation plays, exact to the sample.
nonisolated final class PartyWholeFileReader: PartySampleReader {
    let kind: String
    let isWhole = true
    private let asset: AVURLAsset
    private let track: AVAssetTrack
    private let scrap: URL?
    private var reader: AVAssetReader?
    private var output: AVAssetReaderTrackOutput?
    /// The first buffer may begin before the place that was asked for.
    private var from: Int64 = 0
    private var isFirst = true
    private var scratch: [Float] = []

    init(_ file: URL, mime: String) throws {
        var file = file
        var scrap: URL?
        if mime == PartyMime.webm {
            let output = try OpusRemuxer.remux(webm: Data(contentsOf: file, options: .mappedIfSafe))
            let mp4 = PartyFetch.folder.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
            try output.mp4.write(to: mp4)
            file = mp4
            scrap = mp4
        }
        self.scrap = scrap
        kind = mime == PartyMime.webm ? "opus, whole" : "\(mime), whole"
        // The file has no extension of its own: the host said what it is.
        var options: [String: Any] = [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        if scrap == nil, mime != PartyMime.unknown { options[AVURLAssetOverrideMIMETypeKey] = mime }
        let asset = AVURLAsset(url: file, options: options)
        self.asset = asset
        guard let track = PartyWholeFileReader.audioTrack(of: asset) else { throw PartyDecodeFailure(why: "no audio in the song") }
        self.track = track
    }

    /// Waits on this thread, which has nothing else to do.
    private static func audioTrack(of asset: AVURLAsset) -> AVAssetTrack? {
        final class Box: @unchecked Sendable { var track: AVAssetTrack? }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        asset.loadTracks(withMediaType: .audio) { tracks, _ in
            box.track = tracks?.first
            done.signal()
        }
        done.wait()
        return box.track
    }

    func seek(to frame: Int64) throws {
        reader?.cancelReading()
        let fresh = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
        ])
        output.alwaysCopiesSampleData = false
        guard fresh.canAdd(output) else { throw PartyDecodeFailure(why: "this song can't be decoded") }
        fresh.add(output)
        fresh.timeRange = CMTimeRange(start: CMTime(value: frame, timescale: 48_000), duration: .positiveInfinity)
        guard fresh.startReading() else { throw fresh.error ?? PartyDecodeFailure(why: "this song can't be decoded") }
        reader = fresh
        self.output = output
        from = frame
        isFirst = true
    }

    func read(_ take: (UnsafePointer<Float>, Int) -> Void) throws -> Int {
        guard let reader, let output else { throw PartyDecodeFailure(why: "closed") }
        while true {
            guard let buffer = output.copyNextSampleBuffer() else {
                if reader.status == .failed { throw reader.error ?? PartyDecodeFailure(why: "decoding stopped") }
                return 0
            }
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let floats = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
            guard floats >= 2 else { continue }
            if scratch.count < floats { scratch = [Float](repeating: 0, count: floats) }
            let status = scratch.withUnsafeMutableBytes { raw in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: floats * MemoryLayout<Float>.size, destination: raw.baseAddress!)
            }
            guard status == kCMBlockBufferNoErr else { throw PartyDecodeFailure(why: "decoding stopped") }
            var skip = 0
            if isFirst {
                let at = CMSampleBufferGetPresentationTimeStamp(buffer)
                if at.isNumeric { skip = max(0, Int(from - Int64((at.seconds * 48_000).rounded()))) }
                if skip >= floats / 2 { continue }
                isFirst = false
            }
            let frames = floats / 2 - skip
            scratch.withUnsafeBufferPointer { take($0.baseAddress! + 2 * skip, frames) }
            return frames
        }
    }

    func close() {
        reader?.cancelReading()
        reader = nil
        output = nil
        if let scrap { try? FileManager.default.removeItem(at: scrap) }
    }
}
