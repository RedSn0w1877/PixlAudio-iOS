import Foundation
import Testing
import PixlModel
@testable import PixlAudioCore

/// Surround's fuller layer (`SurroundFullness`, owner 2026-12-09) through the whole stage, fully wet: as loud as stereo
/// (K-weighted, within 1 dB), balanced between the ears, never over −1 dBFS (and never over full scale between samples)
/// on full-scale input, a mono sum that keeps its level, wider than the table alone, and the stage's latency unchanged.
/// A port of Android's `SurroundFullnessTest` (PR #83) with the same programmes and bounds; the signals are 2 s instead
/// of 4 s so the suite stays quick in a debug build.
@Suite("Spatial stage: Surround's fuller layer")
struct SurroundFullnessTests {
    struct Stereo {
        var l: [Float]
        var r: [Float]
    }

    private static let rates = SpatialPreviewTables.sampleRates

    private func surround(_ input: Stereo, rate: Int, fuller: Bool = true) throws -> Stereo {
        let stage = try #require(SpatialStage(coefficients: try SpatialStageRig.coefficients(), sampleRate: Double(rate)))
        stage.enhancesSurround = fuller
        let index = SpatialStageCoefficients.index(of: .surround)
        let out = SpatialStageRig.run(stage, left: input.l, right: input.r, sizes: [512, 1024, 300]) { _ in index }
        #expect(stage.engagement == 1)
        return Stereo(l: out.left, r: out.right)
    }

    // MARK: Signals

