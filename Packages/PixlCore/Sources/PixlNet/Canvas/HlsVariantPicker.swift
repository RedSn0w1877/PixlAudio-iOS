// Port of Android `data/canvas/HlsVariantPicker.kt`, plus `HlsMediaPlaylist` (iOS only: how to fetch one rendition as
// a single file for the on-disk cache).

import Foundation

/// Picks one rendition from an HLS master playlist, so the player loads a single variant (fast start, no bitrate
/// switching, and the same variant the prefetch cached).
///
/// Rule: among H.264 (`avc1`, decodes everywhere) renditions, the cheapest of the smallest ones whose shorter side
/// covers `targetShortSidePx` (the drawn short side in pixels): sharp, and no bigger than needed. When none is that
/// large, the cheapest of the largest. Both allow `sameSizeTolerance` (short sides that close count as the same size).
/// HEVC is used only when a playlist has no H.264 at all.
public enum HlsVariantPicker {
    /// Short sides this close (fraction) count as the same size, so the cheaper one wins.
    public static let sameSizeTolerance = 0.02

    public struct Variant: Sendable, Hashable {
        public var url: String
        public var width: Int
        public var height: Int
        public var bandwidth: Int64
        public var codecs: String

        public init(url: String, width: Int, height: Int, bandwidth: Int64, codecs: String) {
            self.url = url
            self.width = width
            self.height = height
            self.bandwidth = bandwidth
            self.codecs = codecs
        }

        public var shortSide: Int { min(width, height) }
        public var isAvc: Bool { codecs.range(of: "avc1", options: .caseInsensitive) != nil }
    }

    /// The `#EXT-X-STREAM-INF` renditions of `master`, with relative URIs resolved against `masterUrl`.
    public static func parse(_ master: String, masterUrl: String) -> [Variant] {
        let lines = HlsLines.split(master)
        var out: [Variant] = []
        var i = 0
        while i < lines.count {
            let line = lines[i]
            guard line.hasPrefix("#EXT-X-STREAM-INF:") else {
                i += 1
                continue
            }
            let attrs = HlsLines.attributes(String(line.dropFirst("#EXT-X-STREAM-INF:".count)))
            var j = i + 1
            while j < lines.count, lines[j].isEmpty || lines[j].hasPrefix("#") { j += 1 }
            let uri = j < lines.count ? lines[j] : nil
            let resolution = attrs["RESOLUTION"]?.split(separator: "x").map(String.init)
            let w = resolution.flatMap { $0.count > 0 ? Int($0[0]) : nil }
            let h = resolution.flatMap { $0.count > 1 ? Int($0[1]) : nil }
            if let uri, let w, let h {
                out.append(Variant(url: HlsLines.resolve(base: masterUrl, uri: uri), width: w, height: h,
                                   bandwidth: attrs["BANDWIDTH"].flatMap { Int64($0) } ?? Int64.max,
                                   codecs: attrs["CODECS"] ?? ""))
            }
            i = j + 1
        }
        return out
    }

    public static func pick(_ variants: [Variant], targetShortSidePx: Int) -> Variant? {
        guard !variants.isEmpty else { return nil }
        let avc = variants.filter(\.isAvc)
        let pool = avc.isEmpty ? variants : avc
        // "Sharp enough" and "same size" both allow `sameSizeTolerance` (Android PR #84, 2026-12-09): the player draws a
        // tall video full width, and a 1078x1438 at 4 Mbps must win over a 1080x1440 at 14 Mbps there (both seen live on
        // 2026-12-04). Kotlin's Float maths.
        let tolerance = Float(sameSizeTolerance)
        let sharp = pool.filter { Float($0.shortSide) >= Float(targetShortSidePx) * (1 - tolerance) }
        if let smallest = sharp.map(\.shortSide).min() {
            let ceiling = Float(smallest) * (1 + tolerance)
            return sharp.filter { Float($0.shortSide) <= ceiling }
                .min { ($0.bandwidth, $0.shortSide) < ($1.bandwidth, $1.shortSide) }
        }
        // None is sharp enough: the cheapest of the largest. "Largest" allows `sameSizeTolerance`, so a 1080x1440 at
        // 14 Mbps never wins over a 1078x1438 at 4 Mbps (seen live 2026-12-04).
        // Kotlin `filter { shortSide >= largest * (1 - tol) }.minWith(bandwidth, then -shortSide)`; Float maths there.
        guard let largest = pool.map(\.shortSide).max() else { return nil }
        let floor = Float(largest) * (1 - Float(sameSizeTolerance))
        return pool.filter { Float($0.shortSide) >= floor }
            .min { ($0.bandwidth, -$0.shortSide) < ($1.bandwidth, -$1.shortSide) }
    }
}

