import Foundation
import Testing
@testable import PixlLibrary

/// Listen Party's core against the scripts the Android module `:listenparty` wrote (`./gradlew :listenparty:generateGolden`,
/// copied to `Fixtures/listenparty` unchanged). Every line is `input<TAB>output`: the input is a `PartyMessage` naming what to
/// do, the output what the core answered. The interpreter is a port of `GoldenScript.kt`. Never edit a script by hand.
@Suite("Listen Party golden scripts (listenPartyMatchesAndroid)")
struct ListenPartyGoldenTests {
    @Test(arguments: [("text", 90), ("clock", 240), ("anchor", 200), ("sync", 2_500), ("host", 65), ("guest", 140)])
    func script(name: String, atLeast: Int) throws {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures/listenparty"))
        let text = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        var script = PartyGoldenScript()
        var failures: [String] = []
        var checked = 0
        for (i, line) in text.split(separator: "\n", omittingEmptySubsequences: true).enumerated() {
            let tab = try #require(line.firstIndex(of: "\t"))
            let input = String(line[..<tab])
            let wanted = String(line[line.index(after: tab)...])
            let got = script.run(input)
            checked += 1
            if got != wanted && failures.count < 5 {
                failures.append("\(name):\(i + 1) \(input.prefix(300))\n  wanted \(wanted)\n  got    \(got)")
            }
        }
        #expect(failures.isEmpty, "\(failures.joined(separator: "\n"))")
        #expect(checked >= atLeast)
    }
}

struct PartyGoldenScript {
    private final class Counter: @unchecked Sendable {
        var n = 0
        func next() -> String {
            n += 1
            return "tok\(n)"
        }
    }

    private var clock = PartyClockSync()
    private var anchor = PartyAnchorTracker()
    private var sync = PartySyncController()
    private var host = Self.newHost()
    private var guest = PartyGuest(guestId: "g1", name: "Pixel", platform: "android")

    private static func newHost() -> PartyHost {
        let counter = Counter()
        return PartyHost(partyId: "p1", hostName: "Hoa's iPhone", hostPlatform: "ios", inviteCode: "CODE42") { counter.next() }
    }

