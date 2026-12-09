// Port of Android `presentation/components/player/PlayerFullBleed.kt` (branch `player-fullbleed`, 2026-12-04; extended
// cover, branch `player-extend`, PR #84, 2026-12-09).

import Foundation

/// The portrait full player's cover, "extended" (owner, 2026-12-09, with two reference screenshots: "it continues at the
/// bottom and it looks like it's extending the image sorta but blurred, and make the album smaller"). The sharp cover is a
/// full-width square at the very top (edge to edge, under the status bar and the header), at its natural size: no zoom
/// to the player's height. Below it the same picture carries on down to the bottom edge, blurred: a lightly blurred copy,
/// aligned texel for texel with the sharp square, melts in over the square's lower part, and a heavily blurred copy
/// takes over below it. Past the square both go on as the picture's reflection for `reflectFraction` of its height, then
/// their last row runs straight down to the bottom. Real colours only: no saturation boost, no colour bands, no tint.
/// The only other thing drawn is a mild neutral darkening under the header buttons and behind the song block, for
/// legibility.
///
/// An animated cover plays in the same place at its natural aspect (a tall 3:4 video is W × 4W/3), with the same
/// continuation computed for that taller area. Pure, unit-tested (`PlayerFullBleedTests`). Port of Android
/// `PlayerFullBleed.kt` (PR #84, 2026-12-09), the same numbers.
public enum PlayerFullBleed {
    /// The top scrim runs this far below the top bar (pt), then is clear.
    public static let topScrimExtra = 48.0
    /// The bottom scrim starts this far above the title row's top (pt), clear there.
    public static let bottomScrimLead = 140.0

    /// Black alpha of the scrims: at the very top, at the title row, at the bottom edge.
    public struct ScrimAlphas: Sendable, Hashable {
        public var top: Double
        public var title: Double
        public var end: Double

        public init(top: Double, title: Double, end: Double) {
            self.top = top
            self.title = title
            self.end = end
        }
    }

    /// Dark theme. Milder than the full-bleed version's 0.40 / 0.56 / 0.80: the continuation is already soft, so the
    /// darkening only has to carry the light title and controls.
    public static let dark = ScrimAlphas(top: 0.30, title: 0.40, end: 0.58)
    /// Light theme: a touch lighter, still dark enough for the light text that sits on it.
    public static let light = ScrimAlphas(top: 0.26, title: 0.36, end: 0.52)

    public static func scrimAlphas(darkTheme: Bool) -> ScrimAlphas { darkTheme ? dark : light }

    /// Height, in pixels, of the picture at the top of a `width`-wide player: the cover (square) or the video at its
    /// natural `contentAspect` (width / height), full width. A bad aspect gives a square. Kotlin's `roundToInt` (halves up).
    public static func topAreaHeight(width: Int, contentAspect: Double) -> Int {
        guard width > 0 else { return 0 }
        let aspect = contentAspect > 0 && contentAspect.isFinite ? contentAspect : 1
        return max(1, Int((Double(width) / aspect).rounded(.toNearestOrAwayFromZero)))
    }

    /// The shorter side, in pixels, at which a video of `contentAspect` is drawn on a `width`×`height` portrait player
    /// (full width, natural aspect): the rendition only needs to be that sharp (`HlsVariantPicker`). The screen's width.
    public static func videoShortSidePx(width: Int, height: Int, contentAspect: Double) -> Int {
        guard width > 0 else { return 1 }
        return max(1, min(width, topAreaHeight(width: width, contentAspect: contentAspect)))
    }

    /// Where the two blurred copies fade in, as fractions of the top picture's height (1 = its bottom edge; values above
    /// 1 are below the picture). The soft copy goes from clear at `softStart` to opaque at `softEnd`; the deep copy,
    /// drawn over it, from `deepStart` to `deepEnd`.
    public struct Continuation: Sendable, Hashable {
        public var softStart: Double
        public var softEnd: Double
        public var deepStart: Double
        public var deepEnd: Double

        public init(softStart: Double, softEnd: Double, deepStart: Double, deepEnd: Double) {
            self.softStart = softStart
            self.softEnd = softEnd
            self.deepStart = deepStart
            self.deepEnd = deepEnd
        }
    }

    /// The still cover: its last ~third melts into the soft copy, the deep blur takes over just past its bottom edge (a
    /// soft reflection any longer reads as a lake under the cover).
    public static let still = Continuation(softStart: 0.62, softEnd: 0.94, deepStart: 0.92, deepEnd: 1.14)

