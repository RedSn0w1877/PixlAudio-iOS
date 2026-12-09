// Fetch speed (2026-12-09, Android PR #82 `data/stream/PreferredSourceRace.kt`): the pure race behind Pro / Studio
// Pro's "FLAC first, YouTube as the fallback". The app's `InnerTubeService.resolveFresh` runs it.

import Foundation

/// Two ways to the same song's audio where one is preferred (Pro / Studio Pro: the FLAC source before YouTube).
/// Before, the fallback only started once the preferred lookup had given up, so a song the FLAC source doesn't have
/// paid both lookups back to back. Now the fallback starts after `fallbackHeadStartMs` (or at once when the preferred
/// one gives up sooner) and runs alongside:
///
/// - the preferred answer always wins when there is one, however late (the quality setting decides, not the clock),
///   and the fallback is cancelled;
/// - when the preferred lookup comes back empty, the fallback's answer is used, often already there.
///
/// Cancelling the caller cancels both lookups.
public enum PreferredSourceRace {
    /// How long the FLAC lookup runs alone before the YouTube chain starts beside it. Android's live check: a found
    /// track answers in ~560 ms (p90 ~780), a miss takes ~2.3 s (three searches). 800 ms rarely spends a YouTube call
    /// on a track the FLAC source has, and saves a miss ~1.5 s.
    public static let youTubeHeadStartMs: Int64 = 800
    /// How long a YouTube answer the race got while the FLAC file won is kept as the instant fallback.
    public static let spareURLMs: Int64 = 2 * 60_000

    /// `spareFallback`: when the preferred answer won but the fallback had already answered, that answer (free to
    /// keep: a FLAC file the quality setting turns down after reading its first bytes, or a FLAC URL that is refused,
    /// can then move to YouTube without asking again).
    public struct Outcome<T: Sendable>: Sendable {
        public var value: T?
        public var fromPreferred: Bool
        public var spareFallback: T?

        public init(value: T?, fromPreferred: Bool, spareFallback: T? = nil) {
            self.value = value
            self.fromPreferred = fromPreferred
            self.spareFallback = spareFallback
        }
    }

    public static func run<T: Sendable>(
        fallbackHeadStartMs: Int64,
        preferred: @escaping @Sendable () async -> T?,
        fallback: @escaping @Sendable () async -> T?
    ) async -> Outcome<T> {
        let gate = OneShotGate()
        let finished = Finished<T>()
        let fallbackTask = Task<T?, Never> {
            await gate.wait()
            if Task.isCancelled { return nil }
            let value = await fallback()
            finished.set(value)
            return value
        }
        let starter = Task {
            try? await Task.sleep(nanoseconds: UInt64(max(fallbackHeadStartMs, 0)) * 1_000_000)
            gate.open()
        }
        return await withTaskCancellationHandler {
            let preferredValue = await preferred()
            starter.cancel()
            if let preferredValue {
                let spare = finished.value
                fallbackTask.cancel()
                gate.open()
                return Outcome(value: preferredValue, fromPreferred: true, spareFallback: spare)
            }
            gate.open()
            return Outcome(value: await fallbackTask.value, fromPreferred: false)
        } onCancel: {
            starter.cancel()
            fallbackTask.cancel()
            gate.open()
        }
    }

    /// Opens once; every waiter (before or after) goes on.
    private final class OneShotGate: @unchecked Sendable {
        private let lock = NSLock()
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func open() {
            lock.lock()
            guard !isOpen else {
                lock.unlock()
                return
            }
            isOpen = true
            let woken = waiters
            waiters = []
            lock.unlock()
            for waiter in woken { waiter.resume() }
        }

        func wait() async {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                lock.lock()
                if isOpen {
                    lock.unlock()
                    continuation.resume()
                } else {
                    waiters.append(continuation)
                    lock.unlock()
                }
            }
        }
    }

    /// The fallback's answer once it has one (read without waiting).
    private final class Finished<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: T?

        func set(_ value: T?) {
            lock.lock()
            stored = value
            lock.unlock()
        }

        var value: T? {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }
    }
}
