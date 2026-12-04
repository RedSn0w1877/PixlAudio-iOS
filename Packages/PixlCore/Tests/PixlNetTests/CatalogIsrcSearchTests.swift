import Foundation
import Testing
import PixlFoundation
import PixlModel
@testable import PixlNet

// Ports of Android `CatalogIsrcSearchTest`, `CanvasIsrcFinderTest` and the new `CatalogTokenProviderTest` cases (branch
// `player-fullbleed`, 2026-12-04), against the search reply recorded live on 2026-12-04
// (`Fixtures/canvas/search_songs_blinding_lights.json`).

/// The web player page and bundle for the token scrape; nil for any other URL.
private func scrapeReply(_ url: String, page: String, bundle: String) -> HTTPResponse? {
    if url == CatalogTokenProvider.webPlayerPage { return HTTPResponse(statusCode: 200, text: page) }
    if url == CatalogTokenProvider.webPlayerOrigin + "/assets/index~BNq2E3hH4J.js" {
        return HTTPResponse(statusCode: 200, text: bundle)
    }
    return nil
}

private func tokens(_ http: FixtureHTTPClient) -> CatalogTokenProvider {
    CatalogTokenProvider(http: http, store: MemoryTokenStore(), configuredToken: "", nowSec: { CanvasFixtures.nowSec })
}

// MARK: - CatalogIsrcSearch

@Suite struct CatalogIsrcSearchTests {
    let page: String
    let bundle: String
    let reply: String
    let candidates: [CatalogIsrcSearch.Candidate]

    init() throws {
        page = try CanvasFixtures.text("web_player_page.html")
        bundle = try CanvasFixtures.text("web_player_bundle.js")
        reply = try CanvasFixtures.text("search_songs_blinding_lights.json")
        candidates = try #require(CatalogIsrcSearch.parseCandidates(reply))
    }

    func http(status: Int = 200) -> FixtureHTTPClient {
        let page = self.page, bundle = self.bundle, reply = self.reply
        return FixtureHTTPClient { request in
            scrapeReply(request.url, page: page, bundle: bundle) ?? HTTPResponse(statusCode: status, text: reply)
        }
    }

    func search(_ http: FixtureHTTPClient) -> CatalogIsrcSearch {
        CatalogIsrcSearch(http: http, tokens: tokens(http))
    }

