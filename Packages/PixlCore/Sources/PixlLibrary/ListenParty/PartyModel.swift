import Foundation

/// The numbers both platforms share. Times are microseconds of a phone's own monotonic clock unless a name says otherwise.
public enum PartyRules {
    public static let version = 1

    /// The Bonjour service a host announces while its party is open.
    public static let serviceType = "_pixlparty._tcp"

    /// Phones in one party, the host included.
    public static let maxDevices = 4

    /// People waiting for an answer at once; more are turned away.
    public static let maxPending = 4

    /// A guest that says nothing for this long has left the room.
    public static let guestSilentUs: Int64 = 10_000_000

    /// A guest that hears nothing for this long looks for the host again.
    public static let hostSilentUs: Int64 = 6_000_000

    /// How long a guest keeps trying to come back before the party counts as over for it.
    public static let reconnectForUs: Int64 = 30_000_000
    public static let reconnectEveryUs: Int64 = 1_500_000

    /// A request the host leaves unanswered.
    public static let askForUs: Int64 = 60_000_000

    /// After "Not now" the same phone is turned away without asking again for this long.
    public static let deniedForUs: Int64 = 60_000_000

    /// Right after joining a guest measures the host's clock quickly, then keeps it fresh in short bursts.
    public static let firstPings = 10
    public static let pingsPerBurst = 3
    public static let pingGapUs: Int64 = 50_000
    public static let pingEveryUs: Int64 = 2_000_000

    /// How often a guest tells the host how it is doing.
    public static let reportEveryUs: Int64 = 2_000_000

    /// The timing slider: a phone that sounds late can be told to play up to this much earlier (or later).
    public static let maxNudgeMs = 500

    public static let maxName = 40
    public static let maxText = 200
    public static let maxURL = 600
}

/// Text that came from another phone: control characters out, trimmed, capped (in Unicode scalars).
public enum PartyText {
    public static func clean(_ text: String?, max: Int) -> String {
        guard let text else { return "" }
        var out = String.UnicodeScalarView()
        var count = 0
        for c in text.unicodeScalars {
            if count >= max { break }
            let v = c.value
            if v < 0x20 || (0x7F...0x9F).contains(v) || isDirectionMark(v) { continue }
            out.append(c)
            count += 1
        }
        while out.first == " " { out.removeFirst() }
        while out.last == " " { out.removeLast() }
        return String(out)
    }

    /// Marks that turn text around: a name must not be able to rewrite the sentence it is shown in.
    private static func isDirectionMark(_ v: UInt32) -> Bool {
        v == 0x200E || v == 0x200F || (0x202A...0x202E).contains(v) || (0x2066...0x2069).contains(v)
    }

    /// Track keys, tokens and ids travel in a URL path: letters, digits, `-` and `_` only.
    public static func isKey(_ text: String?) -> Bool {
        guard let text, (1...64).contains(text.utf8.count) else { return false }
        return text.utf8.allSatisfy {
            switch $0 {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x2D, 0x5F: true
            default: false
            }
        }
    }

    /// Cover art is loaded from the web by each phone itself, never from an address the host makes up on the network.
    public static func artURL(_ text: String?) -> String {
        guard let text, text.utf8.count <= PartyRules.maxURL, text.hasPrefix("https://"),
              text.utf8.allSatisfy({ $0 > 0x20 && $0 < 0x7F }) else { return "" }
        return text
    }
}

/// What is playing, as the guests see it. `key` names the audio on the host's media route.
public struct PartyTrack: Equatable, Sendable {
    public var key: String
    public var title: String
    public var artist: String
    public var album: String
    public var artURL: String
    public var durationMs: Int64
    public var mime: String

    public init(key: String, title: String, artist: String, album: String, artURL: String, durationMs: Int64, mime: String) {
        self.key = key
        self.title = title
        self.artist = artist
        self.album = album
        self.artURL = artURL
        self.durationMs = durationMs
        self.mime = mime
    }

    public init?(_ message: PartyMessage) {
        guard let key = message["key"], PartyText.isKey(key) else { return nil }
        self.init(
            key: key,
            title: PartyText.clean(message["title"], max: PartyRules.maxText),
            artist: PartyText.clean(message["artist"], max: PartyRules.maxText),
            album: PartyText.clean(message["album"], max: PartyRules.maxText),
            artURL: PartyText.artURL(message["art"]),
            durationMs: min(max(message.long("dur") ?? 0, 0), 86_400_000),
            mime: PartyMime.clean(message["mime"])
        )
    }

