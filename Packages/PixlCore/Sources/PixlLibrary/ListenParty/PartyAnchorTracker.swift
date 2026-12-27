import Foundation

/// Turns the host player's position readings into `PartyTimeline`s worth sending.
///
/// A reading wobbles by a few milliseconds, so while the music simply goes on the line is only moved to the median of
/// nine readings, and only sent again when it moved or is two seconds old. A pause, a new song, another speed or a jump
/// goes out at once.
public struct PartyAnchorTracker: Sendable {
    public static let window = 9
    public static let movedUs: Int64 = 3_000
    public static let jumpUs: Int64 = 60_000
    public static let sureJumpUs: Int64 = 300_000
    public static let pausedJumpUs: Int64 = 20_000
    public static let resendUs: Int64 = 2_000_000

    private var seq: Int64 = 0
    private var sentAtUs: Int64 = 0
    private var pendingJump = false
    private var residuals: [Int64] = []

    public private(set) var current: PartyTimeline?

    public init() {}

    /// A reading taken at `nowUs`. Returns the line to send, or nil when what the guests have is still right.
    public mutating func sample(key: String, playing: Bool, posUs: Int64, nowUs: Int64, ratePpm: Int64) -> PartyTimeline? {
        let pos = max(posUs, 0)
        guard let line = current, line.key == key, line.playing == playing, line.ratePpm == ratePpm else {
            return send(key, playing, pos, nowUs, ratePpm)
        }
        let off = pos &- line.position(at: nowUs)
        let distance = off < 0 ? 0 &- off : off
        if !playing {
            if distance > Self.pausedJumpUs || nowUs &- sentAtUs >= Self.resendUs { return send(key, false, pos, nowUs, ratePpm) }
            return nil
        }
        if distance > Self.jumpUs {
            // One odd reading right around a buffer change is not a seek; two are, and a big one always is.
            if distance > Self.sureJumpUs || pendingJump { return send(key, true, pos, nowUs, ratePpm) }
            pendingJump = true
            return nil
        }
        pendingJump = false
        residuals.append(off)
        if residuals.count < Self.window { return nil }
        let middle = residuals.sorted()[Self.window / 2]
        residuals.removeAll()
        let moved = middle > Self.movedUs || middle < -Self.movedUs
        if !moved && nowUs &- sentAtUs < Self.resendUs { return nil }
        return send(key, true, max(line.position(at: nowUs) &+ middle, 0), nowUs, ratePpm)
    }

    /// Nothing plays any more (the queue was emptied).
    public mutating func clear() {
        current = nil
        pendingJump = false
        residuals.removeAll()
    }

    private mutating func send(_ key: String, _ playing: Bool, _ posUs: Int64, _ nowUs: Int64, _ ratePpm: Int64) -> PartyTimeline {
        seq += 1
        sentAtUs = nowUs
        pendingJump = false
        residuals.removeAll()
        let line = PartyTimeline(seq: seq, key: key, playing: playing, posUs: posUs, atUs: nowUs, ratePpm: ratePpm)
        current = line
        return line
    }
}