/// A variant (media) playlist read as one file to download (iOS: the cover plays from a local file, looped).
///
/// The catalog's motion videos are fragmented MP4: one `.mp4` per rendition, its init section in `#EXT-X-MAP` and every
/// segment an `#EXT-X-BYTERANGE` of the same file, back to back (checked on the live catalog, 2026-12-03). Fetching the
/// pieces in order and writing them one after the other gives a playable fragmented MP4. Pieces that are separate files
/// work the same way. Anything else (MPEG-TS segments, encryption, a live playlist) gives nil: the cover then streams the
/// variant as HLS and nothing is cached.
public struct HlsMediaPlaylist: Sendable, Hashable {
    /// One piece of the file, in order: a URL and an optional byte range (offset, length).
    public struct Piece: Sendable, Hashable {
        public var url: String
        public var offset: Int64?
        public var length: Int64?

        public init(url: String, offset: Int64? = nil, length: Int64? = nil) {
            self.url = url
            self.offset = offset
            self.length = length
        }

        /// The HTTP `Range` header value, or nil for the whole resource.
        public var rangeHeader: String? {
            guard let offset, let length, length > 0 else { return nil }
            return "bytes=\(offset)-\(offset + length - 1)"
        }
    }

    public var pieces: [Piece]
    /// Total seconds of the loop (sum of `#EXTINF`).
    public var durationSeconds: Double

    /// When every piece is a range of one URL, back to back from 0: that URL and the total length (one request).
    public var singleFile: (url: String, length: Int64)? {
        guard let first = pieces.first, pieces.allSatisfy({ $0.url == first.url }) else { return nil }
        var expected: Int64 = 0
        for piece in pieces {
            guard let offset = piece.offset, let length = piece.length, offset == expected, length > 0 else { return nil }
            expected += length
        }
        return expected > 0 ? (first.url, expected) : nil
    }

    public init(pieces: [Piece], durationSeconds: Double) {
        self.pieces = pieces
        self.durationSeconds = durationSeconds
    }

