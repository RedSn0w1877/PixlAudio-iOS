import Foundation
import Testing
import PixlFoundation
@testable import PixlNet

// Animated covers: ports of Android's `data/canvas` tests (branch `live-canvas`, 2026-12-03) against the same recorded
// replies (`Fixtures/canvas/`, live catalog 2026-12-03), plus the iOS-only one-file plan of a variant playlist.

enum CanvasFixtures {
    static func text(_ file: String) throws -> String {
        let name = (file as NSString).deletingPathExtension
        let ext = (file as NSString).pathExtension
        let url = try #require(Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures/canvas"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The AMPWebPlay token in web_player_bundle.js expires at this second (2027-02-10).
    static let webTokenExp: Int64 = 1_802_212_378
    /// "now" in the tests: 2026-12-03, well before `webTokenExp`.
    static let nowSec: Int64 = 1_796_328_000
    /// The tall motion video of "you seem pretty sad for a girl so in love" (the cure, USUG12601729).
    static let foundTallVideo =
        "https://mvod.itunes.apple.com/itunes-assets/HLSVideo211/v4/bd/e4/6a/bde46aad-a50d-d29d-ef83-a986019c38d0/P1327674764_default.m3u8"
}

final class MemoryTokenStore: CanvasTokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: StoredCanvasToken?

    init(_ stored: StoredCanvasToken? = nil) { value = stored }

    var stored: StoredCanvasToken? {
        lock.lock(); defer { lock.unlock() }
        return value
    }

    func load() -> StoredCanvasToken? { stored }

    func save(_ stored: StoredCanvasToken?) {
        lock.lock(); value = stored; lock.unlock()
    }
}

actor MemoryCacheStore: CanvasCacheStore {
    var rows: [String: CachedCanvas] = [:]

    func get(isrc: String) async throws -> CachedCanvas? { rows[isrc] }
    func put(_ entry: CachedCanvas) async throws { rows[entry.isrc] = entry }
    func delete(isrc: String) async throws { rows[isrc] = nil }
    func deleteExpired(nowMs: Int64) async throws { rows = rows.filter { $0.value.expiresAtMs > nowMs } }
    func markVideoCached(isrc: String, variantUrl: String?) async throws { rows[isrc]?.cachedVariantUrl = variantUrl }
    func clear() { rows = [:] }
}

extension FixtureHTTPClient {
    var catalogRequests: [HTTPRequest] { requests.filter { $0.url.contains("/v1/catalog/") } }
    var scrapeRequests: [HTTPRequest] { requests.filter { $0.url.hasPrefix(CatalogTokenProvider.webPlayerOrigin) } }
}

// MARK: - CanvasGate

@Suite struct CanvasGateTests {
    let wifi = CanvasGate.Conditions(unmetered: true, online: true)
    let cellular = CanvasGate.Conditions(unmetered: false, online: true)
    let offline = CanvasGate.Conditions(unmetered: false, online: false)

