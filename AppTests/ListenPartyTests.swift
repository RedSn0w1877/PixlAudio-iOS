import AVFoundation
import Network
import PixlLibrary
import PixlModel
import Synchronization
import XCTest
@testable import PixlAudio

/// Listen Party on this phone (docs/listen-party-spec.md): a real host and real guests over Network.framework on the loopback
/// interface, the audio route, and the guest's player held to the host's line. The rules themselves are PixlCore's
/// (`ListenPartyGoldenTests`, `ListenPartySyncTests`).
@MainActor
final class ListenPartyTests: XCTestCase {
    // MARK: Entry points and words

    func testListenPartyIsASettingsCategoryAfterSongTapAndACover() {
        XCTAssertEqual(SettingsCategory.listenParty.rawValue, "listen_party")
        XCTAssertEqual(SettingsCategory.allCases.firstIndex(of: .listenParty),
                       (SettingsCategory.allCases.firstIndex(of: .songTap) ?? 0) + 1)
        XCTAssertEqual(AppCover.listenParty.id, "listenParty")
    }

    func testEveryWayAPartyEndsHasWords() {
        let reasons: [PartyEnd] = [.over, .removed, .full, .denied, .timeout, .busy, .version, .unreachable, .lost, .bad]
        for reason in reasons {
            for host in ["Pixel", ""] {
                let text = ListenPartyStrings.ended(reason, host: host) ?? ""
                XCTAssertTrue(text.hasSuffix("."), "\(reason): \(text)")
                XCTAssertFalse(text.contains("—"), text)
            }
        }
        XCTAssertNil(ListenPartyStrings.ended(.left, host: "Pixel"), "leaving by choice needs no explanation")
        XCTAssertEqual(ListenPartyStrings.timing(0), "no change")
        XCTAssertEqual(ListenPartyStrings.timing(40), "40 ms earlier")
        XCTAssertEqual(ListenPartyStrings.timing(-40), "40 ms later")
    }

    func testHomesCardSaysWhatATapDoes() {
        let idle = ListenPartyStrings.homeCard(mode: .idle, phones: 0, hostName: "", nearby: nil)
        XCTAssertEqual(idle.title, ListenPartyStrings.title)
        XCTAssertEqual(ListenPartyStrings.homeCard(mode: .idle, phones: 0, hostName: "", nearby: "Pixel").title, "Pixel's party")
        XCTAssertEqual(ListenPartyStrings.homeCard(mode: .hosting, phones: 2, hostName: "", nearby: nil).line, "2 of 4 phones")
        XCTAssertEqual(ListenPartyStrings.homeCard(mode: .guest, phones: 0, hostName: "Pixel", nearby: nil).title, "Pixel's party")
        XCTAssertEqual(ListenPartyStrings.homeCard(mode: .guest, phones: 0, hostName: "", nearby: nil).title, ListenPartyStrings.title)
    }

    /// A code that opened the app waits for a yes; no forgets it, and a phone that is in a party already ignores it.
    func testACodeThatOpenedTheAppWaitsForAYes() throws {
        let playback = PlaybackStore(engine: DemoPlaybackEngine())
        let invite = try XCTUnwrap(PartyInvite("pixlaudio://party?h=192.168.1.24&p=50123&c=demoCode42"))
        let party = ListenPartyController.demo(.home, playback: playback)
        XCTAssertTrue(party.invited(invite))
        XCTAssertEqual(party.invitation, invite)
        XCTAssertEqual(party.mode, .idle, "a link must not join by itself")
        party.answerInvitation(false)
        XCTAssertNil(party.invitation)
        XCTAssertEqual(party.mode, .idle)
        XCTAssertFalse(ListenPartyController.demo(.listenPartyHost, playback: playback).invited(invite))
    }

    // MARK: Pieces

    func testTheLineBufferCutsLinesAndRefusesEndlessOnes() {
        var buffer = PartyLineBuffer()
        XCTAssertEqual(buffer.next(limit: 10), .more)
        buffer.append(Data("ab\r\nc".utf8))
        XCTAssertEqual(buffer.next(limit: 10), .line("ab"))
        XCTAssertEqual(buffer.next(limit: 10), .more)
        buffer.append(Data("d\n\n".utf8))
        XCTAssertEqual(buffer.next(limit: 10), .line("cd"))
        XCTAssertEqual(buffer.next(limit: 10), .line(""))
        buffer.append(Data("0123456789x".utf8))
        XCTAssertEqual(buffer.next(limit: 10), .tooLong)
    }

