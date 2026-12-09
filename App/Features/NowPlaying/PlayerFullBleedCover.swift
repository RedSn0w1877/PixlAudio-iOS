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

/// The portrait player's cover, extended (Android `PlayerFullBleedCover`, PR #84, 2026-12-09; owner: "it continues at the
/// bottom and it looks like it's extending the image sorta but blurred, and make the album smaller"): the still cover as
/// a full-width square at the top, under the status bar and the top bar, its blurred continuation down to the bottom
/// edge (`PlayerCoverContinuation`) and, on top of both, the song's animated cover when there is one and it may play:
/// the video full width at its natural aspect, with its own continuation (from a frame of the video once one is
/// grabbed, the cover's until then). No card, no corners, no glass, no tint: the scrims are separate, fixed siblings
/// (`PlayerFullBleedScrim`). A sideways drag in progress moves the whole picture (a third of the finger, up to a quarter
/// of the width) and fades it (0.4 at the limit).
///
/// Once the video layer is fully opaque the still layer under it is hidden (opacity 0: not drawn), so a playing video
/// costs the video, its copies and the scrims, no hidden overdraw. The cover is decoded at the side it is drawn at, the
/// screen's width (`ArtworkView` at `size.width`: the 1320 px bucket, shared with the album header). The next and
/// previous songs' covers and copies are prepared ahead, so a skip has them ready.
///
/// Takes no touches: the gestures live on `PlayerFullBleedGestureArea`, the picture between the top bar and the title.
struct PlayerFullBleedCover: View {
    let song: Song
    let size: CGSize
    /// The player is expanded and not covered (lyrics, the sync editor): only then does the video play.
    let videoActive: Bool
    let drag: PlayerCoverDrag

    @Environment(PlaybackStore.self) private var playback
    @State private var coverBlur: PlayerCoverBlur?
    /// The song whose video layer is fully opaque over the still one (a new song shows its still at once).
    @State private var opaqueVideoSongId: String?

    init(song: Song, size: CGSize, videoActive: Bool, drag: PlayerCoverDrag) {
        self.song = song
        self.size = size
        self.videoActive = videoActive
        self.drag = drag
        _coverBlur = State(initialValue: PlayerCoverBlurBaker.shared.peek(ArtworkSource(song: song)?.cacheKey))
    }

    var body: some View {
        let source = ArtworkSource(song: song)
        ZStack(alignment: .top) {
            PlayerExtendedCover(blur: coverBlur, areaAspect: 1, ramps: PlayerFullBleed.still, size: size) { area in
                ArtworkView(song: song, size: area.width, cornerRadius: 0)
            }
            // Under an opaque video nothing of this layer shows: an opacity 0 layer isn't drawn at all.
            .opacity(opaqueVideoSongId == song.id ? 0 : 1)
            AnimatedCoverLayer(songId: song.id, active: videoActive,
                               extended: .init(size: size, coverBlur: coverBlur,
                                               onOpaqueChange: { [id = song.id] opaque in
                                                   if opaque {
                                                       opaqueVideoSongId = id
                                                   } else if opaqueVideoSongId == id {
                                                       opaqueVideoSongId = nil
                                                   }
                                               }))
                .frame(width: size.width, height: size.height, alignment: .top)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .modifier(CoverDragEffect(drag: drag, width: size.width))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: source) {
            guard let source else { coverBlur = nil; return }
            if let hit = PlayerCoverBlurBaker.shared.peek(source.cacheKey) {
                coverBlur = hit
                return
            }
            let baked = await PlayerCoverBlurBaker.shared.bake(source)
            if !Task.isCancelled, let baked { coverBlur = baked }
        }
        .task(id: NeighbourKey(songId: song.id, revision: playback.queueRevision, width: size.width)) {
            prepareNeighbours()
        }
    }

    /// Warms the next and previous songs' covers (at the drawn size) and their copies (Android `PrefetchHeroNeighbors`).
    private func prepareNeighbours() {
        guard let index = playback.currentIndex, size.width > 0 else { return }
        let queue = playback.queue
        let pixels = ArtworkPipeline.displayPixelSize(forPoints: size.width)
        for i in [index + 1, index - 1] where queue.indices.contains(i) {
            guard let source = ArtworkSource(song: queue[i]) else { continue }
            ArtworkPipeline.shared.prefetch(source, pixelSize: pixels)
            if PlayerCoverBlurBaker.shared.peek(source.cacheKey) == nil {
                Task(priority: .utility) { _ = await PlayerCoverBlurBaker.shared.bake(source) }
            }
        }
    }

    private nonisolated struct NeighbourKey: Hashable {
        var songId: String
        var revision: Int
        var width: CGFloat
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