    @Test func defaultIsWifiOnlyAndUnknownValuesFallBackToIt() {
        #expect(AnimatedCoversMode.default == .wifiOnly)
        #expect(AnimatedCoversMode.fromStorageKey(nil) == .wifiOnly)
        #expect(AnimatedCoversMode.fromStorageKey("nonsense") == .wifiOnly)
        for mode in AnimatedCoversMode.allCases { #expect(AnimatedCoversMode.fromStorageKey(mode.storageKey) == mode) }
        #expect(AnimatedCoversMode.wifiOnly.storageKey == "wifi_only")
    }

    @Test func offDoesNothingAtAll() {
        #expect(!CanvasGate.mayLookUp(.off, wifi))
        #expect(!CanvasGate.mayPlay(.off, wifi, videoCached: true))
        #expect(!CanvasGate.mayPrefetchVideo(.off, wifi, videoCached: false))
        #expect(!CanvasGate.mayPrefetchLookup(.off, wifi))
    }

    @Test func wifiOnlyUsesTheNetworkOnlyWhenUnmeteredAndCachedVideosPlayAnywhere() {
        let mode = AnimatedCoversMode.wifiOnly
        #expect(CanvasGate.mayLookUp(mode, wifi))
        #expect(!CanvasGate.mayLookUp(mode, cellular))
        #expect(CanvasGate.mayPlay(mode, wifi, videoCached: false))
        #expect(!CanvasGate.mayPlay(mode, cellular, videoCached: false))
        #expect(CanvasGate.mayPlay(mode, cellular, videoCached: true))
        #expect(CanvasGate.mayPlay(mode, offline, videoCached: true))
    }

    @Test func alwaysStreamsOnCellularButPrefetchesTheNextVideoOnlyOnWifi() {
        let mode = AnimatedCoversMode.always
        #expect(CanvasGate.mayLookUp(mode, cellular))
        #expect(CanvasGate.mayPlay(mode, cellular, videoCached: false))
        #expect(!CanvasGate.mayPrefetchVideo(mode, cellular, videoCached: false))
        #expect(CanvasGate.mayPrefetchVideo(mode, wifi, videoCached: false))
        #expect(!CanvasGate.mayPrefetchVideo(mode, wifi, videoCached: true))
        #expect(!CanvasGate.mayLookUp(mode, offline))
    }

    @Test func lowDataModeOnCellularStopsStreamingAndPrefetchLookupsEvenWithAlways() {
        var saver = cellular
        saver.dataSaver = true
        #expect(!CanvasGate.mayPlay(.always, saver, videoCached: false))
        #expect(!CanvasGate.mayPrefetchLookup(.always, saver))
        #expect(CanvasGate.mayPlay(.always, saver, videoCached: true))
    }

    @Test func lowPowerModeAndReduceMotionStopPlayback() {
        for mode in [AnimatedCoversMode.always, .wifiOnly] {
            var battery = wifi
            battery.batterySaver = true
            var motion = wifi
            motion.reduceMotion = true
            #expect(!CanvasGate.mayPlay(mode, battery, videoCached: true))
            #expect(!CanvasGate.mayPlay(mode, motion, videoCached: true))
        }
        var battery = wifi
        battery.batterySaver = true
        #expect(!CanvasGate.mayPrefetchVideo(.always, battery, videoCached: false))
    }
}

// MARK: - CanvasResolver

@Suite struct CanvasResolverTests {
    static let isrc = "USUG12601729"
    /// A source stamps its own id on what it finds: this is what source "a" returns.
    let cover = AnimatedCover(sourceId: "a", videoUrl: "https://mvod.itunes.apple.com/a.m3u8", shape: .tall)

    final class ScriptedSource: CanvasSource, @unchecked Sendable {
        let id: String
        private let lock = NSLock()
        private var _answer: CanvasLookup
        private var _calls = 0

        init(_ id: String, _ answer: CanvasLookup) {
            self.id = id
            _answer = answer
        }

        var answer: CanvasLookup {
            get { lock.lock(); defer { lock.unlock() }; return _answer }
            set { lock.lock(); _answer = newValue; lock.unlock() }
        }

        var calls: Int {
            lock.lock(); defer { lock.unlock() }
            return _calls
        }

        func lookup(isrc: String) async throws -> CanvasLookup {
            lock.withLock {
                _calls += 1
                return _answer
            }
        }
    }

    final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Int64 = 1_000_000_000_000
        var now: Int64 {
            get { lock.lock(); defer { lock.unlock() }; return value }
            set { lock.lock(); value = newValue; lock.unlock() }
        }
    }

    let clock = Clock()
    let store = MemoryCacheStore()

    func resolver(_ sources: any CanvasSource...) -> CanvasResolver {
        let clock = self.clock
        return CanvasResolver(sources: sources, cache: store, nowMs: { clock.now })
    }

    @Test func aHitIsCachedFor30DaysThenAskedAgain() async throws {
        let source = ScriptedSource("a", .found(cover))
        let r = resolver(source)
        let first = await r.resolve(Self.isrc)
        #expect(!first.cacheHit)
        #expect(first.cover == cover)
        let row = try #require(await store.rows[Self.isrc])
        #expect(row.expiresAtMs == clock.now + CanvasCachePolicy.hitTtlMs)

        clock.now += CanvasCachePolicy.hitTtlMs - 1
        let second = await r.resolve(Self.isrc)
        #expect(second.cacheHit)
        #expect(second.cover == cover)
        #expect(source.calls == 1)

        clock.now += 1
        #expect(!(await r.resolve(Self.isrc)).cacheHit)
        #expect(source.calls == 2)
    }

    @Test func aMissIsCachedFor7Days() async throws {
        let source = ScriptedSource("a", .notFound(.noMotionArt))
        let r = resolver(source)
        _ = await r.resolve(Self.isrc)
        let row = try #require(await store.rows[Self.isrc])
        #expect(row.expiresAtMs == clock.now + CanvasCachePolicy.missTtlMs)
        #expect(!row.found)

        clock.now += CanvasCachePolicy.missTtlMs - 1
        #expect((await r.resolve(Self.isrc)).cacheHit)
        clock.now += 1
        _ = await r.resolve(Self.isrc)
        #expect(source.calls == 2)
    }