    @Test func parsesEverySongWithAnIsrc() {
        #expect(candidates.count == 10)
        #expect(candidates.first == CatalogIsrcSearch.Candidate(title: "Blinding Lights", artist: "The Weeknd",
                                                                durationMs: 201_570, isrc: "USUG11904206"))
    }

    @Test func findsTheStudioRecordingNeverTheLiveRemixOrInstrumentalTake() {
        let hit = CatalogIsrcSearch.bestMatch(title: "Blinding Lights", artist: "The Weeknd", durationMs: 200_040,
                                              candidates: candidates)
        #expect(hit?.isrc == "USUG11904206")
        #expect(CatalogIsrcSearch.bestMatch(title: "Blinding Lights (Live)", artist: "The Weeknd", durationMs: 253_000,
                                            candidates: candidates)?.isrc == "USUG12301675")
        // A tag that changes the recording stays part of the title, dashed or bracketed alike.
        #expect(CatalogIsrcSearch.bestMatch(title: "Blinding Lights - Instrumental", artist: "The Weeknd", durationMs: 0,
                                            candidates: candidates)?.isrc == "USUG12003586")
        #expect(CatalogIsrcSearch.bestMatch(title: "Blinding Lights (Instrumental)", artist: "The Weeknd", durationMs: 0,
                                            candidates: candidates)?.isrc == "USUG12003586")
    }

    @Test func aDifferentArtistOrLengthDoesNotMatch() {
        #expect(CatalogIsrcSearch.bestMatch(title: "Blinding Lights", artist: "Someone Else", durationMs: 200_000,
                                            candidates: candidates) == nil)
        #expect(CatalogIsrcSearch.bestMatch(title: "Blinding Lights", artist: "The Weeknd", durationMs: 230_000,
                                            candidates: candidates) == nil)
        #expect(CatalogIsrcSearch.bestMatch(title: "Blinding", artist: "The Weeknd", durationMs: 200_000,
                                            candidates: candidates) == nil)
        #expect(CatalogIsrcSearch.bestMatch(title: "Blinding Lights", artist: "Unknown Artist", durationMs: 200_000,
                                            candidates: candidates) == nil)
    }

    @Test func featuredCreditsRemasterTagsAccentsAndTheSecondArtistDontStopAMatch() {
        let c = [CatalogIsrcSearch.Candidate(title: "Lose Control (feat. Bea)", artist: "Beyoncé & Jay-Z",
                                             durationMs: 180_000, isrc: "USAAA2600001")]
        #expect(CatalogIsrcSearch.bestMatch(title: "Lose Control - 2011 Remaster", artist: "Beyonce, Someone",
                                            durationMs: 181_000, candidates: c)?.isrc == "USAAA2600001")
        #expect(CatalogIsrcSearch.bestMatch(title: "Lose Control feat. Bea", artist: "Jay-Z", durationMs: 179_000,
                                            candidates: c)?.isrc == "USAAA2600001")
        // "with" inside a title is part of it, not a credit.
        #expect(CatalogIsrcSearch.normalizedTitle("Dancing with Myself")
            != CatalogIsrcSearch.normalizedTitle("Dancing with a Stranger"))
        #expect(CatalogIsrcSearch.normalizedTitle("Dancing with Myself (with Someone)") == "dancing with myself")
    }

    @Test func artistNamesMatchWholeNeverInsideAWord() {
        #expect(CatalogIsrcSearch.artistMatches("the weeknd", "The Weeknd & ROSALÍA"))
        #expect(!CatalogIsrcSearch.artistMatches("weeknd", "The Weeknds"))
        #expect(CatalogIsrcSearch.artistMatches("simon", "Simon & Garfunkel"))
    }

    @Test func searchUrlCarriesOnlyTheTerm() {
        let url = CatalogIsrcSearch.searchUrl(kind: .web, storefront: "us", term: "The Weeknd Blinding Lights")
        #expect(url == "https://amp-api.music.apple.com/v1/catalog/us/search?term=The%20Weeknd%20Blinding%20Lights&types=songs&limit=10")
        #expect(CatalogIsrcSearch.searchTerm(title: "Blinding Lights (feat. X)", artist: "The Weeknd, X")
            == "The Weeknd Blinding Lights")
        #expect(CatalogIsrcSearch.searchTerm(title: "Song", artist: "Unknown Artist") == nil)
    }

    /// iOS: the term is encoded as Java's `URLEncoder` does (spaces as `%20`).
    @Test func theTermIsFormEncoded() {
        #expect(CatalogIsrcSearch.formEncode("AC/DC & Beyoncé_x.y-z*") == "AC%2FDC%20%26%20Beyonc%C3%A9_x.y-z*")
    }

    @Test func endToEndOverTheFakeHttpWithTheTokenAndOrigin() async throws {
        let http = self.http()
        let result = await search(http).find(title: "Blinding Lights", artist: "The Weeknd", durationMs: 200_046)
        #expect(result == .found(isrc: "USUG11904206"))
        let request = try #require(http.catalogRequests.first)
        #expect(http.catalogRequests.count == 1)
        #expect(request.url.contains("/v1/catalog/us/search?term=The%20Weeknd%20Blinding%20Lights"))
        #expect(request.header("Origin") == "https://music.apple.com")
    }

    @Test func noStrictMatchSaysHowManyItSawAServerErrorIsAFailure() async {
        let miss = await search(self.http()).find(title: "Blinding Lights", artist: "Nobody", durationMs: 200_046)
        #expect(miss == .noMatch(candidates: 10))
        let down = await search(self.http(status: 503)).find(title: "Blinding Lights", artist: "The Weeknd", durationMs: 200_046)
        #expect(down == .failed("search: HTTP 503"))
    }

    @Test func aTokenThatCantBeHadNamesTheFailingStep() async {
        let reply = self.reply
        let http = FixtureHTTPClient { request in
            request.url == CatalogTokenProvider.webPlayerPage ? HTTPResponse(statusCode: 403, text: "")
                : HTTPResponse(statusCode: 200, text: reply)
        }
        let result = await search(http).find(title: "Blinding Lights", artist: "The Weeknd", durationMs: 200_046)
        #expect(result == .failed("token: page HTTP 403"))
        #expect(http.catalogRequests.isEmpty)
    }
}

