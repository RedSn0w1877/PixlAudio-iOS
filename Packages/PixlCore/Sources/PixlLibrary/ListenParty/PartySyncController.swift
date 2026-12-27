import Foundation

/// What the guest's player is doing at the moment it is asked.
public struct PartyPlayerSnapshot: Equatable, Sendable {
    /// The audio the player is on; nil when it holds nothing.
    public var key: String?
    /// The audio it goes on to by itself when `key` ends.
    public var nextKey: String?
    /// It has enough of `key` to start at once.
    public var ready: Bool
    /// Sound is moving (not merely asked to).
    public var playing: Bool
    public var posUs: Int64
    /// `key` could not be played.
    public var failed: Bool

    public init(key: String?, nextKey: String?, ready: Bool, playing: Bool, posUs: Int64, failed: Bool) {
        self.key = key
        self.nextKey = nextKey
        self.ready = ready
        self.playing = playing
        self.posUs = posUs
        self.failed = failed
    }
}

/// On this phone's clock: at `atUs` the player should be at `posUs`, moving at `ratePpm`.
public struct PartyLocalLine: Equatable, Sendable {
    public let posUs: Int64
    public let atUs: Int64
    public let ratePpm: Int64

    public init(posUs: Int64, atUs: Int64, ratePpm: Int64) {
        self.posUs = posUs
        self.atUs = atUs
        self.ratePpm = ratePpm
    }

    public func position(at localUs: Int64) -> Int64 {
        posUs &+ ((localUs &- atUs) &* ratePpm) / PartyTimeline.normalPpm
    }
}

/// What the guest's player must do now.
public enum PartyPlayerCommand: Equatable, Sendable {
    /// Get this audio ready around the position, silent and paused.
    case load(key: String, posUs: Int64)
    /// Be on the line as soon as possible: jump ahead a little and start exactly when the line gets there.
    case start(key: String, line: PartyLocalLine)
    case pause(key: String, posUs: Int64)
    /// A small change of speed that walks the last few milliseconds off without a jump.
    case rate(ppm: Int64)
    /// Silent while it finds its place, so nobody hears a second copy of the song running late.
    case audible(Bool)
}

/// Keeps a guest on the host's line. Called about ten times a second with a fresh `PartyPlayerSnapshot`.
///
/// Far off (more than `hardUs`) the player jumps: it starts again a moment ahead, and learns how late its own start was
/// so the next one lands closer. Near, it plays up to 1.5 % faster or slower until the difference is gone. The median of
/// five readings decides, never a single one.
public struct PartySyncController: Sendable {
    public static let readings = 5
    public static let hardUs: Int64 = 60_000
    public static let inSyncUs: Int64 = 15_000
    public static let trimFromUs: Int64 = 7_000
    public static let trimDoneUs: Int64 = 2_000
    /// 4 µs of difference per ppm: whatever is left is gone in about four seconds.
    public static let trimDivisor: Int64 = 4
    public static let maxTrimPpm: Int64 = 15_000
    public static let rateStepPpm: Int64 = 400
    public static let settleUs: Int64 = 700_000
    public static let startAgainUs: Int64 = 1_100_000
    public static let stuckUs: Int64 = 2_500_000
    public static let giveUpSilenceUs: Int64 = 6_000_000
    public static let reloadUs: Int64 = 15_000_000
    public static let switchUs: Int64 = 3_000_000
    public static let retryUs: Int64 = 2_000_000
    public static let maxFailures = 3
    public static let maxCompensationUs: Int64 = 400_000
    public static let pausedAwayUs: Int64 = 30_000
    public static let pauseAgainUs: Int64 = 500_000
    public static let earlyEndUs: Int64 = 1_500_000
    public static let lateEndUs: Int64 = 5_000_000

    private var loadingKey: String?
    private var loadedAtUs: Int64 = 0
    private var failures = 0
    private var startedAtUs: Int64 = 0
    private var started = false
    private var measuredSinceStart = false
    private var pausedSeq: Int64 = -1
    private var pausedAtUs: Int64 = 0
    private var audible = true
    /// The last start that was measured landed close enough to be heard: the next one may be heard from its first beat.
    private var trusted = false
    private var ratePpm: Int64 = 0
    private var trimming = false
    private var drifts: [Int64] = []

    /// What starts of this phone's player need to be ahead by; learned.
    public private(set) var startCompensationUs: Int64 = 0

    /// The last median difference, positive when this phone is ahead; nil while it finds its place.
    public private(set) var driftUs: Int64?

    public private(set) var status = PartyStatus.loading

    public init() {}

    /// Another party, or the player was rebuilt. What was learned about this phone's starts is kept.
    public mutating func reset() {
        loadingKey = nil
        failures = 0
        started = false
        pausedSeq = -1
        audible = true
        ratePpm = 0
        trimming = false
        drifts.removeAll()
        driftUs = nil
        status = .loading
    }

