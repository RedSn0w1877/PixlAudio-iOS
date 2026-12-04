import Foundation
import Observation
import PixlFoundation
import PixlModel
import PixlNet
import UIKit

/// Animated covers for the full player (Android `AnimatedCoverStateHolder`): finds the playing song's motion cover,
/// picks the video rendition the cover card needs, prefetches the next song's cover while this one plays, and reports
/// what happened for Developer mode. App-scoped (`AppEnvironment.animatedCovers`), so it keeps working while the player
/// is collapsed; the shell drives `follow` from the playing song (`RootView`), the card only reads `playable`.
///
/// Nothing here blocks the still cover: until a `Playable` for the current song exists (and after any error) the card
/// simply shows the still.
@MainActor
@Observable
final class AnimatedCoverController {
    /// A cover the card may play for `songId`.
    nonisolated struct Playable: Sendable, Equatable {
        var songId: String
        var isrc: String
        var variantUrl: String
        var shape: CanvasShape
        /// The whole video is on disk: plays on any network, even with Wi-Fi only.
        var localFile: URL?
        /// The variant can't be kept as one file: the player streams this HLS playlist.
        var streamURL: URL?
        /// The setting and the network allow fetching it when it isn't on disk.
        var networkAllowed: Bool

        var videoCached: Bool { localFile != nil }
        var mayStream: Bool { videoCached || networkAllowed }
        /// What the player opens, once there is something to open.
        var playURL: URL? { localFile ?? streamURL }
    }

    nonisolated enum Status: Sendable, Equatable {
        case idle, off, noIsrc, looking, waitingForWifi, found, playing, none, error
    }

    /// What the Developer mode row shows for the current song.
    nonisolated struct Diagnostics: Sendable, Equatable {
        var songId: String?
        var status: Status = .idle
        var sourceId: String?
        var cacheHit = false
        var shape: CanvasShape?
        var variant: String?
        var videoCached = false
        var detail: String?
    }

    private(set) var playable: Playable?
    private(set) var diagnostics = Diagnostics()

    @ObservationIgnored private let resolver: CanvasResolver
    @ObservationIgnored private let videoCache: CanvasVideoCache
    @ObservationIgnored private let isrcOf: @Sendable (Song) async -> String?
    @ObservationIgnored private let enabled: Bool
    /// Created with the first song, never at launch (its path monitor starts then).
    @ObservationIgnored private lazy var network = NetworkConditionsMonitor()
    @ObservationIgnored private var pruned = false
    @ObservationIgnored private var fetching: Task<Void, Never>?

    /// `enabled` false (UI tests): nothing is looked up, the card shows the still.
    init(resolver: CanvasResolver, videoCache: CanvasVideoCache, isrcOf: @escaping @Sendable (Song) async -> String?,
         enabled: Bool) {
        self.resolver = resolver
        self.videoCache = videoCache
        self.isrcOf = isrcOf
        self.enabled = enabled
    }

    /// Follows the playing song (`RootView`'s task, keyed on the song and the setting: a change cancels the last run,
    /// like Android's `collectLatest`). Looks the current song up, then prefetches the next one.
    func follow(current song: Song?, next: Song?, mode: AnimatedCoversMode) async {
        playable = nil
        fetching?.cancel()
        fetching = nil
        guard let song else {
            diagnostics = Diagnostics()
            return
        }
        guard enabled else { return }
        if mode == .off {
            diagnostics = Diagnostics(songId: song.id, status: .off)
            return
        }
        if !pruned {
            pruned = true
            await resolver.pruneExpired()
        }
        await showCurrent(song, mode: mode)
        if Task.isCancelled { return }
        // The next song's prefetch failing says nothing about this song's cover: its status stays.
        if let next { await prefetch(next, mode: mode) }
    }

    /// The card wants to play `songId` and the video is not on disk: fetch it (once), then hand the card the file.
    func prepareVideo(songId: String) {
        guard fetching == nil, let p = playable, p.songId == songId, p.playURL == nil, p.networkAllowed else { return }
        let cache = videoCache, resolver = self.resolver
        fetching = Task { [weak self] in
            let fetched = await cache.download(p.variantUrl)
            guard !Task.isCancelled, let self else { return }
            self.fetching = nil
            guard self.playable?.songId == songId else { return }
            switch fetched {
            case .file(let url):
                self.playable?.localFile = url
                self.update(songId) { $0.videoCached = true }
                await resolver.markVideoCached(p.isrc, variantUrl: p.variantUrl)
            case .streamOnly:
                self.playable?.streamURL = URL(string: p.variantUrl)
            case .failed(let gone):
                self.playable = nil
                self.update(songId) {
                    $0.status = .error
                    $0.detail = "video download"
                }
                if gone { await resolver.forget(p.isrc) }
            }
        }
    }

    /// The cover player showed its first frame for `songId`.
    func onFirstFrame(songId: String) {
        update(songId) { $0.status = .playing }
    }

    /// The cover video for `songId` failed: the still stays. Its file is dropped (it may be damaged) and the answer
    /// re-asked next time when the host no longer has it.
    func onPlaybackError(songId: String) {
        guard let p = playable, p.songId == songId else { return }
        playable = nil
        update(songId) {
            $0.status = .error
            $0.detail = "playback"
        }
        let cache = videoCache, resolver = self.resolver
        Task {
            await cache.remove(p.variantUrl)
            await resolver.markVideoCached(p.isrc, variantUrl: nil)
        }
    }

    // MARK: Lookups