    @Test func aFailureIsNeverCachedAndRestsForAFewMinutes() async {
        let source = ScriptedSource("a", .failed("HTTP 503"))
        let r = resolver(source)
        #expect((await r.resolve(Self.isrc)).lookup.isFailed)
        #expect(await store.rows.isEmpty)

        let resting = await r.resolve(Self.isrc)
        #expect(source.calls == 1) // resting
        // The rest still says what went wrong (Developer mode shows it).
        guard case .failed(let message) = resting.lookup else {
            Issue.record("expected a failure, got \(resting.lookup)")
            return
        }
        #expect(message.hasPrefix("HTTP 503"), "\(message)")

        clock.now += CanvasCachePolicy.failureBackoffMs
        source.answer = .found(cover)
        #expect((await r.resolve(Self.isrc)).cover == cover)
        #expect(source.calls == 2)
    }

    @Test func theChainStopsAtTheFirstSourceThatFindsACover() async {
        var b = cover
        b.sourceId = "b"
        var c = cover
        c.sourceId = "c"
        let first = ScriptedSource("a", .notFound(.noMatch))
        let second = ScriptedSource("b", .found(b))
        let third = ScriptedSource("c", .found(c))
        let result = await resolver(first, second, third).resolve(Self.isrc)
        #expect(result.cover?.sourceId == "b")
        #expect(third.calls == 0)
        #expect(await store.rows[Self.isrc]?.sourceId == "b")
    }

    @Test func aFoundCoverWinsOverAFailureAndAFailureBlocksCachingAMiss() async {
        let failing = ScriptedSource("a", .failed("x"))
        let finding = ScriptedSource("b", .found(cover))
        #expect((await resolver(failing, finding).resolve(Self.isrc)).cover != nil)

        await store.clear()
        let none = ScriptedSource("c", .notFound(.noMatch))
        let result = await resolver(ScriptedSource("a", .failed("x")), none).resolve("GBAAA0000002")
        #expect(result.lookup.isFailed)
        #expect(await store.rows.isEmpty)
    }

    @Test func anInvalidIsrcIsNeverLookedUp() async {
        let source = ScriptedSource("a", .found(cover))
        let result = await resolver(source).resolve("not-an-isrc")
        #expect(result.cover == nil)
        #expect(source.calls == 0)
    }

    @Test func forgetDropsTheCachedAnswerAndMarkVideoCachedIsRemembered() async {
        let source = ScriptedSource("a", .found(cover))
        let r = resolver(source)
        _ = await r.resolve(Self.isrc)
        await r.markVideoCached(Self.isrc, variantUrl: "https://mvod.itunes.apple.com/v.m3u8")
        #expect(await r.cached(Self.isrc)?.cachedVariantUrl == "https://mvod.itunes.apple.com/v.m3u8")

        await r.forget(Self.isrc)
        #expect(await r.cached(Self.isrc) == nil)
    }

    @Test func anEntryStampedInTheFutureIsStale() {
        let now = clock.now
        var entry = CachedCanvas(isrc: Self.isrc, sourceId: "a", found: true,
                                 resolvedAtMs: now + 2 * CanvasCachePolicy.dayMs,
                                 expiresAtMs: now + 30 * CanvasCachePolicy.dayMs)
        #expect(!CanvasCachePolicy.isFresh(entry, nowMs: now))
        entry.resolvedAtMs = now
        #expect(CanvasCachePolicy.isFresh(entry, nowMs: now))
    }

    @Test func pruningDeletesExpiredRowsOnly() async {
        let r = resolver(ScriptedSource("a", .notFound(.noMatch)))
        _ = await r.resolve(Self.isrc)
        clock.now += CanvasCachePolicy.missTtlMs
        await r.pruneExpired()
        #expect(await store.rows.isEmpty)
    }

    /// iOS: two lookups of one ISRC at once share one request.
    @Test func concurrentLookupsShareOneRequest() async {
        final class SlowSource: CanvasSource, @unchecked Sendable {
            let id = "slow"
            private let lock = NSLock()
            private var _calls = 0
            var calls: Int { lock.lock(); defer { lock.unlock() }; return _calls }
            func lookup(isrc: String) async throws -> CanvasLookup {
                lock.withLock { _calls += 1 }
                try? await Task.sleep(for: .milliseconds(50))
                return .notFound(.noMatch)
            }
        }
        let source = SlowSource()
        let r = resolver(source)
        async let a = r.resolve(Self.isrc)
        async let b = r.resolve(Self.isrc)
        _ = await (a, b)
        #expect(source.calls == 1)
    }

