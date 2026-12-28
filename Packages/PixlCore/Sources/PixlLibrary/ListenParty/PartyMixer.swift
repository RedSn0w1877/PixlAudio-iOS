import Foundation
import Synchronization

/// A stretch of one song as plain samples (stereo, 48 kHz), written by the thread that decodes and read by the one that plays.
///
/// It holds the last `capacity` frames. The writer never overwrites what is still wanted, so a player can step back or ahead
/// inside it at no cost: a correction needs no new data.
public final class PartyReel: @unchecked Sendable {
    /// The frames that can be read: `from..<to`. `end` is the song's length once the writer has reached it.
    public struct Window: Equatable, Sendable {
        public var from: Int64 = 0
        public var to: Int64 = 0
        public var end: Int64?
    }

    public let capacity: Int
    private let mask: Int64
    /// Interleaved. Written only outside `window`, so the lock is never held while samples are copied.
    fileprivate let samples: UnsafeMutablePointer<Float>
    private let state = Mutex(Window())

    /// - Parameter capacityBits: 20 = 1 048 576 frames, 21.8 s, 8 MB
    public init(capacityBits: Int = 20) {
        capacity = 1 << capacityBits
        mask = Int64(capacity - 1)
        samples = .allocate(capacity: 2 * capacity)
        samples.initialize(repeating: 0, count: 2 * capacity)
    }

    deinit { samples.deallocate() }

    public var window: Window { state.withLock { $0 } }

    /// The writer starts over at `frame`.
    public func restart(at frame: Int64) {
        state.withLock { $0 = Window(from: frame, to: frame, end: nil) }
    }

    /// Adds interleaved frames at the end. Frames before `keepFrom` may be overwritten. Returns how many fitted.
    public func append(_ source: UnsafePointer<Float>, frames: Int, keepFrom: Int64) -> Int {
        let (at, room) = state.withLock { window -> (Int64, Int) in
            let kept = min(max(window.from, keepFrom), window.to)
            let room = min(frames, capacity - Int(window.to - kept))
            window.from = max(window.from, window.to + Int64(room) - Int64(capacity))
            return (window.to, room)
        }
        guard room > 0 else { return 0 }
        let start = Int(at & mask)
        let first = min(room, capacity - start)
        (samples + 2 * start).update(from: source, count: 2 * first)
        if room > first { samples.update(from: source + 2 * first, count: 2 * (room - first)) }
        state.withLock { $0.to = at + Int64(room) }
        return room
    }

    /// The song ends where the writer is.
    public func finish() { state.withLock { $0.end = $0.to } }

    @inline(__always)
    fileprivate func index(_ frame: Int64) -> Int { 2 * Int(frame & mask) }
}

/// Plays a guest's song: it knows at which moment each sample it hands out will be heard, and hands out the one that belongs
/// there. A correction is a cross-fade of a few milliseconds or a hair more speed; the sound itself never stops for one.
///
/// `render` runs on the audio thread, everything else on any other. The lock is held for the length of one small buffer.
public final class PartyMixer: @unchecked Sendable {
    public static let sampleRate = 48_000.0
    /// 15 ms: too short to hear as a gap or an echo, long enough not to click.
    static let fadeFrames = 720
    /// 10 ms from silence to full and back.
    static let gainStep: Float = 1 / 480
    static let dryWarningFrames: Int64 = 600
    /// After running dry: this much has to be there before it goes on, or it would run dry again at once.
    static let refillFrames: Int64 = 24_000

    /// Where the music is, for `PartyPlayerSnapshot`.
    public struct Report: Equatable, Sendable {
        /// The reel that plays; 0 for none.
        public var id = 0
        public var isSounding = false
        /// The position at `atUs`, moving at `ratePpm` while it sounds.
        public var posUs: Int64 = 0
        public var atUs: Int64 = 0
        public var ratePpm: Int64 = PartyTimeline.normalPpm
        /// How often it ran out of samples, and how often it changed its place.
        public var dryRuns = 0
        public var jumps = 0

        public func position(at nowUs: Int64) -> Int64 {
            isSounding ? max(0, posUs &+ (nowUs &- atUs) * ratePpm / PartyTimeline.normalPpm) : posUs
        }
    }

    private struct Voice {
        var id: Int
        var reel: PartyReel
    }

    private struct State {
        var current: Voice?
        var next: Voice?
        /// Where to be: set by `start`, kept up while it plays so that it can find its place again after running dry.
        var line: PartyLocalLine?
        /// It has to get onto `line`.
        var wantsPlace = false
        var needsRefill = false
        var sounding = false
        var stopping = false
        /// In frames, and a fraction of one.
        var pos = 0.0
        var restUs: Int64 = 0
        var rate = 1.0
        var ratePpm = PartyTimeline.normalPpm
        var gain: Float = 0
        var audible = true
        /// What played before a jump, on its way out.
        var old: Voice?
        var oldPos = 0.0
        var fade = PartyMixer.fadeFrames
        var report = Report()
    }

    private let state = Mutex(State())

    public init() {}

    public var report: Report { state.withLock { $0.report } }

