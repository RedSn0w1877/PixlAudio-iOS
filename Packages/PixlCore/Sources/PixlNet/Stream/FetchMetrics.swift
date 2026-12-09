// Fetch speed (2026-12-09, Android PR #82 `PerformanceMetrics.Timings`): the timings the performance report
// (Settings › Device capabilities › Share report) shows for song fetches and downloads. Aggregates only: no track id,
// no title, no URL.

import Foundation

/// Count, min, max and average of one timing.
public struct TimingSummary: Sendable, Hashable {
    public private(set) var count = 0
    public private(set) var min: Int64 = 0
    public private(set) var max: Int64 = 0
    public private(set) var total: Int64 = 0

    public init() {}

    public var average: Int64 { count == 0 ? 0 : total / Int64(count) }

    public mutating func record(_ value: Int64) {
        if count == 0 {
            min = value
            max = value
        } else {
            min = Swift.min(min, value)
            max = Swift.max(max, value)
        }
        count += 1
        total &+= value
    }

    /// `n=3 min 120 avg 340 max 800` (the unit goes after the name in the report line).
    public var line: String { "n=\(count) min \(min) avg \(average) max \(max)" }
}

/// The process-wide fetch timings (thread-safe; called from actors and background tasks, never the audio path).
public final class FetchMetrics: @unchecked Sendable {
    public static let shared = FetchMetrics()

    /// The FLAC source's lookup on a start (found or not), apart from the YouTube resolve (ms).
    public static let streamFlacLookup = "stream_flac_lookup"
    /// A whole-song download (offline download), first request to last byte (ms).
    public static let songDownload = "song_download"
    /// A whole-song download's speed, KB/s, as a "timing" (read min / avg / max). A resumed download counts only the
    /// bytes it fetched.
    public static let songDownloadKBPerSecond = "song_download_kb_per_s"

    /// The report's order.
    public static let names = [streamFlacLookup, songDownload, songDownloadKBPerSecond]

    private let lock = NSLock()
    private var summaries: [String: TimingSummary] = [:]

    public init() {}

    public func record(_ name: String, _ value: Int64) {
        lock.lock()
        summaries[name, default: TimingSummary()].record(value)
        lock.unlock()
    }

    /// A download's time and speed (bytes it fetched, milliseconds it took).
    public func recordDownload(bytes: Int64, ms: Int64) {
        record(Self.songDownload, ms)
        if ms > 0, bytes > 0 { record(Self.songDownloadKBPerSecond, bytes / ms) }
    }

    public func summary(_ name: String) -> TimingSummary? {
        lock.lock()
        defer { lock.unlock() }
        return summaries[name]
    }

    /// The report's lines, one per timing that has samples (`stream_flac_lookup (ms): n=… min … avg … max …`).
    public func reportLines() -> [String] {
        Self.names.compactMap { name in
            guard let summary = summary(name), summary.count > 0 else { return nil }
            let unit = name == Self.songDownloadKBPerSecond ? "KB/s" : "ms"
            return "\(name) (\(unit)): \(summary.line)"
        }
    }

    public func reset() {
        lock.lock()
        summaries.removeAll()
        lock.unlock()
    }
}
