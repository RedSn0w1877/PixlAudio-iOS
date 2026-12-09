import CoreGraphics
import PixlFoundation
import PixlLyrics
import Synchronization
import SwiftUI

// The blurred continuation under the player's sharp cover (`PlayerFullBleed`; Android `PlayerCoverContinuation.kt`,
// PR #84, 2026-12-09): two pre-blurred copies of the picture, baked once per cover off the main thread, drawn as plain
// images. No live blur (a `.blur` or a material would re-run every frame the player redraws: the seek bar, the swipe,
// the video) for a picture that never changes. The 128 px copies are blurred once (a few ms) and cost one bilinear
// upscale each per frame; the upscale is part of the softening.
//
// iOS: the vertical masks are baked into the copies' alpha, row by row (the ramps are fractions of the top picture's
// height, the same rows of the copy whatever its size), so the draw is plain images: no mask, no offscreen pass. The
// copies are baked once per ramp set (still and video), the video ones used only while an animated cover plays.

/// The two blurred copies of one picture (real colours, premultiplied BGRA), `PlayerFullBleed.blurTexels` wide: the
/// picture's rows then `PlayerFullBleed.reflectRows` of them mirrored below, with the still's and the video's ramps in
/// their alpha, plus `tail`, the deep copy's last row (opaque), which runs on down to the bottom edge.
nonisolated final class PlayerCoverBlur: @unchecked Sendable {
    let key: String
    /// Texels per side of the picture's square.
    let side: Int
    /// Rows of each copy: `side` + the reflected ones.
    let rows: Int
    private let stillSoft: CGImage
    private let stillDeep: CGImage
    private let videoSoft: CGImage
    private let videoDeep: CGImage
    let tail: CGImage

    init(key: String, side: Int, rows: Int, stillSoft: CGImage, stillDeep: CGImage, videoSoft: CGImage,
         videoDeep: CGImage, tail: CGImage) {
        self.key = key
        self.side = side
        self.rows = rows
        self.stillSoft = stillSoft
        self.stillDeep = stillDeep
        self.videoSoft = videoSoft
        self.videoDeep = videoDeep
        self.tail = tail
    }

    /// The soft and deep copies masked for `ramps` (`PlayerFullBleed.still` or `.video`).
    func copies(for ramps: PlayerFullBleed.Continuation) -> (soft: CGImage, deep: CGImage) {
        ramps == PlayerFullBleed.video ? (videoSoft, videoDeep) : (stillSoft, stillDeep)
    }
}