    func testSecretsAreLettersAndDigitsAndDiffer() {
        let secrets = (0..<50).map { _ in PartyNetwork.secret(32) }
        XCTAssertEqual(Set(secrets).count, 50)
        XCTAssertTrue(secrets.allSatisfy { $0.count == 32 && PartyText.isKey($0) })
    }

    func testASongIsNamedByItsVideoOrAFingerprintNeverByItsPath() throws {
        let file = try TestAudio.sine(frequency: 440, seconds: 0.1)
        let song = TestAudio.song(file, id: "f:Music/My secret folder/a.wav", seconds: 0.1)
        let key = PartySongs.key(song, address: file)
        XCTAssertTrue(PartyText.isKey(key), key)
        XCTAssertEqual(key, PartySongs.key(song, address: file), "stable")
        XCTAssertFalse(key.contains("secret"))
        let track = PartySongs.track(song, address: file, durationMs: 100, mime: PartyMime.unknown)
        XCTAssertEqual(track.title, "Test")
        XCTAssertFalse(track.fields.contains { $0.value.contains("secret") }, "a file's path never leaves this phone")
    }

    /// Skipping fast: a song that was skipped away from may be ready last, and does not come back.
    func testASkippedSongThatIsReadyLateDoesNotTakeTheNewOnesPlace() async throws {
        let slow = try TestAudio.sine(frequency: 440, seconds: 0.1), quick = try TestAudio.sine(frequency: 660, seconds: 0.1)
        let first = TestAudio.song(slow, id: "f:slow", seconds: 0.1), second = TestAudio.song(quick, id: "f:quick", seconds: 0.1)
        let songs = PartySongs(fetcher: nil)
        var slowIsDone = false
        songs.play(first, durationMs: 100) {
            try? await Task.sleep(for: .milliseconds(400))
            slowIsDone = true
            return slow
        }
        songs.play(second, durationMs: 100) { quick }
        let isHere = await waitUntil(timeout: 5) { songs.current?.songId == second.id }
        XCTAssertTrue(isHere)
        _ = await waitUntil(timeout: 5) { slowIsDone }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(songs.current?.songId, second.id)
        songs.follow(with: first) { _ in slow }
        let follows = await waitUntil(timeout: 5) { songs.next?.songId == first.id }
        XCTAssertTrue(follows)
        songs.play(first, durationMs: 100) { nil }
        XCTAssertEqual(songs.current?.songId, first.id, "the next song was ready and is taken as it is")
        XCTAssertNil(songs.next)
    }