    /// A video: it moves, and the blurred copy over it doesn't, so only its last ~sixth melts (a frozen strip any taller
    /// reads as a smudge on the moving picture).
    public static let video = Continuation(softStart: 0.84, softEnd: 0.98, deepStart: 0.96, deepEnd: 1.14)

    /// Blur of the two copies, as a fraction of the picture's width (Gaussian σ). On a 1080 px wide player: soft ≈ 19 px,
    /// deep ≈ 76 px.
    public static let softSigmaFraction = 0.018
    public static let deepSigmaFraction = 0.070

    /// Side, in texels, of the decoded cover the copies are blurred from (and of a video frame grab).
    public static let blurTexels = 128

    /// How far below the picture its blurred copies go on as its reflection (a fraction of its height); from there the
    /// last reflected row carries on straight down to the bottom edge, so a tall screen never shows the top of the
    /// picture again near its bottom.
    public static let reflectFraction = 0.30

    /// `reflectFraction` of a `size`-row copy, in rows (at least 1).
    public static func reflectRows(_ size: Int) -> Int {
        min(max(1, Int((Double(size) * reflectFraction).rounded(.toNearestOrAwayFromZero))), max(1, size))
    }

    /// `pixels` (`size`² ARGB, row 0 at the top) with their last `reflect` rows mirrored below them: `size` wide,
    /// `size + reflect` tall. Drawn with its last row carried on to the bottom edge, the picture reflects for a short
    /// while, then its row `size - reflect` (blurred) runs straight down instead of the whole picture repeating upside
    /// down (sky at the bottom of a sea cover).
    public static func reflected(_ pixels: [UInt32], size: Int, reflect: Int) -> [UInt32] {
        guard size > 0, pixels.count >= size * size else { return pixels }
        let reflect = min(max(0, reflect), size)
        var out = [UInt32](repeating: 0, count: size * (size + reflect))
        out.replaceSubrange(0..<(size * size), with: pixels[0..<(size * size)])
        for k in 0..<reflect {
            let from = (size - 1 - k) * size
            let to = (size + k) * size
            out.replaceSubrange(to..<(to + size), with: pixels[from..<(from + size)])
        }
        return out
    }

    /// The opacity of a copy at `position` (a fraction of the top picture's height): clear above `start`, opaque from
    /// `end` down, smoothstep between, so neither end of the ramp shows as a line.
    public static func rampAlpha(_ position: Double, start: Double, end: Double) -> Double {
        let span = max(end - start, 1e-6)
        let t = min(max((position - start) / span, 0), 1)
        return smoothstep(t)
    }

    /// A gradient stop: `location` from 0 (top) to 1 (bottom), black at `alpha`.
    public struct Stop: Sendable, Hashable {
        public var location: Double
        public var alpha: Double

        public init(_ location: Double, _ alpha: Double) {
            self.location = location
            self.alpha = alpha
        }
    }

    /// The bottom scrim's stops over its own height `height`, which starts `lead` above the title row: clear at its
    /// top, `ScrimAlphas.title` at the title row, then `ScrimAlphas.end` at the bottom. Eased (smoothstep, a few stops),
    /// so neither end shows as an edge. Locations rise from 0 to 1.
    public static func bottomScrimStops(height: Double, lead: Double, alphas: ScrimAlphas) -> [Stop] {
        guard height > 0 else { return [Stop(0, alphas.end), Stop(1, alphas.end)] }
        let titleAt = min(max(lead / height, 0), 1)
        var out: [Stop] = []
        out.reserveCapacity(easeSteps + 2)
        for i in 0...easeSteps {
            let t = Double(i) / Double(easeSteps)
            out.append(Stop(titleAt * t, alphas.title * smoothstep(t)))
        }
        if titleAt < 1 { out.append(Stop(1, alphas.end)) }
        return out
    }

    /// The top scrim's stops over its own height: `ScrimAlphas.top` at the top edge, clear at the bottom.
    public static func topScrimStops(alphas: ScrimAlphas) -> [Stop] {
        (0...easeSteps).map { i in
            let t = Double(i) / Double(easeSteps)
            return Stop(t, alphas.top * (1 - smoothstep(t)))
        }
    }

    /// The area that takes the cover's gestures: the picture between the top bar and the title (half-open,
    /// `topInset ..< contentTop`; empty when the title reaches the top bar).
    public static func gestureBand(topInset: Int, contentTop: Int) -> Range<Int> {
        topInset..<max(topInset, contentTop)
    }

    static let easeSteps = 6

    private static func smoothstep(_ t: Double) -> Double { t * t * (3 - 2 * t) }
}
