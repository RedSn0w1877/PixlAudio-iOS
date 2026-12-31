import Foundation
import Testing
@testable import PixlLibrary

/// Small repeatable randomness for the simulations (xorshift, the Android `Dice`).
private struct Dice {
    private var state: Int64
    init(_ seed: Int64) { state = seed == 0 ? 88_172_645_463_325_252 : seed }
    mutating func next(_ bound: Int64) -> Int64 {
        state ^= state << 13
        state ^= Int64(bitPattern: UInt64(bitPattern: state) >> 7)
        state ^= state << 17
        return ((state % bound) + bound) % bound
    }
    mutating func around(_ spread: Int64) -> Int64 { next(2 * spread + 1) - spread }
}

/// A guest's player with the faults of a real one: it takes time to load, starts late by an amount it does not know, runs on
/// a crystal of its own, and its readings wobble. `truePosition` is what is really heard.
private struct SimulatedPlayer {
    var dice: Dice
    let startLatencyUs: Int64
    var crystalPpm: Int64 = 0
    var key: String?
    var queued: String?
    var audible = true
    var starts = 0
    var loads = 0
    var failNext = false
    private var failed = false
    private var readyAtUs: Int64 = 0
    private var anchorPos: Int64 = 0
    private var anchorUs: Int64 = 0
    private var soundFromUs = Int64.max
    private var ratePpm: Int64 = 1_000_000

    init(seed: Int64, startLatencyUs: Int64, crystalPpm: Int64 = 0) {
        dice = Dice(seed)
        self.startLatencyUs = startLatencyUs
        self.crystalPpm = crystalPpm
    }

    func truePosition(_ nowUs: Int64) -> Int64 {
        nowUs < soundFromUs ? anchorPos : anchorPos + (nowUs - anchorUs) * (ratePpm + crystalPpm) / 1_000_000
    }

    func isPlaying(_ nowUs: Int64) -> Bool { nowUs >= soundFromUs }

    mutating func snapshot(_ nowUs: Int64) -> PartyPlayerSnapshot {
        PartyPlayerSnapshot(key: key, nextKey: queued, ready: key != nil && !failed && nowUs >= readyAtUs, playing: isPlaying(nowUs),
                            posUs: max(truePosition(nowUs) + dice.around(2_000), 0), failed: failed)
    }

    mutating func carryOut(_ command: PartyPlayerCommand, _ nowUs: Int64) {
        switch command {
        case .load(let key, let posUs):
            loads += 1
            self.key = key
            queued = nil
            failed = failNext
            readyAtUs = nowUs + 400_000
            anchorPos = posUs
            soundFromUs = .max
        case .start(let key, let line):
            starts += 1
            if self.key != key {
                self.key = key
                queued = nil
            }
            let aim = nowUs + 250_000
            let begins = aim + startLatencyUs + dice.around(4_000)
            anchorPos = line.position(at: aim)
            anchorUs = begins
            soundFromUs = begins
            ratePpm = line.ratePpm
        case .pause(let key, let posUs):
            self.key = key
            anchorPos = posUs
            soundFromUs = .max
        case .rate(let ppm):
            anchorPos = truePosition(nowUs)
            anchorUs = nowUs
            ratePpm = ppm
        case .audible(let on):
            audible = on
        }
    }

    mutating func goOn(_ nowUs: Int64) {
        key = queued
        queued = nil
        anchorPos = 0
        anchorUs = nowUs
        soundFromUs = nowUs
    }

    mutating func stall(_ nowUs: Int64) {
        anchorPos = truePosition(nowUs)
        soundFromUs = .max
    }
}

private struct Room {
    struct Heard {
        let atUs: Int64
        let errorUs: Int64
        let audible: Bool
        let playing: Bool
    }

    var player: SimulatedPlayer
    var controller = PartySyncController()
    let offset: Int64 = 7_000_000_000
    var nowUs: Int64 = 50_000_000
    var heard: [Heard] = []
    var said: [PartyPlayerCommand] = []
    var line: PartyTimeline?
    var durationMs: Int64 = 200_000

    init(_ player: SimulatedPlayer) { self.player = player }

