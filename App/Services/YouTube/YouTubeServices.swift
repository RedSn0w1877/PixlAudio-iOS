import Foundation
import Observation
import enum PixlLibrary.BrainText
import PixlModel
import PixlNet

/// Stage 11's object graph (built once in `AppEnvironment`): the YouTube session, InnerTube resolution, the sparse
/// stream cache and the streaming resource loader, downloads, prefetching, YouTube Music search and the device-code
/// sign-in. UI tests get the demo variant: no network objects at all, deterministic screen states.
@MainActor
@Observable
final class YouTubeServices {
    let isDemo: Bool
    let downloads: DownloadManager
    @ObservationIgnored let account: YouTubeAccount?
    @ObservationIgnored let service: InnerTubeService?
    @ObservationIgnored let cache: StreamCache?
    @ObservationIgnored let fetcher: StreamFetcher?
    /// Prepared Opus files (iOS plays YouTube's Opus stream repackaged into MP4; `OpusStreams.swift`).
    @ObservationIgnored let opus: OpusStreamStore?
    @ObservationIgnored private let opusPreparer: OpusPreparer?
    @ObservationIgnored let deviceAuth: GoogleDeviceAuthClient?
    @ObservationIgnored let poTokens: PoTokenGenerator?
    @ObservationIgnored let searchProvider: (any SearchProviding)?
    /// YouTube Music's history page (listening-history import; cookie sessions only).
    @ObservationIgnored let historyClient: YouTubeMusicHistoryClient?
    /// YouTube Music radios for the music brain (docs/brain-spec.md, 3.3): anonymous calls on the plain session, under
    /// the YouTube request budget. Nil in UI tests.
    @ObservationIgnored let radioSource: (any RadioSource)?
    /// The request budget `radioSource` spends (60 a day, 24 at once): the brain's refresh reads what is left of it
    /// and leaves the foreground its reserve (docs/brain-spec.md, 3.7).
    @ObservationIgnored let radioBudget: HostBudget?
    @ObservationIgnored private let loader: YouTubeResourceLoader?
    @ObservationIgnored private var prefetcher: YouTubePrefetcher?
    @ObservationIgnored private let accounts: AccountsStore
    @ObservationIgnored private var started = false

    init(launch: LaunchConfiguration, library: LibraryStore, persistence: PersistenceActor?, accounts: AccountsStore) {
        self.accounts = accounts
        isDemo = launch.isUITest
        guard !launch.isUITest else {
            account = nil
            service = nil
            cache = nil
            fetcher = nil
            opus = nil
            opusPreparer = nil
            deviceAuth = nil
            poTokens = nil
            searchProvider = nil
            historyClient = nil
            radioSource = nil
            radioBudget = nil
            loader = nil
            downloads = DownloadManager(service: nil, fetcher: nil)
            return
        }
        let plain = URLSessionHTTPClient(session: YouTubeNetwork.makeSession())
        let poTokens = PoTokenGenerator(http: plain, freshVisitorData: {
            // A visitorData of its own (Android recreates one with every generator).
            let request = InnerTubeRequests.post(path: "visitor_id", body: InnerTubeRequests.visitorIdBody(),
                                                 profile: InnerTubeContexts.web)
            guard let response = try? await plain.send(request), response.isSuccessful,
                  let json = OrgJSON.parse(response.body)?.objectValue else { return nil }
            return InnerTubeParsing.visitorData(json)
        })
        self.poTokens = poTokens
        let account = YouTubeAccount(http: plain, poTokens: poTokens)
        self.account = account
        historyClient = YouTubeMusicHistoryClient(http: plain, session: account)
        // No cookie and no sign-in visitor id: only the process-wide anonymous one (nil until it was fetched).
        let radioBudget = HostBudget()
        self.radioBudget = radioBudget
        radioSource = YouTubeRadioSource(
            client: InnerTubeRadioClient(http: plain, visitorData: { await account.anonymousVisitorData() }),
            budget: radioBudget, fold: { BrainText.fold($0) })
        let deviceAuth = GoogleDeviceAuthClient(http: plain, store: account)
        self.deviceAuth = deviceAuth
        let innerTube = GoogleBearerHTTPClient(inner: plain, accessToken: { await deviceAuth.validAccessToken() })
        let service = InnerTubeService(innerTubeHTTP: innerTube, plainHTTP: plain, account: account,
                                       remote: RemoteClientConfigStore(http: plain))
        self.service = service
        let cache = StreamCache()
        self.cache = cache
        let fetcher = StreamFetcher(service: service, cache: cache, session: YouTubeNetwork.makeSession(timeout: 25, maxConnectionsPerHost: 12))
        self.fetcher = fetcher
        let opus = OpusStreamStore()
        self.opus = opus
        opusPreparer = OpusPreparer(store: opus, service: service, session: YouTubeNetwork.makeSession(timeout: 30))
        loader = YouTubeResourceLoader(fetcher: fetcher, onComplete: { videoId in
            Task { await cache.evictIfNeeded(keeping: videoId) }
        })
        downloads = DownloadManager(service: service, fetcher: fetcher)
        searchProvider = YouTubeMusicSearchProvider(
            service: service,
            importer: YouTubeLibraryImporter(library: library, persistence: persistence, writesCache: true))
    }

