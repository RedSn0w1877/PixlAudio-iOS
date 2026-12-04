// Port of Android `data/canvas/CatalogCanvasSource.kt`: source A, the catalog's album motion art (`editorialVideo`),
// found by ISRC.
//
// One request per ISRC, checked against a live reply on 2026-12-03 (fixtures under `Tests/PixlNetTests/Fixtures/canvas/`):
//
// `GET /v1/catalog/us/songs?filter[isrc]=…&include=albums&extend[albums]=editorialVideo`
//
// - `data[]` = every catalog song with that ISRC (the original album, singles, label compilations); an unknown ISRC
//   gives `data: []`.
// - `data[].relationships.albums.data[].attributes.editorialVideo` = the album's motion art, keyed `motionDetailTall` /
//   `motionTallVideo3x4` (3:4) and `motionDetailSquare` / `motionSquareVideo1x1` (1:1), each `{ video: <HLS master>,
//   previewFrame: { url, width, height, bgColor, … } }`. Only albums that have motion art carry the key.
// - The web token is only accepted with `Origin: https://music.apple.com` (401 without it).
//
// Album choice: a non-compilation album first (the artist's own release), then the order given. Within it, tall before
// square. Video URLs must be https on the catalog's media hosts.
//
// The storefront is fixed to `us`: nothing about the listener (not even their country) is sent.

import Foundation
import PixlFoundation

public struct CatalogCanvasSource: CanvasSource {
    public static let sourceId = "catalog"
    public static let defaultStorefront = "us"
    /// Failures about the token start with this, so Developer mode can name the step (Android `TOKEN_PREFIX`).
    public static let tokenPrefix = "token: "
    static let webHost = "https://amp-api.music.apple.com"
    static let officialHost = "https://api.music.apple.com"
    static let requestTimeoutSeconds: Double = 12

    static let tallKeys = ["motionDetailTall", "motionTallVideo3x4"]
    static let squareKeys = ["motionDetailSquare", "motionSquareVideo1x1"]

    public let id = CatalogCanvasSource.sourceId
    private let http: any HTTPClient
    private let tokens: CatalogTokenProvider
    private let storefront: String

    public init(http: any HTTPClient, tokens: CatalogTokenProvider, storefront: String = CatalogCanvasSource.defaultStorefront) {
        self.http = http
        self.tokens = tokens
        self.storefront = storefront
    }

    /// One request's outcome: a refused token is told apart from every real answer.
    private enum Attempt {
        case unauthorized
        case answer(CanvasLookup)
    }

    public func lookup(isrc: String) async throws -> CanvasLookup {
        guard let first = await tokens.token() else { return await noToken() }
        let firstResult = await lookup(isrc, with: first)
        // The official host may leave motion art out; ask the web host before calling it "none".
        if first.kind == .configured {
            let refused: Bool
            switch firstResult {
            case .unauthorized: refused = true
            case .answer(.notFound(.noMotionArt)): refused = false
            case .answer(let lookup): return lookup
            }
            if refused { await tokens.invalidate(first) }
            guard let web = await tokens.token(preferWeb: true) else { return await noToken() }
            return await retryOnce(isrc, with: web)
        }
        switch firstResult {
        case .answer(let lookup):
            return lookup
        case .unauthorized:
            await tokens.invalidate(first)
            guard let fresh = await tokens.token(preferWeb: true) else { return await noToken() }
            return await retryOnce(isrc, with: fresh)
        }
    }

    private func retryOnce(_ isrc: String, with token: CatalogToken) async -> CanvasLookup {
        switch await lookup(isrc, with: token) {
        case .answer(let lookup):
            return lookup
        case .unauthorized:
            await tokens.invalidate(token)
            return .failed(Self.tokenPrefix + "refused twice")
        }
    }

    /// No token could be had: the provider's reason for it (page HTTP 403, no web token in bundle...).
    private func noToken() async -> CanvasLookup {
        .failed(Self.tokenPrefix + (await tokens.lastFailure ?? "none"))
    }

