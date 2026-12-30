import AVFoundation
import Foundation
import Network
import Observation
import PixlLibrary
import PixlModel
import UIKit

/// Listen Party (docs/listen-party-spec.md): two to four phones in one room play one song together. One phone is the host and
/// plays as always; the others hear the same bytes, sent over the Wi-Fi they share, at the same moment.
///
/// This is the one place that knows a party's state on this phone. The rules are PixlCore's (`PartyHost`, `PartyGuest`,
/// `PartySyncController`); the sockets are `PartyServer` and `PartyClient`; a guest's sound is `PartyGuestPlayer`. Made on
/// first use, so nothing about it exists at app start, and nothing runs unless the screen is open or a party is on.
@MainActor
@Observable
final class ListenPartyController {
    enum Mode: Equatable { case idle, hosting, guest }

    /// What a guest's screen shows.
    struct GuestScreen: Equatable {
        var stage = PartyGuestStage.connecting
        var hostName = ""
        var members: [PartyMember] = []
        var track: PartyTrack?
        var status = PartyStatus.loading
        var isPlaying = false
    }

    /// Who wants to know about parties nearby: the Listen Party screen, or Home's card while Home is in front.
    enum Looker: Hashable { case screen, home }

    private(set) var mode = Mode.idle {
        didSet {
            noteChange()
            updateBrowser()
        }
    }
    /// Open parties on this Wi-Fi (while somebody looks for them).
    private(set) var nearby: [PartyNearby] = [] {
        didSet { noteChange() }
    }
    /// "Local Network" is off for PixlAudio.
    private(set) var isNetworkBlocked = false

    // Hosting
    private(set) var members: [PartyMember] = [] {
        didSet { if mode == .hosting { noteChange() } }
    }
    private(set) var requests: [PartyJoinRequest] = [] {
        didSet { noteChange() }
    }
    private(set) var invite: PartyInvite?

    // Guest
    private(set) var guest = GuestScreen() {
        didSet { if mode == .guest, guest.hostName != oldValue.hostName { noteChange() } }
    }
    /// A party's code that opened the app (the iPhone's Camera reads it as a link). It waits for a yes on the screen: a link
    /// can come from anywhere, and joining stops this phone's own music.
    private(set) var invitation: PartyInvite?
    /// Paused on this phone only (its own button, the lock screen, headphones pulled out).
    private(set) var isHeld = false
    /// Why the last party ended, or why one could not start; one plain sentence.
    private(set) var note: String?
    /// The timing slider, in milliseconds; positive plays earlier. Kept on this phone.
    var nudgeMs: Int {
        didSet { defaults.set(nudgeMs, forKey: Self.nudgeKey) }
    }

    static let nudgeKey = "listen_party_nudge_ms"
    /// Set once Listen Party has been opened here. Only then does Home look for parties: looking makes iOS ask about the
    /// local network, and that question belongs to the feature's own screen.
    static let usedKey = "listen_party_used"
    private static let transitionsOwner = "listenParty"
    /// A party nobody joined, with nothing playing, closes by itself.
    private static let emptyForUs: Int64 = 20 * 60 * 1_000_000

    @ObservationIgnored private let playback: PlaybackStore
    @ObservationIgnored private let services: PlaybackServices?
    @ObservationIgnored private let fetcher: StreamFetcher?
    @ObservationIgnored private let deviceName: () -> String
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var browser: PartyBrowser?
    @ObservationIgnored private var lookers: Set<Looker> = []
    /// The last party hosted here: right after it ends the network may still announce it, and this phone must not offer it.
    @ObservationIgnored private var ownPartyId = ""
    @ObservationIgnored private let keepAlive = PartyKeepAlive()
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    // Host
    @ObservationIgnored private var server: PartyServer?
    @ObservationIgnored private var songs: PartySongs
    @ObservationIgnored private var anchor = PartyAnchorTracker()
    @ObservationIgnored private var toldTracks: (PartyTrack?, PartyTrack?) = (nil, nil)
    @ObservationIgnored private var lastPosUs: Int64 = 0
    @ObservationIgnored private var emptySinceUs: Int64?

