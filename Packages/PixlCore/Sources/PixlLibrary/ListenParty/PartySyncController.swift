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
    /// Be on the line as soon as possible: a player that has to stop for it jumps ahead a little and starts when the line
    /// gets there.
    case start(key: String, line: PartyLocalLine)
    case pause(key: String, posUs: Int64)
    /// A small change of speed that walks the last few milliseconds off without a jump.
    case rate(ppm: Int64)
    /// Silent while it finds its place, so nobody hears a second copy of the song running late.
    case audible(Bool)
}

/// Why the music was put in a new place; for the details a listener can send.
public enum PartyStartReason: String, Sendable {
    /// The first time on this song, or after a pause.
    case place
    /// The host moved to another place in the song.
    case seek
    /// Too far from the host to walk back.
    case drift
    /// It was told to play and nothing was heard.
    case silent
}

/// Something the controller did, for the details a listener can send: what, when, and the difference it saw.
public struct PartySyncNote: Equatable, Sendable {
    public let atUs: Int64
    public let what: String
    public let driftUs: Int64
}

/// Keeps a guest on the host's line. Called about ten times a second with a fresh `PartyPlayerSnapshot`.
///
/// The music comes first: once it is heard it is not muted or stopped for a small difference. Up to `Tuning.jumpUs` is walked
/// off by playing a little faster or slower, one steady change of speed at a time; only more than that is a jump, and each
/// jump makes the next one wait longer. A player's own word about its position is not believed right after a start, when it is
/// often wrong, but only once two looks at it agree.
public struct PartySyncController: Sendable {
    public static let readings = 5
    public static let agreeUs: Int64 = 12_000
    public static let believeAfterUs: Int64 = 4_000_000
    public static let inSyncUs: Int64 = 30_000
    public static let stillInSyncUs: Int64 = 45_000
    /// 4 µs of difference per ppm: whatever is left is gone in about four seconds.
    public static let trimDivisor: Int64 = 4
    public static let trimStepPpm: Int64 = 1_000
    public static let seekUs: Int64 = 250_000
    /// A move of the host's line that is worth a note.
    public static let movedLineUs: Int64 = 3_000
    public static let shortSilenceUs: Int64 = 800_000
    public static let stuckUs: Int64 = 3_000_000
    public static let maxSilentTries = 3
    public static let mutedAtMostUs: Int64 = 6_000_000
    public static let maxWaitUs: Int64 = 60_000_000
    public static let forgivenAfterUs: Int64 = 30_000_000
    public static let reloadUs: Int64 = 15_000_000
    public static let switchUs: Int64 = 3_000_000
    public static let retryUs: Int64 = 2_000_000
    public static let maxFailures = 3
    public static let maxCompensationUs: Int64 = 400_000
    public static let pausedAwayUs: Int64 = 30_000
    public static let pauseAgainUs: Int64 = 500_000
    public static let earlyEndUs: Int64 = 1_500_000
    public static let lateEndUs: Int64 = 5_000_000
    public static let maxNotes = 40

    /// What a correction costs decides when one is worth it.
    private struct Tuning: Sendable {
        /// After sound begins, before its position means anything.
        let settleUs: Int64
        let jumpUs: Int64
        let trimFromUs: Int64
        let trimDoneUs: Int64
        let maxTrimPpm: Int64
        let firstWaitUs: Int64
    }

    private let tuning: Tuning
    private let learns: Bool

    private var loadingKey: String?
    private var loadedAtUs: Int64 = 0
    private var failures = 0
    private var startedAtUs: Int64 = 0
    private var started = false
    private var measuredSinceStart = false
    private var pausedSeq: Int64 = -1
    private var pausedAtUs: Int64 = 0
    private var ratePpm: Int64 = 0

    /// Since when sound is moving; nil while it is not.
    private var soundSinceUs: Int64?
    private var silentSinceUs: Int64 = 0
    /// It ran dry (or was interrupted) in the middle: where it goes on is no fault of a correction.
    private var ranDry = false
    private var silentTries = 0

    private var audible = true
    private var mutedAtUs: Int64 = 0
    /// The last start that was measured landed close enough: the next one may be heard from its first beat.
    private var trusted = false

    /// No jump before this moment, and how long the one after the next has to wait.
    private var calmUntilUs: Int64 = 0
    private var waitUs: Int64
    private var syncedSinceUs: Int64?

    private var trimPpm: Int64 = 0
    private var lastMiddleUs: Int64?
    private var lastLine: PartyTimeline?
    private var lastNudgeUs: Int64 = 0
    private var drifts: [Int64] = []

