import Foundation
import Network
import PixlLibrary
import Synchronization

/// A guest's connection to the host. `PartyGuest` decides, on `queue`; this class opens the socket, stamps every answered ping
/// the moment it arrives, and tries again when the connection drops.
nonisolated final class PartyClient: @unchecked Sendable {
    /// What the player and the screen read, as of now.
    struct Snapshot: Equatable, Sendable {
        var stage = PartyGuestStage.connecting
        var end: PartyEnd?
        var hostName = ""
        var members: [PartyMember] = []
        var track: PartyTrack?
        var next: PartyTrack?
        /// The line to play by, once the song it speaks of is known.
        var timeline: PartyTimeline?
        /// The host's clock minus this phone's.
        var offsetUs: Int64?
        /// The most `offsetUs` can be wrong by, the best and the last round trip: for the sync details.
        var clockBoundUs: Int64?
        var bestRttUs: Int64?
        var lastRttUs: Int64?
        /// `http://<host>:<port>` and the token that opens it.
        var base = ""
        var token = ""
        /// How many times it was let in: more than once after a dropped connection.
        var arrivals = 0

        func url(for track: PartyTrack) -> URL? {
            base.isEmpty ? nil : URL(string: base + PartyHTTP.path(key: track.key, mime: track.mime, token: token))
        }
    }

    private struct Shared {
        var snapshot = Snapshot()
        var status = PartyStatus.loading
        var driftUs: Int64?
    }

    private static let connectWithin: TimeInterval = 8

    private let queue = DispatchQueue(label: "io.github.redsn0w1877.pixlaudio.party.guest", qos: .userInteractive)
    private let clockUs: @Sendable () -> Int64
    private let onChanged: @Sendable () -> Void
    private let shared = Mutex(Shared())

    // Only touched on `queue`.
    private var guest: PartyGuest
    /// Where the host is: what was found nearby at first, its address once a connection was made.
    private var endpoint: NWEndpoint
    private var base = ""
    private var connection: NWConnection?
    /// Counts connections: what an old one still has to say is ignored.
    private var attempt = 0
    private var arrivals = 0
    private var buffer = PartyLineBuffer()
    private var ticker: (any DispatchSourceTimer)?

    /// - Parameter onChanged: something the screen shows changed; called on the party's queue
    init(endpoint: NWEndpoint, guest: PartyGuest, clockUs: @escaping @Sendable () -> Int64 = PartyClock.nowUs,
         onChanged: @escaping @Sendable () -> Void) {
        self.endpoint = endpoint
        self.guest = guest
        self.clockUs = clockUs
        self.onChanged = onChanged
    }

    var snapshot: Snapshot { shared.withLock { $0.snapshot } }

    /// How this phone's player is doing: told to the host.
    func report(_ status: PartyStatus, driftUs: Int64?) {
        shared.withLock {
            $0.status = status
            $0.driftUs = driftUs
        }
    }

    func start() {
        queue.async { [self] in
            carryOut([.connect])
            let ticker = DispatchSource.makeTimerSource(queue: queue)
            ticker.schedule(deadline: .now() + 0.05, repeating: 0.05, leeway: .milliseconds(5))
            ticker.setEventHandler { [weak self] in
                guard let self else { return }
                let (status, drift) = shared.withLock { ($0.status, $0.driftUs) }
                carryOut(guest.tick(nowUs: clockUs(), status: status, driftUs: drift))
            }
            self.ticker = ticker
            ticker.resume()
        }
    }

    func leave() {
        queue.async { [self] in carryOut(guest.leave()) }
    }

    /// Cuts the connection as a dead Wi-Fi would (tests: the guest must come back by itself).
    func dropConnectionForTesting() {
        queue.async { [self] in
            hangUp(politely: false)
            carryOut(guest.closed(nowUs: clockUs()))
        }
    }

    // MARK: On the queue

    private func carryOut(_ effects: [PartyGuestEffect]) {
        var changed = false
        for effect in effects {
            switch effect {
            case .send(let line): connection?.send(content: Data((line + "\n").utf8), completion: .idempotent)
            case .connect: connect()
            case .close: hangUp(politely: true)
            case .changed: changed = true
            }
        }
        publish()
        if guest.stage == .ended, let ticker {
            ticker.cancel()
            self.ticker = nil
        }
        if changed { onChanged() }
    }

    private func publish() {
        if guest.stage == .inside, shared.withLock({ $0.snapshot.stage }) != .inside { arrivals += 1 }
        let fresh = Snapshot(stage: guest.stage, end: guest.end, hostName: guest.hostName, members: guest.members, track: guest.track,
                             next: guest.next, timeline: guest.playable, offsetUs: guest.clock.offsetUs, clockBoundUs: guest.clock.boundUs,
                             bestRttUs: guest.clock.bestRttUs, lastRttUs: guest.clock.lastRttUs, base: base, token: guest.token,
                             arrivals: arrivals)
        shared.withLock { $0.snapshot = fresh }
    }

    private func hangUp(politely: Bool) {
        attempt += 1
        buffer = PartyLineBuffer()
        guard let old = connection else { return }
        connection = nil
        old.stateUpdateHandler = nil
        if politely {
            // Lets a last line out before the connection goes.
            old.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .idempotent)
            queue.asyncAfter(deadline: .now() + 0.4) { old.cancel() }
        } else {
            old.cancel()
        }
    }

    private func connect() {
        hangUp(politely: false)
        let mine = attempt
        let fresh = NWConnection(to: endpoint, using: PartyNetwork.parameters())
        connection = fresh
        fresh.stateUpdateHandler = { [weak self, weak fresh] state in
            guard let self, let fresh, mine == attempt else { return }
            switch state {
            case .ready:
                if let peer = PartyNetwork.ipv4(fresh.currentPath?.remoteEndpoint), let port = NWEndpoint.Port(rawValue: peer.port),
                   let address = IPv4Address(peer.address) {
                    base = "http://\(peer.address):\(peer.port)"
                    // Coming back goes straight there: Bonjour may take seconds to answer again.
                    endpoint = .hostPort(host: .ipv4(address), port: port)
                }
                carryOut(guest.connected(nowUs: clockUs()))
                receive(fresh, mine)
            case .waiting(let error):
                // Nobody listens there. Anything else (no Wi-Fi yet, the system's question about the local network still open)
                // may solve itself before the time is up.
                if case .posix(let code) = error, code == .ECONNREFUSED { lost(mine) }
            case .failed, .cancelled:
                lost(mine)
            default:
                break
            }
        }
        fresh.start(queue: queue)
        queue.asyncAfter(deadline: .now() + Self.connectWithin) { [weak self, weak fresh] in
            guard let self, let fresh, fresh.state != .ready else { return }
            lost(mine)
        }
    }

    private func lost(_ which: Int) {
        guard which == attempt else { return }
        hangUp(politely: false)
        carryOut(guest.closed(nowUs: clockUs()))
    }

    private func receive(_ from: NWConnection, _ mine: Int) {
        from.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self, weak from] data, _, done, error in
            guard let self, let from, mine == attempt else { return }
            let atUs = clockUs()
            if let data { buffer.append(data) }
            reading: while mine == attempt {
                switch buffer.next(limit: PartyMessage.maxLineBytes) {
                case .line(let line): carryOut(guest.line(line, nowUs: atUs))
                case .more: break reading
                case .tooLong:
                    lost(mine)
                    return
                }
            }
            guard mine == attempt else { return }
            if done || error != nil { lost(mine) } else { receive(from, mine) }
        }
    }
}

