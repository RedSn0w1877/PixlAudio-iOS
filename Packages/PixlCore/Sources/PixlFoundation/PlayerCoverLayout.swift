// Port of Android `presentation/components/player/PlayerCoverLayout.kt` (branch `live-canvas`, 2026-12-03) and the
// pieces of `PlayerHeroMath` / `SwipeIntent` the cover card's swipe uses.

import Foundation

/// Where the cover card sits in the full player (owner, 2026-12-03: "bring the song cover down halfway"). The cover
/// no longer bleeds to the top edge: it is a large rounded card in the free space between the top bar and the title,
/// with the title and controls below.
///
/// To move the card up or down, change `verticalBias` only.
public enum PlayerCoverLayout {
    /// How far down the card sits in the free space between the top bar and the title: 0 = right under the top bar,
    /// 0.5 = centred (the default), 1 = right above the title. It only has an effect when the free space is taller
    /// than the card is wide.
    public static let verticalBias = 0.5
    /// Space at the card's left and right (pt). The card is at most the width minus twice this.
    public static let sideGutter = 24.0
    /// The least space kept above and below the card (pt).
    public static let minVerticalGap = 16.0
    /// Card corner radius (pt).
    public static let cornerRadius = 32.0
    /// A sideways drag past this commits a skip (Android `horizontalIntentSwipe` threshold, 64 dp).
    public static let swipeCommitDistance = 64.0
    /// The video fades in over the still once its first frame is drawn (seconds).
    public static let videoFadeIn = 0.45
    /// A paused cover player is released after this long (collapsed player, lyrics open, backgrounded), seconds.
    public static let releaseAfter = 15.0

    /// The card's box in the player's own points.
    public struct Placement: Sendable, Hashable {
        public var x: Int
        public var y: Int
        public var size: Int

        public init(x: Int, y: Int, size: Int) {
            self.x = x
            self.y = y
            self.size = size
        }
    }

    /// The square card for a player `width` wide whose free space runs from `top` (under the top bar) to `bottom`
    /// (the title row's top). Never negative; zero-sized when there is no room. Kotlin's integer maths (`roundToInt`
    /// rounds halves up, `/ 2` truncates).
    public static func place(width: Int, top: Int, bottom: Int, gutter: Int, minGap: Int,
                             bias: Double = verticalBias) -> Placement {
        let free = max(0, bottom - top)
        let maxByHeight = max(0, free - 2 * minGap)
        let maxByWidth = max(0, width - 2 * gutter)
        let size = min(maxByWidth, maxByHeight)
        let slack = maxByHeight - size
        let y = top + minGap + Int((Double(slack) * min(max(bias, 0), 1)).rounded(.toNearestOrAwayFromZero))
        let x = (width - size) / 2
        return Placement(x: x, y: size == 0 ? top : y, size: size)
    }

    /// Android `PlayerHeroMath.dragOffset`: the card follows a sideways drag at a third, up to a quarter of its width.
    public static func dragOffset(_ dx: Double, width: Double) -> Double {
        guard width > 0 else { return 0 }
        let limit = width * 0.25
        return min(max(dx / 3, -limit), limit)
    }

    /// The card's opacity while it is dragged by `offset` (from `dragOffset`): 1 at rest, 0.4 at a full width.
    public static func dragAlpha(offset: Double, width: Double) -> Double {
        width > 0 ? 1 - (abs(offset) / width) * 0.6 : 1
    }

    /// Android `SwipeIntent.commitDirection`: +1 for a swipe to the right past `threshold`, -1 to the left, 0 when it
    /// was too short. Left = next, right = previous (as the mini player).
    public static func commitDirection(_ dx: Double, threshold: Double = swipeCommitDistance) -> Int {
        if dx >= threshold { return 1 }
        if dx <= -threshold { return -1 }
        return 0
    }

    /// The cover card's width in pixels on a screen (the video rendition must be at least this sharp).
    public static func targetShortSidePx(screenWidth: Double, screenHeight: Double, scale: Double) -> Int {
        let shortSide = min(screenWidth, screenHeight) * scale
        return max(1, Int(shortSide - 2 * sideGutter * scale))
    }
}
