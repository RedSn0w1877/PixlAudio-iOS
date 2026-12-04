// Port of Android `presentation/components/player/PlayerFullBleed.kt` (branch `player-fullbleed`, 2026-12-04).

import Foundation

/// The portrait full player's full-bleed cover (owner, 2026-12-04: "replace the full screen thing and the bottom part
/// ... just seamlessly continue the song cover instead of faking it with blurred colors"). The cover, or its animated
/// video, fills the whole player edge to edge, aspect-fill and centre-cropped; the title and controls sit on it. The
/// only thing drawn over the picture is a neutral dark scrim: a short one under the header buttons and one rising behind
/// the song block. No blurred copy, no colour band, no card. Pure, unit-tested (`PlayerFullBleedTests`).
///
/// A tall 3:4 video on a ~9:20 phone is scaled to the player's height and loses a little of each side; a square still
/// is scaled to the height too and loses more of each side (centred).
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

    /// Dark theme: a deeper scrim, like the rest of the dark player.
    public static let dark = ScrimAlphas(top: 0.40, title: 0.56, end: 0.80)
    /// Light theme: a touch lighter, still dark enough for the light text that sits on it.
    public static let light = ScrimAlphas(top: 0.32, title: 0.50, end: 0.74)

    public static func scrimAlphas(darkTheme: Bool) -> ScrimAlphas { darkTheme ? dark : light }

    /// Where a picture goes to cover a box.
    public struct Fill: Sendable, Hashable {
        public var x: Int
        public var y: Int
        public var width: Int
        public var height: Int

        public init(x: Int, y: Int, width: Int, height: Int) {
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }
    }

    /// Aspect-fill, centred: the smallest scale at which a picture of `contentAspect` (width / height) covers a
    /// `width`×`height` box. The overflow is split evenly on both sides (so x or y is ≤ 0). An empty box or a bad
    /// aspect gives the box. Kotlin's integer maths (`roundToInt` rounds halves up, `/ 2` truncates toward zero).
    public static func aspectFill(width: Int, height: Int, contentAspect: Double) -> Fill {
        guard width > 0, height > 0, contentAspect > 0, contentAspect.isFinite else {
            return Fill(x: 0, y: 0, width: max(0, width), height: max(0, height))
        }
        let boxAspect = Double(width) / Double(height)
        let w: Int
        let h: Int
        if boxAspect > contentAspect {
            // The box is wider than the picture: fit the width, crop top and bottom.
            w = width
            h = max(height, Int((Double(width) / contentAspect).rounded(.toNearestOrAwayFromZero)))
        } else {
            // The box is taller (any phone in portrait): fit the height, crop the sides.
            h = height
            w = max(width, Int((Double(height) * contentAspect).rounded(.toNearestOrAwayFromZero)))
        }
        return Fill(x: (width - w) / 2, y: (height - h) / 2, width: w, height: h)
    }

    /// The shorter side, in pixels, at which a video of `contentAspect` is drawn on a `width`×`height` player: the
    /// rendition only needs to be that sharp (`HlsVariantPicker`).
    public static func videoShortSidePx(width: Int, height: Int, contentAspect: Double) -> Int {
        let fill = aspectFill(width: width, height: height, contentAspect: contentAspect)
        return max(1, min(fill.width, fill.height))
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
