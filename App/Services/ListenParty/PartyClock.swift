import Darwin
import Foundation

/// A Listen Party's clock on this phone: microseconds that keep running while the phone sleeps (docs/listen-party-spec.md,
/// section 1), the clock every `t0…t3`, `at` and player position is stamped with.
nonisolated enum PartyClock {
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    static func nowUs() -> Int64 {
        Int64(mach_continuous_time() * UInt64(timebase.numer) / UInt64(timebase.denom) / 1_000)
    }

    /// The clock the audio system stamps its buffers with; it stops while the phone sleeps.
    static func uptimeUs(ticks: UInt64 = mach_absolute_time()) -> Int64 {
        Int64(ticks * UInt64(timebase.numer) / UInt64(timebase.denom) / 1_000)
    }

    /// How far `nowUs` is ahead of `uptimeUs`: it only grows while the phone sleeps, so it is measured afresh now and then.
    static func aheadOfUptimeUs() -> Int64 {
        let before = uptimeUs()
        let now = nowUs()
        return now - before - (uptimeUs() - before) / 2
    }
}
