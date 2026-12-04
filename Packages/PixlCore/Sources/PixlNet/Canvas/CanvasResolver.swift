// Port of Android `data/canvas/CanvasResolver.kt`: the resolver chain and its cache rules.

import Foundation
import PixlModel

/// The resolver chain: the cache first, then each `CanvasSource` in order. The first source that finds a cover wins
/// and is cached for `CanvasCachePolicy.hitTtlMs`; when every source answers "nothing" the miss is cached for
/// `missTtlMs`; when a source fails and none found anything, nothing is cached and the ISRC rests for
/// `failureBackoffMs`. Concurrent calls for one ISRC share one lookup.
public actor CanvasResolver {
    private let sources: [any CanvasSource]
    private let cache: any CanvasCacheStore
    private let nowMs: @Sendable () -> Int64
    private var inFlight: [String: Task<CanvasResolution, Never>] = [:]
    private var failedAt: [String: Int64] = [:]
    /// The message of each resting ISRC's last failure, so the rest still says what went wrong (Developer mode).
    private var failedWhy: [String: String] = [:]
    static let retryLabel = "2 min"

    public init(sources: [any CanvasSource], cache: any CanvasCacheStore,
                nowMs: @escaping @Sendable () -> Int64 = { currentTimeMillis() }) {
        self.sources = sources
        self.cache = cache
        self.nowMs = nowMs
    }

    /// The cached answer for `isrc` if it is still fresh, without touching the network.
    public func cached(_ isrc: String) async -> CanvasResolution? {
        guard let entry = try? await cache.get(isrc: isrc), CanvasCachePolicy.isFresh(entry, nowMs: nowMs()) else {
            return nil
        }
        return CanvasResolution(isrc: isrc, lookup: entry.toLookup(), cacheHit: true,
                                cachedVariantUrl: entry.cachedVariantUrl)
    }

    /// Resolves `isrc` (already normalized, upper case). Never throws.
    public func resolve(_ isrc: String) async -> CanvasResolution {
        guard CatalogCanvasSource.isValidIsrc(isrc) else {
            return CanvasResolution(isrc: isrc, lookup: .notFound(.noMatch), cacheHit: false)
        }
        if let hit = await cached(isrc) { return hit }
        if let at = failedAt[isrc], nowMs() - at < CanvasCachePolicy.failureBackoffMs {
            let why = failedWhy[isrc] ?? "a failure"
            return CanvasResolution(isrc: isrc, lookup: .failed("\(why) (resting \(Self.retryLabel))"), cacheHit: false)
        }
        if let running = inFlight[isrc] { return await running.value }
        let task = Task { await self.lookupAndStore(isrc) }
        inFlight[isrc] = task
        let result = await task.value
        inFlight[isrc] = nil
        return result
    }

    /// Deletes expired answers (run once per process).
    public func pruneExpired() async {
        try? await cache.deleteExpired(nowMs: nowMs())
    }

    /// Remembers (or with nil, forgets) that `variantUrl`'s video is on disk for `isrc`.
    public func markVideoCached(_ isrc: String, variantUrl: String?) async {
        try? await cache.markVideoCached(isrc: isrc, variantUrl: variantUrl)
    }

    /// Drops what is known about `isrc` (e.g. its video stopped playing), so the next call asks again.
    public func forget(_ isrc: String) async {
        failedAt[isrc] = nil
        try? await cache.delete(isrc: isrc)
    }

    private func lookupAndStore(_ isrc: String) async -> CanvasResolution {
        var failure: String?
        var notFound: CanvasLookup.Reason?
        var lastSourceId = sources.first?.id ?? "none"
        for source in sources {
            let result: CanvasLookup
            do {
                result = try await source.lookup(isrc: isrc)
            } catch {
                result = .failed(String(describing: type(of: error)))
            }
            switch result {
            case .found:
                await store(isrc, sourceId: source.id, lookup: result)
                failedAt[isrc] = nil
                return CanvasResolution(isrc: isrc, lookup: result, cacheHit: false)
            case .notFound(let reason):
                // NO_MOTION_ART says more than NO_MATCH: keep the most telling one.
                if notFound == nil || reason == .noMotionArt { notFound = reason }
                lastSourceId = source.id
            case .failed(let message):
                if failure == nil { failure = message }
            }
        }
        if let failure {
            failedAt[isrc] = nowMs()
            failedWhy[isrc] = failure
            return CanvasResolution(isrc: isrc, lookup: .failed(failure), cacheHit: false)
        }
        let miss = CanvasLookup.notFound(notFound ?? .noMatch)
        await store(isrc, sourceId: lastSourceId, lookup: miss)
        failedAt[isrc] = nil
        return CanvasResolution(isrc: isrc, lookup: miss, cacheHit: false)
    }

    private func store(_ isrc: String, sourceId: String, lookup: CanvasLookup) async {
        let now = nowMs()
        let cover = lookup.cover
        let entry = CachedCanvas(isrc: isrc, sourceId: sourceId, found: cover != nil, videoUrl: cover?.videoUrl,
                                 shape: cover?.shape, previewFrameUrl: cover?.previewFrameUrl,
                                 backgroundHex: cover?.backgroundHex, resolvedAtMs: now,
                                 expiresAtMs: CanvasCachePolicy.expiresAt(found: cover != nil, nowMs: now))
        try? await cache.put(entry)
    }
}