    /// Reads a VOD fragmented-MP4 variant playlist; nil for anything this cache can't turn into one file.
    public static func parse(_ text: String, playlistUrl: String) -> HlsMediaPlaylist? {
        let lines = HlsLines.split(text)
        guard lines.first == "#EXTM3U", lines.contains("#EXT-X-ENDLIST") else { return nil }
        var pieces: [Piece] = []
        var hasMap = false
        var duration = 0.0
        var pendingRange: (length: Int64, offset: Int64?)?
        var lastEnd: [String: Int64] = [:]
        for line in lines {
            if line.hasPrefix("#EXT-X-KEY:") {
                let method = HlsLines.attributes(String(line.dropFirst("#EXT-X-KEY:".count)))["METHOD"]
                if method != nil, method != "NONE" { return nil }
            } else if line.hasPrefix("#EXT-X-MAP:") {
                guard !hasMap, pieces.isEmpty else { return nil }
                let attrs = HlsLines.attributes(String(line.dropFirst("#EXT-X-MAP:".count)))
                guard let uri = attrs["URI"] else { return nil }
                let url = HlsLines.resolve(base: playlistUrl, uri: uri)
                var piece = Piece(url: url)
                if let range = attrs["BYTERANGE"], let parsed = HlsLines.byteRange(range) {
                    piece.length = parsed.length
                    piece.offset = parsed.offset ?? 0
                    lastEnd[url] = (parsed.offset ?? 0) + parsed.length
                }
                pieces.append(piece)
                hasMap = true
            } else if line.hasPrefix("#EXTINF:") {
                let value = line.dropFirst("#EXTINF:".count).split(separator: ",", maxSplits: 1).first.map(String.init) ?? ""
                duration += Double(value.trimmingCharacters(in: .whitespaces)) ?? 0
            } else if line.hasPrefix("#EXT-X-BYTERANGE:") {
                guard let parsed = HlsLines.byteRange(String(line.dropFirst("#EXT-X-BYTERANGE:".count))) else { return nil }
                pendingRange = parsed
            } else if !line.isEmpty, !line.hasPrefix("#") {
                let url = HlsLines.resolve(base: playlistUrl, uri: line)
                // MPEG-TS can't be joined into a file the player opens.
                if url.lowercased().split(separator: "?").first?.hasSuffix(".ts") == true { return nil }
                var piece = Piece(url: url)
                if let range = pendingRange {
                    let offset = range.offset ?? lastEnd[url] ?? 0
                    piece.offset = offset
                    piece.length = range.length
                    lastEnd[url] = offset + range.length
                }
                pendingRange = nil
                pieces.append(piece)
            }
        }
        // A file the player can open needs the init section and at least one fragment.
        guard hasMap, pieces.count >= 2 else { return nil }
        return HlsMediaPlaylist(pieces: pieces, durationSeconds: duration)
    }
}

/// Small shared helpers for reading playlists.
enum HlsLines {
    static func split(_ text: String) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// `NAME=value` pairs of an attribute list; quoted values keep their commas and lose the quotes.
    static func attributes(_ list: String) -> [String: String] {
        var out: [String: String] = [:]
        let chars = Array(list)
        var i = 0
        while i < chars.count {
            var name = ""
            while i < chars.count, chars[i] != "=" {
                if chars[i] != "," && chars[i] != " " { name.append(chars[i]) }
                i += 1
            }
            guard i < chars.count else { break }
            i += 1 // '='
            var value = ""
            if i < chars.count, chars[i] == "\"" {
                i += 1
                while i < chars.count, chars[i] != "\"" {
                    value.append(chars[i])
                    i += 1
                }
                i += 1 // closing quote
                while i < chars.count, chars[i] != "," { i += 1 }
            } else {
                while i < chars.count, chars[i] != "," {
                    value.append(chars[i])
                    i += 1
                }
            }
            if i < chars.count { i += 1 } // ','
            if !name.isEmpty, name.allSatisfy({ $0.isUppercase || $0.isNumber || $0 == "-" || $0 == "_" }) {
                out[name] = value.trimmingCharacters(in: .whitespaces)
            }
        }
        return out
    }

    /// `length[@offset]`.
    static func byteRange(_ text: String) -> (length: Int64, offset: Int64?)? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: "@", omittingEmptySubsequences: false)
        guard let first = parts.first, let length = Int64(first), length > 0 else { return nil }
        if parts.count > 1 {
            guard let offset = Int64(parts[1]), offset >= 0 else { return nil }
            return (length, offset)
        }
        return (length, nil)
    }

    /// Android `HlsVariantPicker.resolve`.
    static func resolve(base: String, uri: String) -> String {
        if uri.hasPrefix("https://") || uri.hasPrefix("http://") { return uri }
        guard let schemeEnd = base.range(of: "://") else { return uri }
        let scheme = base[..<schemeEnd.lowerBound]
        let rest = base[schemeEnd.upperBound...]
        if uri.hasPrefix("/") {
            let host = rest.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
            return "\(scheme)://\(host)\(uri)"
        }
        guard let lastSlash = base.lastIndex(of: "/") else { return uri }
        return String(base[..<lastSlash]) + "/" + uri
    }
}