    /// iOS: the stored row round-trips its shape and turns back into the same cover.
    @Test func aCachedRowTurnsBackIntoTheCover() {
        let row = CachedCanvas(isrc: Self.isrc, sourceId: "a", found: true, videoUrl: cover.videoUrl, shape: .tall,
                               resolvedAtMs: 0, expiresAtMs: 1)
        #expect(row.toLookup() == .found(cover))
        let miss = CachedCanvas(isrc: Self.isrc, sourceId: "a", found: false, resolvedAtMs: 0, expiresAtMs: 1)
        #expect(miss.toLookup() == .notFound(.noMotionArt))
    }
}

// MARK: - CatalogCanvasSource

@Suite struct CatalogCanvasSourceTests {
    let page: String
    let bundle: String
    let webToken: String

    init() throws {
        page = try CanvasFixtures.text("web_player_page.html")
        bundle = try CanvasFixtures.text("web_player_bundle.js")
        webToken = try #require(CatalogTokenProvider.pickWebToken(bundle, nowSec: CanvasFixtures.nowSec)).token
    }

    func source(_ http: FixtureHTTPClient, store: MemoryTokenStore = MemoryTokenStore(),
                configured: String = "") -> CatalogCanvasSource {
        CatalogCanvasSource(http: http, tokens: CatalogTokenProvider(http: http, store: store, configuredToken: configured,
                                                                    nowSec: { CanvasFixtures.nowSec }))
    }

    func catalogReplying(_ fixture: String) throws -> FixtureHTTPClient {
        let body = try CanvasFixtures.text(fixture)
        let page = self.page, bundle = self.bundle
        return FixtureHTTPClient { request in
            if request.url == CatalogTokenProvider.webPlayerPage { return HTTPResponse(statusCode: 200, text: page) }
            if request.url.hasSuffix("/assets/index~BNq2E3hH4J.js") { return HTTPResponse(statusCode: 200, text: bundle) }
            return HTTPResponse(statusCode: 200, text: body)
        }
    }

    @Test func foundPicksTheArtistsOwnAlbumAndItsTallVideo() async throws {
        let http = try catalogReplying("songs_isrc_found.json")
        let result = try await source(http).lookup(isrc: "USUG12601729")
        let cover = try #require(result.cover)
        #expect(cover.shape == .tall)
        #expect(cover.videoUrl == CanvasFixtures.foundTallVideo)
        #expect(cover.backgroundHex == "4d5c64")
        #expect(cover.sourceId == CatalogCanvasSource.sourceId)
        #expect(cover.previewFrameUrl?.hasPrefix("https://is1-ssl.mzstatic.com/") == true)
        // One catalog request, to the web host, with the token and the Origin it needs.
        #expect(http.catalogRequests.count == 1)
        let request = try #require(http.catalogRequests.first)
        #expect(request.url.hasPrefix("https://amp-api.music.apple.com/v1/catalog/us/songs?filter%5Bisrc%5D=USUG12601729"))
        #expect(request.url.contains("extend%5Balbums%5D=editorialVideo"))
        #expect(request.header("Authorization") == "Bearer \(webToken)")
        #expect(request.header("Origin") == "https://music.apple.com")
    }

    @Test func noMotionArtTheSongExistsButNoAlbumHasAVideo() async throws {
        let result = try await source(try catalogReplying("songs_isrc_no_motion.json")).lookup(isrc: "USRC12601916")
        #expect(result == .notFound(.noMotionArt))
    }

    @Test func isrcMissTheCatalogHasNoSongWithThatIsrc() async throws {
        let result = try await source(try catalogReplying("songs_isrc_miss.json")).lookup(isrc: "ZZZZZ9999999")
        #expect(result == .notFound(.noMatch))
    }

