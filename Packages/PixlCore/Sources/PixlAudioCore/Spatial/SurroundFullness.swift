// Surround's "fuller" layer (owner, 2026-12-09: "lock in and make surround sound so much fuller and wonderful"): a port
// of Android's `data/spatial/playback/SurroundFullness.kt` (PR #83, handoff/2026-12-09-polish.md §1) with the same
// constants. `SpatialStage` runs it on the Surround profile's wet signal, after the table's maths and before the soft
// limiter and the mix with the dry signal. The table itself (the worker's file) is untouched, so the golden tests still
// prove the app and the worker agree; this layer is the app's own and is off whenever the stage runs as the reference
// (`SpatialStage.limits` false).
//
// Per frame, on the wet output `w` and the dry input `x` delayed by the table's `lowDelay` (so both line up):
// 1. Centre anchor: `mid(x)` band-passed (high-pass 160 Hz, low-pass 6 kHz) × 0.20 into both ears, in phase: the voice
//    stays solid in the middle while the room opens around it.
// 2. Envelopment field: `side(x) + 0.40·mid(x)`, band-limited (280 Hz … 6.5 kHz: no bass smear, no hiss), through two
//    different chains of three Schroeder all-passes (g = 0.5; left 4.4 / 7.0 / 11.6 ms, right 5.5 / 8.35 / 12.75 ms)
//    and a pre-delay (10.0 ms left, 12.5 ms right: later than the direct sound, so it is heard beside and behind),
//    added `+0.80·field` to the left and `−0.80·field` to the right. The two copies are decorrelated: wide and diffuse,
//    and the mono sum gets diffuse energy rather than a cancellation.
// 3. Early reflections: the same band of `mid(x)` (its own filter state) at 6.5 ms × 0.10 and 9.1 ms × 0.07 into the
//    left ear, 8.1 ms × 0.10 and 9.6 ms × 0.07 into the right: the near walls the table's sparse room lacks.
// 4. Low end: an RBJ low shelf, +2.5 dB under 95 Hz (shelf slope 1), on both ears.
// 5. Level: +2 dB of make-up, so Surround is as loud as stereo (the table's gain keeps 4 dB of headroom, the layers
//    above add about 2 dB), then a stereo-linked peak limiter with no look-ahead: ceiling −1 dBFS, the peak being the
//    larger of the sample and 1.12 × a cubic estimate of the inter-sample point before it; instant attack, 80 ms release.
// No added latency: every layer is causal and the direct path is not delayed.
//
// Real-time rules: everything is allocated in `init`; `process` never allocates, locks or logs. Biquads in Double (as
// the stage's), rings in Float.

import Foundation

/// The fuller layer of one stage. Not thread-safe: the stage's render thread owns it.
public final class SurroundFullness: @unchecked Sendable {
    // MARK: Constants (Android's companion object, value for value)

    /// Ring size (a power of two): 42 ms at 48 kHz, more than the longest delay (12.75 ms).
    static let ring = 2048

    public static let anchorGain = 0.20
    public static let anchorHighpassHz = 160.0
    public static let anchorLowpassHz = 6000.0

    public static let fieldGain: Float = 0.80
    public static let fieldMid = 0.40
    public static let fieldHighpassHz = 280.0
    public static let fieldLowpassHz = 6500.0
    public static let allpassGain: Float = 0.5
    public static let allpassLeftMs: [Double] = [4.4, 7.0, 11.6]
    public static let allpassRightMs: [Double] = [5.5, 8.35, 12.75]
    public static let fieldDelayLeftMs = 10.0
    public static let fieldDelayRightMs = 12.5

    /// (delay ms, gain) of the early reflections into each ear.
    public static let earlyLeft: [(ms: Double, gain: Float)] = [(6.5, 0.10), (9.1, 0.07)]
    public static let earlyRight: [(ms: Double, gain: Float)] = [(8.1, 0.10), (9.6, 0.07)]

    public static let shelfHz = 95.0
    public static let shelfDb = 2.5

    public static let makeupDb: Float = 2.0
    public static let makeup: Float = Float(pow(10.0, Double(makeupDb) / 20.0))

    /// −1 dBFS, the same threshold as the stage's soft limiter (which then never engages).
    public static let ceiling: Float = 0.8912509
    public static let intersampleMargin: Float = 1.12
    public static let releaseMs = 80.0

    /// `round(ms × rate / 1000)` samples.
    public static func samples(_ ms: Double, rate: Int) -> Int { Int((ms * Double(rate) / 1000.0).rounded()) }

    // MARK: State

    private var rate = 0