/// Bakes `PlayerCoverBlur`s off the main thread, once per picture; the last 8 stay cached (Android's LRU of 8). A bake
/// already running for a key is joined, not repeated (the neighbour prefetch and the player can ask at once).
nonisolated final class PlayerCoverBlurBaker: Sendable {
    static let shared = PlayerCoverBlurBaker()

    private struct State {
        var cache: [String: PlayerCoverBlur] = [:]
        var order: [String] = []
        var inFlight: [String: Task<PlayerCoverBlur?, Never>] = [:]
    }

    private let state = Mutex(State())
    static let capacity = 8

    /// The baked copies for `key`, if they are cached (synchronous: the player's first frame uses it).
    func peek(_ key: String?) -> PlayerCoverBlur? {
        guard let key, !key.isEmpty else { return nil }
        return state.withLock { $0.cache[key] }
    }

    /// The cover `source` (decoded at 128 px by `ArtworkPipeline`, which shares that size with the colour extraction).
    func bake(_ source: ArtworkSource) async -> PlayerCoverBlur? {
        let key = source.cacheKey
        return await bake(key: key) {
            guard let image = await ArtworkPipeline.shared.image(source, pixelSize: PlayerFullBleed.blurTexels,
                                                                 priority: .utility) else { return nil }
            return Self.squarePixels(image.cgImage, crop: true)
        }
    }

    /// A video frame: squashed to a square (the continuation stretches it back over the video's area, as Android's
    /// `TextureView.getBitmap(128, 128)`).
    func bake(key: String, frame: CGImage) async -> PlayerCoverBlur? {
        await bake(key: key) { Self.squarePixels(frame, crop: false) }
    }

    private func bake(key: String, pixels: @escaping @Sendable () async -> [UInt32]?) async -> PlayerCoverBlur? {
        let task: Task<PlayerCoverBlur?, Never> = state.withLock { s in
            if let running = s.inFlight[key] { return running }
            if let hit = s.cache[key] { return Task { hit } }
            let task = Task.detached(priority: .utility) { () -> PlayerCoverBlur? in
                guard let art = await pixels(), !Task.isCancelled else { return nil }
                return Self.bakePixels(key: key, art: art, size: PlayerFullBleed.blurTexels)
            }
            s.inFlight[key] = task
            return task
        }
        let result = await task.value
        state.withLock { s in
            s.inFlight[key] = nil
            guard let result, s.cache[key] == nil else { return }
            s.cache[key] = result
            s.order.append(key)
            if s.order.count > Self.capacity { s.cache[s.order.removeFirst()] = nil }
        }
        return result
    }

    /// Blocking: blurs `art` (`size`² ARGB, opaque) twice, reflects, masks. Not cached (the async paths cache).
    static func bakePixels(key: String, art: [UInt32], size: Int) -> PlayerCoverBlur? {
        let softSigma = Float(PlayerFullBleed.softSigmaFraction * Double(size))
        let deepSigma = Float(PlayerFullBleed.deepSigmaFraction * Double(size))
        // opaque = mirrored edges, so the blur at the picture's bottom edge already is the blur of the picture
        // continuing as its own reflection: extending it below is seamless.
        let reflect = PlayerFullBleed.reflectRows(size)
        let soft = PlayerFullBleed.reflected(SpriteBlur.bakeSprite(art: art, artSize: size, pad: 0, sigma: softSigma,
                                                                   opaque: true), size: size, reflect: reflect)
        let deep = PlayerFullBleed.reflected(SpriteBlur.bakeSprite(art: art, artSize: size, pad: 0, sigma: deepSigma,
                                                                   opaque: true), size: size, reflect: reflect)
        let rows = size + reflect
        let still = PlayerFullBleed.still, video = PlayerFullBleed.video
        guard let stillSoft = masked(soft, size: size, rows: rows, start: still.softStart, end: still.softEnd),
              let stillDeep = masked(deep, size: size, rows: rows, start: still.deepStart, end: still.deepEnd),
              let videoSoft = masked(soft, size: size, rows: rows, start: video.softStart, end: video.softEnd),
              let videoDeep = masked(deep, size: size, rows: rows, start: video.deepStart, end: video.deepEnd),
              let tail = masked(Array(deep[((rows - 1) * size)..<(rows * size)]), size: size, rows: 1,
                                start: -1, end: -1)
        else { return nil }
        return PlayerCoverBlur(key: key, side: size, rows: rows, stillSoft: stillSoft, stillDeep: stillDeep,
                               videoSoft: videoSoft, videoDeep: videoDeep, tail: tail)
    }

    /// `pixels` (ARGB, `size` wide, `rows` tall) as a premultiplied image whose row y has the opacity of the ramp
    /// `start` → `end` at its centre, (y + 0.5) / `size` of the picture's height.
    private static func masked(_ pixels: [UInt32], size: Int, rows: Int, start: Double, end: Double) -> CGImage? {
        var out = [UInt32](repeating: 0, count: size * rows)
        for y in 0..<rows {
            let alpha = PlayerFullBleed.rampAlpha((Double(y) + 0.5) / Double(size), start: start, end: end)
            let a = UInt32((alpha * 255).rounded())
            for x in 0..<size {
                let c = pixels[y * size + x]
                let r = ((c >> 16) & 0xFF) * a / 255
                let g = ((c >> 8) & 0xFF) * a / 255
                let b = (c & 0xFF) * a / 255
                out[y * size + x] = (a << 24) | (r << 16) | (g << 8) | b
            }
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let data = out.withUnsafeBufferPointer { Data(buffer: $0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        // 0xAARRGGBB words, little-endian in memory: premultiplied-first + 32-bit little = BGRA.
        return CGImage(width: size, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                       space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue
                                                | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// `image` drawn into `blurTexels`² over black (opaque ARGB words): centre-cropped (`crop`) or squashed.
    static func squarePixels(_ image: CGImage, crop: Bool) -> [UInt32]? {
        let n = PlayerFullBleed.blurTexels
        var words = [UInt32](repeating: 0, count: n * n)
        let drawn = words.withUnsafeMutableBytes { raw -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(data: raw.baseAddress, width: n, height: n, bitsPerComponent: 8,
                                      bytesPerRow: n * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                          | CGBitmapInfo.byteOrder32Little.rawValue)
            else { return false }
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: n, height: n))
            ctx.interpolationQuality = .high
            let w = CGFloat(max(image.width, 1)), h = CGFloat(max(image.height, 1))
            let side = CGFloat(n)
            if crop {
                let scale = max(side / w, side / h)
                let dw = w * scale, dh = h * scale
                ctx.draw(image, in: CGRect(x: (side - dw) / 2, y: (side - dh) / 2, width: dw, height: dh))
            } else {
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            }
            return true
        }
        // Drawn over opaque black: every word is opaque, so premultiplied = straight ARGB. Row 0 is the top.
        return drawn ? words : nil
    }
}

/// The continuation over the whole player (`size`), drawn above the sharp picture: the soft copy melting in over the
/// picture's lower part and carrying on below it, then the deep copy, then the deep copy's last row down to the bottom
/// edge. `areaHeight` is the top picture's height (the width for the square cover, 4/3 of it for a tall video),
/// `ramps` where the copies fade in. On a new picture the new copies fade in over the old ones in 320 ms (Android
/// `rememberPlayerCoverBlurFade`, FastOutSlowIn); the old ones stay opaque under them, so nothing dips. Takes no touches.
struct PlayerCoverContinuation: View {
    let blur: PlayerCoverBlur?
    let ramps: PlayerFullBleed.Continuation
    let areaHeight: CGFloat
    let size: CGSize

    @State private var shown: PlayerCoverBlur?
    @State private var leaving: PlayerCoverBlur?
    @State private var progress: Double = 1
    @State private var generation = 0

    static let fadeDuration = 0.32

    init(blur: PlayerCoverBlur?, ramps: PlayerFullBleed.Continuation, areaHeight: CGFloat, size: CGSize) {
        self.blur = blur
        self.ramps = ramps
        self.areaHeight = areaHeight
        self.size = size
        _shown = State(initialValue: blur)
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let leaving {
                PlayerCoverCopies(blur: leaving, ramps: ramps, areaHeight: areaHeight, size: size)
            }
            if let shown {
                PlayerCoverCopies(blur: shown, ramps: ramps, areaHeight: areaHeight, size: size)
                    .opacity(progress)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: blur?.key) { _, _ in
            guard blur !== shown else { return }
            generation += 1
            let current = generation
            leaving = shown
            shown = blur
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { progress = 0 }
            withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: Self.fadeDuration)) {
                progress = 1
            } completion: {
                if generation == current { leaving = nil }
            }
        }
    }
}

/// One set of copies, laid out once per size: the two masked copies scaled so their square lines up with the top
/// picture, and the tail from the copies' bottom (1 pt under it, so no seam can open) to the bottom edge.
private struct PlayerCoverCopies: View {
    let blur: PlayerCoverBlur
    let ramps: PlayerFullBleed.Continuation
    let areaHeight: CGFloat
    let size: CGSize

    var body: some View {
        let copies = blur.copies(for: ramps)
        let height = areaHeight * CGFloat(blur.rows) / CGFloat(max(blur.side, 1))
        ZStack(alignment: .top) {
            Image(decorative: copies.soft, scale: 1)
                .resizable()
                .interpolation(.medium)
                .frame(width: size.width, height: height)
            Image(decorative: copies.deep, scale: 1)
                .resizable()
                .interpolation(.medium)
                .frame(width: size.width, height: height)
            if size.height > height - 1 {
                Image(decorative: blur.tail, scale: 1)
                    .resizable()
                    .interpolation(.medium)
                    .frame(width: size.width, height: size.height - height + 1)
                    .offset(y: height - 1)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }
}

/// One layer of the extended cover (Android `PlayerExtendedCover`): `picture` full width at the top at `areaAspect`
/// (width / height), and the blurred continuation over the whole `size`.
struct PlayerExtendedCover<Picture: View>: View {
    let blur: PlayerCoverBlur?
    let areaAspect: Double
    let ramps: PlayerFullBleed.Continuation
    let size: CGSize
    @ViewBuilder let picture: (CGSize) -> Picture

    var body: some View {
        let areaHeight = CGFloat(Self.areaHeight(width: Double(size.width), aspect: areaAspect))
        ZStack(alignment: .top) {
            picture(CGSize(width: size.width, height: areaHeight))
                .frame(width: size.width, height: areaHeight)
            PlayerCoverContinuation(blur: blur, ramps: ramps, areaHeight: areaHeight, size: size)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    /// The top picture's height in points (`PlayerFullBleed.topAreaHeight`, without its pixel rounding).
    static func areaHeight(width: Double, aspect: Double) -> Double {
        let a = aspect > 0 && aspect.isFinite ? aspect : 1
        return max(0, width / a)
    }
}