    @Test func tokenRefreshARefusedStoredTokenIsDroppedAFreshOneScrapedTheLookupRetried() async throws {
        let revoked = "eyJ0eXAiOiJKV1QifQ.eyJpc3MiOiJBTVBXZWJQbGF5In0.revoked"
        let store = MemoryTokenStore(StoredCanvasToken(token: revoked, expiresAtSec: CanvasFixtures.webTokenExp))
        let found = try CanvasFixtures.text("songs_isrc_found.json")
        let page = self.page, bundle = self.bundle
        let http = FixtureHTTPClient { request in
            if request.url == CatalogTokenProvider.webPlayerPage { return HTTPResponse(statusCode: 200, text: page) }
            if request.url.hasSuffix("/assets/index~BNq2E3hH4J.js") { return HTTPResponse(statusCode: 200, text: bundle) }
            if request.header("Authorization") == "Bearer \(revoked)" { return HTTPResponse(statusCode: 401, text: "") }
            return HTTPResponse(statusCode: 200, text: found)
        }
        let result = try await source(http, store: store).lookup(isrc: "USUG12601729")

        #expect(result.cover != nil)
        let calls = http.catalogRequests
        #expect(calls.count == 2)
        #expect(calls.first?.header("Authorization") == "Bearer \(revoked)")
        #expect(calls.last?.header("Authorization") == "Bearer \(webToken)")
        #expect(http.scrapeRequests.count == 2) // page + bundle, once
        #expect(store.stored?.token == webToken)
        #expect(store.stored?.expiresAtSec == CanvasFixtures.webTokenExp)
    }

    @Test func tokenRefreshAnExpiredStoredTokenIsReplacedBeforeAnyLookup() async throws {
        let store = MemoryTokenStore(StoredCanvasToken(token: "old", expiresAtSec: CanvasFixtures.nowSec - 10))
        let http = try catalogReplying("songs_isrc_found.json")
        _ = try await source(http, store: store).lookup(isrc: "USUG12601729")
        #expect(http.catalogRequests.count == 1)
        #expect(http.catalogRequests.first?.header("Authorization") == "Bearer \(webToken)")
    }

    @Test func aStoredTokenThatIsStillValidIsReusedWithoutScraping() async throws {
        let store = MemoryTokenStore(StoredCanvasToken(token: webToken, expiresAtSec: CanvasFixtures.webTokenExp))
        let http = try catalogReplying("songs_isrc_miss.json")
        _ = try await source(http, store: store).lookup(isrc: "ZZZZZ9999999")
        #expect(http.scrapeRequests.isEmpty)
    }

    @Test func refusedTwiceFailsWithoutCachingAnything() async throws {
        let page = self.page, bundle = self.bundle
        let http = FixtureHTTPClient { request in
            if request.url == CatalogTokenProvider.webPlayerPage { return HTTPResponse(statusCode: 200, text: page) }
            if request.url.hasSuffix("/assets/index~BNq2E3hH4J.js") { return HTTPResponse(statusCode: 200, text: bundle) }
            return HTTPResponse(statusCode: 401, text: "")
        }
        #expect(try await source(http).lookup(isrc: "USUG12601729").isFailed)
    }

    @Test func serverErrorFails() async throws {
        let page = self.page, bundle = self.bundle
        let http = FixtureHTTPClient { request in
            if request.url == CatalogTokenProvider.webPlayerPage { return HTTPResponse(statusCode: 200, text: page) }
            if request.url.hasSuffix("/assets/index~BNq2E3hH4J.js") { return HTTPResponse(statusCode: 200, text: bundle) }
            return HTTPResponse(statusCode: 503, text: "")
        }
        #expect(try await source(http).lookup(isrc: "USUG12601729") == .failed("HTTP 503"))
    }

    @Test func configuredTokenOfficialHostFirstThenTheWebHostWhenItShowsNoMotionArt() async throws {
        let noMotion = try CanvasFixtures.text("songs_isrc_no_motion.json")
        let found = try CanvasFixtures.text("songs_isrc_found.json")
        let page = self.page, bundle = self.bundle
        let http = FixtureHTTPClient { request in
            if request.url == CatalogTokenProvider.webPlayerPage { return HTTPResponse(statusCode: 200, text: page) }
            if request.url.hasSuffix("/assets/index~BNq2E3hH4J.js") { return HTTPResponse(statusCode: 200, text: bundle) }
            if request.url.hasPrefix("https://api.music.apple.com") { return HTTPResponse(statusCode: 200, text: noMotion) }
            return HTTPResponse(statusCode: 200, text: found)
        }
        let result = try await source(http, configured: "dev.token.value").lookup(isrc: "USUG12601729")

        #expect(result.cover != nil)
        let calls = http.catalogRequests
        #expect(calls.first?.header("Authorization") == "Bearer dev.token.value")
        #expect(calls.first?.header("Origin") == nil)
        #expect(calls.count == 2)
        #expect(calls.last?.url.hasPrefix("https://amp-api.music.apple.com") == true)
    }