    private func showCurrent(_ song: Song, mode: AnimatedCoversMode) async {
        let songId = song.id
        guard let isrc = await isrcOf(song) else {
            if !Task.isCancelled { diagnostics = Diagnostics(songId: songId, status: .noIsrc) }
            return
        }
        let conditions = await self.conditions()
        var resolution = await resolver.cached(isrc)
        if resolution == nil {
            guard CanvasGate.mayLookUp(mode, conditions) else {
                if !Task.isCancelled { diagnostics = Diagnostics(songId: songId, status: .waitingForWifi) }
                return
            }
            if !Task.isCancelled { diagnostics = Diagnostics(songId: songId, status: .looking) }
            resolution = await resolver.resolve(isrc)
        }
        guard let resolution, !Task.isCancelled else { return }
        guard let cover = resolution.cover else {
            diagnostics = Self.describeMiss(songId, resolution)
            return
        }
        // Network rules only: Low Power Mode / Reduce Motion are checked live by the card.
        var networkOnly = conditions
        networkOnly.batterySaver = false
        let networkAllowed = CanvasGate.mayPlay(mode, networkOnly, videoCached: false)
        // A video already on disk plays without touching the network (Wi-Fi only included). If the LRU dropped it,
        // the mark goes and it is fetched again like any other.
        var localFile: URL?
        if let cachedVariant = resolution.cachedVariantUrl {
            localFile = await videoCache.cachedFile(for: cachedVariant)
            if localFile == nil { await resolver.markVideoCached(isrc, variantUrl: nil) }
        }
        let variantUrl: String
        let variantLabel: String
        if localFile != nil, let cachedVariant = resolution.cachedVariantUrl {
            variantUrl = cachedVariant
            variantLabel = "cached"
        } else {
            guard networkAllowed else {
                if !Task.isCancelled {
                    diagnostics = Diagnostics(songId: songId, status: .waitingForWifi, sourceId: cover.sourceId,
                                              cacheHit: resolution.cacheHit, shape: cover.shape)
                }
                return
            }
            guard let variant = await videoCache.variant(for: cover, targetShortSidePx: Self.targetShortSidePx()) else {
                if !Task.isCancelled {
                    diagnostics = Diagnostics(songId: songId, status: .error, sourceId: cover.sourceId,
                                              cacheHit: resolution.cacheHit, shape: cover.shape, detail: "no rendition")
                }
                return
            }
            variantUrl = variant.url
            variantLabel = "\(variant.width)x\(variant.height)"
        }
        if Task.isCancelled { return }
        playable = Playable(songId: songId, isrc: isrc, variantUrl: variantUrl, shape: cover.shape, localFile: localFile,
                            streamURL: nil, networkAllowed: networkAllowed)
        diagnostics = Diagnostics(songId: songId, status: .found, sourceId: cover.sourceId, cacheHit: resolution.cacheHit,
                                  shape: cover.shape, variant: variantLabel, videoCached: localFile != nil)
    }

    /// Looks the next song up and, on an unmetered network, fetches its video, while this one plays.
    private func prefetch(_ next: Song, mode: AnimatedCoversMode) async {
        guard let isrc = await isrcOf(next), !Task.isCancelled else { return }
        let conditions = await self.conditions()
        var resolution = await resolver.cached(isrc)
        if resolution == nil {
            guard CanvasGate.mayPrefetchLookup(mode, conditions) else { return }
            resolution = await resolver.resolve(isrc)
        }
        guard let resolution, let cover = resolution.cover, !Task.isCancelled else { return }
        var cached = false
        if let variant = resolution.cachedVariantUrl { cached = await videoCache.cachedFile(for: variant) != nil }
        guard CanvasGate.mayPrefetchVideo(mode, conditions, videoCached: cached),
              let variant = await videoCache.variant(for: cover, targetShortSidePx: Self.targetShortSidePx()),
              !Task.isCancelled else { return }
        if case .file = await videoCache.download(variant.url) {
            await resolver.markVideoCached(isrc, variantUrl: variant.url)
        }
    }

    private static func describeMiss(_ songId: String, _ resolution: CanvasResolution) -> Diagnostics {
        switch resolution.lookup {
        case .failed(let message):
            return Diagnostics(songId: songId, status: .error, cacheHit: resolution.cacheHit, detail: message)
        case .notFound(let reason):
            return Diagnostics(songId: songId, status: .none, cacheHit: resolution.cacheHit,
                               detail: reason == .noMatch ? "song not in catalog" : "no motion art")
        case .found:
            return Diagnostics(songId: songId, status: .found, cacheHit: resolution.cacheHit)
        }
    }

    private func update(_ songId: String, _ change: (inout Diagnostics) -> Void) {
        guard diagnostics.songId == songId else { return }
        var d = diagnostics
        change(&d)
        if d != diagnostics { diagnostics = d }
    }

    /// The network (Wi-Fi or wired without Low Data Mode or a hotspot = unmetered; Low Data Mode = Android's Data
    /// Saver) and Low Power Mode (Android's battery saver, which also holds back the next song's video).
    private func conditions() async -> CanvasGate.Conditions {
        network.startIfNeeded()
        for _ in 0..<10 where network.conditions.network == .unknown {
            try? await Task.sleep(for: .milliseconds(100))
        }
        let c = network.conditions
        let unmetered = (c.network == .wifi || c.network == .wired) && !c.isExpensive && !c.isConstrained
        return CanvasGate.Conditions(unmetered: unmetered, online: c.network != .offline,
                                     dataSaver: c.isConstrained,
                                     batterySaver: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    /// The cover card's width in pixels on this screen (the rendition must be at least this sharp).
    private static func targetShortSidePx() -> Int {
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        guard let screen else { return 1000 }
        return PlayerCoverLayout.targetShortSidePx(screenWidth: Double(screen.bounds.width),
                                                   screenHeight: Double(screen.bounds.height),
                                                   scale: Double(screen.scale))
    }
}