    /// The frame the decoder should work around: where the music is, or where it will have to be.
    public func wantedFrame(_ id: Int, nowUs: Int64) -> Int64? {
        state.withLock { s in
            if s.next?.id == id { return 0 }
            guard s.current?.id == id else { return nil }
            if s.wantsPlace, let line = s.line { return Self.frame(line.position(at: nowUs)) }
            return s.sounding ? Int64(s.pos) : Self.frame(s.restUs)
        }
    }

    private static func frame(_ us: Int64) -> Int64 { Int64(Double(max(us, 0)) * sampleRate / 1_000_000) }
    private static func micros(_ frames: Double) -> Int64 { Int64(frames * 1_000_000 / sampleRate) }

    // MARK: What it is told

    /// Another song, silent at `posUs`.
    public func load(_ reel: PartyReel, id: Int, posUs: Int64) {
        state.withLock { s in
            s.current = Voice(id: id, reel: reel)
            s.next = nil
            s.old = nil
            s.fade = Self.fadeFrames
            s.line = nil
            s.wantsPlace = false
            s.needsRefill = false
            s.sounding = false
            s.stopping = false
            s.gain = 0
            s.restUs = max(posUs, 0)
            s.report.id = id
            s.report.isSounding = false
            s.report.posUs = s.restUs
        }
    }

    /// The song that follows by itself; nil for none.
    public func follow(_ reel: PartyReel?, id: Int) {
        state.withLock { $0.next = reel.map { Voice(id: id, reel: $0) } }
    }

    /// Goes on to the following song now. False when there is none.
    public func skip() -> Bool {
        state.withLock { s in
            guard let next = s.next else { return false }
            s.old = s.sounding ? s.current : nil
            s.oldPos = s.pos
            s.fade = s.sounding ? 0 : Self.fadeFrames
            s.current = next
            s.next = nil
            s.sounding = false
            s.wantsPlace = false
            s.restUs = 0
            s.report.id = next.id
            s.report.isSounding = false
            s.report.posUs = 0
            return true
        }
    }

    /// Plays on `line`, at once if it plays already.
    public func start(_ line: PartyLocalLine) {
        state.withLock { s in
            s.line = line
            s.wantsPlace = true
            s.stopping = false
            s.ratePpm = line.ratePpm
            s.rate = Double(line.ratePpm) / 1_000_000
        }
    }

    public func pause(at posUs: Int64?) {
        state.withLock { s in
            s.wantsPlace = false
            s.line = nil
            if let posUs { s.restUs = max(posUs, 0) } else if s.sounding { s.restUs = Self.micros(s.pos) }
            if s.sounding { s.stopping = true }
            s.report.isSounding = false
            s.report.posUs = s.restUs
        }
    }

    public func setRate(ppm: Int64) {
        state.withLock { s in
            s.ratePpm = ppm
            s.rate = Double(ppm) / 1_000_000
        }
    }

    public func setAudible(_ on: Bool) { state.withLock { $0.audible = on } }

    // MARK: The audio thread