    @Test func configuredTokenRefusedFallsBackToTheWebTokenForGood() async throws {
        let found = try CanvasFixtures.text("songs_isrc_found.json")
        let page = self.page, bundle = self.bundle
        let http = FixtureHTTPClient { request in
            if request.url == CatalogTokenProvider.webPlayerPage { return HTTPResponse(statusCode: 200, text: page) }
            if request.url.hasSuffix("/assets/index~BNq2E3hH4J.js") { return HTTPResponse(statusCode: 200, text: bundle) }
            if request.header("Authorization") == "Bearer dev.token.value" { return HTTPResponse(statusCode: 401, text: "") }
            return HTTPResponse(statusCode: 200, text: found)
        }
        let tokens = CatalogTokenProvider(http: http, store: MemoryTokenStore(), configuredToken: "dev.token.value",
                                          nowSec: { CanvasFixtures.nowSec })
        let source = CatalogCanvasSource(http: http, tokens: tokens)
        #expect(try await source.lookup(isrc: "USUG12601729").cover != nil)
        #expect(!(await tokens.hasConfiguredToken))
        #expect(await tokens.token()?.kind != .configured)
    }

    @Test func onlyCatalogMediaHostsOverHttpsAreAccepted() {
        #expect(CatalogCanvasSource.isAllowedMediaUrl(CanvasFixtures.foundTallVideo))
        #expect(CatalogCanvasSource.isAllowedMediaUrl("https://is1-ssl.mzstatic.com/image/x.jpg"))
        #expect(!CatalogCanvasSource.isAllowedMediaUrl("http://mvod.itunes.apple.com/a.m3u8"))
        #expect(!CatalogCanvasSource.isAllowedMediaUrl("https://apple.com.evil.example/a.m3u8"))
        #expect(!CatalogCanvasSource.isAllowedMediaUrl("https://evil.example/apple.com/a.m3u8"))
    }

    @Test func squareIsUsedWhenAnAlbumHasNoTallVideo() throws {
        let body = """
            {"data":[{"id":"1","type":"songs","relationships":{"albums":{"data":[{"id":"2","type":"albums",
            "attributes":{"isCompilation":false,"editorialVideo":{"motionSquareVideo1x1":{
            "video":"https://mvod.itunes.apple.com/sq.m3u8","previewFrame":{"url":"https://is1-ssl.mzstatic.com/{w}x{h}bb.jpg","bgColor":"112233"}}}}}]}}}]}
            """
        let cover = try #require(CatalogCanvasSource.parseSongsResponse(body).cover)
        #expect(cover.shape == .square)
        #expect(cover.videoUrl == "https://mvod.itunes.apple.com/sq.m3u8")
        #expect(cover.backgroundHex == "112233")
    }

    /// iOS: the ISRC check (`^[A-Z0-9]{12}$`).
    @Test func isrcShape() {
        #expect(CatalogCanvasSource.isValidIsrc("USUG12601729"))
        #expect(!CatalogCanvasSource.isValidIsrc("usug12601729"))
        #expect(!CatalogCanvasSource.isValidIsrc("USUG1260172"))
        #expect(!CatalogCanvasSource.isValidIsrc("US-UG1-26-01729"))
    }
}

// MARK: - CatalogTokenProvider

@Suite struct CatalogTokenProviderTests {
    @Test func findsTheIndexScriptBundleAndSkipsTheStylesheet() throws {
        let page = try CanvasFixtures.text("web_player_page.html")
        #expect(CatalogTokenProvider.findBundlePath(page) == "/assets/index~BNq2E3hH4J.js")
        #expect(CatalogTokenProvider.findBundlePath("<html><link href=\"/assets/index~x.css\"></html>") == nil)
    }

    @Test func picksTheWebPlayerTokenNotTheOtherJwtsAndTheNewestOfTwo() throws {
        let bundle = try CanvasFixtures.text("web_player_bundle.js")
        let picked = try #require(CatalogTokenProvider.pickWebToken(bundle, nowSec: CanvasFixtures.nowSec))
        #expect(picked.expiresAtSec == CanvasFixtures.webTokenExp)
        let claims = try #require(CatalogTokenProvider.decodeClaims(picked.token))
        #expect(claims.iss == "AMPWebPlay")
        #expect(claims.exp == CanvasFixtures.webTokenExp)
    }

