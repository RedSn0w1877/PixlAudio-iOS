import PixlFoundation
import PixlModel
import SwiftUI

/// The sideways drag of the portrait player's full-bleed cover: the gesture band writes it, the picture reads it. Only
/// `CoverDragEffect` reads `x`, so a frame of the drag re-renders that modifier and nothing else (not the player, not
/// the artwork view).
@MainActor
@Observable
final class PlayerCoverDrag {
    var x: CGFloat = 0
}

/// The portrait player's cover, full bleed (Android `PlayerFullBleedCover`, branch `player-fullbleed`, 2026-12-04;
/// owner: "remove the blur ... just seamlessly continue the song cover instead of faking it with blurred colors"): the
/// still cover fills the whole player, the top bar and status bar included, aspect fill and centre-cropped
/// (`PlayerFullBleed.aspectFill`), and on top of it the song's animated cover when there is one and it may play,
/// cropped the same way (`AVPlayerLayer` `.resizeAspectFill` over the same frame). No card, no corners, no glass, no
/// blurred copy: the scrims are separate, fixed siblings (`PlayerFullBleedScrim`). A sideways drag in progress moves
/// the picture (a third of the finger, up to a quarter of the width) and fades it (0.4 at the limit).
///
/// Takes no touches: the gestures live on `PlayerFullBleedGestureArea`, the picture between the top bar and the title.
struct PlayerFullBleedCover: View {
    let song: Song
    let size: CGSize
    /// The player is expanded and not covered (lyrics, the sync editor): only then does the video play.
    let videoActive: Bool
    let drag: PlayerCoverDrag

    var body: some View {
        // A cover is square: on a portrait phone it is scaled to the player's height and loses the same amount of each
        // side. Laid out once per size; nothing here is read per frame.
        let fill = PlayerFullBleed.aspectFill(width: Int(size.width.rounded()), height: Int(size.height.rounded()),
                                              contentAspect: 1)
        let side = CGFloat(max(fill.width, fill.height, 1))
        ZStack {
            ArtworkView(song: song, size: side, cornerRadius: 0)
                .frame(width: CGFloat(fill.width), height: CGFloat(fill.height))
                .position(x: CGFloat(fill.x) + CGFloat(fill.width) / 2, y: CGFloat(fill.y) + CGFloat(fill.height) / 2)
            AnimatedCoverLayer(songId: song.id, active: videoActive)
                .frame(width: size.width, height: size.height)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .modifier(CoverDragEffect(drag: drag, width: size.width))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Moves and fades the picture with the drag (Android `PlayerHeroMath.dragOffset`, on the layer only).
private struct CoverDragEffect: ViewModifier {
    let drag: PlayerCoverDrag
    let width: CGFloat

    func body(content: Content) -> some View {
        let offset = CGFloat(PlayerCoverLayout.dragOffset(Double(drag.x), width: Double(width)))
        content
            .offset(x: offset)
            .opacity(PlayerCoverLayout.dragAlpha(offset: Double(offset), width: Double(width)))
    }
}

/// A neutral dark scrim over the cover, for legibility only (Android `PlayerFullBleedScrim`). `top`: the one under the
/// header buttons (darkest at the top edge, clear at its bottom); else the one behind the song block (clear at its top,
/// `ScrimAlphas.title` at the title row `PlayerFullBleed.bottomScrimLead` below it, darkest at the bottom). One
/// gradient per size and theme, never rebuilt per frame; it takes no touches.
struct PlayerFullBleedScrim: View {
    let top: Bool
    let darkTheme: Bool

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(stops: Self.stops(top: top, darkTheme: darkTheme, height: proxy.size.height),
                           startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    static func stops(top: Bool, darkTheme: Bool, height: CGFloat) -> [Gradient.Stop] {
        let alphas = PlayerFullBleed.scrimAlphas(darkTheme: darkTheme)
        let stops = top ? PlayerFullBleed.topScrimStops(alphas: alphas)
            : PlayerFullBleed.bottomScrimStops(height: Double(height), lead: PlayerFullBleed.bottomScrimLead, alphas: alphas)
        return stops.map { Gradient.Stop(color: .black.opacity($0.alpha), location: CGFloat($0.location)) }
    }
}

/// What the old artwork carousel and the cover card did, on the picture between the top bar and the title, full width
/// (Android `FullPlayerHeroGestureArea` over `PlayerFullBleed.gestureBand`): swipe sideways to skip (the picture follows,
/// 64 pt commits, left = next), tap for the album, double-tap to like (heart burst), long press for the song's quick
/// actions, and the same VoiceOver actions. Vertical drags are left to the sheet.
struct PlayerFullBleedGestureArea: View {
    let song: Song
    let drag: PlayerCoverDrag
    var onAlbumTap: (Song) -> Void
    var onSkip: (_ next: Bool) -> Void
    /// Like / unlike the song; returns whether it is liked now (the heart the burst draws).
    var onToggleLike: (() -> Bool)?

    @Environment(SettingsStore.self) private var settings
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var skipCount = 0
    @State private var burstCount = 0
    @State private var burstIsLike = true

    /// Android `MotionScheme.expressive().defaultSpatialSpec` for the picture settling back.
    private static let settle = Animation.spring(response: 0.45, dampingFraction: 0.8)

    var body: some View {
        @Bindable var drag = drag
        Color.clear
            .overlay { HeartBurst(trigger: burstCount, isLike: burstIsLike) }
            .contentShape(.rect)
            .modifier(CardDoubleTap(action: settings.behavior.gesturePlayerArtworkDoubleTapLike && !voiceOver
                                        ? { like() } : nil))
            .onTapGesture { if song.albumId != -1 { onAlbumTap(song) } }
            .modifier(CardSwipe(isEnabled: settings.behavior.gesturePlayerArtworkSwipe && !voiceOver,
                                dragX: $drag.x, onRelease: release))
            .songQuickActions(song: song, isEnabled: settings.behavior.gesturePlayerArtworkLongPress)
            .pixlHaptic(.impact(weight: .medium), trigger: skipCount)
            .pixlHaptic(.success, trigger: burstCount)
            .accessibilityElement()
            .accessibilityLabel(song.album)
            .accessibilityHint("Opens the album")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("player.cover")
            .accessibilityActions {
                Button("Next song") { onSkip(true) }
                Button("Previous song") { onSkip(false) }
                if onToggleLike != nil, settings.behavior.gesturePlayerArtworkDoubleTapLike {
                    Button("Like or unlike") { like() }
                }
            }
    }

    private func like() {
        guard let onToggleLike else { return }
        burstIsLike = onToggleLike()
        burstCount += 1
    }

    /// Android `horizontalIntentSwipe` with a 64 dp threshold: commit, or settle back.
    private func release(_ dx: CGFloat) {
        withAnimation(Self.settle) { drag.x = 0 }
        let direction = PlayerCoverLayout.commitDirection(Double(dx))
        guard direction != 0 else { return }
        skipCount += 1
        onSkip(direction < 0)
    }
}