    // Guest
    @ObservationIgnored private var client: PartyClient?
    @ObservationIgnored private var sound: PartyGuestPlayer?
    @ObservationIgnored private var sync = PartySyncController(seamless: true)
    @ObservationIgnored private var isInterrupted = false
    @ObservationIgnored private var ownMusicWasQuiet = false
    @ObservationIgnored private var remote: PartyGuestRemote?
    @ObservationIgnored private var shownTimeline: (seq: Int64, held: Bool)?
    /// The last known difference to the host's clock: right after coming back it is measured afresh, and the music goes on.
    @ObservationIgnored private var lastOffsetUs: Int64?

    init(playback: PlaybackStore, services: PlaybackServices?, fetcher: StreamFetcher?, deviceName: @escaping () -> String,
         defaults: UserDefaults = .standard) {
        self.playback = playback
        self.services = services
        self.fetcher = fetcher
        self.deviceName = deviceName
        self.defaults = defaults
        songs = PartySongs(fetcher: fetcher)
        nudgeMs = min(max(defaults.integer(forKey: Self.nudgeKey), -PartyRules.maxNudgeMs), PartyRules.maxNudgeMs)
    }

    /// The pill over the shell and the player's menu follow along (not in the demo states: those show the screen itself).
    private func noteChange() {
        guard services != nil else { return }
        ListenPartyPresence.shared.set(mode, phones: members.count, hostName: mode == .guest ? guest.hostName : "",
                                       nearby: mode == .idle ? nearby : [], requests: mode == .hosting ? requests : [])
    }

    /// The name the other phones show for this one.
    var name: String { deviceName() }

    func clearNote() { note = nil }

    // MARK: Looking around

    /// The Listen Party screen, or Home, starts or stops wanting to know. The search itself runs only while somebody does and
    /// this phone is in no party.
    func look(_ on: Bool, for looker: Looker = .screen) {
        guard services != nil else { return }
        if on {
            lookers.insert(looker)
            if looker == .screen { defaults.set(true, forKey: Self.usedKey) }
        } else {
            lookers.remove(looker)
        }
        updateBrowser()
    }

    private func updateBrowser() {
        guard services != nil else { return }
        guard !lookers.isEmpty, mode == .idle else {
            browser?.stop()
            browser = nil
            if !nearby.isEmpty { nearby = [] }
            return
        }
        guard browser == nil else { return }
        let browser = PartyBrowser { [weak self] event in
            Task { @MainActor in self?.browsed(event) }
        }
        self.browser = browser
        browser.start()
    }

    private func browsed(_ event: PartyBrowser.Event) {
        guard browser != nil else { return }
        switch event {
        case .found(let parties):
            isNetworkBlocked = false
            let others = parties.filter { $0.id != ownPartyId }
            if nearby != others { nearby = others }
        case .blocked:
            isNetworkBlocked = true
        }
    }

    // MARK: Hosting

    func startHosting(advertise: Bool = true) {
        guard mode == .idle, let services else { return }
        guard !playback.isRemoteActive else {
            note = ListenPartyStrings.stopConnectFirst
            return
        }
        note = nil
        invitation = nil
        ownPartyId = PartyNetwork.secret(12)
        let host = PartyHost(partyId: ownPartyId, hostName: name, hostPlatform: "ios", inviteCode: PartyNetwork.secret(10),
                             newToken: { PartyNetwork.secret(32) })
        let code = host.inviteCode
        let server = PartyServer(host: host, advertisedName: advertise ? name : nil, audio: { [weak self] key in
            await self?.source(for: key)
        }, onEvent: { [weak self] event in
            Task { @MainActor in self?.serverSaid(event, code: code) }
        })
        self.server = server
        songs = PartySongs(fetcher: fetcher)
        anchor = PartyAnchorTracker()
        toldTracks = (nil, nil)
        lastPosUs = 0
        emptySinceUs = nil
        members = [PartyMember(id: PartyHost.hostId, name: name, platform: "ios", status: .paused)]
        requests = []
        mode = .hosting
        // Guests follow one song at a time: a crossfade would be two.
        services.engine.suspendTransitions(owner: Self.transitionsOwner)
        services.session.activate()
        keepAlive.start()
        watchSession()
        server.start()
        run { $0.hostTick() }
    }

    private func source(for key: String) -> (any PartyAudioSource)? { songs.source(for: key) }