    @Test func noTokenOnceEveryWebTokenIsWithinTheRefreshMarginOfExpiring() throws {
        let bundle = try CanvasFixtures.text("web_player_bundle.js")
        let late = CanvasFixtures.webTokenExp - CatalogTokenProvider.refreshMarginSec
        #expect(CatalogTokenProvider.pickWebToken(bundle, nowSec: late) == nil)
    }

    @Test func unreadableJwtsAreIgnored() {
        #expect(CatalogTokenProvider.decodeClaims("eyJhbGciOiJub25lIn0.eyJub3QganNvbg.x") == nil)
        #expect(CatalogTokenProvider.pickWebToken("no tokens here", nowSec: CanvasFixtures.nowSec) == nil)
    }

    /// iOS: two callers at once scrape once.
    @Test func concurrentCallersScrapeOnce() async throws {
        let page = try CanvasFixtures.text("web_player_page.html")
        let bundle = try CanvasFixtures.text("web_player_bundle.js")
        let http = FixtureHTTPClient { request in
            try? await Task.sleep(for: .milliseconds(20))
            if request.url == CatalogTokenProvider.webPlayerPage { return HTTPResponse(statusCode: 200, text: page) }
            return HTTPResponse(statusCode: 200, text: bundle)
        }
        let tokens = CatalogTokenProvider(http: http, store: MemoryTokenStore(), configuredToken: "",
                                          nowSec: { CanvasFixtures.nowSec })
        async let a = tokens.token()
        async let b = tokens.token()
        let (first, second) = await (a, b)
        #expect(first != nil)
        #expect(first == second)
        #expect(http.requests.count == 2)
    }
}

// MARK: - HlsVariantPicker

@Suite struct HlsVariantPickerTests {
    let variants: [HlsVariantPicker.Variant]

    init() throws {
        variants = HlsVariantPicker.parse(try CanvasFixtures.text("hls_tall_master.m3u8"),
                                          masterUrl: CanvasFixtures.foundTallVideo)
    }

    @Test func readsEveryStreamRenditionAndSkipsTheIFramePlaylists() {
        #expect(variants.count == 28)
        #expect(variants.allSatisfy { $0.url.hasPrefix("https://mvod.itunes.apple.com/") && $0.url.hasSuffix(".m3u8") })
        #expect(!variants.contains { $0.url.contains("iframes") })
        #expect(variants.filter(\.isAvc).count == 12)
    }

    @Test func theCheapestH264RenditionAtLeastAsWideAsTheCard() throws {
        let pick = try #require(HlsVariantPicker.pick(variants, targetShortSidePx: 1000))
        #expect(pick.width == 1078 && pick.height == 1438)
        #expect(pick.bandwidth == 4_016_538)
        #expect(pick.isAvc)

        let small = try #require(HlsVariantPicker.pick(variants, targetShortSidePx: 600))
        #expect(small.width == 664 && small.height == 886)
        #expect(small.isAvc)
    }

    @Test func theLargestThereIsWhenNothingIsAsWideAsTheCard() throws {
        let pick = try #require(HlsVariantPicker.pick(variants, targetShortSidePx: 4000))
        #expect(pick.width == 1078)
        #expect(pick.bandwidth == 4_016_538)
    }

    @Test func fullBleedSizeA2PxLargerRenditionAt3xTheBitrateDoesntWin() throws {
        // Seen live on 2026-12-04: 1078x1438 at 4 Mbps and 1080x1440 at 14 Mbps, nothing near 1800 px.
        let master = """
            #EXTM3U
            #EXT-X-STREAM-INF:BANDWIDTH=14244543,CODECS="avc1.640028",RESOLUTION=1080x1440
            big.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=4016538,CODECS="avc1.640028",RESOLUTION=1078x1438
            same.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=2812386,CODECS="avc1.640028",RESOLUTION=830x1106
            small.m3u8
            """
        let parsed = HlsVariantPicker.parse(master, masterUrl: "https://mvod.itunes.apple.com/a/master.m3u8")
        let pick = try #require(HlsVariantPicker.pick(parsed, targetShortSidePx: 1800))
        #expect(pick.width == 1078 && pick.bandwidth == 4_016_538)
        // The extended player (2026-12-09) draws it 1080 px wide: 1078 is sharp enough, and cheaper.
        let fullWidth = try #require(HlsVariantPicker.pick(parsed, targetShortSidePx: 1080))
        #expect(fullWidth.width == 1078 && fullWidth.bandwidth == 4_016_538)
    }