    /// Hooks the streaming loader, the resolver and the prefetcher into the playback stack.
    func install(on playback: PlaybackServices?) {
        guard let playback, let loader, let cache, let service, let fetcher else { return }
        StreamingResourceLoaderRegistry.shared.register(scheme: YouTubeSongIdentity.scheme) { _ in loader }
        playback.engine.factory.resolver = StreamingPlayableURLResolver(base: playback.engine.factory.resolver, cache: cache,
                                                                        opus: opus)
        let prefetcher = YouTubePrefetcher(engine: playback.engine, service: service, fetcher: fetcher,
                                           network: NetworkConditionsMonitor(), opus: opusPreparer, cache: cache)
        self.prefetcher = prefetcher
        playback.onUpcomingChanged = { [weak prefetcher] in prefetcher?.upcomingChanged() }
        playback.onPlayStateChanged = { [weak prefetcher] playing in prefetcher?.playingChanged(playing) }
        // Settings › Developer › Test playback: the song's Opus line, with what the engine is playing right now.
        if let opus {
            let engine = playback.engine
            Task {
                await service.setOpusStatusProvider { [weak engine] videoId in
                    let playing = await MainActor.run { engine?.activeItem?.asset.url }
                    return await opus.statusLine(videoId: videoId, playingURL: playing, cache: cache)
                }
            }
        }
    }

    /// Launch work (cheap): sign-in state, downloads, cache trim.
    func start() {
        guard !started, !isDemo else { return }
        started = true
        downloads.start()
        Task { await refreshAccountState() }
        // The first play after launch otherwise waits for YouTube's visitor id (one small request, fetched once per
        // process) before it can ask for the stream (Android's live check: ~1.1 s on that tap). Quietly, a second after
        // launch (fetch speed 2026-12-09: was 3 s, and skipped in Low Power Mode, where the first tap then paid it); a
        // failed fetch holds further ones for 30 s (`VisitorDataProvider`).
        if let account, HeavyWorkGate.shared.allowsLaunchWork {
            Task(priority: .utility) {
                try? await Task.sleep(for: .seconds(1))
                await account.warmUpVisitorData()
            }
        }
        if let cache { Task.detached(priority: .utility) { await cache.evictIfNeeded(keeping: nil) } }
        if let opus { Task.detached(priority: .utility) { await opus.evictIfNeeded() } }
    }

    /// Mirrors the session into `AccountsStore.youtube`.
    func refreshAccountState() async {
        guard let account else { return }
        accounts.youtube = await account.hasSession ? .signedIn(displayName: "YouTube") : .signedOut
    }

    // MARK: Sign-in (Android YouTubeAuthManager)

    /// Saves a cookie captured by the web sign-in or pasted by the user; false when it has no SAPISID.
    func saveCookie(_ cookie: String, visitorData: String?) async -> Bool {
        guard let account, YouTubeCookieText.hasSAPISID(cookie) else { return false }
        await account.saveCookie(cookie)
        if let visitorData { await account.saveVisitorData(visitorData) }
        await service?.invalidateAll()
        await refreshAccountState()
        return true
    }

    /// The signed-in YouTube Music history as plays; nil when not signed in with a cookie or YouTube refused.
    func fetchMusicHistory(nowMs: Int64, timeZone: TimeZone) async -> [ImportedPlay]? {
        guard let historyClient, let account, await account.hasCookie else { return nil }
        return await historyClient.fetchPlays(nowMs: nowMs, timeZone: timeZone)
    }

    func signOut() async {
        await account?.signOut()
        await service?.invalidateAll()
        await refreshAccountState()
    }
}