// MARK: - CanvasIsrcFinder

@Suite struct CanvasIsrcFinderTests {
    let page: String
    let bundle: String
    let reply: String
    let song: Song

    init() throws {
        page = try CanvasFixtures.text("web_player_page.html")
        bundle = try CanvasFixtures.text("web_player_bundle.js")
        reply = try CanvasFixtures.text("search_songs_blinding_lights.json")
        var s = Song.emptySong()
        s.id = "s1"
        s.title = "Blinding Lights"
        s.artist = "The Weeknd"
        s.duration = 200_046
        s.spotifyId = "0VjIjW4GlUZAMYd2vXMi3b"
        song = s
    }

    func http(status: Int = 200) -> FixtureHTTPClient {
        let page = self.page, bundle = self.bundle, reply = self.reply
        return FixtureHTTPClient { request in
            scrapeReply(request.url, page: page, bundle: bundle) ?? HTTPResponse(statusCode: status, text: reply)
        }
    }

    func finder(_ http: FixtureHTTPClient, library: String? = nil,
                stored: Box<[String]> = Box([])) -> CanvasIsrcFinder {
        CanvasIsrcFinder(fromLibrary: { _ in library },
                         search: CatalogIsrcSearch(http: http, tokens: tokens(http)),
                         remember: { song, isrc in stored.mutate { $0.append("\(song.id)=\(isrc)") } })
    }

    @Test func theLibrarysIsrcWinsAndNothingIsSearched() async {
        let http = self.http()
        let answer = await finder(http, library: "GBAAA0000001").find(song, mayUseNetwork: true)
        #expect(answer == .found(isrc: "GBAAA0000001", origin: .library))
        #expect(http.requests.isEmpty)
    }

    @Test func noIsrcInTheLibraryAStrictSearchFindsItStoresItAndRemembersIt() async {
        let http = self.http()
        let stored = Box<[String]>([])
        let f = finder(http, stored: stored)
        let first = await f.find(song, mayUseNetwork: true)
        #expect(first == .found(isrc: "USUG11904206", origin: .search))
        #expect(stored.value == ["s1=USUG11904206"])
        let searches = http.catalogRequests.count
        #expect(await f.find(song, mayUseNetwork: false) == first)
        #expect(http.catalogRequests.count == searches)
    }

    @Test func withoutNetworkPermissionItWaitsInsteadOfSearching() async {
        let http = self.http()
        let answer = await finder(http).find(song, mayUseNetwork: false)
        guard case .missing(_, let waiting) = answer else {
            Issue.record("expected missing, got \(answer)")
            return
        }
        #expect(waiting)
        #expect(http.requests.isEmpty)
    }

    @Test func aMissIsRememberedAFailureIsNot() async {
        let http = self.http()
        let f = finder(http)
        var other = song
        other.id = "s2"
        other.artist = "Nobody"
        let miss = await f.find(other, mayUseNetwork: true)
        guard case .missing(_, let waiting) = miss else {
            Issue.record("expected missing, got \(miss)")
            return
        }
        #expect(!waiting)
        let count = http.catalogRequests.count
        _ = await f.find(other, mayUseNetwork: true)
        #expect(http.catalogRequests.count == count)

        let down = finder(self.http(status: 503))
        #expect(await down.find(song, mayUseNetwork: true) == .failed(why: "search: HTTP 503"))
    }

