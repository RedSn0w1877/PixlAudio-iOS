import Foundation

/// What the host's sockets and screen must do; the caller carries them out in order.
public enum PartyHostEffect: Equatable, Sendable {
    case send(conn: Int, line: String)
    case close(conn: Int)
    /// The list of phones or of requests changed.
    case changed
}

/// Someone at the door.
public struct PartyJoinRequest: Equatable, Sendable, Identifiable {
    public let conn: Int
    public let name: String
    public let platform: String
    public var id: Int { conn }

    public init(conn: Int, name: String, platform: String) {
        self.conn = conn
        self.name = name
        self.platform = platform
    }
}

/// The host's side of the control channel: who is in, who is asking, and what everyone is told. No sockets, no clock.
///
/// Nobody gets in on their own: the host answers each request, unless the phone shows the code from the invite the host
/// put on its screen, or the token of a guest that only lost its connection. The token is also the key to the audio.
public struct PartyHost: Sendable {
    public static let hostId = "host"

    private enum Stage { case new, asking, inside }

    private struct Peer {
        let conn: Int
        var seenUs: Int64
        var stage = Stage.new
        var id = ""
        var name = ""
        var platform = ""
        var askedUs: Int64 = 0
        var status = PartyStatus.loading
        var driftUs: Int64 = 0
    }

    public let partyId: String
    public let inviteCode: String
    private let hostName: String
    private let hostPlatform: String
    private let newToken: @Sendable () -> String

    /// In the order they connected.
    private var peers: [Peer] = []
    /// Tokens given out, by guest id: how a dropped guest comes back without asking again.
    private var tokens: [String: String] = [:]
    private var deniedUntilUs: [String: Int64] = [:]
    private var track: PartyTrack?
    private var next: PartyTrack?
    private var timeline: PartyTimeline?
    private var ended = false

    /// - Parameter newToken: a fresh unguessable string (letters and digits), 16 characters or more
    public init(partyId: String, hostName: String, hostPlatform: String, inviteCode: String, newToken: @escaping @Sendable () -> String) {
        self.partyId = partyId
        self.hostName = hostName
        self.hostPlatform = hostPlatform
        self.inviteCode = inviteCode
        self.newToken = newToken
    }

    public var guestCount: Int { peers.count { $0.stage == .inside } }

    /// Everyone in the party, the host first.
    public var members: [PartyMember] {
        let hostStatus: PartyStatus = timeline?.playing == true ? .inSync : .paused
        return [PartyMember(id: Self.hostId, name: hostName, platform: hostPlatform, status: hostStatus)]
            + peers.filter { $0.stage == .inside }
            .map { PartyMember(id: $0.id, name: $0.name, platform: $0.platform, status: $0.status) }
    }

    public var requests: [PartyJoinRequest] {
        peers.filter { $0.stage == .asking }.map { PartyJoinRequest(conn: $0.conn, name: $0.name, platform: $0.platform) }
    }

    /// Whether the holder of `token` may fetch the audio `key`: a guest that is (or just was) in, and only what plays now or next.
    public func mayFetch(token: String?, key: String) -> Bool {
        guard !ended, let token else { return false }
        return tokens.values.contains(token) && (track?.key == key || next?.key == key)
    }

    private func index(_ conn: Int) -> Int? { peers.firstIndex { $0.conn == conn } }

    public mutating func connected(_ conn: Int, nowUs: Int64) {
        if ended { return }
        let peer = Peer(conn: conn, seenUs: nowUs)
        if let i = index(conn) { peers[i] = peer } else { peers.append(peer) }
    }

    public mutating func closed(_ conn: Int) -> [PartyHostEffect] {
        guard let i = index(conn) else { return [] }
        let peer = peers.remove(at: i)
        return peer.stage == .new ? [] : changed(roster: peer.stage == .inside)
    }

    /// A ping was answered where the line was read.
    public mutating func alive(_ conn: Int, nowUs: Int64) {
        if let i = index(conn) { peers[i].seenUs = nowUs }
    }

