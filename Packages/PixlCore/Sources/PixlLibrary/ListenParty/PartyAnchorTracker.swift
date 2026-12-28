import Foundation

/// Turns the host player's position readings into `PartyTimeline`s worth sending.
///
/// Every move of the line is a correction every guest has to make, so a reading that wobbles, or that wanders for a second
/// after a start, must not move it: while the music simply goes on the line moves to the median of nine readings, and only
/// when that is `movedUs` away. Otherwise the same line is repeated every two seconds. A pause, a new song or another speed
/// goes out at once, a seek with the second reading that shows it.
public struct PartyAnchorTracker: Sendable {
    public static let window = 9
    public static let movedUs: Int64 = 6_000
    public static let jumpUs: Int64 = 80_000
    public static let jumpReadings = 8
    public static let seekUs: Int64 = 400_000
    public static let seekReadings = 2
    public static let pausedJumpUs: Int64 = 20_000
    public static let resendUs: Int64 = 2_000_000

    private var seq: Int64 = 0
    private var sentAtUs: Int64 = 0
    private var awayFor = 0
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
            // One odd reading right around a buffer change is not a seek. A small distance has to last longer than a big one.
            awayFor += 1
            if awayFor >= (distance > Self.seekUs ? Self.seekReadings : Self.jumpReadings) { return send(key, true, pos, nowUs, ratePpm) }
            return nil
        }
        awayFor = 0
        residuals.append(off)
        if residuals.count < Self.window { return nil }
        let middle = residuals.sorted()[Self.window / 2]
        residuals.removeAll()
        let moved = middle > Self.movedUs || middle < -Self.movedUs
        if !moved && nowUs &- sentAtUs < Self.resendUs { return nil }
        // Said again unmoved: adding what is within the wobble each time would let the line wander.
        return send(key, true, max(line.position(at: nowUs) &+ (moved ? middle : 0), 0), nowUs, ratePpm)
    }

    /// Nothing plays any more (the queue was emptied).
    public mutating func clear() {
        current = nil
        awayFor = 0
        residuals.removeAll()
    }

    private mutating func send(_ key: String, _ playing: Bool, _ posUs: Int64, _ nowUs: Int64, _ ratePpm: Int64) -> PartyTimeline {
        seq += 1
        sentAtUs = nowUs
        awayFor = 0
        residuals.removeAll()
        let line = PartyTimeline(seq: seq, key: key, playing: playing, posUs: posUs, atUs: nowUs, ratePpm: ratePpm)
        current = line
        return line
    }
}
