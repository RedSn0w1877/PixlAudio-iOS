import Foundation

/// How far the host's clock is ahead of this phone's, from ping / pong pairs (the NTP arithmetic).
///
/// Wi-Fi delays are lopsided when a radio sleeps or the link is busy carrying the song, and a lopsided trip is a wrong
/// offset. The fastest round trips are the ones that waited for nothing, so only those count.
public struct PartyClockSync: Sendable {
    public static let minSamples = 4
    public static let maxSamples = 32
    public static let best = 5
    public static let maxRttUs: Int64 = 2_000_000
    public static let keepUs: Int64 = 30_000_000

    private struct Sample {
        let offsetUs: Int64
        let rttUs: Int64
        let atUs: Int64
    }

    private var samples: [Sample] = []

    public init() {}

    /// One answered ping: sent at `t0` and answered at `t3` on this phone's clock, received at `t1` and answered at `t2` on
    /// the host's. False when the numbers cannot be true.
    @discardableResult
    public mutating func add(t0: Int64, t1: Int64, t2: Int64, t3: Int64) -> Bool {
        let rtt = (t3 &- t0) &- (t2 &- t1)
        if t3 < t0 || t2 < t1 || rtt < 0 || rtt > Self.maxRttUs { return false }
        samples.append(Sample(offsetUs: ((t1 &- t0) &+ (t2 &- t3)) / 2, rttUs: rtt, atUs: t3))
        while samples.count > Self.maxSamples || (samples.count > Self.minSamples && t3 &- samples[0].atUs > Self.keepUs) {
            samples.removeFirst()
        }
        return true
    }

    public mutating func reset() { samples.removeAll() }

    /// The offset to add to this phone's clock to get the host's; nil until enough pings were answered.
    public var offsetUs: Int64? {
        guard samples.count >= Self.minSamples else { return nil }
        let sorted = samples.enumerated().sorted {
            if $0.element.rttUs != $1.element.rttUs { return $0.element.rttUs < $1.element.rttUs }
            if $0.element.atUs != $1.element.atUs { return $0.element.atUs > $1.element.atUs }
            return $0.offset < $1.offset
        }.map(\.element)
        let limit = sorted[0].rttUs * 3 / 2 + 1_000
        var sum: Int64 = 0
        var count: Int64 = 0
        for sample in sorted {
            if count == Self.best || sample.rttUs > limit { break }
            sum = sum &+ (sample.offsetUs &- sorted[0].offsetUs)
            count += 1
        }
        return sorted[0].offsetUs &+ sum / count
    }

    /// The fastest round trip seen lately: half of it bounds how wrong `offsetUs` can be.
    public var bestRttUs: Int64? { samples.map(\.rttUs).min() }
}