    func testAFileIsReadInPiecesAndNamedByItsFirstBytes() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        try TestAudioFiles.writeM4A(to: url, seconds: 1)
        let bytes = try Data(contentsOf: url)
        let source = PartyFileAudio(url: url)
        let info = try await source.info()
        XCTAssertEqual(info.length, Int64(bytes.count))
        XCTAssertEqual(info.mime, PartyMime.mp4)
        let piece = try await source.read(from: 10, upTo: 30)
        XCTAssertEqual(piece, bytes.subdata(in: 10..<30))
    }

    // MARK: A real party over the loopback interface

    /// The host's clock runs 7 s ahead of the guests': what no phone may notice.
    private nonisolated static let hostAheadUs: Int64 = 7_000_000

    /// A host on a real port with these files to give, and what it said.
    private final class Host {
        private struct State: Sendable {
            var port: UInt16?
            var snapshot = PartyServer.Snapshot()
            var failure: String?
        }

        private final class Box: Sendable { let state = Mutex(State()) }

        private let box = Box()
        let server: PartyServer

        init(files: [String: URL] = [:]) {
            let box = box
            let host = PartyHost(partyId: PartyNetwork.secret(12), hostName: "Host phone", hostPlatform: "ios", inviteCode: "invite42",
                                 newToken: { PartyNetwork.secret(32) })
            server = PartyServer(host: host, advertisedName: nil, clockUs: { PartyClock.nowUs() + ListenPartyTests.hostAheadUs },
                                 audio: { key in files[key].map { PartyFileAudio(url: $0) } }, onEvent: { event in
                box.state.withLock {
                    switch event {
                    case .ready(let port): $0.port = port
                    case .changed(let snapshot): $0.snapshot = snapshot
                    case .failed(let why): $0.failure = why
                    }
                }
            })
            server.start()
        }

        var port: UInt16? { box.state.withLock { $0.port } }
        var members: [PartyMember] { box.state.withLock { $0.snapshot.members } }
        var requests: [PartyJoinRequest] { box.state.withLock { $0.snapshot.requests } }
        var failure: String? { box.state.withLock { $0.failure } }
        static func nowUs() -> Int64 { PartyClock.nowUs() + ListenPartyTests.hostAheadUs }
    }

    private func openHost(files: [String: URL] = [:]) async throws -> (host: Host, port: UInt16) {
        let host = Host(files: files)
        _ = await waitUntil(timeout: 10) { host.port != nil || host.failure != nil }
        XCTAssertNil(host.failure)
        return (host, try XCTUnwrap(host.port, "the host never listened"))
    }

    private func guest(_ id: String, port: UInt16, code: String = "") throws -> PartyClient {
        let client = PartyClient(endpoint: .hostPort(host: .ipv4(.loopback), port: try XCTUnwrap(NWEndpoint.Port(rawValue: port))),
                                 guest: PartyGuest(guestId: id, name: "Phone \(id)", platform: "ios", inviteCode: code), onChanged: {})
        client.start()
        return client
    }

    private func track(_ key: String, seconds: Int64, mime: String = PartyMime.mp4) -> PartyTrack {
        PartyTrack(key: key, title: "Song \(key)", artist: "Artist", album: "Album", artURL: "", durationMs: seconds * 1_000, mime: mime)
    }

    private func m4a(seconds: Int) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("party-\(UUID().uuidString).m4a")
        try TestAudioFiles.writeM4A(to: url, seconds: seconds)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func testAskingLettingInTheClockTheRosterAndTheEnd() async throws {
        let (host, port) = try await openHost()
        defer { host.server.close() }
        let asker = try guest("a", port: port)
        defer { asker.leave() }
        let asked = await waitUntil(timeout: 10) { host.requests.count == 1 }
        XCTAssertTrue(asked, "the host was not asked")
        XCTAssertEqual(asker.snapshot.stage, .waiting)
        XCTAssertEqual(asker.snapshot.hostName, "Host phone")
        let conn = try XCTUnwrap(host.requests.first?.conn)
        host.server.run { $0.approve(conn) }
        let isIn = await waitUntil(timeout: 5) { asker.snapshot.stage == .inside }
        XCTAssertTrue(isIn)

        let scanner = try guest("b", port: port, code: "invite42")
        defer { scanner.leave() }
        let joined = await waitUntil(timeout: 10) { scanner.snapshot.stage == .inside && asker.snapshot.members.count == 3 }
        XCTAssertTrue(joined, "the code lets a phone in without a question, and everyone hears of it")
        XCTAssertTrue(host.requests.isEmpty)
        XCTAssertEqual(asker.snapshot.members.map(\.name), ["Host phone", "Phone a", "Phone b"])

        let timed = await waitUntil(timeout: 5) { asker.snapshot.offsetUs != nil && scanner.snapshot.offsetUs != nil }
        XCTAssertTrue(timed, "no clock")
        try await Task.sleep(for: .seconds(1))
        for client in [asker, scanner] {
            let offset = try XCTUnwrap(client.snapshot.offsetUs)
            XCTAssertLessThan(abs(offset - Self.hostAheadUs), 5_000, "the host's clock is \(offset - Self.hostAheadUs) µs off")
        }

        asker.report(.inSync, driftUs: 1_000)
        let told = await waitUntil(timeout: 5) { host.members.first { $0.id == "a" }?.status == .inSync }
        XCTAssertTrue(told, "the host does not see how the phone is doing")

        host.server.run { $0.remove("b", nowUs: Host.nowUs()) }
        let removed = await waitUntil(timeout: 5) { scanner.snapshot.stage == .ended }
        XCTAssertTrue(removed)
        XCTAssertEqual(scanner.snapshot.end, .removed)

        host.server.close()
        let over = await waitUntil(timeout: 5) { asker.snapshot.stage == .ended }
        XCTAssertTrue(over)
        XCTAssertEqual(asker.snapshot.end, .over)
    }

    func testAGuestThatLosesTheConnectionComesBackByItself() async throws {
        let (host, port) = try await openHost()
        defer { host.server.close() }
        let client = try guest("a", port: port, code: "invite42")
        defer { client.leave() }
        let isIn = await waitUntil(timeout: 10) { client.snapshot.stage == .inside }
        XCTAssertTrue(isIn)
        let firstToken = client.snapshot.token
        XCTAssertFalse(firstToken.isEmpty)
        client.dropConnectionForTesting()
        // On this interface it is back within one look at the state: that it was let in anew shows in the count.
        let isBack = await waitUntil(timeout: 10) {
            let now = client.snapshot
            return now.stage == .inside && now.arrivals == 2 && now.offsetUs != nil
        }
        XCTAssertTrue(isBack, "it did not come back")
        XCTAssertEqual(client.snapshot.token, firstToken, "what its player is loading must keep working")
        XCTAssertEqual(host.members.map(\.id), [PartyHost.hostId, "a"], "one phone, not two")
        XCTAssertTrue(host.requests.isEmpty, "a phone that was in is not asked about again")
    }

    func testAPartyNobodyHostsCannotBeReached() async throws {
        let (host, port) = try await openHost()
        host.server.close()
        try await Task.sleep(for: .seconds(1))
        let client = try guest("a", port: port)
        let ended = await waitUntil(timeout: 40) { client.snapshot.stage == .ended }
        XCTAssertTrue(ended)
        XCTAssertEqual(client.snapshot.end, .unreachable)
    }

    func testTheAudioRouteGivesRangesToGuestsAndNothingToAnyoneElse() async throws {
        let file = try m4a(seconds: 2)
        let bytes = try Data(contentsOf: file)
        let (host, port) = try await openHost(files: ["song1": file, "other": file])
        defer { host.server.close() }
        let current = track("song1", seconds: 2)
        host.server.run { $0.setTracks(current, next: nil) }
        let client = try guest("a", port: port, code: "invite42")
        defer { client.leave() }
        let knows = await waitUntil(timeout: 10) { client.snapshot.track != nil }
        XCTAssertTrue(knows)
        XCTAssertEqual(client.snapshot.track, current)
        let url = try XCTUnwrap(client.snapshot.url(for: current))

        let (whole, wholeAnswer) = try await fetch(url)
        XCTAssertEqual(wholeAnswer.statusCode, 200)
        XCTAssertEqual(whole, bytes)
        XCTAssertEqual(wholeAnswer.value(forHTTPHeaderField: "Content-Type"), PartyMime.mp4)
        let (piece, pieceAnswer) = try await fetch(url, range: "bytes=100-299")
        XCTAssertEqual(pieceAnswer.statusCode, 206)
        XCTAssertEqual(piece, bytes.subdata(in: 100..<300))
        XCTAssertEqual(pieceAnswer.value(forHTTPHeaderField: "Content-Range"), "bytes 100-299/\(bytes.count)")
        let (_, past) = try await fetch(url, range: "bytes=\(bytes.count)-")
        XCTAssertEqual(past.statusCode, 416)

        let noToken = try XCTUnwrap(URL(string: "http://127.0.0.1:\(port)/t/song1.m4a?k=\(PartyNetwork.secret(32))"))
        let (_, refused) = try await fetch(noToken)
        XCTAssertEqual(refused.statusCode, 403, "a stranger on the Wi-Fi gets nothing")
        let notPlaying = try XCTUnwrap(client.snapshot.url(for: track("other", seconds: 2)))
        let (_, alsoRefused) = try await fetch(notPlaying)
        XCTAssertEqual(alsoRefused.statusCode, 403, "a guest gets what plays now and next, not the library")
    }

    private func fetch(_ url: URL, range: String? = nil) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        if let range { request.setValue(range, forHTTPHeaderField: "Range") }
        let (data, answer) = try await URLSession.shared.data(for: request)
        return (data, try XCTUnwrap(answer as? HTTPURLResponse))
    }

    // MARK: The guest's player

    /// What the controller does ten times a second, for a guest.
    private func follow(_ client: PartyClient, with player: PartyGuestPlayer, _ sync: inout PartySyncController) {
        let now = client.snapshot
        let source: (String) -> (url: URL, mime: String)? = { key in
            for track in [now.track, now.next] {
                if let track, track.key == key, let url = now.url(for: track) { return (url, track.mime) }
            }
            return nil
        }
        let (state, nowUs) = player.snapshot()
        let commands = sync.tick(nowUs: nowUs, offsetUs: now.offsetUs, timeline: now.timeline, durationMs: now.track?.durationMs ?? 0,
                                 nudgeUs: 0, player: state)
        for command in commands { player.carryOut(command, source: source) }
        if state.key == now.track?.key, state.ready || state.playing { player.setNext(now.next?.key, source: source) }
    }

    /// The host plays; the guest fetches the song from it, starts, and is where the host is. Then the next song.
    func testAGuestPlaysTheHostsSongOnTheHostsLineAndGoesOnToTheNext() async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        try session.setActive(true)
        let (host, port) = try await openHost(files: ["song1": try m4a(seconds: 60), "song2": try m4a(seconds: 60)])
        defer { host.server.close() }
        let first = track("song1", seconds: 60), second = track("song2", seconds: 60)
        let startUs = Host.nowUs()
        host.server.run { $0.setTracks(first, next: second) }
        host.server.run { $0.setTimeline(PartyTimeline(seq: 1, key: "song1", playing: true, posUs: 5_000_000, atUs: startUs,
                                                       ratePpm: PartyTimeline.normalPpm)) }
        let client = try guest("a", port: port, code: "invite42")
        let player = PartyGuestPlayer()
        defer {
            player.stop()
            client.leave()
        }
        var sync = PartySyncController(seamless: true)

        try await waitForSync(client, player, &sync, key: "song1")
        // Where the guest is against where the host's line says, read here and not by the controller that steers by it.
        let (heard, atUs) = player.snapshot()
        let lineUs = 5_000_000 + (atUs + Self.hostAheadUs - startUs)
        XCTAssertLessThan(abs(heard.posUs - lineUs), 40_000, "the guest is \(heard.posUs - lineUs) µs off the host's line")

        let prepared = await waitUntil(timeout: 10) {
            follow(client, with: player, &sync)
            return player.snapshot().player.nextKey == "song2"
        }
        XCTAssertTrue(prepared, "the next song is fetched ahead")
        let secondUs = Host.nowUs()
        host.server.run { $0.setTracks(second, next: nil) }
        host.server.run { $0.setTimeline(PartyTimeline(seq: 2, key: "song2", playing: true, posUs: 0, atUs: secondUs,
                                                       ratePpm: PartyTimeline.normalPpm)) }
        try await waitForSync(client, player, &sync, key: "song2")

        let pausedUs = Host.nowUs()
        host.server.run { $0.setTimeline(PartyTimeline(seq: 3, key: "song2", playing: false, posUs: 20_000_000, atUs: pausedUs,
                                                       ratePpm: PartyTimeline.normalPpm)) }
        let paused = await waitUntil(timeout: 8) {
            follow(client, with: player, &sync)
            let state = player.snapshot().player
            return !state.playing && abs(state.posUs - 20_000_000) < 50_000
        }
        XCTAssertTrue(paused, "the host paused: \(player.snapshot())")
    }

    private func waitForSync(_ client: PartyClient, _ player: PartyGuestPlayer, _ sync: inout PartySyncController, key: String) async throws {
        var history: [String] = []
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline {
            follow(client, with: player, &sync)
            let state = player.snapshot().player
            if state.key == key, state.playing, sync.status == .inSync { return }
            let line = "\(state.key ?? "-") ready \(state.ready) playing \(state.playing) \(sync.status) drift \(sync.driftUs.map(String.init) ?? "-")"
            if history.last != line { history.append(line) }
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTFail("the guest never got in time on \(key):\n" + history.suffix(40).joined(separator: "\n"))
        throw CancellationError()
    }

    // MARK: The first real party's trouble

    /// A file that arrives at `bytesPerSecond` from the moment it was made, as the host's own download does.
    private nonisolated struct SlowAudio: PartyAudioSource {
        let file: PartyFileAudio
        let startedUs = PartyClock.nowUs()
        let bytesPerSecond: Int64

        private func arrived() -> Int64 { (PartyClock.nowUs() - startedUs) * bytesPerSecond / 1_000_000 }

        @concurrent func info() async throws -> (length: Int64, mime: String) { try await file.info() }

        @concurrent func read(from offset: Int64, upTo end: Int64) async throws -> Data {
            while arrived() <= offset { try await Task.sleep(for: .milliseconds(20)) }
            return try await file.read(from: offset, upTo: min(end, arrived()))
        }
    }

    private nonisolated final class Port: Sendable { let value = Mutex<UInt16?>(nil) }

    /// Two channels at 44.1 kHz: noise (so that it is as big as music), and a loud tick of 5 ms at every full second.
    private func ticking(_ ext: String, seconds: Int, noise: Float) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("party-\(UUID().uuidString).\(ext)")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let settings: [String: Any] = ext == "flac"
            ? [AVFormatIDKey: kAudioFormatFLAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16]
            : [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 44_100))
        buffer.frameLength = 44_100
        var state: UInt64 = 1
        for _ in 0..<seconds {
            for c in 0..<2 {
                let lane = try XCTUnwrap(buffer.floatChannelData)[c]
                for i in 0..<44_100 {
                    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                    lane[i] = noise * (Float(state >> 40) / Float(1 << 24) - 0.5) + (i < 220 ? 0.8 * sin(Float(i) * 0.3) : 0)
                }
            }
            try file.write(from: buffer)
        }
        return url
    }

    /// The host is still fetching the song, and the guest joins in its middle. The first version stopped, looked for its place
    /// and started over for nine tenths of the time; now nothing but the wait for the first bytes may be silent.
    func testASongThatIsStillArrivingPlaysOnOnceItPlays() async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        try session.setActive(true)
        for (ext, mime) in [("flac", PartyMime.flac), ("m4a", PartyMime.mp4)] {
            let slow = SlowAudio(file: PartyFileAudio(url: try ticking(ext, seconds: 100, noise: 0.05)), bytesPerSecond: 900_000)
            let rules = PartyHost(partyId: "p", hostName: "Host", hostPlatform: "ios", inviteCode: "invite42",
                                  newToken: { PartyNetwork.secret(32) })
            let port = Port()
            let server = PartyServer(host: rules, advertisedName: nil, clockUs: { PartyClock.nowUs() + Self.hostAheadUs }, audio: { _ in slow },
                                     onEvent: { event in if case .ready(let number) = event { port.value.withLock { $0 = number } } })
            server.start()
            defer { server.close() }
            _ = await waitUntil(timeout: 10) { port.value.withLock { $0 } != nil }
            let song = track("song", seconds: 100, mime: mime)
            let beganUs = PartyClock.nowUs() + Self.hostAheadUs
            server.run { $0.setTracks(song, next: nil) }
            server.run { $0.setTimeline(PartyTimeline(seq: 1, key: "song", playing: true, posUs: 30_000_000, atUs: beganUs,
                                                      ratePpm: PartyTimeline.normalPpm)) }
            let client = try guest("a", port: try XCTUnwrap(port.value.withLock { $0 }), code: "invite42")
            let player = PartyGuestPlayer()
            defer {
                player.stop()
                client.leave()
            }
            var sync = PartySyncController(seamless: true)
            let sounds = await waitUntil(timeout: 30) {
                follow(client, with: player, &sync)
                return player.snapshot().player.playing
            }
            XCTAssertTrue(sounds, "\(ext) never played: \(player.details)")
            var silent = 0, looks = 0, late = 0
            var worst: Int64 = 0
            let until = PartyClock.nowUs() + 20_000_000
            while PartyClock.nowUs() < until {
                follow(client, with: player, &sync)
                let (state, atUs) = player.snapshot()
                looks += 1
                if !state.playing { silent += 1 }
                let off = abs(state.posUs - (30_000_000 + atUs + Self.hostAheadUs - beganUs))
                worst = max(worst, off)
                if off > 30_000 { late += 1 }
                try await Task.sleep(for: .milliseconds(100))
            }
            let said = "\(ext): silent \(silent), late \(late) of \(looks), \(worst) us at worst\n\(player.details)\n"
                + sync.notes.map { "\($0.what) \($0.driftUs)" }.joined(separator: ", ")
            XCTAssertEqual(silent, 0, said)
            XCTAssertEqual(sync.starts, 1, said)
            XCTAssertLessThan(late, looks / 20, said)
            XCTAssertEqual(sync.status, .inSync, said)
        }
    }

    /// What reaches the speaker, against what was written into the file: the ticks have to come at the full seconds, wherever
    /// in the song the guest comes in.
    func testEveryFormatIsHeardWhereItBelongsInTheSong() async throws {
        for (ext, mime) in [("flac", PartyMime.flac), ("m4a", PartyMime.mp4)] {
            let (host, port) = try await openHost(files: ["song": try ticking(ext, seconds: 60, noise: 0)])
            defer { host.server.close() }
            let song = track("song", seconds: 60, mime: mime)
            host.server.run { $0.setTracks(song, next: nil) }
            let client = try guest("a", port: port, code: "invite42")
            defer { client.leave() }
            let knows = await waitUntil(timeout: 10) { client.snapshot.track != nil }
            XCTAssertTrue(knows)
            let url = try XCTUnwrap(client.snapshot.url(for: song))
            for startUs in [100_000, 7_300_000, 41_600_000] as [Int64] {
                let ticks = try await tickTimes(url, mime, from: startUs)
                XCTAssertGreaterThanOrEqual(ticks.count, 2, "\(ext) from \(startUs)")
                for tick in ticks {
                    let off = tick - (tick + 500_000) / 1_000_000 * 1_000_000
                    XCTAssertLessThan(abs(off), 1_500, "\(ext) from \(startUs): a tick at \(tick)")
                }
            }
        }
    }

    /// Decodes three seconds from `startUs` on and returns where in the song (µs) a tick begins.
    private func tickTimes(_ url: URL, _ mime: String, from startUs: Int64) async throws -> [Int64] {
        let mixer = PartyMixer()
        let feed = try PartySongFeed(id: 1, url: url, mime: mime) { mixer.wantedFrame(1, nowUs: 0) }
        defer { feed.close() }
        mixer.load(feed.reel, id: 1, posUs: startUs)
        let isThere = await waitUntil(timeout: 20) { feed.reel.window.to > startUs * 48 / 1_000 + 170_000 || feed.failure != nil }
        XCTAssertTrue(isThere && feed.failure == nil, feed.failure ?? "nothing was decoded")
        mixer.start(PartyLocalLine(posUs: startUs, atUs: 0, ratePpm: PartyTimeline.normalPpm))
        var left = [Float](repeating: 0, count: 480), right = left
        var found: [Int64] = []
        var quiet = 48_000
        for step in 0..<300 {
            mixer.render(left: &left, right: &right, frames: 480, heardAtUs: Int64(step) * 10_000)
            for i in 0..<480 {
                if abs(left[i]) > 0.25 {
                    if quiet > 4_800 { found.append(startUs + Int64(step) * 10_000 + Int64(i) * 1_000 / 48) }
                    quiet = 0
                } else {
                    quiet += 1
                }
            }
        }
        return found
    }

    /// YouTube's Opus comes in WebM, which AVFoundation does not open: the guest repackages it.
    func testAWebmSongIsRepackagedOnTheGuest() async throws {
        let webm = FileManager.default.temporaryDirectory.appendingPathComponent("party-\(UUID().uuidString).webm")
        try XCTUnwrap(OpusTestFixture.webm).write(to: webm)
        defer { try? FileManager.default.removeItem(at: webm) }
        let info = try await PartyFileAudio(url: webm).info()
        XCTAssertEqual(info.mime, PartyMime.webm)
        let (host, port) = try await openHost(files: ["opus": webm])
        defer { host.server.close() }
        let song = track("opus", seconds: 1, mime: PartyMime.webm)
        let now = Host.nowUs()
        host.server.run { $0.setTracks(song, next: nil) }
        host.server.run { $0.setTimeline(PartyTimeline(seq: 1, key: "opus", playing: false, posUs: 200_000, atUs: now,
                                                       ratePpm: PartyTimeline.normalPpm)) }
        let client = try guest("a", port: port, code: "invite42")
        let player = PartyGuestPlayer()
        defer {
            player.stop()
            client.leave()
        }
        var sync = PartySyncController(seamless: true)
        let ready = await waitUntil(timeout: 20) {
            follow(client, with: player, &sync)
            let state = player.snapshot().player
            return state.key == "opus" && state.ready && !state.failed
        }
        XCTAssertTrue(ready, "\(player.snapshot())")
    }

    func testASongTheHostNoLongerHasIsSaidToBeUnplayable() {
        let player = PartyGuestPlayer()
        defer { player.stop() }
        player.carryOut(.load(key: "gone", posUs: 0), source: { _ in nil })
        XCTAssertTrue(player.snapshot().player.failed)
    }
}