    // Biquads (a0 = 1): anchor high- and low-pass (mono), field high- and low-pass (the field source), the early
    // reflections' own pair, the low shelf (left and right).
    private var ahp = SpatialBiquad.identity, alp = SpatialBiquad.identity
    private var fhp = SpatialBiquad.identity, flp = SpatialBiquad.identity
    private var shelf = SpatialBiquad.identity
    private var ahpState = SpatialBiquadState(), alpState = SpatialBiquadState()
    private var fhpState = SpatialBiquadState(), flpState = SpatialBiquadState()
    private var ehpState = SpatialBiquadState(), elpState = SpatialBiquadState()
    private var shelfLState = SpatialBiquadState(), shelfRState = SpatialBiquadState()

    /// Six all-pass rings, then the left field, the right field and the early reflections' source: `9 × ring` floats.
    private let storage: UnsafeMutablePointer<Float>
    private static let ringCount = 9
    /// The all-pass delays (left chain, then right), the field pre-delays and the reflections' delays, in samples.
    private let delays: UnsafeMutablePointer<Int>
    private static let delayCount = 6 + 2 + 4
    private var pos = 0
    /// The reflections' gains, read on the render thread from the instance (no global array access there).
    private let egl0: Float, egl1: Float, egr0: Float, egr1: Float

    // Limiter.
    private var gain: Float = 1
    private var releaseCoef: Float = 0
    private var prevL1: Float = 0, prevL2: Float = 0, prevR1: Float = 0, prevR2: Float = 0

    /// The limiter's gain right now (1: not limiting), for tests.
    public var limiterGain: Float { gain }

    public init() {
        storage = .allocate(capacity: Self.ringCount * Self.ring)
        storage.initialize(repeating: 0, count: Self.ringCount * Self.ring)
        delays = .allocate(capacity: Self.delayCount)
        delays.initialize(repeating: 0, count: Self.delayCount)
        egl0 = Self.earlyLeft[0].gain
        egl1 = Self.earlyLeft[1].gain
        egr0 = Self.earlyRight[0].gain
        egr1 = Self.earlyRight[1].gain
    }

    deinit {
        storage.deallocate()
        delays.deallocate()
    }

    /// Coefficients and delays for `sampleRate`; nothing to do when it did not change. Keeps the state.
    public func configure(sampleRate: Int) {
        guard sampleRate != rate, sampleRate > 0 else { return }
        rate = sampleRate
        let r = Double(sampleRate)
        ahp = .highpass(sampleRate: r, cutoffHz: Self.anchorHighpassHz)
        alp = .lowpass(sampleRate: r, cutoffHz: Self.anchorLowpassHz)
        fhp = .highpass(sampleRate: r, cutoffHz: Self.fieldHighpassHz)
        flp = .lowpass(sampleRate: r, cutoffHz: Self.fieldLowpassHz)
        shelf = Self.lowShelf(sampleRate: r, hz: Self.shelfHz, db: Self.shelfDb)
        for i in 0..<3 {
            delays[i] = Self.samples(Self.allpassLeftMs[i], rate: sampleRate)
            delays[i + 3] = Self.samples(Self.allpassRightMs[i], rate: sampleRate)
        }
        delays[6] = Self.samples(Self.fieldDelayLeftMs, rate: sampleRate)
        delays[7] = Self.samples(Self.fieldDelayRightMs, rate: sampleRate)
        delays[8] = Self.samples(Self.earlyLeft[0].ms, rate: sampleRate)
        delays[9] = Self.samples(Self.earlyLeft[1].ms, rate: sampleRate)
        delays[10] = Self.samples(Self.earlyRight[0].ms, rate: sampleRate)
        delays[11] = Self.samples(Self.earlyRight[1].ms, rate: sampleRate)
        releaseCoef = Float(1.0 - exp(-1.0 / (Self.releaseMs * r / 1000.0)))
    }

    /// Back to silence: empty rings and filters, the limiter open.
    public func reset() {
        storage.update(repeating: 0, count: Self.ringCount * Self.ring)
        ahpState = SpatialBiquadState(); alpState = SpatialBiquadState()
        fhpState = SpatialBiquadState(); flpState = SpatialBiquadState()
        ehpState = SpatialBiquadState(); elpState = SpatialBiquadState()
        shelfLState = SpatialBiquadState(); shelfRState = SpatialBiquadState()
        pos = 0
        gain = 1
        prevL1 = 0; prevL2 = 0; prevR1 = 0; prevR2 = 0
    }