    public mutating func line(_ conn: Int, _ text: String, nowUs: Int64) -> [PartyHostEffect] {
        guard let i = index(conn) else { return [] }
        guard let message = PartyMessage.parse(text) else { return drop(i) }
        peers[i].seenUs = nowUs
        switch message.type {
        case "hello":
            return hello(i, message, nowUs)
        case "ping":
            guard let answer = PartyPing.answer(text, t1: nowUs, t2: nowUs) else { return [] }
            return [.send(conn: conn, line: answer)]
        case "state":
            guard peers[i].stage == .inside else { return [] }
            let status = PartyStatus(wire: message["st"])
            peers[i].driftUs = message.long("drift") ?? 0
            if status == peers[i].status { return [] }
            peers[i].status = status
            return changed(roster: true)
        case "bye":
            tokens[peers[i].id] = nil
            return drop(i)
        default:
            return []
        }
    }

    private mutating func hello(_ index: Int, _ message: PartyMessage, _ nowUs: Int64) -> [PartyHostEffect] {
        let conn = peers[index].conn
        guard peers[index].stage == .new else { return [] }
        if message.int("v") != PartyRules.version { return refuse(conn, "version") }
        guard let id = message["id"], PartyText.isKey(id), id != Self.hostId else { return refuse(conn, "bad") }
        let name = PartyText.clean(message["name"], max: PartyRules.maxName)
        peers[index].id = id
        peers[index].name = name.isEmpty ? "Phone" : name
        peers[index].platform = message["os"] == "ios" ? "ios" : "android"

        var out: [PartyHostEffect] = []
        let token = message["token"] ?? ""
        let known = !token.isEmpty && tokens[id] == token
        // The same phone again: its old connection is dead even if nobody noticed yet.
        for old in peers.filter({ $0.conn != conn && $0.id == id && $0.stage != .new }) {
            if old.stage == .inside && !known { return refuse(conn, "bad") }
            peers.removeAll { $0.conn == old.conn }
            out.append(.close(conn: old.conn))
        }
        if known || (!inviteCode.isEmpty && message["code"] == inviteCode) {
            return out + admit(conn, kept: known ? token : nil)
        }
        if guestCount >= PartyRules.maxDevices - 1 { return out + refuse(conn, "full") }
        if let until = deniedUntilUs[id], nowUs < until { return out + refuse(conn, "denied") }
        if requests.count >= PartyRules.maxPending { return out + refuse(conn, "busy") }
        if let i = self.index(conn) {
            peers[i].stage = .asking
            peers[i].askedUs = nowUs
        }
        out.append(.send(conn: conn, line: PartyMessage("wait", [.init("host", hostName)]).encode()))
        out.append(.changed)
        return out
    }

    public mutating func approve(_ conn: Int) -> [PartyHostEffect] {
        guard let i = index(conn), peers[i].stage == .asking else { return [] }
        return admit(conn)
    }

    public mutating func deny(_ conn: Int, nowUs: Int64) -> [PartyHostEffect] {
        guard let i = index(conn), peers[i].stage == .asking else { return [] }
        deniedUntilUs[peers[i].id] = nowUs &+ PartyRules.deniedForUs
        return refuse(conn, "denied") + [.changed]
    }

    /// The host shows a guest out. It has to ask again to come back.
    public mutating func remove(_ guestId: String, nowUs: Int64) -> [PartyHostEffect] {
        guard let i = peers.firstIndex(where: { $0.id == guestId && $0.stage == .inside }) else { return [] }
        let conn = peers[i].conn
        tokens[guestId] = nil
        deniedUntilUs[guestId] = nowUs &+ PartyRules.deniedForUs
        peers.remove(at: i)
        return [.send(conn: conn, line: PartyMessage("end", [.init("reason", "removed")]).encode()), .close(conn: conn)]
            + changed(roster: true)
    }

    /// - Parameter kept: the token of a guest that comes back: what its player is still fetching keeps working.
    private mutating func admit(_ conn: Int, kept: String? = nil) -> [PartyHostEffect] {
        if guestCount >= PartyRules.maxDevices - 1 { return refuse(conn, "full") + [.changed] }
        guard let i = index(conn) else { return [] }
        let token = kept ?? newToken()
        peers[i].stage = .inside
        tokens[peers[i].id] = token
        deniedUntilUs[peers[i].id] = nil
        var out: [PartyHostEffect] = [.send(conn: conn, line: PartyMessage("welcome", [
            .init("v", String(PartyRules.version)), .init("party", partyId), .init("host", hostName), .init("token", token),
        ]).encode())]
        if let track { out.append(.send(conn: conn, line: trackLine("track", track))) }
        if let timeline { out.append(.send(conn: conn, line: timeline.message.encode())) }
        if track != nil { out.append(.send(conn: conn, line: trackLine("next", next))) }
        return out + changed(roster: true)
    }