    public var fields: [PartyMessage.Field] {
        [
            .init("key", key), .init("title", title), .init("artist", artist), .init("album", album),
            .init("art", artURL), .init("dur", String(durationMs)), .init("mime", mime),
        ]
    }
}

/// Where the host's playback is: at host time `atUs` the listener of the host's phone hears `posUs` of `key`, moving at
/// `ratePpm` (1 000 000 = normal speed). Everything a guest does follows from this one line.
public struct PartyTimeline: Equatable, Sendable {
    public static let normalPpm: Int64 = 1_000_000

    public var seq: Int64
    public var key: String
    public var playing: Bool
    public var posUs: Int64
    public var atUs: Int64
    public var ratePpm: Int64

    public init(seq: Int64, key: String, playing: Bool, posUs: Int64, atUs: Int64, ratePpm: Int64) {
        self.seq = seq
        self.key = key
        self.playing = playing
        self.posUs = posUs
        self.atUs = atUs
        self.ratePpm = ratePpm
    }

    public init?(_ message: PartyMessage) {
        guard let key = message["key"], PartyText.isKey(key), let seq = message.long("seq"), let pos = message.long("pos"),
              let at = message.long("at"), let rate = message.long("rate"), (0...86_400_000_000).contains(pos),
              (250_000...4_000_000).contains(rate) else { return nil }
        self.init(seq: seq, key: key, playing: message.flag("play"), posUs: pos, atUs: at, ratePpm: rate)
    }

    public func position(at hostUs: Int64) -> Int64 {
        playing ? posUs &+ ((hostUs &- atUs) &* ratePpm) / Self.normalPpm : posUs
    }

    public var message: PartyMessage {
        PartyMessage("time", [
            .init("seq", String(seq)), .init("key", key), .init("play", playing ? "1" : "0"), .init("pos", String(posUs)),
            .init("at", String(atUs)), .init("rate", String(ratePpm)),
        ])
    }
}

/// How a guest is doing, in the words the wire uses.
public enum PartyStatus: String, Sendable, CaseIterable {
    case loading
    case catchingUp = "catching"
    case inSync = "synced"
    case paused
    case cannotPlay = "failed"

    public init(wire: String?) { self = wire.flatMap(PartyStatus.init(rawValue:)) ?? .loading }
}

/// A phone in the party. The host is the first one and has the id `host`.
public struct PartyMember: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let platform: String
    public let status: PartyStatus

    public init(id: String, name: String, platform: String, status: PartyStatus) {
        self.id = id
        self.name = name
        self.platform = platform
        self.status = status
    }
}

public enum PartyMime {
    public static let webm = "audio/webm"
    public static let mp4 = "audio/mp4"
    public static let flac = "audio/flac"
    public static let mpeg = "audio/mpeg"
    public static let unknown = "application/octet-stream"

    /// The audio types a party carries; anything else is unknown (the guest's player looks at the bytes).
    public static func clean(_ type: String?) -> String {
        guard let type else { return unknown }
        let plain = String(type.prefix { $0 != ";" }).trimmingCharacters(in: .whitespacesAndNewlines)
        switch plain {
        case webm, "video/webm": return webm
        case mp4, "video/mp4", "audio/x-m4a", "audio/m4a", "audio/aac": return mp4
        case flac, "audio/x-flac": return flac
        case mpeg, "audio/mp3": return mpeg
        default: return unknown
        }
    }

    /// What a file is, from its first bytes.
    public static func sniff(_ head: [UInt8]) -> String {
        if head.starts(with: [0x1A, 0x45, 0xDF, 0xA3]) { return webm }
        if head.count >= 8, head[4..<8].elementsEqual([0x66, 0x74, 0x79, 0x70]) { return mp4 }
        if head.starts(with: [0x66, 0x4C, 0x61, 0x43]) { return flac }
        if head.starts(with: [0x49, 0x44, 0x33]) { return mpeg }
        if head.count >= 2, head[0] == 0xFF, head[1] & 0xE0 == 0xE0 { return mpeg }
        return unknown
    }

    /// The extension the media address ends in: AVFoundation decides how to open a stream partly from it.
    public static func fileExtension(_ mime: String) -> String {
        switch mime {
        case webm: "webm"
        case mp4: "m4a"
        case flac: "flac"
        case mpeg: "mp3"
        default: "bin"
        }
    }
}
