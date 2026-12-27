import Foundation
import Network
import PixlLibrary

/// What Listen Party's sockets have in common (docs/listen-party-spec.md, sections 2 and 3).
nonisolated enum PartyNetwork {
    /// Plain TCP over IPv4 (what both apps announce and what the invite carries), never over the mobile network, and without
    /// Nagle's delay: a ping that waits for company measures the wait.
    static func parameters() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = 8
        let parameters = NWParameters(tls: nil, tcp: tcp)
        parameters.prohibitedInterfaceTypes = [.cellular]
        parameters.serviceClass = .responsiveData
        if let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options { ip.version = .v4 }
        return parameters
    }

    /// `192.168.1.20` for an endpoint that is an IPv4 address, whatever interface it was seen on.
    static func ipv4(_ endpoint: NWEndpoint?) -> (address: String, port: UInt16)? {
        guard case .hostPort(let host, let port)? = endpoint else { return nil }
        let bytes: [UInt8]
        switch host {
        case .ipv4(let address): bytes = Array(address.rawValue)
        case .ipv6(let address):
            guard let mapped = address.asIPv4 else { return nil }
            bytes = Array(mapped.rawValue)
        default: return nil
        }
        return (bytes.map(String.init).joined(separator: "."), port.rawValue)
    }

    /// This phone's address on the Wi-Fi it is on (or on the hotspot it shares), for the invite. Nil without either.
    static func wifiAddress() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var found: [(name: String, address: String)] = []
        var next = list
        while let entry = next {
            next = entry.pointee.ifa_next
            guard let socketAddress = entry.pointee.ifa_addr, socketAddress.pointee.sa_family == UInt8(AF_INET),
                  Int32(entry.pointee.ifa_flags) & IFF_UP != 0 else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(socketAddress, socklen_t(socketAddress.pointee.sa_len), &text, socklen_t(text.count), nil, 0,
                              NI_NUMERICHOST) == 0 else { continue }
            let address = String(decoding: text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            found.append((String(cString: entry.pointee.ifa_name), address))
        }
        let usable = found.filter { PartyInvite.isPrivateIPv4($0.address) && !$0.address.hasPrefix("127.") }
        return (usable.first { $0.name.hasPrefix("en") } ?? usable.first { $0.name.hasPrefix("bridge") })?.address
    }

    /// Letters and digits nobody can guess: the invite's code, the tokens and the ids of a party.
    static func secret(_ length: Int) -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789")
        var random = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &random)] })
    }
}

/// Cuts a connection's bytes into lines. A line longer than the limit ends the connection.
nonisolated struct PartyLineBuffer {
    private var bytes: [UInt8] = []

    mutating func append(_ data: Data) { bytes.append(contentsOf: data) }

    enum Next: Equatable {
        case line(String)
        case more
        case tooLong
    }

    mutating func next(limit: Int) -> Next {
        guard let end = bytes.firstIndex(of: 0x0A) else { return bytes.count > limit ? .tooLong : .more }
        guard end <= limit else { return .tooLong }
        var line = bytes[..<end]
        if line.last == 0x0D { line = line.dropLast() }
        let text = String(decoding: line, as: UTF8.self)
        bytes.removeSubrange(...end)
        return .line(text)
    }
}