    @Test func hevcOnlyWhenThereIsNoH264AndRelativeUrisResolveAgainstTheMaster() throws {
        let master = """
            #EXTM3U
            #EXT-X-STREAM-INF:BANDWIDTH=100,CODECS="hvc1.2.4.L123.B0",RESOLUTION=486x648
            v/low.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=200,CODECS="hvc1.2.4.L123.B0",RESOLUTION=1080x1440
            /abs/high.m3u8
            """
        let parsed = HlsVariantPicker.parse(master, masterUrl: "https://mvod.itunes.apple.com/a/b/master.m3u8")
        #expect(parsed.first?.url == "https://mvod.itunes.apple.com/a/b/v/low.m3u8")
        #expect(parsed.last?.url == "https://mvod.itunes.apple.com/abs/high.m3u8")
        #expect(HlsVariantPicker.pick(parsed, targetShortSidePx: 900)?.width == 1080)
        #expect(HlsVariantPicker.pick([], targetShortSidePx: 900) == nil)
    }
}

// MARK: - HlsMediaPlaylist (iOS)

@Suite struct HlsMediaPlaylistTests {
    static let variantUrl = "https://mvod.itunes.apple.com/itunes-assets/HLSVideo211/v4/bd/e4/6a/bde46aad-a50d-d29d-ef83-a986019c38d0/P1327674764_Anull_video_gr240_sdr_664x886.m3u8"

    @Test func theRecordedVariantIsOneFragmentedMp4FetchedInOneRequest() throws {
        let playlist = try #require(HlsMediaPlaylist.parse(try CanvasFixtures.text("hls_tall_variant_664x886.m3u8"),
                                                           playlistUrl: Self.variantUrl))
        #expect(playlist.pieces.count == 4) // the init section and three fragments
        let file = try #require(playlist.singleFile)
        #expect(file.url.hasSuffix("/P1327674764_Anull_video_gr240_sdr_664x886-.mp4"))
        #expect(file.url.hasPrefix("https://mvod.itunes.apple.com/itunes-assets/HLSVideo211/"))
        #expect(file.length == 1_849_990 + 1_101_078)
        #expect(abs(playlist.durationSeconds - 3 * 3.67033) < 0.0001)
        #expect(playlist.pieces[1].rangeHeader == "bytes=879-909247")
    }

    @Test func separateFragmentFilesAreJoinedInOrder() throws {
        let text = """
            #EXTM3U
            #EXT-X-VERSION:7
            #EXT-X-PLAYLIST-TYPE:VOD
            #EXT-X-MAP:URI="init.mp4"
            #EXTINF:4.0,
            seg1.m4s
            #EXTINF:4.0,
            seg2.m4s
            #EXT-X-ENDLIST
            """
        let playlist = try #require(HlsMediaPlaylist.parse(text, playlistUrl: "https://mvod.itunes.apple.com/a/v.m3u8"))
        #expect(playlist.pieces.map(\.url) == ["https://mvod.itunes.apple.com/a/init.mp4",
                                              "https://mvod.itunes.apple.com/a/seg1.m4s",
                                              "https://mvod.itunes.apple.com/a/seg2.m4s"])
        #expect(playlist.singleFile == nil)
        #expect(playlist.pieces[0].rangeHeader == nil)
    }

    @Test func transportStreamEncryptedOrLivePlaylistsAreNotCached() {
        let ts = "#EXTM3U\n#EXTINF:4,\na.ts\n#EXT-X-ENDLIST\n"
        #expect(HlsMediaPlaylist.parse(ts, playlistUrl: "https://mvod.itunes.apple.com/v.m3u8") == nil)
        let encrypted = "#EXTM3U\n#EXT-X-KEY:METHOD=SAMPLE-AES,URI=\"k\"\n#EXT-X-MAP:URI=\"i.mp4\"\n#EXTINF:4,\ns.m4s\n#EXT-X-ENDLIST\n"
        #expect(HlsMediaPlaylist.parse(encrypted, playlistUrl: "https://mvod.itunes.apple.com/v.m3u8") == nil)
        let live = "#EXTM3U\n#EXT-X-MAP:URI=\"i.mp4\"\n#EXTINF:4,\ns.m4s\n"
        #expect(HlsMediaPlaylist.parse(live, playlistUrl: "https://mvod.itunes.apple.com/v.m3u8") == nil)
    }
}