    /// What starts of this phone's player need to be ahead by; learned.
    public private(set) var startCompensationUs: Int64 = 0

    /// The last median difference, positive when this phone is ahead; nil while it finds its place.
    public private(set) var driftUs: Int64?

    public private(set) var status = PartyStatus.loading

    /// Starts so far, the first one of each song included.
    public private(set) var starts = 0

    /// How often the sound stopped by itself.
    public private(set) var gaps = 0

    /// The last `maxNotes` things it did, oldest first.
    public private(set) var notes: [PartySyncNote] = []

    /// - Parameter seamless: the player can change place and speed without a break in the sound, so small differences are
    ///   worth correcting
    public init(seamless: Bool = false) {
        tuning = seamless
            ? Tuning(settleUs: 200_000, jumpUs: 60_000, trimFromUs: 8_000, trimDoneUs: 2_000, maxTrimPpm: 10_000, firstWaitUs: 1_000_000)
            : Tuning(settleUs: 700_000, jumpUs: 90_000, trimFromUs: 15_000, trimDoneUs: 5_000, maxTrimPpm: 12_000, firstWaitUs: 4_000_000)
        learns = !seamless
        waitUs = tuning.firstWaitUs
    }

    /// Another party: like `reset`, and what was counted and noted is of the party before.
    public mutating func newParty() {
        reset()
        starts = 0
        gaps = 0
        notes = []
    }

    /// The player goes on after it was put aside. What was learned about this phone's starts is kept.
    public mutating func reset() {
        loadingKey = nil
        failures = 0
        forget()
        pausedSeq = -1
        audible = true
        ratePpm = 0
        lastLine = nil
        calmUntilUs = 0
        waitUs = tuning.firstWaitUs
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
        let hostUs = nowUs &+ offsetUs
        let expected = timeline.position(at: hostUs)
        let target = max(expected &+ nudgeUs, 0)
        let key = timeline.key
        let endUs = durationMs * 1_000
        let before = lastLine
        lastLine = timeline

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
                forget()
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

        if nudgeUs != lastNudgeUs {
            // The listener is listening for the difference: no waiting.
            lastNudgeUs = nudgeUs
            calm()
        }
        if !started {
            let can = player.ready || player.nextKey == key
            status = can ? .catchingUp : .loading
            if can {
                calm()
                out += start(key, target, timeline.ratePpm, nowUs, .place, 0)
            }
            return out
        }
        if let before, before != timeline, before.key == key, before.playing {
            let moved = expected &- before.position(at: hostUs)
            if moved > Self.seekUs || moved < -Self.seekUs {
                calm()
                status = .catchingUp
                out += start(key, target, timeline.ratePpm, nowUs, .seek, moved)
                return out
            }
            if moved > Self.movedLineUs || moved < -Self.movedLineUs { note(nowUs, "line", moved) }
        }

        if !player.playing {
            if soundSinceUs != nil {
                soundSinceUs = nil
                silentSinceUs = nowUs
                ranDry = true
                gaps += 1
                forgetReadings()
                note(nowUs, "dry", 0)
            }
            // Asked to play and silent: out of data, or something else took the sound. It may well go on by itself, and a new
            // start would make it fetch all over again: each one is given longer than the last.
            let silent = nowUs &- max(startedAtUs, silentSinceUs)
            if silent > Self.shortSilenceUs { status = player.ready ? .catchingUp : .loading }
            if player.ready && silent > Self.stuckUs << Int64(min(silentTries, Self.maxSilentTries)) {
                silentTries += 1
                out += start(key, target, timeline.ratePpm, nowUs, .silent, 0)
            }
            return out
        }
        guard let since = soundSinceUs else {
            soundSinceUs = nowUs
            forgetReadings()
            if ranDry { calm() }
            ranDry = false
            return out
        }
        if nowUs &- since < tuning.settleUs { return out }

        drifts.append(player.posUs &- target)
        if drifts.count < Self.readings { return out }
        let drift = drifts.sorted()[Self.readings / 2]
        drifts.removeAll()
        let last = lastMiddleUs
        lastMiddleUs = drift
        driftUs = drift
        let agrees = last.map { drift &- $0 <= Self.agreeUs && drift &- $0 >= -Self.agreeUs } ?? false
        // Its position still wanders, as it does right after a start.
        if !agrees && nowUs &- since < Self.believeAfterUs { return out }
        silentTries = 0

        if !measuredSinceStart && learns { learn(drift) }
        let first = !measuredSinceStart
        measuredSinceStart = true
        let distance = drift < 0 ? 0 &- drift : drift
        if first { trusted = distance <= tuning.jumpUs }

        if distance > tuning.jumpUs {
            syncedSinceUs = nil
            status = .catchingUp
            if nowUs >= calmUntilUs {
                // Not heard yet, it may try again soon; heard, every jump makes the next one rarer.
                calmUntilUs = nowUs &+ (audible ? waitUs : 0)
                if audible { waitUs = min(waitUs * 2, Self.maxWaitUs) }
                out += start(key, target, timeline.ratePpm, nowUs, .drift, drift)
                return out
            }
            if nowUs &- mutedAtUs > Self.mutedAtMostUs { out += setAudible(true, nowUs) }
        } else {
            out += setAudible(true, nowUs)
            let near = distance <= Self.inSyncUs || (status == .inSync && distance <= Self.stillInSyncUs)
            status = near ? .inSync : .catchingUp
            if let synced = syncedSinceUs {
                if nowUs &- synced > Self.forgivenAfterUs { waitUs = tuning.firstWaitUs }
            } else {
                syncedSinceUs = nowUs
            }
        }
        trim(drift, distance)
        let wanted = timeline.ratePpm + trimPpm * timeline.ratePpm / PartyTimeline.normalPpm
        if wanted != ratePpm {
            ratePpm = wanted
            out.append(.rate(ppm: wanted))
            note(nowUs, "rate \(trimPpm)", drift)
        }
        return out
    }