    mutating func run(_ input: String) -> String {
        guard let m = PartyMessage.parse(input) else { return "unreadable" }
        func l(_ key: String) -> Int64 { m.long(key) ?? 0 }
        func s(_ key: String) -> String { m[key] ?? "" }
        func timeline() -> PartyTimeline {
            PartyTimeline(seq: l("seq"), key: s("key"), playing: m.flag("play"), posUs: l("pos"), atUs: l("at"), ratePpm: l("rate"))
        }
        let c = Int(l("c"))
        let effects: [PartyGuestEffect]
        let now = l("now")
        switch m.type {
        case "wire":
            return PartyMessage.parse(s("line"))?.encode() ?? "-"
        case "clean":
            return PartyMessage("out", [.init("t", PartyText.clean(s("t"), max: Int(l("max"))))]).encode()
        case "art":
            return PartyText.artURL(s("u"))
        case "mime":
            let mime = PartyMime.clean(s("t"))
            return "\(mime) \(PartyMime.fileExtension(mime))"
        case "track":
            return PartyTrack(m).map { PartyMessage("track", $0.fields).encode() } ?? "-"
        case "invite":
            return PartyInvite(s("t"))?.encode() ?? "-"
        case "slice":
            let slice = PartyHTTP.slice(m["r"], total: l("total"))
            return "\(slice.status) \(slice.start) \(slice.endInclusive) \(slice.length)"
        case "head":
            return PartyHTTP.head(PartyHTTP.slice(m["r"], total: l("total")), total: l("total"), mime: s("mime"))
                .replacingOccurrences(of: "\r\n", with: "|")
        case "request":
            let lines = s("t").split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            return PartyHTTP.parse(lines).map { "\($0.key) \($0.token) \($0.headOnly) \($0.range ?? "-")" } ?? "-"

        case "clock_new":
            clock = PartyClockSync()
            return "ok"
        case "clock":
            let ok = clock.add(t0: l("t0"), t1: l("t1"), t2: l("t2"), t3: l("t3"))
            return "\(ok) \(Self.show(clock.offsetUs)) \(Self.show(clock.boundUs)) \(Self.show(clock.bestRttUs))"

        case "anchor_new":
            anchor = PartyAnchorTracker()
            return "ok"
        case "anchor":
            return anchor.sample(key: s("key"), playing: m.flag("play"), posUs: l("pos"), nowUs: now, ratePpm: l("rate"))?
                .message.encode() ?? "-"

        case "sync_new":
            sync = PartySyncController(seamless: m.flag("seamless"))
            return "ok"
        case "sync":
            let player = PartyPlayerSnapshot(key: m["pkey"], nextKey: m["pnext"], ready: m.flag("pready"), playing: m.flag("pplay"),
                                             posUs: l("ppos"), failed: m.flag("pfail"))
            let commands = sync.tick(nowUs: now, offsetUs: m.long("off"), timeline: m["seq"] == nil ? nil : timeline(),
                                     durationMs: l("dur"), nudgeUs: l("nudge"), player: player)
            let state = "\(sync.status.rawValue) \(Self.show(sync.driftUs)) \(sync.startCompensationUs) \(sync.starts) \(sync.notes.last?.what ?? "-")"
            return (commands.map(Self.show) + [state]).joined(separator: "; ")

        case "host_new":
            host = Self.newHost()
            return "ok"
        case "host_connected":
            host.connected(c, nowUs: now)
            return "ok"
        case "host_alive":
            host.alive(c, nowUs: now)
            return "ok"
        case "host_closed": return Self.show(host.closed(c))
        case "host_line": return Self.show(host.line(c, s("line"), nowUs: now))
        case "host_approve": return Self.show(host.approve(c))
        case "host_deny": return Self.show(host.deny(c, nowUs: now))
        case "host_remove": return Self.show(host.remove(s("id"), nowUs: now))
        case "host_tick": return Self.show(host.tick(nowUs: now))
        case "host_end": return Self.show(host.end())
        case "host_tracks": return Self.show(host.setTracks(Self.track(m["a"]), next: Self.track(m["b"])))
        case "host_time": return Self.show(host.setTimeline(timeline()))
        case "host_fetch": return "\(host.mayFetch(token: s("token"), key: s("key")))"

        case "guest_new":
            guest = PartyGuest(guestId: "g1", name: "Pixel", platform: "android", inviteCode: s("code"))
            return "ok"
        case "guest_connected": effects = guest.connected(nowUs: now)
        case "guest_closed": effects = guest.closed(nowUs: now)
        case "guest_line": effects = guest.line(s("line"), nowUs: now)
        case "guest_tick": effects = guest.tick(nowUs: now, status: PartyStatus(wire: m["st"]), driftUs: m.long("drift"))
        case "guest_leave": effects = guest.leave()
        default: return "unknown"
        }
        // Only now: the line says how the guest stands after the step.
        return showGuest(effects)
    }

    private static func track(_ key: String?) -> PartyTrack? {
        key.map { PartyTrack(key: $0, title: "Song \($0)", artist: "Artist", album: "", artURL: "", durationMs: 180_000, mime: PartyMime.mp4) }
    }

    private static func show(_ value: Int64?) -> String { value.map { String($0) } ?? "-" }

    private static func show(_ command: PartyPlayerCommand) -> String {
        switch command {
        case .load(let key, let posUs): "load \(key) \(posUs)"
        case .start(let key, let line): "start \(key) \(line.posUs) \(line.atUs) \(line.ratePpm)"
        case .pause(let key, let posUs): "pause \(key) \(posUs)"
        case .rate(let ppm): "rate \(ppm)"
        case .audible(let on): on ? "loud" : "quiet"
        }
    }

    private static func show(_ effects: [PartyHostEffect]) -> String {
        if effects.isEmpty { return "-" }
        return effects.map {
            switch $0 {
            case .send(let conn, let line): "to \(conn) \(line)"
            case .close(let conn): "close \(conn)"
            case .changed: "changed"
            }
        }.joined(separator: "; ")
    }

    private func showGuest(_ effects: [PartyGuestEffect]) -> String {
        let did = effects.map {
            switch $0 {
            case .send(let line): "send \(line)"
            case .connect: "connect"
            case .close: "close"
            case .changed: "changed"
            }
        }.joined(separator: "; ")
        let state = [
            guest.stage.rawValue, guest.end?.rawValue ?? "-", String(guest.members.count), guest.track?.key ?? "-",
            guest.next?.key ?? "-", Self.show(guest.playable?.seq),
        ].joined(separator: " ")
        return "\(state) | \(did)"
    }
}
