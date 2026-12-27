import Foundation

/// What the guest's socket must do; the caller carries them out in order.
public enum PartyGuestEffect: Equatable, Sendable {
    case send(String)
    case connect
    case close
    /// Something the screen or the player reads changed.
    case changed
}

public enum PartyGuestStage: String, Sendable {
    case connecting
    /// The host was asked and has not answered.
    case waiting
    case inside = "in"
    /// Was in; the connection dropped and is being tried again.
    case reconnecting
    case ended
}

/// Why a party ended for a guest.
public enum PartyEnd: String, Sendable, CaseIterable {
    case left, over, removed, full, denied, timeout, busy, version, unreachable, lost, bad

    public init(wire: String?) { self = wire.flatMap(PartyEnd.init(rawValue:)) ?? .bad }
}

/// The guest's side of the control channel. No sockets, no clock: `tick` is called about twenty times a second.
public struct PartyGuest: Sendable {
    public private(set) var stage = PartyGuestStage.connecting
    public private(set) var end: PartyEnd?
    public private(set) var hostName = ""
    public private(set) var members: [PartyMember] = []
    public private(set) var track: PartyTrack?
    public private(set) var next: PartyTrack?
    public private(set) var timeline: PartyTimeline?
    /// Opens the host's media route.
    public private(set) var token = ""
    public private(set) var clock = PartyClockSync()

    private let guestId: String
    private let name: String
    private let platform: String
    private let inviteCode: String

    private var connected = false
    private var pingsLeft = 0
    private var nextPingUs: Int64 = 0
    private var heardUs: Int64 = 0
    private var lostUs: Int64 = 0
    private var retryUs: Int64 = 0
    private var reportUs: Int64 = 0
    private var reported: PartyStatus?

    public init(guestId: String, name: String, platform: String, inviteCode: String = "") {
        self.guestId = guestId
        self.name = name
        self.platform = platform
        self.inviteCode = inviteCode
    }

    public mutating func connected(nowUs: Int64) -> [PartyGuestEffect] {
        if stage == .ended { return [.close] }
        connected = true
        heardUs = nowUs
        var fields: [PartyMessage.Field] = [
            .init("v", String(PartyRules.version)), .init("id", guestId), .init("name", name), .init("os", platform),
        ]
        if !token.isEmpty { fields.append(.init("token", token)) }
        if !inviteCode.isEmpty { fields.append(.init("code", inviteCode)) }
        return [.send(PartyMessage("hello", fields).encode())]
    }

    /// The connection closed, or could not be made.
    public mutating func closed(nowUs: Int64) -> [PartyGuestEffect] {
        connected = false
        switch stage {
        case .ended:
            return []
        case .inside:
            stage = .reconnecting
            lostUs = nowUs
            retryUs = nowUs
            return [.changed]
        case .reconnecting:
            retryUs = nowUs &+ PartyRules.reconnectEveryUs
            return []
        case .connecting:
            return finish(.unreachable)
        case .waiting:
            return finish(.lost)
        }
    }

    public mutating func line(_ text: String, nowUs: Int64) -> [PartyGuestEffect] {
        if stage == .ended { return [] }
        guard let message = PartyMessage.parse(text) else { return [] }
        heardUs = nowUs
        switch message.type {
        case "pong":
            if let t0 = message.long("t0"), let t1 = message.long("t1"), let t2 = message.long("t2") {
                clock.add(t0: t0, t1: t1, t2: t2, t3: nowUs)
            }
            return []
        case "wait":
            hostName = PartyText.clean(message["host"], max: PartyRules.maxName)
            if stage == .connecting || stage == .reconnecting { stage = .waiting }
        case "welcome":
            if message.int("v") != PartyRules.version { return finish(.version) }
            guard let given = message["token"], PartyText.isKey(given) else { return finish(.bad) }
            token = given
            hostName = PartyText.clean(message["host"], max: PartyRules.maxName)
            stage = .inside
            // The host's phone may have restarted its clock with the app: measure from nothing.
            clock.reset()
            pingsLeft = PartyRules.firstPings
            nextPingUs = nowUs
            reported = nil
        case "refuse", "end":
            return finish(PartyEnd(wire: message["reason"]))
        case "track":
            guard stage == .inside else { return [] }
            track = PartyTrack(message)
            if track == nil { timeline = nil }
        case "next":
            guard stage == .inside else { return [] }
            next = PartyTrack(message)
        case "time":
            guard stage == .inside, let line = PartyTimeline(message) else { return [] }
            timeline = line
        case "roster":
            let count = min(max(message.int("n") ?? 0, 0), PartyRules.maxDevices)
            members = (0..<count).compactMap { i in
                guard let id = message["id\(i)"], PartyText.isKey(id) else { return nil }
                return PartyMember(
                    id: id,
                    name: PartyText.clean(message["name\(i)"], max: PartyRules.maxName),
                    platform: message["os\(i)"] == "ios" ? "ios" : "android",
                    status: PartyStatus(wire: message["st\(i)"])
                )
            }
        default:
            return []
        }
        return [.changed]
    }

    /// The timeline to play by: only once the track it speaks of is known.
    public var playable: PartyTimeline? { timeline.flatMap { $0.key == track?.key ? $0 : nil } }

    public mutating func tick(nowUs: Int64, status: PartyStatus, driftUs: Int64?) -> [PartyGuestEffect] {
        switch stage {
        case .reconnecting:
            if nowUs &- lostUs > PartyRules.reconnectForUs { return finish(.lost) }
            if !connected && nowUs >= retryUs {
                retryUs = nowUs &+ PartyRules.reconnectForUs
                return [.connect]
            }
            return []
        case .waiting:
            // Keeps the line open while the host decides.
            if nowUs >= nextPingUs {
                nextPingUs = nowUs &+ PartyRules.pingEveryUs
                return [.send(PartyPing.ask(nowUs: nowUs))]
            }
            return []
        case .connecting, .ended:
            return []
        case .inside:
            break
        }
        if nowUs &- heardUs > PartyRules.hostSilentUs { return [.close] + closed(nowUs: nowUs) }
        var out: [PartyGuestEffect] = []
        if nowUs >= nextPingUs {
            if pingsLeft == 0 { pingsLeft = PartyRules.pingsPerBurst }
            pingsLeft -= 1
            nextPingUs = nowUs &+ (pingsLeft == 0 ? PartyRules.pingEveryUs : PartyRules.pingGapUs)
            out.append(.send(PartyPing.ask(nowUs: nowUs)))
        }
        if status != reported || nowUs &- reportUs >= PartyRules.reportEveryUs {
            reported = status
            reportUs = nowUs
            out.append(.send(PartyMessage("state", [.init("st", status.rawValue), .init("drift", String(driftUs ?? 0))]).encode()))
        }
        return out
    }

    public mutating func leave() -> [PartyGuestEffect] {
        if stage == .ended { return [] }
        return (connected ? [.send(PartyMessage("bye").encode())] : []) + finish(.left)
    }

    private mutating func finish(_ reason: PartyEnd) -> [PartyGuestEffect] {
        stage = .ended
        end = reason
        timeline = nil
        return [.close, .changed]
    }
}