    private func serverSaid(_ event: PartyServer.Event, code: String) {
        guard mode == .hosting else { return }
        switch event {
        case .ready(let port):
            invite = PartyNetwork.wifiAddress().map { PartyInvite(host: $0, port: Int(port), code: code) }
        case .changed(let snapshot):
            let asking = Set(requests.map(\.conn))
            if members != snapshot.members { members = snapshot.members }
            // The question itself, with its buttons, is shown over the shell (`ListenPartyShellOverlay`).
            if requests != snapshot.requests { requests = snapshot.requests }
            if let new = snapshot.requests.first(where: { !asking.contains($0.conn) }) {
                PixlAccessibility.announce(ListenPartyStrings.wantsToJoin(new.name))
            }
        case .failed:
            endParty(note: ListenPartyStrings.couldNotStart)
        }
    }

    func letIn(_ request: PartyJoinRequest) { server?.run { $0.approve(request.conn) } }

    func notNow(_ request: PartyJoinRequest) {
        server?.run { $0.deny(request.conn, nowUs: PartyClock.nowUs()) }
    }

    func remove(_ member: PartyMember) {
        server?.run { $0.remove(member.id, nowUs: PartyClock.nowUs()) }
    }

    /// Ten times a second: what is heard here, and where in it.
    private func hostTick() {
        guard let services, let server else { return }
        if playback.isRemoteActive {
            endParty(note: ListenPartyStrings.stopConnectFirst)
            return
        }
        let engine = services.engine
        guard let song = engine.queue.current?.song else {
            songs.clear()
            tell(server, nil, nil)
            closeWhenEmpty(playing: false)
            return
        }
        let item = engine.activeItem
        let isLoaded = item?.entry.song.id == song.id
        if let item, isLoaded {
            let resolver = engine.factory.resolver
            var own: URL?
            // Sing's version or a Spatial audio render of the song is this phone's own: the guests get the song itself.
            if case .own = item.audio { own = item.asset.url }
            songs.play(song, durationMs: Int64(item.durationSeconds * 1_000)) {
                if let own { return own }
                return await resolver.playableURL(for: song)
            }
            let following = engine.queue.nextIndexForAutoAdvance.flatMap { engine.queue.entry(at: $0)?.song }
            // Nobody to send it to yet: the next song is not fetched on their account.
            if members.count > 1 { songs.follow(with: following) { await resolver.playableURL(for: $0) } }
        }
        if let current = songs.current, current.songId == song.id { tell(server, current.track, songs.next?.track) }
        guard let key = toldTracks.0?.key else { return }

        let isTold = songs.current?.songId == song.id && isLoaded
        let before = PartyClock.nowUs()
        let position = isTold ? Int64((item?.positionSeconds ?? 0) * 1_000_000) : lastPosUs
        let after = PartyClock.nowUs()
        // Interrupted between the two readings: they don't belong together.
        guard after - before < 2_000 else { return }
        let player = engine.active.player
        // On its way to another place nothing is heard: the guests wait there, and start when the sound does.
        let isSeeking = item?.seekTargetSeconds != nil || item?.pendingSeekSeconds != nil
        let playing = isTold && !isSeeking && engine.playWhenReady && player.rate != 0 && player.timeControlStatus == .playing
        lastPosUs = position
        let rate = playing ? Int64((Double(player.rate) * 1_000_000).rounded()) : PartyTimeline.normalPpm
        if let line = anchor.sample(key: key, playing: playing, posUs: position, nowUs: before + (after - before) / 2, ratePpm: rate) {
            server.run { $0.setTimeline(line) }
        }
        closeWhenEmpty(playing: engine.playWhenReady)
    }

    private func tell(_ server: PartyServer, _ track: PartyTrack?, _ next: PartyTrack?) {
        guard toldTracks.0 != track || toldTracks.1 != next else { return }
        toldTracks = (track, next)
        if track == nil {
            anchor.clear()
            server.run { $0.setTimeline(nil) }
        }
        server.run { $0.setTracks(track, next: next) }
    }

    private func closeWhenEmpty(playing: Bool) {
        guard members.count <= 1, requests.isEmpty, !playing else {
            emptySinceUs = nil
            return
        }
        let now = PartyClock.nowUs()
        if let since = emptySinceUs {
            if now - since > Self.emptyForUs { endParty(note: ListenPartyStrings.closedEmpty) }
        } else {
            emptySinceUs = now
        }
    }

