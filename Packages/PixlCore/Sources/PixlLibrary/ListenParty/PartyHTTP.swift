import Foundation

/// The media route: `GET /t/<key>.<ext>?k=<token>` with an optional single byte range. Just enough HTTP/1.1 for two players.
public struct PartyMediaRequest: Equatable, Sendable {
    public let key: String
    public let token: String
    public let headOnly: Bool
    public let range: String?
}

/// The bytes to answer with: `status` 200, 206 or 416 (then the bounds mean nothing).
public struct PartyMediaSlice: Equatable, Sendable {
    public let status: Int
    public let start: Int64
    public let endInclusive: Int64

    public var length: Int64 { status == 416 ? 0 : endInclusive - start + 1 }
}

public enum PartyHTTP {
    public static let maxHeadBytes = 16_384

    public static func isHTTP(_ firstLine: String) -> Bool { firstLine.hasPrefix("GET ") || firstLine.hasPrefix("HEAD ") }

    public static func path(key: String, mime: String, token: String) -> String {
        "/t/\(key).\(PartyMime.fileExtension(mime))?k=\(token)"
    }

    /// Nil for anything but the one route. `lines` are the request line and the headers, without line ends.
    public static func parse(_ lines: [String]) -> PartyMediaRequest? {
        guard let first = lines.first else { return nil }
        let parts = first.split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1."), parts[0] == "GET" || parts[0] == "HEAD",
              parts[1].hasPrefix("/t/") else { return nil }
        let target = parts[1].dropFirst(3)
        let path = target.prefix { $0 != "?" }
        let key = String(path.prefix { $0 != "." })
        let query = target.dropFirst(path.count + 1)
        guard let pair = query.split(separator: "&", omittingEmptySubsequences: false).first(where: { $0.hasPrefix("k=") }) else {
            return nil
        }
        let token = String(pair.dropFirst(2))
        guard PartyText.isKey(key), PartyText.isKey(token) else { return nil }
        var range: String?
        for line in lines.dropFirst() {
            guard let at = line.firstIndex(of: ":"), line[..<at].lowercased() == "range" else { continue }
            range = line[line.index(after: at)...].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return PartyMediaRequest(key: key, token: token, headOnly: parts[0] == "HEAD", range: range)
    }

    /// Which bytes of a file of `total` bytes `range` asks for. Something that is not a single byte range means the whole file.
    public static func slice(_ range: String?, total: Int64) -> PartyMediaSlice {
        let whole = PartyMediaSlice(status: 200, start: 0, endInclusive: total - 1)
        let none = PartyMediaSlice(status: 416, start: 0, endInclusive: 0)
        guard let range, range.hasPrefix("bytes="), !range.contains(",") else { return whole }
        let spec = range.dropFirst(6).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let dash = spec.firstIndex(of: "-") else { return whole }
        let first = String(spec[..<dash])
        let last = String(spec[spec.index(after: dash)...])
        if first.isEmpty {
            guard let count = PartyMessage.parseLong(last) else { return whole }
            if count <= 0 { return none }
            return PartyMediaSlice(status: 206, start: max(0, total - count), endInclusive: total - 1)
        }
        guard let start = PartyMessage.parseLong(first), start >= 0 else { return whole }
        var end = total - 1
        if !last.isEmpty {
            guard let given = PartyMessage.parseLong(last), given >= 0 else { return whole }
            end = given
        }
        if start >= total || end < start { return none }
        return PartyMediaSlice(status: 206, start: start, endInclusive: min(end, total - 1))
    }

    /// The whole head of the answer, blank line included.
    public static func head(_ slice: PartyMediaSlice, total: Int64, mime: String) -> String {
        var out = "HTTP/1.1 \(slice.status)"
        switch slice.status {
        case 200: out += " OK\r\n"
        case 206: out += " Partial Content\r\n"
        default: out += " Range Not Satisfiable\r\n"
        }
        if slice.status == 416 {
            out += "Content-Range: bytes */\(total)\r\n"
        } else {
            out += "Content-Type: \(mime)\r\n"
            if slice.status == 206 { out += "Content-Range: bytes \(slice.start)-\(slice.endInclusive)/\(total)\r\n" }
        }
        out += "Accept-Ranges: bytes\r\n"
        out += "Content-Length: \(slice.length)\r\n"
        out += "Cache-Control: no-store\r\n"
        out += "Connection: close\r\n\r\n"
        return out
    }

    public static func error(_ status: Int, _ reason: String) -> String {
        "HTTP/1.1 \(status) \(reason)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
    }
}

/// The code on the host's screen: where the party is and the word that opens the door.
public struct PartyInvite: Equatable, Sendable {
    public static let prefix = "pixlaudio://party"

    public let host: String
    public let port: Int
    public let code: String

    public init(host: String, port: Int, code: String) {
        self.host = host
        self.port = port
        self.code = code
    }

    public func encode() -> String { "\(Self.prefix)?h=\(host)&p=\(port)&c=\(code)" }

    /// Only a private IPv4 address: an invite never sends a phone out to the internet.
    public init?(_ text: String) {
        guard text.utf16.count <= 200, text.hasPrefix(Self.prefix + "?") else { return nil }
        var host = ""
        var port = 0
        var code = ""
        for part in text.dropFirst(Self.prefix.count + 1).split(separator: "&", omittingEmptySubsequences: false) {
            let value = String(part.dropFirst(2))
            if part.hasPrefix("h=") {
                host = value
            } else if part.hasPrefix("p=") {
                port = PartyMessage.parseLong(value).flatMap { (1...65_535).contains($0) ? Int($0) : nil } ?? 0
            } else if part.hasPrefix("c=") {
                code = value
            }
        }
        guard Self.isPrivateIPv4(host), port != 0, PartyText.isKey(code) else { return nil }
        self.init(host: host, port: port, code: code)
    }

    public static func isPrivateIPv4(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        var n: [Int] = []
        for part in parts {
            guard (1...3).contains(part.utf8.count), part.utf8.allSatisfy({ (0x30...0x39).contains($0) }),
                  let value = Int(part), value <= 255 else { return false }
            n.append(value)
        }
        return n[0] == 10 || (n[0] == 172 && (16...31).contains(n[1])) || (n[0] == 192 && n[1] == 168)
            || (n[0] == 169 && n[1] == 254) || (n[0] == 100 && (64...127).contains(n[1])) || n[0] == 127
    }
}
