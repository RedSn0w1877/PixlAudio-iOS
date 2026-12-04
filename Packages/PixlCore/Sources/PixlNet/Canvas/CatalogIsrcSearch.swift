// Port of Android `data/canvas/CatalogIsrcSearch.kt` (branch `player-fullbleed`, 2026-12-04).

import Foundation
import PixlFoundation

/// The ISRC of a song that has none in the library (a track imported from an album page, a YouTube Music pick, a local
/// file without the tag), found by a strict catalog search on its title, artist and length:
///
/// `GET /v1/catalog/us/search?term=<artist> <title>&types=songs&limit=10` (same host, token and Origin as
/// `CatalogCanvasSource`; checked live on 2026-12-04, each song carries `attributes.isrc`).
///
/// Strict means: the normalized titles are equal (featured credits and "remastered" tags aside, so a live / remix /
/// instrumental take never stands in for the studio one), the song's main artist is one of the candidate's artists,
/// and the lengths agree within `durationToleranceMs` when both are known. Nothing about the listener is sent; the term
/// is the song's own title and artist.
public struct CatalogIsrcSearch: Sendable {
    public enum Result: Sendable, Hashable {
        case found(isrc: String)
        /// The catalog answered, nothing matched strictly. `candidates`: how many songs it offered.
        case noMatch(candidates: Int)
        case failed(String)
    }

    /// One catalog song from a search reply.
    public struct Candidate: Sendable, Hashable {
        public var title: String
        public var artist: String
        public var durationMs: Int64
        public var isrc: String

        public init(title: String, artist: String, durationMs: Int64, isrc: String) {
            self.title = title
            self.artist = artist
            self.durationMs = durationMs
            self.isrc = isrc
        }
    }

    /// Lengths must agree this closely (ms) when both are known: a radio edit or a remaster differs more.
    public static let durationToleranceMs: Int64 = 3_000
    static let limit = 10
    static let maxTermChars = 120
    static let requestTimeoutSeconds: Double = 12

    private let http: any HTTPClient
    private let tokens: CatalogTokenProvider
    private let storefront: String

    public init(http: any HTTPClient, tokens: CatalogTokenProvider,
                storefront: String = CatalogCanvasSource.defaultStorefront) {
        self.http = http
        self.tokens = tokens
        self.storefront = storefront
    }

    /// A reply: the parsed candidates, a failure, or a refused token.
    private enum Reply {
        case candidates([Candidate])
        case failure(Result)
        case unauthorized
    }

    public func find(title: String, artist: String, durationMs: Int64) async -> Result {
        guard let term = Self.searchTerm(title: title, artist: artist) else { return .noMatch(candidates: 0) }
        guard let first = await tokens.token() else { return await noToken() }
        let answer = await ask(first, term: term)
        if case .unauthorized = answer {
            await tokens.invalidate(first)
            guard let fresh = await tokens.token(preferWeb: true) else { return await noToken() }
            let retry = await ask(fresh, term: term)
            if case .unauthorized = retry {
                await tokens.invalidate(fresh)
                return .failed(CatalogCanvasSource.tokenPrefix + "refused twice")
            }
            return Self.result(retry, title: title, artist: artist, durationMs: durationMs)
        }
        return Self.result(answer, title: title, artist: artist, durationMs: durationMs)
    }

    private func noToken() async -> Result {
        .failed(CatalogCanvasSource.tokenPrefix + (await tokens.lastFailure ?? "none"))
    }

    private func ask(_ token: CatalogToken, term: String) async -> Reply {
        var headers = [HTTPHeader("Authorization", "Bearer \(token.value)"), HTTPHeader("Accept", "application/json")]
        if token.kind == .web { headers.append(HTTPHeader("Origin", CatalogTokenProvider.webPlayerOrigin)) }
        let request = HTTPRequest(url: Self.searchUrl(kind: token.kind, storefront: storefront, term: term),
                                  headers: headers, timeout: Self.requestTimeoutSeconds)
        let response: HTTPResponse
        do {
            response = try await http.send(request)
        } catch let error as HTTPTransportError {
            return .failure(.failed("search: " + error.kind))
        } catch {
            return .failure(.failed("search: " + String(describing: type(of: error))))
        }
        switch response.statusCode {
        case 200...299:
            guard let candidates = Self.parseCandidates(response.text) else {
                return .failure(.failed("search: unreadable reply"))
            }
            return .candidates(candidates)
        case 401, 403: return .unauthorized
        case 404: return .candidates([])
        default: return .failure(.failed("search: HTTP \(response.statusCode)"))
        }
    }