    /// - Parameters:
    ///   - offsetUs: the host's clock minus this phone's (`PartyClockSync.offsetUs`)
    ///   - durationMs: the current track's length, 0 when unknown
    ///   - nudgeUs: the listener's own correction: positive plays earlier
    public mutating func tick(
        nowUs: Int64, offsetUs: Int64?, timeline: PartyTimeline?, durationMs: Int64, nudgeUs: Int64, player: PartyPlayerSnapshot
    ) -> [PartyPlayerCommand] {
        var out: [PartyPlayerCommand] = []
        guard let offsetUs, let timeline else {
            forget()
            status = .loading
            if player.playing, let key = player.key { out.append(.pause(key: key, posUs: player.posUs)) }
            return out
        }
        let expected = timeline.position(at: nowUs &+ offsetUs)
        let target = max(expected &+ nudgeUs, 0)
        let key = timeline.key
        let endUs = durationMs * 1_000

        if player.key != key {
            // The song ran out here a moment before the host's word about the next one arrived: right where it should be.
            let wentOnByItself = loadingKey != nil && loadingKey != player.key && player.key != nil && timeline.playing
                && durationMs > 0 && expected >= endUs - Self.earlyEndUs && expected <= endUs + Self.lateEndUs
            if wentOnByItself { return out }
            if player.nextKey == key && (loadingKey != key || nowUs &- loadedAtUs <= Self.switchUs) {
                if loadingKey != key {
                    loadingKey = key
                    loadedAtUs = nowUs
                    failures = 0
                    forget()
                } else if started || !timeline.playing {
                    // Told to move on to the queued song already; the player has not got there yet.
                    return out
                }
            } else {
                forget()
                status = .loading
                if loadingKey != key { failures = 0 }
                if loadingKey != key || player.nextKey == key || nowUs &- loadedAtUs > Self.reloadUs {
                    out.append(load(key, target, nowUs))
                }
                return out
            }
        } else {
            if loadingKey != key {
                // It went on to this one by itself: keep playing, measure afresh.
                loadingKey = key
                failures = 0
                drifts.removeAll()
                started = player.playing
                startedAtUs = nowUs
                measuredSinceStart = true
            }
            if player.failed {
                forget()
                if failures >= Self.maxFailures {
                    status = .cannotPlay
                } else {
                    status = .loading
                    if nowUs &- loadedAtUs > Self.retryUs {
                        failures += 1
                        out.append(load(key, target, nowUs))
                    }
                }
                return out
            }
        }

        if !timeline.playing {
            forget()
            status = player.ready || player.nextKey == key ? .paused : .loading
            let again = player.playing && nowUs &- pausedAtUs > Self.pauseAgainUs
            if pausedSeq != timeline.seq || again {
                let away = player.posUs &- timeline.posUs
                if player.playing || player.key != key || away > Self.pausedAwayUs || away < -Self.pausedAwayUs {
                    out.append(.pause(key: key, posUs: timeline.posUs))
                }
                pausedSeq = timeline.seq
                pausedAtUs = nowUs
            }
            return out
        }
        pausedSeq = -1

        // Past the end: nothing to play until the host says what comes next.
        if durationMs > 0 && expected >= endUs && player.key == key { return out }

        if !started {
            let can = player.ready || player.nextKey == key
            status = can ? .catchingUp : .loading
            if can { out += start(key, target, timeline.ratePpm, nowUs) }
            return out
        }
        let sinceStart = nowUs &- startedAtUs
        if !player.playing {
            // Asked to start and still silent: out of data, or something else took the sound. Try again, not in a rush.
            drifts.removeAll()
            driftUs = nil
            if sinceStart > Self.stuckUs {
                status = player.ready ? .catchingUp : .loading
                if player.ready { out += start(key, target, timeline.ratePpm, nowUs) }
            }
            return out
        }
        if sinceStart < Self.settleUs { return out }

        drifts.append(player.posUs &- target)
        if drifts.count < Self.readings { return out }
        let drift = drifts.sorted()[Self.readings / 2]
        drifts.removeAll()
        driftUs = drift
        let distance = drift < 0 ? 0 &- drift : drift

        if distance > Self.hardUs {
            if !measuredSinceStart { learn(drift) }
            measuredSinceStart = true
            trusted = false
            status = .catchingUp
            if sinceStart > Self.startAgainUs {
                out += start(key, target, timeline.ratePpm, nowUs)
            } else if sinceStart > Self.giveUpSilenceUs {
                out += setAudible(true)
            }
            return out
        }
        if !measuredSinceStart { learn(drift) }
        measuredSinceStart = true
        trusted = true
        status = distance <= Self.inSyncUs ? .inSync : .catchingUp
        out += setAudible(true)
        trimming = trimming ? distance > Self.trimDoneUs : distance > Self.trimFromUs
        let trim = trimming ? min(max(-drift / Self.trimDivisor, -Self.maxTrimPpm), Self.maxTrimPpm) : 0
        let wanted = timeline.ratePpm + trim * timeline.ratePpm / PartyTimeline.normalPpm
        let change = wanted - ratePpm
        if change > Self.rateStepPpm || change < -Self.rateStepPpm || (trim == 0 && change != 0) {
            ratePpm = wanted
            out.append(.rate(ppm: wanted))
        }
        return out
    }

    private mutating func load(_ key: String, _ posUs: Int64, _ nowUs: Int64) -> PartyPlayerCommand {
        loadingKey = key
        loadedAtUs = nowUs
        return .load(key: key, posUs: posUs)
    }

    private mutating func start(_ key: String, _ targetUs: Int64, _ rate: Int64, _ nowUs: Int64) -> [PartyPlayerCommand] {
        var out: [PartyPlayerCommand] = []
        started = true
        startedAtUs = nowUs
        measuredSinceStart = false
        ratePpm = rate
        trimming = false
        drifts.removeAll()
        driftUs = nil
        if !trusted { out += setAudible(false) }
        out.append(.start(key: key, line: PartyLocalLine(posUs: targetUs &+ startCompensationUs, atUs: nowUs, ratePpm: rate)))
        return out
    }

    /// The first reading after a start says how late (or early) this phone's player really began.
    private mutating func learn(_ driftUs: Int64) {
        startCompensationUs = min(max(startCompensationUs &- driftUs, -Self.maxCompensationUs), Self.maxCompensationUs)
    }

    private mutating func setAudible(_ on: Bool) -> [PartyPlayerCommand] {
        if audible == on { return [] }
        audible = on
        return [.audible(on)]
    }

    private mutating func forget() {
        started = false
        trimming = false
        drifts.removeAll()
        driftUs = nil
    }
}