    // MARK: Joining

    func join(_ party: PartyNearby) { join(party.endpoint, code: "", hostName: party.name) }

    /// A party's code opened the app. False when this phone is in a party already.
    @discardableResult
    func invited(_ invite: PartyInvite) -> Bool {
        guard mode == .idle else { return false }
        note = nil
        invitation = invite
        return true
    }

    /// The answer to `invitation`.
    func answerInvitation(_ yes: Bool) {
        guard let invite = invitation else { return }
        invitation = nil
        if yes { join(scanned: invite.encode()) }
    }

    /// What the camera read. False when it is not a Listen Party code.
    @discardableResult
    func join(scanned text: String) -> Bool {
        guard let invite = PartyInvite(text), let address = IPv4Address(invite.host), let port = NWEndpoint.Port(rawValue: UInt16(invite.port))
        else { return false }
        guard mode == .idle else { return true }
        join(.hostPort(host: .ipv4(address), port: port), code: invite.code, hostName: "")
        return true
    }

    private func join(_ endpoint: NWEndpoint, code: String, hostName: String) {
        guard mode == .idle, let services else { return }
        guard !playback.isRemoteActive else {
            note = ListenPartyStrings.stopConnectFirst
            return
        }
        note = nil
        invitation = nil
        playback.pause()
        guest = GuestScreen(hostName: hostName)
        isHeld = false
        isInterrupted = false
        ownMusicWasQuiet = false
        shownTimeline = nil
        lastOffsetUs = nil
        sync.newParty()
        sound = PartyGuestPlayer()
        let rules = PartyGuest(guestId: PartyNetwork.secret(16), name: name, platform: "ios", inviteCode: code)
        let client = PartyClient(endpoint: endpoint, guest: rules) { [weak self] in
            Task { @MainActor in self?.clientChanged() }
        }
        self.client = client
        mode = .guest
        services.session.activate()
        keepAlive.start()
        watchSession()
        let remote = PartyGuestRemote(party: self)
        self.remote = remote
        services.nowPlaying.remote = remote
        client.start()
        run { $0.guestTick() }
    }

    func leave() {
        client?.leave()
        endParty(note: nil)
    }

    private func clientChanged() {
        guard mode == .guest, let client else { return }
        let now = client.snapshot
        if now.stage == .ended {
            endParty(note: now.end.flatMap { ListenPartyStrings.ended($0, host: guest.hostName) })
            return
        }
        var screen = guest
        screen.stage = now.stage
        if !now.hostName.isEmpty { screen.hostName = now.hostName }
        screen.members = now.members
        screen.track = now.track
        screen.isPlaying = now.timeline?.playing ?? false
        if guest != screen { guest = screen }
        updateLockScreen(now)
    }

    /// Ten times a second: is this phone where the host is?
    private func guestTick() {
        guard let client, let sound else { return }
        // The listener started music of their own: that is leaving.
        if playback.isPlaying {
            if ownMusicWasQuiet {
                client.leave()
                endParty(note: ListenPartyStrings.leftForOwnMusic, keepingSession: true)
                return
            }
        } else {
            ownMusicWasQuiet = true
        }
        let now = client.snapshot
        guard now.stage == .inside || now.stage == .reconnecting, !isHeld, !isInterrupted else {
            show(.paused, driftUs: nil)
            return
        }
        let source: (String) -> (url: URL, mime: String)? = { key in
            for track in [now.track, now.next] {
                if let track, track.key == key, let url = now.url(for: track) { return (url, track.mime) }
            }
            return nil
        }
        if let offset = now.offsetUs { lastOffsetUs = offset }
        let (player, nowUs) = sound.snapshot()
        let commands = sync.tick(nowUs: nowUs, offsetUs: lastOffsetUs, timeline: now.timeline, durationMs: now.track?.durationMs ?? 0,
                                 nudgeUs: Int64(nudgeMs) * 1_000, player: player)
        for command in commands { sound.carryOut(command, source: source) }
        if player.key == now.track?.key, player.ready || player.playing { sound.setNext(now.next?.key, source: source) }
        show(sync.status, driftUs: sync.driftUs)
        updateLockScreen(now)
    }