    mutating func run(seconds: Double) {
        let until = nowUs + Int64(seconds * 1_000_000)
        while nowUs < until {
            let snapshot = player.snapshot(nowUs)
            for command in controller.tick(nowUs: nowUs, offsetUs: offset, timeline: line, durationMs: durationMs, nudgeUs: 0, player: snapshot) {
                said.append(command)
                player.carryOut(command, nowUs)
            }
            if let line {
                heard.append(Heard(atUs: nowUs, errorUs: player.truePosition(nowUs) - line.position(at: nowUs + offset),
                                   audible: player.audible, playing: player.isPlaying(nowUs)))
            }
            nowUs += 100_000
        }
    }

    mutating func hostStarts(_ key: String, _ posUs: Int64, _ seq: Int64) {
        line = PartyTimeline(seq: seq, key: key, playing: true, posUs: posUs, atUs: nowUs + offset, ratePpm: 1_000_000)
    }

    func worst(since: Int64) -> Int64 { heard.filter { $0.atUs >= since }.map { abs($0.errorUs) }.max() ?? .max }
}

/// The Android `SyncControllerTest`, the part the golden scripts do not say out loud: how close a guest really gets.
@Suite("Listen Party: staying together")
struct ListenPartySyncTests {
    private static let second: Int64 = 1_000_000

    @Test("a guest who walks in mid-song ends up within a few milliseconds and stays there",
          arguments: [(0, 0, 1), (30_000, 20, 2), (120_000, -40, 3), (180_000, 60, 4), (-15_000, -60, 5), (250_000, 100, 6)] as [(Int64, Int64, Int64)])
    func joinsMidSong(latency: Int64, crystal: Int64, seed: Int64) throws {
        var room = Room(SimulatedPlayer(seed: seed, startLatencyUs: latency, crystalPpm: crystal))
        room.hostStarts("a", 61 * Self.second, 1)
        let began = room.nowUs
        room.run(seconds: 120)
        #expect(room.worst(since: began + 12 * Self.second) <= 12_000)
        #expect(room.controller.status == .inSync)
        // Never heard badly out of time: silent until it is close.
        let loud = room.heard.filter { $0.audible && $0.playing }
        #expect((loud.map { abs($0.errorUs) }.max() ?? .max) <= 75_000)
        #expect(room.player.starts <= 4)
        #expect(try #require(loud.first).atUs - began < 5 * Self.second)
    }

    @Test func pauseStopsAtTheHostsPosition() throws {
        var room = Room(SimulatedPlayer(seed: 4, startLatencyUs: 60_000))
        room.hostStarts("a", 0, 1)
        room.run(seconds: 15)
        var line = try #require(room.line)
        line.posUs = line.position(at: room.nowUs + room.offset)
        line.atUs = room.nowUs + room.offset
        line.playing = false
        line.seq = 2
        room.line = line
        room.run(seconds: 3)
        #expect(room.controller.status == .paused)
        #expect(room.player.truePosition(room.nowUs) == line.posUs)
        room.hostStarts("a", line.posUs, 3)
        room.run(seconds: 8)
        #expect(room.controller.status == .inSync)
        #expect(room.worst(since: room.nowUs - 2 * Self.second) <= 10_000)
    }

    @Test func seekAndStallAreFollowed() {
        var room = Room(SimulatedPlayer(seed: 5, startLatencyUs: 90_000))
        room.hostStarts("a", 0, 1)
        room.run(seconds: 15)
        room.hostStarts("a", 150 * Self.second, 2)
        let at = room.nowUs
        room.run(seconds: 10)
        #expect(room.worst(since: at + 4 * Self.second) <= 12_000)
        #expect(room.player.loads == 1)
        room.player.stall(room.nowUs)
        room.run(seconds: 12)
        #expect(room.worst(since: room.nowUs - 3 * Self.second) <= 12_000)
    }