    /// Seeded white Gaussian noise (Box–Muller on a 64-bit LCG).
    private static func gaussian(_ frames: Int, seed: UInt64) -> [Double] {
        var state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1
        func uniform() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (Double(state >> 11) + 0.5) / Double(1 << 53)
        }
        var out = [Double](repeating: 0, count: frames)
        var i = 0
        while i < frames {
            let u1 = uniform(), u2 = uniform()
            let radius = (-2 * log(u1)).squareRoot()
            out[i] = radius * cos(2 * Double.pi * u2)
            if i + 1 < frames { out[i + 1] = radius * sin(2 * Double.pi * u2) }
            i += 2
        }
        return out
    }

    /// Pink noise (Paul Kellet's filter on white Gaussian noise), RMS 1.
    static func pink(_ frames: Int, seed: UInt64) -> [Double] {
        let white = gaussian(frames, seed: seed)
        var b0 = 0.0, b1 = 0.0, b2 = 0.0, b3 = 0.0, b4 = 0.0, b5 = 0.0, b6 = 0.0
        var out = white.map { w -> Double in
            b0 = 0.99886 * b0 + w * 0.0555179; b1 = 0.99332 * b1 + w * 0.0750759
            b2 = 0.96900 * b2 + w * 0.1538520; b3 = 0.86650 * b3 + w * 0.3104856
            b4 = 0.55000 * b4 + w * 0.5329522; b5 = -0.7616 * b5 - w * 0.0168980
            let y = b0 + b1 + b2 + b3 + b4 + b5 + b6 + w * 0.5362
            b6 = w * 0.115926
            return y
        }
        let rms = (out.reduce(0) { $0 + $1 * $1 } / Double(frames)).squareRoot()
        for i in out.indices { out[i] /= rms }
        return out
    }

    /// Three kinds of programme: partly correlated (a band with a centre), uncorrelated, and mono.
    static func programmes(_ frames: Int) -> [(name: String, input: Stereo)] {
        let a = pink(frames, seed: 1), b = pink(frames, seed: 2), c = pink(frames, seed: 3)
        return [
            ("correlated", Stereo(l: (0..<frames).map { Float(0.1 * (a[$0] + 0.6 * b[$0])) },
                                  r: (0..<frames).map { Float(0.1 * (a[$0] + 0.6 * c[$0])) })),
            ("uncorrelated", Stereo(l: b.map { Float(0.1 * $0) }, r: c.map { Float(0.1 * $0) })),
            ("mono", Stereo(l: a.map { Float(0.1 * $0) }, r: a.map { Float(0.1 * $0) })),
        ]
    }

    // MARK: Measures

    /// BS.1770 K-weighting for any rate (the shelf and the high-pass, as the RBJ forms the standard's filters come from).
    private static func kWeighted(_ x: [Double], rate: Int) -> [Double] {
        let gainDb = 3.999843853973347, q = 0.7071752369554196, fc = 1681.974450955533
        let a = pow(10.0, gainDb / 40)
        var w0 = 2 * Double.pi * fc / Double(rate)
        var alpha = sin(w0) / (2 * q)
        var c = cos(w0)
        let sa = 2 * a.squareRoot() * alpha
        var a0 = (a + 1) - (a - 1) * c + sa
        let shelf = [a * ((a + 1) + (a - 1) * c + sa) / a0, -2 * a * ((a - 1) + (a + 1) * c) / a0,
                     a * ((a + 1) + (a - 1) * c - sa) / a0, 2 * ((a - 1) - (a + 1) * c) / a0,
                     ((a + 1) - (a - 1) * c - sa) / a0]
        w0 = 2 * Double.pi * 38.13547087602444 / Double(rate)
        alpha = sin(w0) / (2 * 0.5003270373238773)
        c = cos(w0)
        a0 = 1 + alpha
        let highpass = [(1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0, -2 * c / a0, (1 - alpha) / a0]
        func biquad(_ x: [Double], _ k: [Double]) -> [Double] {
            var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
            return x.map { x0 in
                let y = k[0] * x0 + k[1] * x1 + k[2] * x2 - k[3] * y1 - k[4] * y2
                x2 = x1; x1 = x0; y2 = y1; y1 = y
                return y
            }
        }
        return biquad(biquad(x, shelf), highpass)
    }

    private static func meanSquare(_ x: [Double], skip: Int) -> Double {
        var sum = 0.0
        for i in skip..<x.count { sum += x[i] * x[i] }
        return sum / Double(x.count - skip)
    }

    private static func meanSquare(_ x: [Float], skip: Int) -> Double { meanSquare(x.map(Double.init), skip: skip) }

    /// K-weighted loudness of a stereo pair in dB (relative: both channels' mean squares summed), from `skip` on.
    private static func loudness(_ s: Stereo, rate: Int, skip: Int) -> Double {
        let l = kWeighted(s.l.map(Double.init), rate: rate), r = kWeighted(s.r.map(Double.init), rate: rate)
        return 10 * log10(meanSquare(l, skip: skip) + meanSquare(r, skip: skip))
    }

    /// K-weighted loudness of the mono sum `(L + R) / 2`, from `skip` on.
    private static func monoLoudness(_ s: Stereo, rate: Int, skip: Int) -> Double {
        let m = kWeighted(zip(s.l, s.r).map { (Double($0) + Double($1)) * 0.5 }, rate: rate)
        return 10 * log10(meanSquare(m, skip: skip))
    }

    /// The largest value between samples, by 4× windowed-sinc interpolation (32 taps a side, Hann window).
    private static func truePeak(_ x: [Float], skip: Int) -> Double {
        let half = 32
        var kernels = [[Double]]()
        for phase in 1...3 {
            let frac = Double(phase) / 4
            kernels.append((-half + 1...half).map { k in
                let t = Double(k) - frac
                return sin(Double.pi * t) / (Double.pi * t) * (0.5 + 0.5 * cos(Double.pi * t / Double(half)))
            })
        }
        var peak = 0.0
        x.withUnsafeBufferPointer { x in
            for i in skip..<(x.count - half) {
                peak = max(peak, abs(Double(x[i])))
                for kernel in kernels {
                    var sum = 0.0
                    var j = i - half + 1
                    for w in kernel {
                        sum += Double(x[j]) * w
                        j += 1
                    }
                    peak = max(peak, abs(sum))
                }
            }
        }
        return peak
    }

    /// The lag (0 ..< 300 frames) at which the output's mono sum best matches the input's.
    private static func lag(_ input: Stereo, _ output: Stereo) -> Int {
        let a = zip(input.l, input.r).map { Double($0) + Double($1) }
        let b = zip(output.l, output.r).map { Double($0) + Double($1) }
        let n = a.count - 400
        var best = 0, bestValue = -Double.infinity
        a.withUnsafeBufferPointer { a in
            b.withUnsafeBufferPointer { b in
                for lag in 0..<300 {
                    var sum = 0.0
                    for i in 0..<n { sum += a[i] * b[i + lag] }
                    if sum > bestValue {
                        bestValue = sum
                        best = lag
                    }
                }
            }
        }
        return best
    }

    // MARK: Tests

    @Test func surroundIsAsLoudAsStereoWithinOneDecibelAtBothRates() throws {
        for rate in Self.rates {
            for (name, input) in Self.programmes(rate * 2) {
                let out = try surround(input, rate: rate)
                let diff = Self.loudness(out, rate: rate, skip: rate / 2) - Self.loudness(input, rate: rate, skip: rate / 2)
                #expect(abs(diff) <= 1.0, "\(name) at \(rate) Hz: \(diff) dB from stereo")
            }
        }
    }

    @Test func energyStaysBalancedBetweenTheEars() throws {
        let rate = 48_000
        for (name, input) in Self.programmes(rate * 2) {
            let out = try surround(input, rate: rate)
            let balance = 10 * log10(Self.meanSquare(out.l, skip: rate / 2) / Self.meanSquare(out.r, skip: rate / 2))
            #expect(abs(balance) <= 0.5, "\(name): left vs right \(balance) dB")
        }
    }

    @Test func theMonoSumKeepsItsLevel() throws {
        for rate in Self.rates {
            for (name, input) in Self.programmes(rate * 2) {
                let out = try surround(input, rate: rate)
                let diff = Self.monoLoudness(out, rate: rate, skip: rate / 2)
                    - Self.monoLoudness(input, rate: rate, skip: rate / 2)
                #expect(abs(diff) <= 1.5, "\(name) at \(rate) Hz: mono sum moved \(diff) dB")
            }
        }
    }

    @Test func surroundIsWiderThanTheTableAlone() throws {
        let rate = 48_000
        let input = Self.programmes(rate * 2)[0].input
        func correlation(_ s: Stereo) -> Double {
            var lr = 0.0, ll = 0.0, rr = 0.0
            for i in (rate / 2)..<s.l.count {
                lr += Double(s.l[i]) * Double(s.r[i])
                ll += Double(s.l[i]) * Double(s.l[i])
                rr += Double(s.r[i]) * Double(s.r[i])
            }
            return lr / (ll * rr).squareRoot()
        }
        let plain = correlation(try surround(input, rate: rate, fuller: false))
        let fuller = correlation(try surround(input, rate: rate))
        #expect(fuller < plain, "interaural correlation \(fuller), table alone \(plain)")
    }

    @Test func fullScaleInputNeverClips() throws {
        for rate in Self.rates {
            let frames = rate
            let sine = (0..<frames).map { Float(sin(2 * Double.pi * 1000 * Double($0) / Double(rate))) }
            let square = (0..<frames).map { i -> Float in
                let v = sin(2 * Double.pi * 997 * Double(i) / Double(rate))
                return v > 0 ? 1 : (v < 0 ? -1 : 0)
            }
            let a = Self.pink(frames, seed: 11), b = Self.pink(frames, seed: 12), c = Self.pink(frames, seed: 13)
            let crushedL = (0..<frames).map { Float(min(max(0.45 * (a[$0] + 0.5 * b[$0]), -1), 1)) }
            let crushedR = (0..<frames).map { Float(min(max(0.45 * (a[$0] + 0.5 * c[$0]), -1), 1)) }
            let cases: [(String, Stereo)] = [
                ("sine", Stereo(l: sine, r: sine)),
                ("square", Stereo(l: square, r: square)),
                ("square, one side", Stereo(l: square, r: [Float](repeating: 0, count: frames))),
                ("clipped noise", Stereo(l: crushedL, r: crushedR)),
            ]
            for (name, input) in cases {
                let out = try surround(input, rate: rate)
                let samplePeak = max(out.l.map(abs).max() ?? 0, out.r.map(abs).max() ?? 0)
                #expect(samplePeak <= SurroundFullness.ceiling + 1e-4, "\(name) at \(rate) Hz: sample peak \(samplePeak)")
                let truePeak = max(Self.truePeak(out.l, skip: rate / 4), Self.truePeak(out.r, skip: rate / 4))
                #expect(truePeak < 1.0, "\(name) at \(rate) Hz: true peak \(truePeak)")
            }
        }
    }

    @Test func theStagesLatencyIsUnchanged() throws {
        for rate in Self.rates {
            let input = Self.programmes(rate)[0].input
            let lowDelay = try #require(SpatialFixtures.tables().table(for: .surround, sampleRate: rate)).lowDelay
            let plain = Self.lag(input, try surround(input, rate: rate, fuller: false))
            let fuller = Self.lag(input, try surround(input, rate: rate))
            #expect(plain == fuller, "at \(rate) Hz")
            #expect(abs(fuller - lowDelay) <= 8, "at \(rate) Hz: lag \(fuller), lowDelay \(lowDelay)")
        }
    }

    @Test func silenceStaysSilentAndAResetForgetsTheRoom() {
        let fuller = SurroundFullness()
        fuller.configure(sampleRate: 48_000)
        let n = 512
        var l = [Float](repeating: 0.5, count: n), r = [Float](repeating: -0.5, count: n)
        let dl = [Float](repeating: 0.5, count: n), dr = [Float](repeating: -0.5, count: n)
        l.withUnsafeMutableBufferPointer { l in
            r.withUnsafeMutableBufferPointer { r in
                fuller.process(wetL: l.baseAddress!, wetR: r.baseAddress!, dryL: dl, dryR: dr, n: n)
            }
        }
        fuller.reset()
        var zl = [Float](repeating: 0, count: n), zr = [Float](repeating: 0, count: n)
        let silence = [Float](repeating: 0, count: n)
        zl.withUnsafeMutableBufferPointer { zl in
            zr.withUnsafeMutableBufferPointer { zr in
                fuller.process(wetL: zl.baseAddress!, wetR: zr.baseAddress!, dryL: silence, dryR: silence, n: n)
            }
        }
        #expect(zl.allSatisfy { $0 == 0 } && zr.allSatisfy { $0 == 0 }, "silence in, silence out after a reset")
        #expect(fuller.limiterGain == 1)
    }

    /// The table alone (`limits` off: the golden tests' reference) never gets the layer.
    @Test func theReferenceModeSkipsTheLayer() throws {
        let rate = 48_000
        let input = Self.programmes(rate / 2)[0].input
        let coefficients = try SpatialStageRig.coefficients()
        let index = SpatialStageCoefficients.index(of: .surround)
        let reference = try #require(SpatialStage(coefficients: coefficients, sampleRate: Double(rate)))
        reference.limits = false
        let a = SpatialStageRig.run(reference, left: input.l, right: input.r) { _ in index }
        let noLayer = try #require(SpatialStage(coefficients: coefficients, sampleRate: Double(rate)))
        noLayer.limits = false
        noLayer.enhancesSurround = false
        let b = SpatialStageRig.run(noLayer, left: input.l, right: input.r) { _ in index }
        #expect(a.left == b.left && a.right == b.right)
    }
}
