import CoreMedia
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

    /// The moment `partyUs` on the clock AVFoundation starts players by. The two only drift apart while the phone sleeps, so
    /// the difference is measured afresh every time.
    static func hostTime(at partyUs: Int64) -> CMTime {
        let host = CMClockGetTime(CMClockGetHostTimeClock())
        return CMTimeAdd(host, CMTime(value: partyUs - nowUs(), timescale: 1_000_000))
    }
}