    /// Processes `n` frames in place: `wetL` / `wetR` are the table's output and become Surround's, limited; `dryL` /
    /// `dryR` are the dry input lined up with them (read only). All four are contiguous (stride 1).
    public func process(wetL: UnsafeMutablePointer<Float>, wetR: UnsafeMutablePointer<Float>,
                        dryL: UnsafePointer<Float>, dryR: UnsafePointer<Float>, n: Int) {
        guard rate != 0, n > 0 else { return }
        let size = Self.ring
        let mask = size - 1
        let r0 = storage, r1 = storage + size, r2 = storage + 2 * size
        let r3 = storage + 3 * size, r4 = storage + 4 * size, r5 = storage + 5 * size
        let fieldL = storage + 6 * size, fieldR = storage + 7 * size, early = storage + 8 * size
        let d0 = delays[0], d1 = delays[1], d2 = delays[2], d3 = delays[3], d4 = delays[4], d5 = delays[5]
        let fdl = delays[6], fdr = delays[7]
        let el0 = delays[8], el1 = delays[9], er0 = delays[10], er1 = delays[11]
        let egl0 = self.egl0, egl1 = self.egl1, egr0 = self.egr0, egr1 = self.egr1
        let g = Self.allpassGain
        let fieldGain = Self.fieldGain
        let anchorGain = Self.anchorGain
        let fieldMid = Self.fieldMid
        let makeup = Self.makeup
        let ceiling = Self.ceiling
        let margin = Self.intersampleMargin
        let release = releaseCoef
        let ahp = self.ahp, alp = self.alp, fhp = self.fhp, flp = self.flp, shelf = self.shelf
        var lg = gain
        var pl1 = prevL1, pl2 = prevL2, pr1 = prevR1, pr2 = prevR2
        var p = pos
        for j in 0..<n {
            let xl = Double(dryL[j])
            let xr = Double(dryR[j])
            let mid = 0.5 * (xl + xr)
            let side = 0.5 * (xl - xr)

            let anchor = Float(anchorGain * alpState.run(ahpState.run(mid, ahp), alp))

            let src = Float(flpState.run(fhpState.run(side + fieldMid * mid, fhp), flp))
            // Left chain.
            var a = Self.allpass(r0, p, d0, mask, g, src)
            a = Self.allpass(r1, p, d1, mask, g, a)
            a = Self.allpass(r2, p, d2, mask, g, a)
            // Right chain.
            var b = Self.allpass(r3, p, d3, mask, g, src)
            b = Self.allpass(r4, p, d4, mask, g, b)
            b = Self.allpass(r5, p, d5, mask, g, b)
            fieldL[p] = a
            fieldR[p] = b
            early[p] = Float(elpState.run(ehpState.run(mid, fhp), flp))

            var l = wetL[j] + anchor + fieldGain * fieldL[(p - fdl) & mask]
            var r = wetR[j] + anchor - fieldGain * fieldR[(p - fdr) & mask]
            l += egl0 * early[(p - el0) & mask] + egl1 * early[(p - el1) & mask]
            r += egr0 * early[(p - er0) & mask] + egr1 * early[(p - er1) & mask]

            l = makeup * Float(shelfLState.run(Double(l), shelf))
            r = makeup * Float(shelfRState.run(Double(r), shelf))

            // The limiter: the sample, and a cubic estimate of the inter-sample point between the previous one and it
            // (the next sample extrapolated linearly: (−x[n−2] + 10·x[n−1] + 7·x[n]) / 16).
            let ml = (-pl2 + 10 * pl1 + 7 * l) * 0.0625
            let mr = (-pr2 + 10 * pr1 + 7 * r) * 0.0625
            let peak = max(max(abs(l), abs(r)), margin * max(abs(ml), abs(mr)))
            let need: Float = peak > ceiling ? ceiling / peak : 1
            lg = need < lg ? need : lg + (need - lg) * release
            pl2 = pl1; pl1 = l; pr2 = pr1; pr1 = r
            wetL[j] = l * lg
            wetR[j] = r * lg
            p = (p + 1) & mask
        }
        pos = p
        gain = lg
        prevL1 = pl1; prevL2 = pl2; prevR1 = pr1; prevR2 = pr2
    }

    /// One Schroeder all-pass step on `ring` at `p` (`w[n] = x[n] + g·w[n−D]; y[n] = w[n−D] − g·w[n]`).
    @inline(__always)
    private static func allpass(_ ring: UnsafeMutablePointer<Float>, _ p: Int, _ delay: Int, _ mask: Int, _ g: Float,
                                _ x: Float) -> Float {
        let delayed = ring[(p - delay) & mask]
        let w = x + g * delayed
        ring[p] = w
        return delayed - g * w
    }

    /// RBJ low shelf, shelf slope 1, a0 normalised to 1.
    static func lowShelf(sampleRate: Double, hz: Double, db: Double) -> SpatialBiquad {
        let a = pow(10.0, db / 40.0)
        let w0 = 2.0 * Double.pi * hz / sampleRate
        let c = cos(w0)
        let alpha = sin(w0) / 2.0 * 2.0.squareRoot()
        let s = 2.0 * a.squareRoot() * alpha
        let a0 = (a + 1) + (a - 1) * c + s
        return SpatialBiquad(b0: a * ((a + 1) - (a - 1) * c + s) / a0,
                             b1: 2 * a * ((a - 1) - (a + 1) * c) / a0,
                             b2: a * ((a + 1) - (a - 1) * c - s) / a0,
                             a1: -2 * ((a - 1) + (a + 1) * c) / a0,
                             a2: ((a + 1) + (a - 1) * c - s) / a0)
    }
}
