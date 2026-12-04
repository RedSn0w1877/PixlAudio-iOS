// Animated covers ("live canvas"), port of Android `data/canvas/CanvasModels.kt` (branch `live-canvas`, 2026-12-03):
// a short, silent, looping video that stands in for a song's still cover in the full player. Pure Swift, so the whole
// pipeline is tested against recorded replies (`CanvasTests`).
//
// The pipeline: a song's ISRC -> `CanvasResolver` (cache, then each `CanvasSource` in turn) -> an `AnimatedCover` (an
// HLS master playlist) -> `HlsVariantPicker` picks one rendition -> `HlsMediaPlaylist` says how to fetch it as one
// file -> a muted looping player in the app. Anything that fails anywhere leaves the still cover on screen.
//
// Never name the source in user-visible text (docs/handoff/2026-12-03-live-canvas.md).

import Foundation

/// The shape of the motion video. Tall is 3:4 (portrait phones), square is 1:1.
public enum CanvasShape: String, Sendable, Hashable, CaseIterable {
    case tall
    case square

    /// The key stored in the cache (Android `storageKey`).
    public var storageKey: String { rawValue }

    /// Width / height.
    public var aspect: Double {
        switch self {
        case .tall: 3.0 / 4.0
        case .square: 1
        }
    }

    public static func fromStorageKey(_ key: String?) -> CanvasShape? {
        guard let key else { return nil }
        return CanvasShape(rawValue: key)
    }
}

/// One animated cover, as a source found it. URLs only; nothing is downloaded here.
public struct AnimatedCover: Sendable, Hashable {
    /// `CanvasSource.id` of the source that found it.
    public var sourceId: String
    /// HLS master playlist of the motion video.
    public var videoUrl: String
    public var shape: CanvasShape
    /// A still of the video's first frame, as a URL template with `{w}` and `{h}`; may be nil.
    public var previewFrameUrl: String?
    /// Background colour the source gives for the frame, `RRGGBB`, or nil.
    public var backgroundHex: String?

    public init(sourceId: String, videoUrl: String, shape: CanvasShape, previewFrameUrl: String? = nil,
                backgroundHex: String? = nil) {
        self.sourceId = sourceId
        self.videoUrl = videoUrl
        self.shape = shape
        self.previewFrameUrl = previewFrameUrl
        self.backgroundHex = backgroundHex
    }
}

/// What one source said about one ISRC.
public enum CanvasLookup: Sendable, Hashable {
    case found(AnimatedCover)
    /// The source answered and has nothing: the song isn't there, or it has no motion art.
    case notFound(Reason)
    /// The source could not answer (network, token, unexpected reply). Never cached.
    case failed(String)

    public enum Reason: Sendable, Hashable {
        case noMatch
        case noMotionArt
    }

    public var cover: AnimatedCover? {
        if case .found(let cover) = self { return cover }
        return nil
    }

    public var isFailed: Bool {
        if case .failed = self { return true }
        return false
    }
}

/// A swappable place animated covers come from (like the YouTube stream resolvers' strategies).
public protocol CanvasSource: Sendable {
    /// Short stable id, stored in the cache and shown in Developer mode.
    var id: String { get }

    func lookup(isrc: String) async throws -> CanvasLookup
}

/// What `CanvasResolver.resolve` hands back: the answer plus where it came from, for diagnostics.
public struct CanvasResolution: Sendable, Hashable {
    public var isrc: String
    public var lookup: CanvasLookup
    /// True when the answer came from the cache (no network).
    public var cacheHit: Bool
    /// The variant playlist whose video is already on disk, if any.
    public var cachedVariantUrl: String?

    public init(isrc: String, lookup: CanvasLookup, cacheHit: Bool, cachedVariantUrl: String? = nil) {
        self.isrc = isrc
        self.lookup = lookup
        self.cacheHit = cacheHit
        self.cachedVariantUrl = cachedVariantUrl
    }

    public var cover: AnimatedCover? { lookup.cover }
}

/// One cached answer for one ISRC (a hit with its video, or a miss), as the store keeps it.
public struct CachedCanvas: Sendable, Hashable, Codable {
    public var isrc: String
    public var sourceId: String
    public var found: Bool
    public var videoUrl: String?
    /// `CanvasShape.storageKey`.
    public var shape: String?
    public var previewFrameUrl: String?
    public var backgroundHex: String?
    public var resolvedAtMs: Int64
    public var expiresAtMs: Int64
    /// The variant playlist whose video is on disk, if one is.
    public var cachedVariantUrl: String?

    public init(isrc: String, sourceId: String, found: Bool, videoUrl: String? = nil, shape: CanvasShape? = nil,
                previewFrameUrl: String? = nil, backgroundHex: String? = nil, resolvedAtMs: Int64, expiresAtMs: Int64,
                cachedVariantUrl: String? = nil) {
        self.isrc = isrc
        self.sourceId = sourceId
        self.found = found
        self.videoUrl = videoUrl
        self.shape = shape?.storageKey
        self.previewFrameUrl = previewFrameUrl
        self.backgroundHex = backgroundHex
        self.resolvedAtMs = resolvedAtMs
        self.expiresAtMs = expiresAtMs
        self.cachedVariantUrl = cachedVariantUrl
    }

    public func toLookup() -> CanvasLookup {
        if found, let videoUrl, let shape = CanvasShape.fromStorageKey(shape) {
            return .found(AnimatedCover(sourceId: sourceId, videoUrl: videoUrl, shape: shape,
                                        previewFrameUrl: previewFrameUrl, backgroundHex: backgroundHex))
        }
        return .notFound(.noMotionArt)
    }
}

/// Persistent cache of resolutions (a small file in the app, a dictionary in tests).
public protocol CanvasCacheStore: Sendable {
    func get(isrc: String) async throws -> CachedCanvas?
    func put(_ entry: CachedCanvas) async throws
    func delete(isrc: String) async throws
    func deleteExpired(nowMs: Int64) async throws
    /// Notes that the whole video of `variantUrl` is on disk (prefetched or played), or with nil that it no longer is.
    func markVideoCached(isrc: String, variantUrl: String?) async throws
}

/// How long answers live. Hits 30 days (the video URLs have stayed stable for at least that long in open-source use);
/// misses 7 days, since labels add motion art to new releases after launch. Failures are never stored;
/// `CanvasResolver` only holds them back in memory for a few minutes.
public enum CanvasCachePolicy {
    public static let dayMs: Int64 = 24 * 60 * 60 * 1000
    public static let hitTtlMs: Int64 = 30 * dayMs
    public static let missTtlMs: Int64 = 7 * dayMs
    /// A failed lookup is not retried for this long (memory only).
    public static let failureBackoffMs: Int64 = 2 * 60 * 1000
    /// An entry stamped this far in the future means the clock moved back: treat it as stale.
    public static let maxClockSkewMs: Int64 = dayMs

    public static func expiresAt(found: Bool, nowMs: Int64) -> Int64 { nowMs + (found ? hitTtlMs : missTtlMs) }

    public static func isFresh(_ entry: CachedCanvas, nowMs: Int64) -> Bool {
        nowMs < entry.expiresAtMs && entry.resolvedAtMs <= nowMs + maxClockSkewMs
    }
}