    @Test func theNextSongFollowsWithoutAGap() {
        var room = Room(SimulatedPlayer(seed: 6, startLatencyUs: 50_000))
        room.durationMs = 20_000
        room.hostStarts("a", 0, 1)
        room.run(seconds: 10)
        room.player.queued = "b"
        room.run(seconds: 9.8)
        room.player.goOn(room.nowUs + 200_000)
        room.run(seconds: 0.4)
        let said = room.said.count
        room.line = PartyTimeline(seq: 2, key: "b", playing: true, posUs: 200_000, atUs: room.nowUs + room.offset, ratePpm: 1_000_000)
        room.durationMs = 200_000
        room.run(seconds: 6)
        #expect(room.player.loads == 1)
        let after = room.said.dropFirst(said).filter {
            switch $0 {
            case .start, .pause: true
            default: false
            }
        }
        #expect(after.isEmpty)
        #expect(room.controller.status == .inSync)
    }

    @Test func aSongThisPhoneCannotPlayIsLeftAloneAfterThreeMoreTries() {
        var player = SimulatedPlayer(seed: 2, startLatencyUs: 0)
        player.failNext = true
        var room = Room(player)
        room.hostStarts("a", 0, 1)
        room.run(seconds: 60)
        #expect(room.player.loads == 4)
        #expect(room.controller.status == .cannotPlay)
        room.player.failNext = false
        room.hostStarts("b", 0, 2)
        room.run(seconds: 8)
        #expect(room.controller.status == .inSync)
    }

    /// Numbers another phone made up may put the music in the wrong place, never bring the app down (Swift traps where the
    /// JVM wraps).
    @Test func absurdNumbersFromTheNetworkDoNotTrap() {
        let huge = String(repeating: "9", count: 18)
        var guest = PartyGuest(guestId: "g", name: "n", platform: "ios")
        _ = guest.connected(nowUs: 0)
        _ = guest.line("welcome v=1 party=p host=h token=t", nowUs: 1)
        _ = guest.line("track key=a dur=\(huge)", nowUs: 2)
        for at in ["-\(huge)", huge] {
            _ = guest.line("time seq=\(huge) key=a play=1 pos=0 at=\(at) rate=4000000", nowUs: 3)
            for i in 0..<8 { _ = guest.line("pong t0=\(-Int64(i)) t1=\(at) t2=\(at)", nowUs: Int64(i)) }
            var controller = PartySyncController()
            for step in 0..<80 {
                let now = Int64(step) * 100_000
                let snapshot = PartyPlayerSnapshot(key: "a", nextKey: nil, ready: true, playing: step > 3, posUs: Int64(step), failed: false)
                _ = controller.tick(nowUs: now, offsetUs: guest.clock.offsetUs ?? 0, timeline: guest.playable, durationMs: 0, nudgeUs: 0, player: snapshot)
            }
        }
        #expect(guest.stage == .inside)
    }

    /// The Android `PartyCoreTest` says the same lines.
    @Test func theSyncDetailsSayItInTheSameWordsOnBothPhones() {
        var details = PartySyncDetails(
            nowUs: 60 * Self.second, app: "Test 1", status: .inSync, driftUs: -3_600, startCompensationUs: 71_200, starts: 2, gaps: 1,
            clockBoundUs: 2_400, bestRttUs: 4_100, lastRttUs: 87_900, player: "FLAC", fetchedPercent: 62, aheadMs: 35_400, latencyUs: 12_300,
            nudgeMs: 0, notes: [PartySyncNote(atUs: 10 * Self.second, what: "place", driftUs: 0),
                                PartySyncNote(atUs: 47_550_000, what: "rate 3000", driftUs: -12_400)])
        #expect(details.report == """
            Listen Party sync, Test 1
            Now: synced, off by -4 ms
            Host clock: within 2 ms, ping 4 ms at best, 88 ms last
            Song: FLAC, 62 % here, 35 s ahead
            Starts: 2, gaps: 1, start delay 71 ms, output 12 ms
            12.4 s ago: rate 3000, -12 ms
            50.0 s ago: place

            """)
        details.driftUs = nil
        details.clockBoundUs = nil
        details.fetchedPercent = -1
        details.latencyUs = nil
        details.nudgeMs = 40
        #expect(details.lines == ["Now: synced, finding its place", "Host clock: not known yet", "Song: FLAC, 35 s ahead",
                                  "Starts: 2, gaps: 1, start delay 71 ms, slider 40 ms"])
    }
}