    /// iOS: the memory keeps the 512 most recently used answers.
    @Test func theMemoryForgetsTheLeastRecentlyUsedPastItsLimit() async {
        let calls = Box(0)
        let f = CanvasIsrcFinder(fromLibrary: { _ in nil }, search: { _, _, _ in
            calls.mutate { $0 += 1 }
            return .noMatch(candidates: 0)
        })
        func song(_ i: Int) -> Song {
            var s = self.song
            s.title = "Song \(i)"
            return s
        }
        for i in 0...CanvasIsrcFinder.maxRemembered { _ = await f.find(song(i), mayUseNetwork: true) }
        #expect(calls.value == CanvasIsrcFinder.maxRemembered + 1)
        _ = await f.find(song(CanvasIsrcFinder.maxRemembered), mayUseNetwork: true)
        #expect(calls.value == CanvasIsrcFinder.maxRemembered + 1)
        _ = await f.find(song(0), mayUseNetwork: true)
        #expect(calls.value == CanvasIsrcFinder.maxRemembered + 2)
    }
}

// MARK: - CatalogTokenProvider: why a scrape failed

@Suite struct CatalogTokenProviderFailureTests {
    let page: String
    let bundle: String

    init() throws {
        page = try CanvasFixtures.text("web_player_page.html")
        bundle = try CanvasFixtures.text("web_player_bundle.js")
    }

    @Test func eachFailingStepOfTheScrapeIsNamedForDeveloperMode() async {
        let bundleUrl = CatalogTokenProvider.webPlayerOrigin + "/assets/index~BNq2E3hH4J.js"
        let page = self.page
        let cases: [(@Sendable (String) -> HTTPResponse, String)] = [
            ({ _ in HTTPResponse(statusCode: 403, text: "") }, "page HTTP 403"),
            ({ _ in HTTPResponse(statusCode: 200, text: "<html></html>") }, "no script bundle in page"),
            ({ url in url == bundleUrl ? HTTPResponse(statusCode: 404, text: "") : HTTPResponse(statusCode: 200, text: page) },
             "bundle HTTP 404"),
            ({ url in url == bundleUrl ? HTTPResponse(statusCode: 200, text: "no jwt") : HTTPResponse(statusCode: 200, text: page) },
             "no web token in bundle"),
        ]
        for (route, why) in cases {
            let provider = tokens(FixtureHTTPClient { request in route(request.url) })
            #expect(await provider.token() == nil)
            #expect(await provider.lastFailure == why)
        }
        let offline = tokens(FixtureHTTPClient { _ in throw HTTPTransportError(message: "down") })
        #expect(await offline.token() == nil)
        #expect(await offline.lastFailure == "IOException")
    }

    @Test func aWorkingScrapeClearsTheLastFailure() async {
        let fail = Box(true)
        let page = self.page, bundle = self.bundle
        let provider = tokens(FixtureHTTPClient { request in
            if fail.value { return HTTPResponse(statusCode: 503, text: "") }
            return scrapeReply(request.url, page: page, bundle: bundle) ?? HTTPResponse(statusCode: 200, text: bundle)
        })
        #expect(await provider.token() == nil)
        #expect(await provider.lastFailure == "page HTTP 503")
        fail.mutate { $0 = false }
        #expect(await provider.token()?.kind == .web)
        #expect(await provider.lastFailure == nil)
    }

    /// The catalog lookup names the token step the same way.
    @Test func aLookupWithoutATokenSaysWhy() async throws {
        let http = FixtureHTTPClient { _ in HTTPResponse(statusCode: 403, text: "") }
        let source = CatalogCanvasSource(http: http, tokens: tokens(http))
        #expect(try await source.lookup(isrc: "USUG12601729") == .failed("token: page HTTP 403"))
    }
}