/// A party somebody nearby has open.
nonisolated struct PartyNearby: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let endpoint: NWEndpoint
}

/// Looks for open parties on this Wi-Fi over Bonjour. Runs only while the screen is up and this phone is in no party.
nonisolated final class PartyBrowser: @unchecked Sendable {
    enum Event: Sendable {
        case found([PartyNearby])
        /// The listener turned "Local Network" off for the app: nothing can be found or joined.
        case blocked
    }

    private let queue = DispatchQueue(label: "io.github.redsn0w1877.pixlaudio.party.browser", qos: .userInitiated)
    private let browser: NWBrowser

    init(onEvent: @escaping @Sendable (Event) -> Void) {
        browser = NWBrowser(for: .bonjourWithTXTRecord(type: PartyRules.serviceType, domain: nil), using: PartyNetwork.parameters())
        browser.browseResultsChangedHandler = { results, _ in onEvent(.found(Self.parties(results))) }
        browser.stateUpdateHandler = { state in
            // kDNSServiceErr_PolicyDenied
            if case .waiting(.dns(let code)) = state, code == -65_570 { onEvent(.blocked) }
        }
    }

    func start() { browser.start(queue: queue) }
    func stop() { browser.cancel() }

    private static func parties(_ results: Set<NWBrowser.Result>) -> [PartyNearby] {
        var found: [String: PartyNearby] = [:]
        for result in results {
            guard case .service(let name, _, _, _) = result.endpoint, case .bonjour(let record) = result.metadata,
                  record["v"] == String(PartyRules.version), let id = record["id"], PartyText.isKey(id) else { continue }
            let shown = PartyText.clean(name, max: PartyRules.maxName)
            found[id] = PartyNearby(id: id, name: shown.isEmpty ? "Phone" : shown, endpoint: result.endpoint)
        }
        return found.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }
}