    /// Fills one buffer. `heardAtUs` is the moment its first frame reaches the listener's ear, on the clock of `start`'s line.
    /// Returns false when it is all silence.
    @discardableResult
    public func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int, heardAtUs: Int64) -> Bool {
        state.withLock { s in
            if s.wantsPlace { Self.takePlace(&s, frames, heardAtUs) }
            guard s.sounding, let voice = s.current else {
                left.update(repeating: 0, count: frames)
                right.update(repeating: 0, count: frames)
                if s.stopping { s.stopping = false }
                return false
            }
            Self.play(&s, voice, left, right, frames, heardAtUs)
            return true
        }
    }

    /// Goes to where the line is at this moment, if the samples are there.
    private static func takePlace(_ s: inout State, _ frames: Int, _ heardAtUs: Int64) {
        guard let voice = s.current, let line = s.line else { return }
        let target = Double(max(line.position(at: heardAtUs), 0)) * sampleRate / 1_000_000
        let window = voice.reel.window
        let least = Int64(target) + Int64(Double(frames) * s.rate) + 4 + (s.needsRefill || !s.sounding ? refillFrames : 0)
        guard Int64(target) >= window.from, least <= window.to || (window.end.map { Int64(target) < $0 } ?? false) else { return }
        if s.sounding {
            s.old = voice
            s.oldPos = s.pos
            s.fade = 0
            // The new place comes in under the old one, at the volume it had.
        } else if s.fade >= fadeFrames {
            s.old = nil
            s.gain = 0
        }
        s.pos = target
        s.sounding = true
        s.wantsPlace = false
        s.needsRefill = false
        s.report.jumps += 1
    }

    private static func play(_ s: inout State, _ first: Voice, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>,
                             _ frames: Int, _ heardAtUs: Int64) {
        var voice = first
        var window = voice.reel.window
        let oldWindow = s.old?.reel.window
        let isPlain = s.ratePpm == PartyTimeline.normalPpm
        if isPlain { s.pos = s.pos.rounded() }
        s.report.id = voice.id
        s.report.isSounding = !s.stopping
        if !s.stopping { s.report.posUs = micros(s.pos) }
        s.report.atUs = heardAtUs
        s.report.ratePpm = s.ratePpm
        // Still wanting a place here means its samples are not there yet, and what plays is the wrong part of the song.
        let goal: Float = s.audible && !s.stopping && !s.wantsPlace ? 1 : 0

        var i = 0
        while i < frames {
            // The song is over: on to the next one without a gap, or silence.
            if let end = window.end, s.pos >= Double(end) {
                let over = s.pos - Double(end)
                if let next = s.next, next.reel.window.to > Int64(frames) {
                    s.current = next
                    s.next = nil
                    s.pos = over
                    voice = next
                    window = next.reel.window
                    let nowUs = heardAtUs + micros(Double(i))
                    s.line = PartyLocalLine(posUs: micros(over), atUs: nowUs, ratePpm: s.ratePpm)
                    s.report.id = next.id
                    s.report.posUs = micros(over)
                    s.report.atUs = nowUs
                    continue
                }
                s.sounding = false
                s.restUs = micros(Double(end))
                s.report.isSounding = false
                s.report.posUs = s.restUs
                break
            }
            // Out of samples: it finds its place again on the line once there is enough.
            if isDry(window, s.pos) {
                window = voice.reel.window
                if isDry(window, s.pos) {
                    s.sounding = false
                    s.needsRefill = true
                    s.report.dryRuns += 1
                    s.report.isSounding = false
                    s.restUs = micros(s.pos)
                    s.report.posUs = s.restUs
                    if s.stopping { s.stopping = false } else { s.wantsPlace = s.line != nil }
                    break
                }
                continue
            }
            // About to run dry: quiet by then, so that it does not end in a click.
            let now = window.end == nil && Int64(s.pos) + dryWarningFrames >= window.to ? 0 : goal
            if s.gain < now { s.gain = min(now, s.gain + gainStep) } else if s.gain > now { s.gain = max(now, s.gain - gainStep) }
            if s.stopping, s.gain == 0 {
                s.sounding = false
                s.stopping = false
                break
            }
            var (l, r) = sample(voice.reel, window, s.pos, isPlain)
            if s.fade < fadeFrames {
                if let old = s.old, let oldWindow, Int64(s.oldPos) >= oldWindow.from, Int64(s.oldPos) + 3 < oldWindow.to {
                    let angle = Float(s.fade) / Float(fadeFrames) * .pi / 2
                    let (oldL, oldR) = sample(old.reel, oldWindow, s.oldPos, false)
                    let new = sin(angle), gone = cos(angle)
                    l = l * new + oldL * gone
                    r = r * new + oldR * gone
                    s.oldPos += s.rate
                }
                s.fade += 1
                if s.fade == fadeFrames { s.old = nil }
            }
            left[i] = l * s.gain
            right[i] = r * s.gain
            s.pos += s.rate
            i += 1
        }
        if i < frames {
            // A sudden end would click: the last few milliseconds that were written go down to nothing.
            let tail = min(i, 240)
            for k in 0..<tail {
                let gain = Float(k) / Float(tail)
                left[i - 1 - k] *= gain
                right[i - 1 - k] *= gain
            }
            (left + i).update(repeating: 0, count: frames - i)
            (right + i).update(repeating: 0, count: frames - i)
        }
        // Where the line is now, corrections included: what it goes back to after running dry.
        if s.sounding, !s.stopping, !s.wantsPlace, s.line != nil {
            s.line = PartyLocalLine(posUs: micros(s.pos), atUs: heardAtUs + micros(Double(frames)), ratePpm: s.ratePpm)
        }
    }

    /// Nothing to play at `pos`: not decoded yet, or the writer went somewhere else.
    @inline(__always)
    private static func isDry(_ window: PartyReel.Window, _ pos: Double) -> Bool {
        let at = Int64(pos)
        return at < window.from || (window.end == nil && at + 3 >= window.to)
    }

    /// The sound at `pos`, between two samples when it falls there (4-point Hermite).
    @inline(__always)
    private static func sample(_ reel: PartyReel, _ window: PartyReel.Window, _ pos: Double, _ isPlain: Bool) -> (Float, Float) {
        let whole = Int64(pos)
        let samples = reel.samples
        let b = reel.index(whole)
        if isPlain { return (samples[b], samples[b + 1]) }
        let t = Float(pos - Double(whole))
        let last = window.to - 1
        let a = reel.index(max(whole - 1, window.from)), c = reel.index(min(whole + 1, last)), d = reel.index(min(whole + 2, last))
        return (hermite(samples[a], samples[b], samples[c], samples[d], t),
                hermite(samples[a + 1], samples[b + 1], samples[c + 1], samples[d + 1], t))
    }

    @inline(__always)
    private static func hermite(_ a: Float, _ b: Float, _ c: Float, _ d: Float, _ t: Float) -> Float {
        let slope = (c - a) * 0.5
        let next = (d - b) * 0.5
        let gap = b - c
        let bend = slope + gap
        let curve = bend + gap + next
        return ((curve * t - (bend + curve)) * t + slope) * t + b
    }
}