    private mutating func refuse(_ conn: Int, _ reason: String) -> [PartyHostEffect] {
        peers.removeAll { $0.conn == conn }
        return [.send(conn: conn, line: PartyMessage("refuse", [.init("reason", reason)]).encode()), .close(conn: conn)]
    }

    private mutating func drop(_ i: Int) -> [PartyHostEffect] {
        let peer = peers.remove(at: i)
        let out: [PartyHostEffect] = [.close(conn: peer.conn)]
        return peer.stage == .new ? out : out + changed(roster: peer.stage == .inside)
    }

    /// The current song (nil when nothing is loaded) and the one that follows it (nil when nothing does).
    public mutating func setTracks(_ current: PartyTrack?, next following: PartyTrack?) -> [PartyHostEffect] {
        var out: [PartyHostEffect] = []
        let newTrack = current != track
        if newTrack {
            track = current
            out += toGuests(trackLine("track", current))
        }
        if newTrack || following != next {
            next = following
            out += toGuests(trackLine("next", following))
        }
        return out
    }

    public mutating func setTimeline(_ line: PartyTimeline?) -> [PartyHostEffect] {
        let wasPlaying = timeline?.playing == true
        timeline = line
        var out: [PartyHostEffect] = []
        if let line { out += toGuests(line.message.encode()) }
        if (line?.playing == true) != wasPlaying { out.append(.changed) }
        return out
    }

    /// Once a second or so: guests that went quiet, requests nobody answered.
    public mutating func tick(nowUs: Int64) -> [PartyHostEffect] {
        var out: [PartyHostEffect] = []
        var left = false
        for peer in peers {
            if peer.stage == .asking && nowUs &- peer.askedUs > PartyRules.askForUs {
                out += refuse(peer.conn, "timeout")
                out.append(.changed)
            } else if nowUs &- peer.seenUs > PartyRules.guestSilentUs {
                peers.removeAll { $0.conn == peer.conn }
                out.append(.close(conn: peer.conn))
                if peer.stage == .inside { left = true }
                if peer.stage == .asking { out.append(.changed) }
            }
        }
        if left { out += changed(roster: true) }
        return out
    }

    /// The host ends the party for everyone.
    public mutating func end() -> [PartyHostEffect] {
        ended = true
        let bye = PartyMessage("end", [.init("reason", "over")]).encode()
        var out: [PartyHostEffect] = []
        for peer in peers {
            out.append(.send(conn: peer.conn, line: bye))
            out.append(.close(conn: peer.conn))
        }
        peers.removeAll()
        tokens.removeAll()
        out.append(.changed)
        return out
    }

    private func trackLine(_ type: String, _ track: PartyTrack?) -> String {
        PartyMessage(type, track?.fields ?? []).encode()
    }

    private func toGuests(_ line: String) -> [PartyHostEffect] {
        peers.filter { $0.stage == .inside }.map { .send(conn: $0.conn, line: line) }
    }

    /// Tells the screen and, when the party itself changed, every guest who is in.
    private func changed(roster: Bool) -> [PartyHostEffect] {
        if !roster { return [.changed] }
        let all = members
        var fields: [PartyMessage.Field] = [.init("n", String(all.count))]
        for (i, member) in all.enumerated() {
            fields.append(.init("id\(i)", member.id))
            fields.append(.init("name\(i)", member.name))
            fields.append(.init("os\(i)", member.platform))
            fields.append(.init("st\(i)", member.status.rawValue))
        }
        return toGuests(PartyMessage("roster", fields).encode()) + [.changed]
    }
}

/// Ping and pong, answered where the line is read so nothing waits in between.
public enum PartyPing {
    public static func ask(nowUs: Int64) -> String { PartyMessage("ping", [.init("t0", String(nowUs))]).encode() }

    /// The answer to a ping line received at `t1` and answered at `t2`; nil when `line` is not a ping.
    public static func answer(_ line: String, t1: Int64, t2: Int64) -> String? {
        guard line.hasPrefix("ping "), let t0 = PartyMessage.parse(line)?.long("t0") else { return nil }
        return PartyMessage("pong", [.init("t0", String(t0)), .init("t1", String(t1)), .init("t2", String(t2))]).encode()
    }
}
