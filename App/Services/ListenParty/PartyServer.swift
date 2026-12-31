import Foundation
import Network
import PixlLibrary

/// The host's one port (docs/listen-party-spec.md, section 3): control lines and the audio itself share it. The first line of
/// a connection says which it is.
///
/// Every decision is `PartyHost`'s and runs on `queue`, which is also where the sockets answer: a ping is stamped the moment
/// it is read and its answer the moment it is written, with nothing in between (never on the main thread).
nonisolated final class PartyServer: @unchecked Sendable {
    struct Snapshot: Equatable, Sendable {
        var members: [PartyMember] = []
        var requests: [PartyJoinRequest] = []
    }

    enum Event: Sendable {
        /// Listening on this port.
        case ready(UInt16)
        case changed(Snapshot)
        /// The port could not be opened, or was taken away.
        case failed(String)
    }

    private final class Connection: @unchecked Sendable {
        enum Mode { case first, control, media }
        let id: Int
        let nw: NWConnection
        let openedUs: Int64
        var mode = Mode.first
        var buffer = PartyLineBuffer()
        var head: [String] = []
        var closing = false
        var serving: Task<Void, Never>?

        init(id: Int, nw: NWConnection, openedUs: Int64) {
            self.id = id
            self.nw = nw
            self.openedUs = openedUs
        }
    }

    private static let maxConnections = 32
    private static let firstLineUs: Int64 = 10_000_000

    private let queue = DispatchQueue(label: "io.github.redsn0w1877.pixlaudio.party.host", qos: .userInteractive)
    private let clockUs: @Sendable () -> Int64
    private let audio: @Sendable (String) async -> (any PartyAudioSource)?
    private let onEvent: @Sendable (Event) -> Void
    /// Announced over Bonjour (nil: tests, which join by address).
    private let service: NWListener.Service?

    // Only touched on `queue`.
    private var host: PartyHost
    private var listener: NWListener?
    private var connections: [Int: Connection] = [:]
    private var nextId = 1
    private var ticker: (any DispatchSourceTimer)?
    private var closed = false

    init(host: PartyHost, advertisedName: String?, clockUs: @escaping @Sendable () -> Int64 = PartyClock.nowUs,
         audio: @escaping @Sendable (String) async -> (any PartyAudioSource)?, onEvent: @escaping @Sendable (Event) -> Void) {
        self.host = host
        self.clockUs = clockUs
        self.audio = audio
        self.onEvent = onEvent
        service = advertisedName.map {
            NWListener.Service(name: $0, type: PartyRules.serviceType, domain: nil,
                               txtRecord: NWTXTRecord(["v": String(PartyRules.version), "id": host.partyId]))
        }
    }

    func start() {
        queue.async { [self] in
            do {
                let listener = try NWListener(using: PartyNetwork.parameters())
                listener.service = service
                listener.stateUpdateHandler = { [weak self, weak listener] state in
                    guard let self else { return }
                    switch state {
                    case .ready: onEvent(.ready(listener?.port?.rawValue ?? 0))
                    case .failed(let error): if !closed { onEvent(.failed(error.localizedDescription)) }
                    default: break
                    }
                }
                listener.newConnectionHandler = { [weak self] in self?.accept($0) }
                self.listener = listener
                listener.start(queue: queue)
            } catch {
                onEvent(.failed(error.localizedDescription))
            }
            let ticker = DispatchSource.makeTimerSource(queue: queue)
            ticker.schedule(deadline: .now() + 1, repeating: 1)
            ticker.setEventHandler { [weak self] in self?.tick() }
            self.ticker = ticker
            ticker.resume()
        }
    }

    /// Runs `body` where the party's decisions are made and carries out what it asks for.
    func run(_ body: @escaping @Sendable (inout PartyHost) -> [PartyHostEffect]) {
        queue.async { [self] in
            guard !closed else { return }
            carryOut(body(&host))
        }
    }

    /// Tells every guest that it is over, then lets go of the port.
    func close() {
        queue.async { [self] in
            guard !closed else { return }
            carryOut(host.end())
            closed = true
            ticker?.cancel()
            listener?.cancel()
            // The goodbyes are on their way; what is still open a moment later is cut.
            queue.asyncAfter(deadline: .now() + 0.5) { [self] in
                for connection in connections.values { drop(connection) }
                connections.removeAll()
            }
        }
    }

    // MARK: On the queue

    private func tick() {
        let now = clockUs()
        for connection in connections.values where connection.mode == .first && now - connection.openedUs > Self.firstLineUs {
            drop(connection)
        }
        carryOut(host.tick(nowUs: now))
    }

    private func carryOut(_ effects: [PartyHostEffect]) {
        var changed = false
        for effect in effects {
            switch effect {
            case .send(let conn, let line):
                if let connection = connections[conn], !connection.closing { send(line, on: connection) }
            case .close(let conn):
                if let connection = connections[conn] { hangUp(connection) }
            case .changed:
                changed = true
            }
        }
        if changed { onEvent(.changed(Snapshot(members: host.members, requests: host.requests))) }
    }

    private func send(_ line: String, on connection: Connection) {
        connection.nw.send(content: Data((line + "\n").utf8), completion: .idempotent)
    }

    /// Lets the last line out, then closes.
    private func hangUp(_ connection: Connection) {
        guard !connection.closing else { return }
        connection.closing = true
        connection.nw.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .idempotent)
        queue.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.drop(connection) }
    }

    private func drop(_ connection: Connection) {
        connection.closing = true
        connection.serving?.cancel()
        connection.nw.cancel()
        connections[connection.id] = nil
    }

    private func accept(_ nw: NWConnection) {
        guard !closed, connections.count < Self.maxConnections, let peer = PartyNetwork.ipv4(nw.endpoint),
              PartyInvite.isPrivateIPv4(peer.address) else {
            nw.cancel()
            return
        }
        let connection = Connection(id: nextId, nw: nw, openedUs: clockUs())
        nextId += 1
        connections[connection.id] = connection
        nw.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection else { return }
            switch state {
            case .failed, .cancelled: ended(connection)
            default: break
            }
        }
        nw.start(queue: queue)
        receive(connection)
    }

    private func receive(_ connection: Connection) {
        connection.nw.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self, weak connection] data, _, done, error in
            guard let self, let connection else { return }
            let atUs = clockUs()
            if let data, !data.isEmpty, !connection.closing {
                connection.buffer.append(data)
                read(connection, atUs)
            }
            if error != nil || (done && connection.mode != .media) {
                ended(connection)
            } else if !connection.closing, !done {
                receive(connection)
            }
        }
    }

    private func ended(_ connection: Connection) {
        guard connections[connection.id] != nil else { return }
        let wasControl = connection.mode == .control
        drop(connection)
        if wasControl { carryOut(host.closed(connection.id)) }
    }

    private func read(_ connection: Connection, _ atUs: Int64) {
        while !connection.closing {
            let limit = connection.mode == .control ? PartyMessage.maxLineBytes : PartyHTTP.maxHeadBytes
            switch connection.buffer.next(limit: limit) {
            case .more:
                return
            case .tooLong:
                ended(connection)
                return
            case .line(let line):
                switch connection.mode {
                case .first where PartyHTTP.isHTTP(line):
                    connection.mode = .media
                    connection.head = [line]
                case .first:
                    connection.mode = .control
                    host.connected(connection.id, nowUs: atUs)
                    control(connection, line, atUs)
                case .control:
                    control(connection, line, atUs)
                case .media:
                    guard connection.serving == nil else { return }
                    if line.isEmpty {
                        serve(connection)
                    } else if connection.head.count < 100 {
                        connection.head.append(line)
                    } else {
                        ended(connection)
                    }
                }
            }
        }
    }

    private func control(_ connection: Connection, _ line: String, _ atUs: Int64) {
        if line.hasPrefix("ping ") {
            guard let answer = PartyPing.answer(line, t1: atUs, t2: clockUs()) else { return }
            send(answer, on: connection)
            host.alive(connection.id, nowUs: atUs)
        } else {
            carryOut(host.line(connection.id, line, nowUs: atUs))
        }
    }

    // MARK: The media route

    private func serve(_ connection: Connection) {
        let nw = connection.nw
        guard let request = PartyHTTP.parse(connection.head) else {
            return answer(connection, PartyHTTP.error(400, "Bad Request"))
        }
        guard host.mayFetch(token: request.token, key: request.key) else {
            return answer(connection, PartyHTTP.error(403, "Forbidden"))
        }
        let audio = self.audio
        connection.serving = Task { [weak self, weak connection] in
            guard let source = await audio(request.key) else {
                self?.finish(connection, PartyHTTP.error(404, "Not Found"))
                return
            }
            guard let info = try? await source.info() else {
                self?.finish(connection, PartyHTTP.error(503, "Not Ready"))
                return
            }
            let slice = PartyHTTP.slice(request.range, total: info.length)
            let head = PartyHTTP.head(slice, total: info.length, mime: info.mime)
            if request.headOnly || slice.status == 416 {
                self?.finish(connection, head)
                return
            }
            do {
                try await nw.sendAll(Data(head.utf8))
                var at = slice.start
                while at <= slice.endInclusive {
                    try Task.checkCancellation()
                    let data = try await source.read(from: at, upTo: slice.endInclusive + 1)
                    // Fewer bytes than were promised: cutting the connection is the honest answer.
                    guard !data.isEmpty else { throw CancellationError() }
                    try await nw.sendAll(data)
                    at += Int64(data.count)
                }
                self?.finish(connection, nil)
            } catch {
                nw.cancel()
            }
        }
    }

    private func answer(_ connection: Connection, _ head: String) {
        connection.nw.send(content: Data(head.utf8), completion: .idempotent)
        hangUp(connection)
    }

    /// From the serving task: a last word (or none), then the end of the answer. The connection goes once everything is out.
    private func finish(_ connection: Connection?, _ head: String?) {
        guard let connection else { return }
        connection.nw.send(content: head.map { Data($0.utf8) }, contentContext: .finalMessage, isComplete: true,
                           completion: .contentProcessed { [weak self] _ in
            guard let self else { return }
            queue.asyncAfter(deadline: .now() + 1) { [weak self] in self?.drop(connection) }
        })
    }
}

nonisolated extension NWConnection {
    /// Sends `data` and waits until the connection has taken it: what paces the audio to the guest's reading.
    func sendAll(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }
}
