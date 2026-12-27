import Foundation

/// One line of a Listen Party's control channel: `type key=value key=value`, ending in a line feed on the wire
/// (docs/listen-party-spec.md, section 4). A port of the Android module `:listenparty`, held to its golden scripts.
///
/// Values are percent-encoded UTF-8 (everything but `A-Z a-z 0-9 - _ . ~` becomes `%XX`), so a line never holds a space
/// or a line feed of its own. Unknown types and keys are ignored by whoever reads them.
///
/// Numbers that came from another phone are added and multiplied with the wrapping operators everywhere in this folder:
/// a made-up time must give a wrong position, as it does on Android, and never a crash.
public struct PartyMessage: Equatable, Sendable {
    public struct Field: Equatable, Sendable {
        public let name: String
        public let value: String
        public init(_ name: String, _ value: String) {
            self.name = name
            self.value = value
        }
    }

    /// Longest line accepted, in bytes. A track with long names stays well below it.
    public static let maxLineBytes = 8_192
    public static let maxFields = 40

    public let type: String
    public let fields: [Field]

    public init(_ type: String, _ fields: [Field] = []) {
        self.type = type
        self.fields = fields
    }

    public subscript(_ key: String) -> String? { fields.first { $0.name == key }?.value }

    public func long(_ key: String) -> Int64? { self[key].flatMap(Self.parseLong) }

    public func int(_ key: String) -> Int? { long(key).flatMap { Int32(exactly: $0) }.map(Int.init) }

    public func flag(_ key: String) -> Bool { self[key] == "1" }

    /// The line without its line feed.
    public func encode() -> String {
        var out = Array(type.utf8)
        for field in fields {
            out.append(0x20)
            out.append(contentsOf: field.name.utf8)
            out.append(0x3D)
            for c in field.value.utf8 {
                if Self.isPlain(c) {
                    out.append(c)
                } else {
                    out.append(0x25)
                    out.append(Self.hex[Int(c >> 4)])
                    out.append(Self.hex[Int(c & 15)])
                }
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static let hex = Array("0123456789ABCDEF".utf8)

    /// Nil for anything that is not a well-formed line.
    public static func parse(_ line: String) -> PartyMessage? {
        let bytes = Array(line.utf8)
        guard !bytes.isEmpty, bytes.count <= maxLineBytes else { return nil }
        let parts = bytes.split(separator: 0x20, omittingEmptySubsequences: false)
        guard parts.count <= maxFields + 1, isName(parts[0]) else { return nil }
        var fields: [Field] = []
        fields.reserveCapacity(parts.count - 1)
        for part in parts.dropFirst() {
            guard let at = part.firstIndex(of: 0x3D), at > part.startIndex, isName(part[..<at]),
                  let value = unescape(part[(at + 1)...]) else { return nil }
            fields.append(Field(String(decoding: part[..<at], as: UTF8.self), value))
        }
        return PartyMessage(String(decoding: parts[0], as: UTF8.self), fields)
    }

    private static func isName(_ text: ArraySlice<UInt8>) -> Bool {
        !text.isEmpty && text.count <= 16
            && text.allSatisfy { (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) || $0 == 0x5F }
    }

    private static func isPlain(_ c: UInt8) -> Bool {
        switch c {
        case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x2D, 0x5F, 0x2E, 0x7E: true
        default: false
        }
    }

    private static func unescape(_ text: ArraySlice<UInt8>) -> String? {
        var out: [UInt8] = []
        out.reserveCapacity(text.count)
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            if c == 0x25 {
                guard i + 2 < text.endIndex, let high = hex.firstIndex(of: text[i + 1]),
                      let low = hex.firstIndex(of: text[i + 2]) else { return nil }
                out.append(UInt8(high * 16 + low))
                i += 3
            } else {
                guard isPlain(c) else { return nil }
                out.append(c)
                i += 1
            }
        }
        return String(validating: out, as: UTF8.self)
    }

    /// A plain decimal of at most 18 digits, with an optional minus sign.
    public static func parseLong(_ text: String) -> Int64? {
        var digits = Substring(text).utf8
        let negative = digits.first == 0x2D
        if negative { digits = digits.dropFirst() }
        guard (1...18).contains(digits.count) else { return nil }
        var value: Int64 = 0
        for c in digits {
            guard (0x30...0x39).contains(c) else { return nil }
            value = value * 10 + Int64(c - 0x30)
        }
        return negative ? -value : value
    }
}
