import Foundation

/// How far the host's clock is ahead of this phone's, from ping / pong pairs.
///
/// One round trip does not say when in between the host answered, only that it was somewhere in between: the true offset is
/// within half the round trip of the middle. Every answer is such a range, so the truth is where all ranges overlap. The value
/// is only moved when an answer proves it wrong. A ping that waited for a sleeping radio has a wide range and moves nothing,
/// where an average would follow it and drag the music along.
///
/// Two crystals drift apart a little, so an answer's range widens as it ages.
public struct PartyClockSync: Sendable {
    public static let minSamples = 4
    public static let maxSamples = 32
    public static let maxRttUs: Int64 = 2_000_000
    /// More than two phones' crystals differ.
    public static let driftPpm: Int64 = 100

    private struct Sample {
        let offsetUs: Int64
        let rttUs: Int64
        let atUs: Int64

        func half(at nowUs: Int64) -> Int64 {
            rttUs / 2 &+ 1 &+ (max(nowUs &- atUs, 0) &* PartyClockSync.driftPpm) / 1_000_000
        }
    }

    private var samples: [Sample] = []
    private var lowUs: Int64 = 0
    private var highUs: Int64 = 0

    /// The offset to add to this phone's clock to get the host's; nil until enough pings were answered.
    public private(set) var offsetUs: Int64?

    public init() {}

    /// One answered ping: sent at `t0` and answered at `t3` on this phone's clock, received at `t1` and answered at `t2` on
    /// the host's. False when the numbers cannot be true.
    @discardableResult
    public mutating func add(t0: Int64, t1: Int64, t2: Int64, t3: Int64) -> Bool {
        let rtt = (t3 &- t0) &- (t2 &- t1)
        if t3 < t0 || t2 < t1 || rtt < 0 || rtt > Self.maxRttUs { return false }
        samples.append(Sample(offsetUs: ((t1 &- t0) &+ (t2 &- t3)) / 2, rttUs: rtt, atUs: t3))
        if samples.count > Self.maxSamples {
            // The one that says least goes, never the newest.
            var widest = 0
            for i in 1..<(samples.count - 1) where samples[i].half(at: t3) > samples[widest].half(at: t3) { widest = i }
            samples.remove(at: widest)
        }
        settle(t3)
        return true
    }

    private mutating func settle(_ nowUs: Int64) {
        while true {
            var low = Int64.min
            var high = Int64.max
            for sample in samples {
                let half = sample.half(at: nowUs)
                low = max(low, sample.offsetUs &- half)
                high = min(high, sample.offsetUs &+ half)
            }
            if low <= high || samples.count == 1 {
                // The other way round only when made-up numbers wrapped around.
                lowUs = min(low, high)
                highUs = max(low, high)
                break
            }
            // They cannot all be true: a clock was set anew. The oldest is the likeliest to speak of the clock before.
            samples.removeFirst()
        }
        if samples.count < Self.minSamples {
            // Right after such a change what was known is wrong by an unknown amount; until then there was nothing.
            offsetUs = offsetUs.map { min(max($0, lowUs), highUs) }
            return
        }
        offsetUs = min(max(offsetUs ?? (lowUs &+ (highUs &- lowUs) / 2), lowUs), highUs)
    }

    public mutating func reset() {
        samples.removeAll()
        offsetUs = nil
        lowUs = 0
        highUs = 0
    }

    /// How wrong `offsetUs` can be at most.
    public var boundUs: Int64? { offsetUs.map { max(highUs &- $0, $0 &- lowUs) } }

    /// The fastest round trip among the answers kept.
    public var bestRttUs: Int64? { samples.map(\.rttUs).min() }

    /// The last answered round trip.
    public var lastRttUs: Int64? { samples.last?.rttUs }
}