    private static func result(_ reply: Reply, title: String, artist: String, durationMs: Int64) -> Result {
        switch reply {
        case .failure(let result): return result
        case .unauthorized: return .failed("search: unexpected")
        case .candidates(let candidates):
            if let hit = bestMatch(title: title, artist: artist, durationMs: durationMs, candidates: candidates) {
                return .found(isrc: hit.isrc)
            }
            return .noMatch(candidates: candidates.count)
        }
    }

    // MARK: Pure parts (tested)

    public static func searchUrl(kind: CatalogToken.Kind, storefront: String, term: String) -> String {
        let host = kind == .web ? CatalogCanvasSource.webHost : CatalogCanvasSource.officialHost
        return "\(host)/v1/catalog/\(storefront)/search?term=\(formEncode(term))&types=songs&limit=\(limit)"
    }

    /// Java `URLEncoder.encode(term, UTF-8)` with `+` turned into `%20`: letters, digits and `.-*_` stay, every other
    /// UTF-8 byte is `%XX` (upper-case hex).
    static func formEncode(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for byte in text.utf8 {
            switch byte {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x2E, 0x2D, 0x2A, 0x5F:
                out.unicodeScalars.append(Unicode.Scalar(byte))
            case 0x20:
                out += "%20"
            default:
                out += "%" + String(byte, radix: 16, uppercase: true).leftPadded(to: 2)
            }
        }
        return out
    }