    private func lookup(_ isrc: String, with token: CatalogToken) async -> Attempt {
        var headers = [HTTPHeader("Authorization", "Bearer \(token.value)"), HTTPHeader("Accept", "application/json")]
        if token.kind == .web { headers.append(HTTPHeader("Origin", CatalogTokenProvider.webPlayerOrigin)) }
        let request = HTTPRequest(url: Self.songsByIsrcUrl(kind: token.kind, storefront: storefront, isrc: isrc),
                                  headers: headers, timeout: Self.requestTimeoutSeconds)
        let response: HTTPResponse
        do {
            response = try await http.send(request)
        } catch let error as HTTPTransportError {
            return .answer(.failed(error.kind))
        } catch {
            return .answer(.failed(String(describing: type(of: error))))
        }
        switch response.statusCode {
        case 200...299: return .answer(Self.parseSongsResponse(response.text))
        case 401, 403: return .unauthorized
        case 404: return .answer(.notFound(.noMatch))
        default: return .answer(.failed("HTTP \(response.statusCode)"))
        }
    }

    public static func songsByIsrcUrl(kind: CatalogToken.Kind, storefront: String, isrc: String) -> String {
        let host = kind == .web ? webHost : officialHost
        return "\(host)/v1/catalog/\(storefront)/songs?filter%5Bisrc%5D=\(isrc)&include=albums&extend%5Balbums%5D=editorialVideo"
    }

    /// `^[A-Z0-9]{12}$`.
    public static func isValidIsrc(_ isrc: String) -> Bool {
        let bytes = Array(isrc.utf8)
        return bytes.count == 12 && bytes.allSatisfy { (0x30...0x39).contains($0) || (0x41...0x5A).contains($0) }
    }

    /// Turns a `songs?filter[isrc]` reply into a lookup result. Pure; tested on recorded replies.
    public static func parseSongsResponse(_ body: String) -> CanvasLookup {
        guard let root = try? JSONParser().parse(body).objectValue else { return .failed("unreadable reply") }
        guard let songs = root["data"]?.arrayValue else { return .failed("no data") }
        if songs.isEmpty { return .notFound(.noMatch) }
        var albums: [JSONObject] = []
        for song in songs {
            guard let related = song.objectValue?["relationships"]?.objectValue?["albums"]?.objectValue?["data"]?.arrayValue
            else { continue }
            for album in related { if let object = album.objectValue { albums.append(object) } }
        }
        // Stable: non-compilations first, each group in the order given.
        let ranked = albums.filter { !isCompilation($0) } + albums.filter(isCompilation)
        for album in ranked {
            guard let video = album["attributes"]?.objectValue?["editorialVideo"]?.objectValue else { continue }
            if let cover = pickVideo(video) { return .found(cover) }
        }
        return .notFound(.noMotionArt)
    }

    private static func isCompilation(_ album: JSONObject) -> Bool {
        album["attributes"]?.objectValue?["isCompilation"]?.boolValue == true
    }

    private static func pickVideo(_ editorialVideo: JSONObject) -> AnimatedCover? {
        for key in tallKeys { if let cover = entry(editorialVideo, key, .tall) { return cover } }
        for key in squareKeys { if let cover = entry(editorialVideo, key, .square) { return cover } }
        // Keys change over the years: anything else with a video, its shape from its name.
        for member in editorialVideo {
            let key = member.key
            let shape: CanvasShape = key.range(of: "Tall", options: .caseInsensitive) != nil ? .tall : .square
            if key.range(of: "Artist", options: .caseInsensitive) != nil { continue }
            if let cover = entry(editorialVideo, key, shape) { return cover }
        }
        return nil
    }

    private static func entry(_ editorialVideo: JSONObject, _ key: String, _ shape: CanvasShape) -> AnimatedCover? {
        guard let item = editorialVideo[key]?.objectValue, let video = item["video"]?.stringValue,
              isAllowedMediaUrl(video) else { return nil }
        let frame = item["previewFrame"]?.objectValue
        let preview = frame?["url"]?.stringValue.flatMap { isAllowedMediaUrl($0) ? $0 : nil }
        let background = frame?["bgColor"]?.stringValue.flatMap { hex -> String? in
            hex.count == 6 && hex.allSatisfy { $0.isLetter || $0.isNumber } ? hex : nil
        }
        return AnimatedCover(sourceId: sourceId, videoUrl: video, shape: shape, previewFrameUrl: preview,
                             backgroundHex: background)
    }

    /// Only https URLs on the catalog's media hosts (`*.apple.com`, `*.mzstatic.com`) are ever handed to a player or an
    /// image loader.
    public static func isAllowedMediaUrl(_ url: String) -> Bool {
        guard url.hasPrefix("https://") else { return false }
        let rest = url.dropFirst("https://".count)
        let authority = rest.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
        let host = (authority.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).first ?? "").lowercased()
        return host.hasSuffix(".apple.com") || host.hasSuffix(".mzstatic.com")
    }
}
