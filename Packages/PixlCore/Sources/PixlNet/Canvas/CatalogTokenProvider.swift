// Port of Android `data/canvas/CatalogTokenProvider.kt`: the catalog's bearer token.

import Foundation
import PixlFoundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A bearer token for the catalog, and which kind it is (they go to different hosts).
public struct CatalogToken: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        /// A developer token from the build settings (official host).
        case configured
        /// The anonymous token the public web player ships in its script bundle.
        case web
    }

    public var value: String
    public var kind: Kind

    public init(value: String, kind: Kind) {
        self.value = value
        self.kind = kind
    }
}

/// The scraped web token and its `exp` (seconds since 1970).
public struct StoredCanvasToken: Sendable, Hashable {
    public var token: String
    public var expiresAtSec: Int64

    public init(token: String, expiresAtSec: Int64) {
        self.token = token
        self.expiresAtSec = expiresAtSec
    }
}

/// Where the scraped web token survives process restarts (a few hundred bytes).
public protocol CanvasTokenStore: Sendable {
    func load() -> StoredCanvasToken?
    func save(_ stored: StoredCanvasToken?)
}

/// Hands out a catalog token: the configured developer token when there is one (until the catalog rejects it),
/// otherwise the anonymous token of the public web player, the way open-source tools get it: fetch the player page,
/// find its `index` script bundle, take the JWT whose payload says `iss = AMPWebPlay` and whose `exp` is still ahead.
/// It is cached (memory + `store`) until `refreshMarginSec` before `exp`, and dropped at once when the catalog answers
/// 401/403. One scrape at a time: concurrent callers wait for the running one.
///
/// Only public pages are fetched, with no cookies and nothing about the listener.
public actor CatalogTokenProvider {
    public static let webPlayerOrigin = "https://music.apple.com"
    public static let webPlayerPage = "\(webPlayerOrigin)/us/browse"
    /// Refresh this long before the token's `exp` (seconds).
    public static let refreshMarginSec: Int64 = 300

    static let webIssuer = "AMPWebPlay"
    static let browserHeaders = [HTTPHeader("Accept", "text/html,application/javascript,*/*")]
    static let requestTimeoutSeconds: Double = 15

    private let http: any HTTPClient
    private let store: any CanvasTokenStore
    private let configuredToken: String
    private let nowSec: @Sendable () -> Int64
    private var configuredRejected = false
    private var cached: StoredCanvasToken?
    private var loadedFromStore = false
    private var scraping: Task<Scrape, Never>?

    /// Why the last web-token fetch gave nothing ("page HTTP 403", "no web token in bundle", an error kind...), for
    /// Developer mode; nil after a fetch that worked (Android `lastFailure`).
    public private(set) var lastFailure: String?

    /// A scrape's outcome: the token, or a short reason naming the step that failed.
    enum Scrape: Sendable {
        case token(StoredCanvasToken)
        case failure(String)
    }

    public init(http: any HTTPClient, store: any CanvasTokenStore, configuredToken: String,
                nowSec: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970) }) {
        self.http = http
        self.store = store
        self.configuredToken = configuredToken
        self.nowSec = nowSec
    }

    /// Whether a configured developer token is still in use.
    public var hasConfiguredToken: Bool {
        !configuredToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !configuredRejected
    }

    /// The token to use now; `preferWeb` skips the configured one. Nil when none can be had.
    public func token(preferWeb: Bool = false) async -> CatalogToken? {
        if !preferWeb, hasConfiguredToken { return CatalogToken(value: configuredToken, kind: .configured) }
        if !loadedFromStore {
            loadedFromStore = true
            if cached == nil { cached = store.load() }
        }
        if let current = cached, current.expiresAtSec - Self.refreshMarginSec > nowSec() {
            return CatalogToken(value: current.token, kind: .web)
        }
        let task: Task<Scrape, Never>
        if let running = scraping {
            task = running
        } else {
            let http = self.http, now = nowSec()
            task = Task { await Self.scrape(http: http, nowSec: now) }
            scraping = task
        }
        let outcome = await task.value
        if scraping == task { scraping = nil }
        let fresh: StoredCanvasToken
        switch outcome {
        case .token(let token):
            fresh = token
            lastFailure = nil
        case .failure(let why):
            lastFailure = why
            return nil
        }
        if cached != fresh {
            cached = fresh
            store.save(fresh)
        }
        return CatalogToken(value: fresh.token, kind: .web)
    }

    /// The catalog refused `token`: never hand it out again.
    public func invalidate(_ token: CatalogToken) {
        switch token.kind {
        case .configured:
            configuredRejected = true
        case .web:
            if cached?.token == token.value {
                cached = nil
                store.save(nil)
            }
        }
    }

    /// Never throws: a failure is a short reason saying which step failed (Android `scrapeOrReason`).
    static func scrape(http: any HTTPClient, nowSec: Int64) async -> Scrape {
        do {
            let page = try await http.send(HTTPRequest(url: webPlayerPage, headers: browserHeaders,
                                                       timeout: requestTimeoutSeconds))
            guard page.isSuccessful else { return .failure("page HTTP \(page.statusCode)") }
            guard let bundlePath = findBundlePath(page.text) else { return .failure("no script bundle in page") }
            let bundle = try await http.send(HTTPRequest(url: webPlayerOrigin + bundlePath, headers: browserHeaders,
                                                         timeout: requestTimeoutSeconds))
            guard bundle.isSuccessful else { return .failure("bundle HTTP \(bundle.statusCode)") }
            guard let token = pickWebToken(bundle.text, nowSec: nowSec) else { return .failure("no web token in bundle") }
            return .token(token)
        } catch let error as HTTPTransportError {
            return .failure(error.kind)
        } catch {
            return .failure(String(describing: type(of: error)))
        }
    }

    /// The web player's main script bundle path in its HTML, e.g. `/assets/index~abc.js`.
    public static func findBundlePath(_ html: String) -> String? {
        firstMatch(#"/assets/index[^"'\s<>]*?\.js"#, in: html).first
    }

    /// The web token in `script` that is still valid at `nowSec`, the latest-expiring one if several.
    public static func pickWebToken(_ script: String, nowSec: Int64) -> StoredCanvasToken? {
        var best: StoredCanvasToken?
        for jwt in firstMatch(#"eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+"#, in: script, all: true) {
            guard let claims = decodeClaims(jwt), claims.iss == webIssuer,
                  claims.exp - refreshMarginSec > nowSec else { continue }
            if best == nil || claims.exp > best!.expiresAtSec {
                best = StoredCanvasToken(token: jwt, expiresAtSec: claims.exp)
            }
        }
        return best
    }

    /// (iss, exp) of a JWT, or nil when its payload can't be read.
    public static func decodeClaims(_ jwt: String) -> (iss: String, exp: Int64)? {
        let parts = jwt.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 else { return nil }
        var base64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        guard let data = Data(base64Encoded: base64),
              let object = try? JSONParser().parse(String(decoding: data, as: UTF8.self)).objectValue,
              let issValue = object["iss"], let expValue = object["exp"] else { return nil }
        let iss: String
        switch issValue {
        case .string(let s): iss = s
        case .number(let n): iss = n
        case .bool(let b): iss = b ? "true" : "false"
        default: return nil
        }
        guard let exp = KotlinxJSON.long(expValue) else { return nil }
        return (iss, exp)
    }

    private static func firstMatch(_ pattern: String, in text: String, all: Bool = false) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        if !all {
            guard let match = regex.firstMatch(in: text, range: range), let r = Range(match.range, in: text) else {
                return []
            }
            return [String(text[r])]
        }
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }
}
