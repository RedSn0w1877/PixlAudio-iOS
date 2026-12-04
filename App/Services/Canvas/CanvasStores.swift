import Foundation
import PixlNet

// Animated covers' small stores (Android `CanvasAndroidAdapters.kt`: the Room table `animated_cover_cache` and the
// token prefs `animated_covers`).
//
// The answers live in one small JSON file under Caches, not in SwiftData: a new model would need `SchemaV3` and a
// migration stage that cannot be tried without a phone, and a failed migration loses the whole library (the same
// reasoning as `BlockedArtistsStore`). The rows are a cache — a few hundred bytes per ISRC, pruned once per launch — so
// losing the file only costs lookups.

/// `CanvasCacheStore` over `Caches/animated_covers/answers.json`: read once, kept in memory, written back (atomically,
/// coalesced) after a change.
actor FileCanvasCacheStore: CanvasCacheStore {
    /// A cap on rows, oldest dropped first (a library of tens of thousands of songs stays a few MB at most).
    static let maxRows = 20_000

    private let url: URL?
    private var rows: [String: CachedCanvas] = [:]
    private var loaded = false
    private var saveTask: Task<Void, Never>?

    /// `url` nil keeps everything in memory (UI tests).
    init(url: URL?) {
        self.url = url
    }

    static func defaultURL() -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent(CanvasVideoCache.directoryName, isDirectory: true)
            .appendingPathComponent("answers.json")
    }

    func get(isrc: String) async throws -> CachedCanvas? {
        loadIfNeeded()
        return rows[isrc]
    }

    func put(_ entry: CachedCanvas) async throws {
        loadIfNeeded()
        rows[entry.isrc] = entry
        if rows.count > Self.maxRows {
            let oldest = rows.values.sorted { $0.resolvedAtMs < $1.resolvedAtMs }.prefix(rows.count - Self.maxRows)
            for row in oldest { rows[row.isrc] = nil }
        }
        scheduleSave()
    }

    func delete(isrc: String) async throws {
        loadIfNeeded()
        guard rows.removeValue(forKey: isrc) != nil else { return }
        scheduleSave()
    }

    func deleteExpired(nowMs: Int64) async throws {
        loadIfNeeded()
        let before = rows.count
        rows = rows.filter { $0.value.expiresAtMs > nowMs }
        if rows.count != before { scheduleSave() }
    }

    func markVideoCached(isrc: String, variantUrl: String?) async throws {
        loadIfNeeded()
        guard var row = rows[isrc], row.cachedVariantUrl != variantUrl else { return }
        row.cachedVariantUrl = variantUrl
        rows[isrc] = row
        scheduleSave()
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        guard let url, let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([CachedCanvas].self, from: data) else { return }
        for row in decoded { rows[row.isrc] = row }
    }

    /// Writes half a second after the last change (a skip-through writes once).
    private func scheduleSave() {
        guard url != nil else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await self?.save()
        }
    }

    private func save() {
        guard let url else { return }
        let snapshot = Array(rows.values)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// The scraped web token in `UserDefaults` (Android prefs `animated_covers`: `catalog_web_token`,
/// `catalog_web_token_exp`). Device-only: not in the backup tables.
nonisolated final class DefaultsCanvasTokenStore: CanvasTokenStore, @unchecked Sendable {
    static let tokenKey = "catalog_web_token"
    static let expiryKey = "catalog_web_token_exp"

    private let defaults: UserDefaults?

    /// `defaults` nil remembers nothing (UI tests).
    init(defaults: UserDefaults?) {
        self.defaults = defaults
    }

    func load() -> StoredCanvasToken? {
        guard let defaults, let token = defaults.string(forKey: Self.tokenKey), !token.isEmpty else { return nil }
        let exp = Int64(defaults.integer(forKey: Self.expiryKey))
        return exp > 0 ? StoredCanvasToken(token: token, expiresAtSec: exp) : nil
    }

    func save(_ stored: StoredCanvasToken?) {
        guard let defaults else { return }
        if let stored {
            defaults.set(stored.token, forKey: Self.tokenKey)
            defaults.set(Int(stored.expiresAtSec), forKey: Self.expiryKey)
        } else {
            defaults.removeObject(forKey: Self.tokenKey)
            defaults.removeObject(forKey: Self.expiryKey)
        }
    }
}