    /// One steady change of speed until the difference is gone, not a new one with every look.
    private mutating func trim(_ drift: Int64, _ distance: Int64) {
        let most = tuning.maxTrimPpm / Self.trimStepPpm
        let steps = min(max((0 &- drift) / Self.trimDivisor / Self.trimStepPpm, -most), most)
        let fresh = steps == 0 ? (drift < 0 ? Self.trimStepPpm : -Self.trimStepPpm) : steps * Self.trimStepPpm
        if trimPpm == 0 {
            if distance > tuning.trimFromUs { trimPpm = fresh }
            return
        }
        let passed = (drift > 0) == (trimPpm > 0)
        if distance <= tuning.trimDoneUs {
            trimPpm = 0
        } else if passed {
            trimPpm = distance > tuning.trimFromUs ? fresh : 0
        } else if abs(fresh) >= 2 * abs(trimPpm) {
            trimPpm = fresh
        }
    }

    private mutating func load(_ key: String, _ posUs: Int64, _ nowUs: Int64) -> PartyPlayerCommand {
        loadingKey = key
        loadedAtUs = nowUs
        note(nowUs, "load", 0)
        return .load(key: key, posUs: posUs)
    }

    private mutating func start(_ key: String, _ targetUs: Int64, _ rate: Int64, _ nowUs: Int64, _ why: PartyStartReason,
                                _ driftUs: Int64) -> [PartyPlayerCommand] {
        var out: [PartyPlayerCommand] = []
        started = true
        starts += 1
        startedAtUs = nowUs
        soundSinceUs = nil
        ranDry = false
        measuredSinceStart = false
        ratePpm = rate
        forgetReadings()
        // Out of time by an unknown amount at first: better silent for a moment. What is heard already stays heard.
        if why == .place && !trusted { out += setAudible(false, nowUs) }
        note(nowUs, why.rawValue, driftUs)
        out.append(.start(key: key, line: PartyLocalLine(posUs: targetUs &+ startCompensationUs, atUs: nowUs, ratePpm: rate)))
        return out
    }

    /// The first believable reading after a start says how late (or early) this phone's player really began.
    private mutating func learn(_ driftUs: Int64) {
        startCompensationUs = min(max(startCompensationUs &- driftUs, -Self.maxCompensationUs), Self.maxCompensationUs)
    }

    private mutating func setAudible(_ on: Bool, _ nowUs: Int64) -> [PartyPlayerCommand] {
        if audible == on { return [] }
        audible = on
        if !on { mutedAtUs = nowUs }
        return [.audible(on)]
    }

    private mutating func calm() {
        calmUntilUs = 0
        waitUs = tuning.firstWaitUs
    }

    private mutating func forgetReadings() {
        drifts.removeAll()
        lastMiddleUs = nil
        driftUs = nil
        trimPpm = 0
        syncedSinceUs = nil
    }

    private mutating func forget() {
        started = false
        soundSinceUs = nil
        silentSinceUs = 0
        silentTries = 0
        ranDry = false
        forgetReadings()
    }

    private mutating func note(_ atUs: Int64, _ what: String, _ driftUs: Int64) {
        if notes.count == Self.maxNotes { notes.removeFirst() }
        notes.append(PartySyncNote(atUs: atUs, what: what, driftUs: driftUs))
    }
}