    /// How this phone keeps time as a guest, for the listener to read and to send; nil in no party.
    func syncDetails() -> PartySyncDetails? {
        guard let client, let sound else { return nil }
        let now = client.snapshot
        let facts = sound.details
        var player = facts.kind.isEmpty ? "nothing" : facts.kind
        if let failure = facts.failure { player += " (\(failure))" }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        return PartySyncDetails(nowUs: PartyClock.nowUs(), app: "iOS \(version)", status: sync.status, driftUs: sync.driftUs,
                                startCompensationUs: sync.startCompensationUs, starts: sync.starts, gaps: facts.dryRuns,
                                clockBoundUs: now.clockBoundUs, bestRttUs: now.bestRttUs, lastRttUs: now.lastRttUs, player: player,
                                fetchedPercent: facts.fetchedPercent, aheadMs: facts.aheadMs, latencyUs: Int64(facts.latencyMs * 1_000),
                                nudgeMs: nudgeMs, notes: sync.notes)
    }

    private func show(_ status: PartyStatus, driftUs: Int64?) {
        client?.report(status, driftUs: driftUs)
        if guest.status != status { guest.status = status }
    }

    /// Pauses or resumes the party's music on this phone only.
    func setHeld(_ held: Bool) {
        guard mode == .guest, isHeld != held else { return }
        isHeld = held
        if held {
            sound?.hold()
        } else {
            services?.session.activate()
            keepAlive.start()
            sync.reset()
        }
        if let client { updateLockScreen(client.snapshot) }
    }

    /// The lock screen names the party's song; the position is published when it changes course, not as it goes.
    private func updateLockScreen(_ now: PartyClient.Snapshot) {
        guard let services, mode == .guest else { return }
        let key = (seq: now.timeline?.seq ?? -1, held: isHeld)
        if let shownTimeline, shownTimeline == key, services.nowPlaying.party?.track == now.track { return }
        shownTimeline = key
        var position: Int64 = 0
        if let line = now.timeline, let offset = now.offsetUs ?? lastOffsetUs { position = max(0, line.position(at: PartyClock.nowUs() + offset)) }
        services.nowPlaying.party = now.track.map {
            NowPlayingController.Party(track: $0, hostName: guest.hostName, positionSeconds: Double(position) / 1_000_000,
                                       isPlaying: !isHeld && now.timeline?.playing == true)
        } ?? NowPlayingController.Party(track: nil, hostName: guest.hostName, positionSeconds: 0, isPlaying: false)
    }

    // MARK: Ending

    /// The host ends the party for everyone.
    func end() { endParty(note: nil) }

    private func endParty(note: String?, keepingSession: Bool = false) {
        guard mode != .idle else { return }
        let was = mode
        mode = .idle
        self.note = note
        loop?.cancel()
        loop = nil
        keepAlive.stop()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        if was == .hosting {
            server?.close()
            server = nil
            invite = nil
            members = []
            requests = []
            songs.clear()
            services?.engine.resumeTransitions(owner: Self.transitionsOwner)
        } else {
            sound?.stop()
            sound = nil
            client = nil
            isHeld = false
            if let services {
                if services.nowPlaying.remote === remote { services.nowPlaying.remote = nil }
                services.nowPlaying.party = nil
                if !keepingSession { services.session.deactivate() }
            }
            remote = nil
        }
    }

    // MARK: The phone's own events