    /// "<main artist> <title>" without tags, or nil when the song can't be searched for.
    public static func searchTerm(title: String, artist: String) -> String? {
        guard let main = mainArtist(artist) else { return nil }
        let cleanTitle = stripTags(title).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }
        return String("\(main) \(cleanTitle)".prefix(maxTermChars))
    }

    private static let unknownArtists: Set<String> = ["unknown artist", "<unknown>", "various artists", ""]

    /// The first credited artist, or nil for an unknown one.
    public static func mainArtist(_ artist: String) -> String? {
        guard let first = splitArtists(artist).first, !unknownArtists.contains(normalize(first)) else { return nil }
        return first
    }

    static func splitArtists(_ artist: String) -> [String] {
        Patterns.artistSplit.split(artist)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Bracketed or dashed tags that don't change which recording it is.
    static func isNeutralTag(_ tag: String) -> Bool {
        let t = tag.lowercased()
        return t.hasPrefix("feat") || t.hasPrefix("ft.") || t.hasPrefix("ft ") || t.hasPrefix("with ")
            || t.contains("remaster") || t == "explicit" || t == "clean" || t.contains("bonus track")
            || t == "single version" || t == "album version" || t == "original mix"
    }

    /// The title without featured credits and remaster tags; other tags (live, remix...) stay.
    static func stripTags(_ title: String) -> String {
        var t = Patterns.bracketed.replace(title) { match, group in
            isNeutralTag(group.trimmingCharacters(in: .whitespacesAndNewlines)) ? "" : match
        }
        if let dash = Patterns.dashTail.firstMatch(t),
           isNeutralTag(dash.group.trimmingCharacters(in: .whitespacesAndNewlines)) {
            t.removeSubrange(dash.range)
        }
        t = Patterns.featuringTail.replace(t) { _, _ in "" }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Lower case, no accents, words separated by one space, "&" read as "and".
    public static func normalize(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars
        where scalar.properties.generalCategory != .nonspacingMark {
            scalars.append(scalar)
        }
        let spaced = String(scalars).replacingOccurrences(of: "&", with: " and ")
        return Patterns.notWord.replace(spaced) { _, _ in " " }.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func normalizedTitle(_ title: String) -> String { normalize(stripTags(title)) }

    /// Every candidate in a search reply that has an ISRC; nil when the reply can't be read.
    public static func parseCandidates(_ body: String) -> [Candidate]? {
        guard let root = try? JSONParser().parse(body).objectValue else { return nil }
        guard let results = root["results"]?.objectValue,
              let data = results["songs"]?.objectValue?["data"]?.arrayValue else { return [] }
        return data.compactMap { item -> Candidate? in
            guard let attributes = item.objectValue?["attributes"]?.objectValue,
                  let isrc = attributes["isrc"]?.stringValue?.uppercased(), CatalogCanvasSource.isValidIsrc(isrc),
                  let title = attributes["name"]?.stringValue else { return nil }
            return Candidate(title: title, artist: attributes["artistName"]?.stringValue ?? "",
                             durationMs: attributes["durationInMillis"].flatMap(KotlinxJSON.long) ?? 0, isrc: isrc)
        }
    }

    /// The strict match among `candidates` (the closest in length if several), or nil.
    public static func bestMatch(title: String, artist: String, durationMs: Int64, candidates: [Candidate]) -> Candidate? {
        let wantTitle = normalizedTitle(title)
        guard !wantTitle.isEmpty, let main = mainArtist(artist) else { return nil }
        let wantArtist = normalize(main)
        guard !wantArtist.isEmpty else { return nil }
        let matching = candidates.filter { c in
            normalizedTitle(c.title) == wantTitle && artistMatches(wantArtist, c.artist)
                && (durationMs <= 0 || c.durationMs <= 0 || abs(c.durationMs - durationMs) <= durationToleranceMs)
        }
        // Kotlin `minByOrNull`: the first of equals wins.
        func distance(_ c: Candidate) -> Int64 {
            durationMs > 0 && c.durationMs > 0 ? abs(c.durationMs - durationMs) : Int64.max / 2
        }
        var best: Candidate?
        for c in matching where best == nil || distance(c) < distance(best!) { best = c }
        return best
    }

    /// The song's main artist is one of the candidate's credited artists (whole names, not parts of words).
    static func artistMatches(_ wantNormalized: String, _ candidateArtist: String) -> Bool {
        if splitArtists(candidateArtist).contains(where: { normalize($0) == wantNormalized }) { return true }
        return " \(normalize(candidateArtist)) ".contains(" \(wantNormalized) ")
    }

    /// Android's regexes (Java syntax, the same in ICU).
    private enum Patterns {
        static let bracketed = Pattern(#"\s*[(\[]([^)\]]*)[)\]]"#)
        static let featuringTail = Pattern(#"\s+(feat\.|ft\.|featuring)\s+.*$"#, caseInsensitive: true)
        static let dashTail = Pattern(#"\s+-\s+(.*)$"#)
        static let notWord = Pattern(#"[^\p{L}\p{Nd}]+"#)
        static let artistSplit = Pattern(#"\s*(?:,|;|/|&|\+|\bx\b|\bfeat\.|\bft\.|\bfeaturing\b)\s*"#,
                                         caseInsensitive: true)
    }
}

/// A compiled `NSRegularExpression` with Kotlin's `replace { }`, `find` and `split`.
private struct Pattern: @unchecked Sendable {
    let regex: NSRegularExpression?

    init(_ pattern: String, caseInsensitive: Bool = false) {
        regex = try? NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
    }

    private func matches(_ text: String) -> [NSTextCheckingResult] {
        regex?.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) ?? []
    }

    /// Each match replaced by `transform(whole match, group 1 or "")`.
    func replace(_ text: String, _ transform: (String, String) -> String) -> String {
        var out = ""
        var last = text.startIndex
        for match in matches(text) {
            guard let range = Range(match.range, in: text) else { continue }
            let group = match.numberOfRanges > 1 ? Range(match.range(at: 1), in: text).map { String(text[$0]) } ?? "" : ""
            out += text[last..<range.lowerBound]
            out += transform(String(text[range]), group)
            last = range.upperBound
        }
        out += text[last...]
        return out
    }

    /// The first match's range and its group 1.
    func firstMatch(_ text: String) -> (range: Range<String.Index>, group: String)? {
        guard let match = regex?.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let range = Range(match.range, in: text) else { return nil }
        let group = Range(match.range(at: 1), in: text).map { String(text[$0]) } ?? ""
        return (range, group)
    }

    /// Kotlin `CharSequence.split(Regex)`: the pieces between matches, empty ones kept.
    func split(_ text: String) -> [String] {
        var out: [String] = []
        var last = text.startIndex
        for match in matches(text) {
            guard let range = Range(match.range, in: text) else { continue }
            out.append(String(text[last..<range.lowerBound]))
            last = range.upperBound
        }
        out.append(String(text[last...]))
        return out
    }
}

private extension String {
    func leftPadded(to length: Int) -> String {
        count >= length ? self : String(repeating: "0", count: length - count) + self
    }
}