    private func run(_ tick: @escaping @MainActor (ListenPartyController) -> Void) {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                tick(self)
                try? await Task.sleep(for: .milliseconds(100), tolerance: .milliseconds(5))
            }
        }
    }

    /// Calls and unplugged headphones. The engine's own `AudioSessionController` looks after the host's music; a guest's player
    /// is not one of its decks.
    private func watchSession() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) {
            @Sendable [weak self] note in
            let began = AudioSessionController.interruptionInfo(note).began
            MainActor.assumeIsolated { self?.interrupted(began) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) {
            @Sendable [weak self] note in
            guard AudioSessionController.routeChangeReason(note) == .oldDeviceUnavailable else { return }
            // Headphones pulled out: not out loud, unasked.
            MainActor.assumeIsolated { self?.setHeld(true) }
        })
    }

    private func interrupted(_ began: Bool) {
        guard mode != .idle else { return }
        isInterrupted = began
        if began {
            if mode == .guest { sound?.hold() }
        } else {
            services?.session.activate()
            keepAlive.start()
            sync.reset()
        }
    }

    // MARK: Demo states (UI tests)

    static func demo(_ screen: DemoScreen, playback: PlaybackStore) -> ListenPartyController {
        let made = ListenPartyController(playback: playback, services: nil, fetcher: nil, deviceName: { "Alex's iPhone" },
                                         defaults: UserDefaults(suiteName: "pixlaudio.uitest") ?? .standard)
        made.nudgeMs = 0
        let host = PartyMember(id: PartyHost.hostId, name: "Alex's iPhone", platform: "ios", status: .inSync)
        let pixel = PartyMember(id: "a", name: "Pixel 10 Pro", platform: "android", status: .inSync)
        let other = PartyMember(id: "b", name: "Kitchen phone", platform: "ios", status: .catchingUp)
        switch screen {
        case .listenPartyHost:
            made.mode = .hosting
            made.members = [host, pixel, other]
            made.requests = [PartyJoinRequest(conn: 9, name: "Sam's phone", platform: "android")]
            made.invite = PartyInvite(host: "192.168.1.24", port: 50_123, code: "demoCode42")
        case .listenPartyGuest:
            made.mode = .guest
            made.guest = GuestScreen(stage: .inside, hostName: "Pixel 10 Pro",
                                     members: [PartyMember(id: PartyHost.hostId, name: "Pixel 10 Pro", platform: "android", status: .inSync),
                                               PartyMember(id: "me", name: "Alex's iPhone", platform: "ios", status: .inSync)],
                                     track: DemoLibrary.songs.first.map {
                                         var track = PartySongs.track($0, address: URL(fileURLWithPath: "/demo.m4a"), durationMs: $0.duration,
                                                                      mime: PartyMime.mp4)
                                         track.artURL = $0.albumArtUriString ?? ""
                                         return track
                                     },
                                     status: .inSync, isPlaying: true)
        case .listenPartyInvited:
            made.invitation = PartyInvite(host: "192.168.1.24", port: 50_123, code: "demoCode42")
        case .listenPartyEnded:
            made.note = ListenPartyStrings.ended(.over, host: "Pixel 10 Pro")
            fallthrough
        default:
            made.nearby = [PartyNearby(id: "p1", name: "Pixel 10 Pro", endpoint: .service(name: "Pixel 10 Pro", type: PartyRules.serviceType,
                                                                                          domain: "local", interface: nil))]
        }
        return made
    }
}

/// The lock screen's and the headphones' buttons while this phone is a guest: play and pause are this phone's own; the rest
/// belongs to the host.
@MainActor
final class PartyGuestRemote: RemotePlaybackOutput {
    private weak var party: ListenPartyController?

    init(party: ListenPartyController) { self.party = party }

    func remotePlay() { party?.setHeld(false) }
    func remotePause() { party?.setHeld(true) }
    func remoteSkipToNext() {}
    func remoteSkipToPrevious() {}
    func remoteSeek(toMs positionMs: Int64) {}
    func remoteSkip(toQueueIndex index: Int) {}
    func remoteRepeatModeChanged(_ mode: RepeatMode) {}
    func remoteQueueChanged() {}
    var remoteIsPlaying: Bool { party.map { !$0.isHeld } ?? false }
    func remotePositionMs() -> Int64 { 0 }
    func remoteDurationMs() -> Int64 { 0 }
}

/// The one controller of the process, made on first use.
@MainActor
enum ListenPartyHub {
    private(set) static var controller: ListenPartyController?

    static func controller(for env: AppEnvironment) -> ListenPartyController {
        if let controller { return controller }
        let made: ListenPartyController
        if env.launch.isUITest {
            made = .demo(env.launch.screen ?? .listenParty, playback: env.playback)
        } else {
            made = ListenPartyController(playback: env.playback, services: env.playbackServices, fetcher: env.youtube.fetcher,
                                         deviceName: { [weak env] in env?.songTap.name ?? SongTapSettings.deviceName })
            Task { await PartyGuestPlayer.removeLeftovers() }
        }
        controller = made
        return made
    }
}

extension AppEnvironment {
    /// Listen Party's controller, made on first use.
    var listenParty: ListenPartyController { ListenPartyHub.controller(for: self) }
}
