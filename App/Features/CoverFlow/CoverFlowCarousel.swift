import PixlFoundation
import PixlModel
import QuartzCore
import SwiftUI
import UIKit

// The carousel of Cover Flow (Android `CoverFlowScreen.Carousel`): the window of 11 covers around the middle, each
// turned, moved and scaled from d = index - position alone (`coverFlowTransform`, the iPod motion of 2026-12-04), their
// soft reflections, the flip to the track list, and the touch handling (drag, fling, tap a side cover, tap the middle
// one to flip it). The area clips to its bounds, so inline in Library > Albums the pager's neighbouring pages never
// show the stacks.
//
// Performance: the carousel reads only `controller.centre` (the window changes when the middle cover does); each cover
// layer reads `controller.position` and applies transforms to a card whose inputs don't change, so a frame re-runs
// eleven tiny bodies and no artwork or text. The 3D is one `projectionEffect` per cover with Android's camera (2.6 S
// away, perspective centred on the cover).

/// Where everything sits in the carousel area (Android: the `BoxWithConstraints` maths).
nonisolated struct CoverFlowGeometry: Equatable, Sendable {
    /// Cover size S.
    var size: CGFloat
    /// Cover + gap + reflection.
    var cardHeight: CGFloat
    /// Moves the centred card so the cover's middle sits at 46 % of the area.
    var shiftY: CGFloat
    /// How much the flipped card grows (at most 1.22, never past the area).
    var flipScale: CGFloat
    var areaWidth: CGFloat
    var areaHeight: CGFloat

    /// S = min(0.30 W, 0.66 H) in landscape (full screen), min(0.50 W, 0.60 H) in portrait (inline in Albums).
    init(area: CGSize, landscape: Bool) {
        areaWidth = area.width
        areaHeight = area.height
        let s = landscape ? min(area.width * 0.30, area.height * 0.66) : min(area.width * 0.50, area.height * 0.60)
        size = max(s, 1)
        cardHeight = size * CGFloat(1 + CoverFlowMath.reflectionGap + CoverFlowMath.reflectionHeight)
        shiftY = area.height * 0.46 - area.height / 2 + cardHeight / 2 - size / 2
        flipScale = max(1, min(CGFloat(CoverFlowMath.flipMaxScale), (area.width - 32) / size, (area.height - 16) / size))
    }

    /// The middle cover's centre, in the area's coordinates.
    var coverCentreY: CGFloat { areaHeight * 0.46 }
}

/// How Android's `rotationY` maps onto Core Animation's turn about +y. Both push a layer's RIGHT edge away for a
/// positive angle (Android: checked on rendered frames by `CoverFlowFacingTest`; here by `CoverFlowFacingTests`, which
/// fails if a stack cover's inner edge does not recede), so the angle goes over as it is. The 2026-12-03 port negated
/// it, on the belief that Compose's positive turn brings the right edge forward.
let coverFlowCoreAnimationTurn = 1.0

/// A turn of `degrees` (Android's sign) about the vertical axis through `pivot`, seen from 2.6 S away (Android's
/// `cameraDistance = 2.6 S px / 72`, in RenderNode's 72-per-inch units: the same perspective at every cover size).
func coverFlowProjection(degrees: Double, size: CGFloat, pivot: CGPoint) -> ProjectionTransform {
    if degrees == 0 { return ProjectionTransform() }
    var perspective = CATransform3DIdentity
    perspective.m34 = -1 / CGFloat(CoverFlowMath.perspectiveDistance(Double(max(size, 1))))
    let turn = CATransform3DRotate(perspective, CGFloat(coverFlowCoreAnimationTurn * degrees * .pi / 180), 0, 1, 0)
    let toPivot = CATransform3DMakeTranslation(-pivot.x, -pivot.y, 0)
    let back = CATransform3DMakeTranslation(pivot.x, pivot.y, 0)
    return ProjectionTransform(CATransform3DConcat(CATransform3DConcat(toPivot, turn), back))
}

/// A cover `d` covers from the middle (d > 0 right of it): its offset (× S), scale, turn (face towards the middle,
/// Android's sign) and fade. Android `coverFlowTransform`; shared with `CoverFlowFacingTests`, which renders it.
nonisolated struct CoverFlowPose: Equatable, Sendable {
    var offsetX: Double
    var scale: Double
    var rotation: Double
    var opacity: Double

    init(d: Double, flat: Bool) {
        offsetX = CoverFlowMath.offsetX(d, flat: flat)
        scale = CoverFlowMath.scale(d, flat: flat)
        rotation = CoverFlowMath.rotationY(d, flat: flat)
        opacity = CoverFlowMath.alpha(d)
    }
}

extension View {
    /// Moves, scales and turns a cover card (`size` wide, `cardHeight` tall, the cover on top) like Android's
    /// `graphicsLayer`: scale and turn about the cover's centre, then the sideways offset. Opacity is the caller's.
    func coverFlowTransform(_ pose: CoverFlowPose, size: CGFloat, cardHeight: CGFloat) -> some View {
        let pivot = UnitPoint(x: 0.5, y: 0.5 * size / max(cardHeight, 1))
        return scaleEffect(CGFloat(pose.scale), anchor: pivot)
            .projectionEffect(coverFlowProjection(degrees: pose.rotation, size: size,
                                                  pivot: CGPoint(x: size / 2, y: size / 2)))
            .offset(x: CGFloat(pose.offsetX) * size)
    }
}

/// What the covers' buttons do; a reference, so a card that holds it never differs from frame to frame.
final class CoverFlowActions {
    var openFlip: (Int) -> Void = { _ in }
    var closeFlip: () -> Void = {}
    var play: (CoverFlowItem, [Song], Song?, Bool) -> Void = { _, _, _, _ in }
}

struct CoverFlowCarousel: View {
    let model: CoverFlowModel
    let controller: CoverFlowController
    let flip: CoverFlowFlip
    let actions: CoverFlowActions
    let geometry: CoverFlowGeometry
    let reflections: Bool
    /// A finger is on the carousel (true from touch down until it lifts or the touch is cancelled): inline, Library
    /// holds its pager still meanwhile, so a drag moves the covers, not the tabs (Android: the carousel consumes after
    /// touch slop).
    var onTouch: ((Bool) -> Void)?

    @State private var drag = DragTracking()
    @GestureState private var touching = false

    /// The touch in progress (Android's `awaitEachGesture` locals).
    private struct DragTracking {
        var active = false
        var dragging = false
        var wasMoving = false
        var lastX: CGFloat = 0
    }

    private var flat: Bool { controller.reduceMotion }

    var body: some View {
        let items = model.items
        let centre = controller.centre
        let start = CoverFlowMath.windowStart(centre)
        let end = CoverFlowMath.windowEnd(centre, count: items.count)
        let window = start <= end ? Array(items[start...end]) : []
        ZStack {
            if flip.isFlipped {
                // Showing a back: a tap outside the card flips it round again.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { actions.closeFlip() }
                    .accessibilityHidden(true)
            }
            ForEach(Array(window.enumerated()), id: \.element.key) { offset, item in
                CoverFlowCoverLayer(index: start + offset, item: item, controller: controller, flip: flip,
                                    actions: actions, geometry: geometry, reflections: reflections, flat: flat,
                                    count: items.count)
            }
        }
        .frame(width: geometry.areaWidth, height: geometry.areaHeight)
        .clipped()
        .contentShape(Rectangle())
        .gesture(dragGesture, including: flip.isFlipped ? .subviews : .all)
        .onChange(of: touching) { _, isTouching in
            onTouch?(isTouching)
            guard !isTouching else { return }
            // A touch the system cancelled never reaches `onEnded`: settle what it moved (after `onEnded`, had it run).
            Task { @MainActor in
                guard drag.active else { return }
                let tracking = drag
                drag = DragTracking()
                if tracking.dragging { controller.endDrag() }
                controller.settleNearest()
            }
        }
        .motionBlur(bucket: controller.blurBucket, axis: .horizontal)
        .accessibilityElement(children: .contain)
        .accessibilityScrollAction { edge in
            let c = controller.centre
            let target = edge == .trailing ? c + 1 : (edge == .leading ? c - 1 : c)
            controller.settleTo(min(max(target, 0), max(items.count - 1, 0)), initialVelocity: 0)
        }
        .onAppear { controller.blurPointsPerCover = Double(geometry.size) * CoverFlowMath.firstOffset }
        .onChange(of: geometry) { _, g in controller.blurPointsPerCover = Double(g.size) * CoverFlowMath.firstOffset }
        .onDisappear { if touching { onTouch?(false) } }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($touching) { _, state, _ in state = true }
            .onChanged { value in
                let dragPoints = geometry.size * CGFloat(CoverFlowMath.dragStep)
                if !drag.active {
                    // Touch down: catch whatever moves.
                    drag = DragTracking(active: true, dragging: false, wasMoving: controller.isAnimating, lastX: 0)
                    controller.stop()
                }
                let dx = value.translation.width
                if !drag.dragging {
                    // Horizontal touch slop (Android's), then the carousel follows the finger.
                    guard abs(dx) > 8, abs(dx) >= abs(value.translation.height) else { return }
                    drag.dragging = true
                    // Only the travel past the slop moves the carousel (Android's `overSlop`).
                    drag.lastX = dx > 0 ? 8 : -8
                    controller.beginDrag()
                }
                controller.dragBy(-Double((dx - drag.lastX) / dragPoints))
                drag.lastX = dx
            }
            .onEnded { value in
                let dragPoints = geometry.size * CGFloat(CoverFlowMath.dragStep)
                let tracking = drag
                drag = DragTracking()
                if tracking.dragging {
                    controller.dragBy(-Double((value.translation.width - tracking.lastX) / dragPoints))
                    controller.endDrag()
                    controller.fling(-Double(value.velocity.width / dragPoints))
                } else if !tracking.wasMoving && hypot(Double(value.translation.width), Double(value.translation.height)) < 10 {
                    tap(at: value.startLocation)
                } else {
                    controller.settleNearest()
                }
            }
    }

    private func tap(at point: CGPoint) {
        let count = model.items.count
        let dx = Double((point.x - geometry.areaWidth / 2) / geometry.size)
        let index = CoverFlowMath.hitIndex(dx, position: controller.position, count: count, flat: flat)
        if index == controller.centre {
            if abs(point.y - geometry.coverCentreY) <= geometry.size / 2 { actions.openFlip(index) }
        } else if index >= 0 {
            controller.settleTo(index, initialVelocity: 0)
        }
    }
}

/// One cover in the window: reads the position each frame and turns, moves, scales and fades its card.
private struct CoverFlowCoverLayer: View {
    let index: Int
    let item: CoverFlowItem
    let controller: CoverFlowController
    let flip: CoverFlowFlip
    let actions: CoverFlowActions
    let geometry: CoverFlowGeometry
    let reflections: Bool
    let flat: Bool
    let count: Int

    /// The layer's transform at this frame (Android's `graphicsLayer` block: `coverFlowTransform`, then the flip).
    private var pose: (pose: CoverFlowPose, d: Double, isFlipCard: Bool) {
        let d = Double(index) - controller.position
        let isFlipCard = flip.index == index
        var pose = CoverFlowPose(d: d, flat: flat)
        if isFlipCard {
            let angle = flip.angle
            pose.scale *= 1 + (Double(geometry.flipScale) - 1) * angle / 180
            if flat {
                pose.opacity *= abs(1 - angle / 90)
            } else {
                // Two halves: the front turns 0…90, then the back comes round from -90 to 0.
                pose.rotation += angle < 90 ? angle : angle - 180
            }
        } else {
            pose.opacity *= flip.dim
        }
        return (pose, d, isFlipCard)
    }

    var body: some View {
        let (pose, d, isFlipCard) = self.pose
        CoverFlowCard(item: item, size: geometry.size, cardHeight: geometry.cardHeight,
                      showsBack: isFlipCard && flip.showsBack, reflection: reflections && !isFlipCard,
                      actions: actions)
            .coverFlowTransform(pose, size: geometry.size, cardHeight: geometry.cardHeight)
            .offset(y: geometry.shiftY)
            .opacity(pose.opacity)
            // Draw order: the centre on top, each stack's inner covers in front (continuous in d).
            .zIndex(isFlipCard ? 1 : CoverFlowMath.zIndex(d))
            .allowsHitTesting(isFlipCard && flip.showsBack)
            .modifier(CoverAccessibility(item: item, index: index, count: count, isCentre: index == controller.centre,
                                         isFlipCard: isFlipCard, controller: controller, actions: actions))
    }
}

/// VoiceOver (Android: each built cover is its own node with a click action; the carousel scrolls one cover at a time
/// and says "3 of 120"): the middle cover flips and is adjustable (swipe up / down = next / previous), a side cover
/// moves there.
private struct CoverAccessibility: ViewModifier {
    let item: CoverFlowItem
    let index: Int
    let count: Int
    let isCentre: Bool
    let isFlipCard: Bool
    let controller: CoverFlowController
    let actions: CoverFlowActions

    func body(content: Content) -> some View {
        if isFlipCard {
            content.accessibilityElement(children: .contain)
        } else {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.subtitle.isEmpty ? item.title : "\(item.title), \(item.subtitle)")
                .accessibilityValue(isCentre ? CoverFlowStrings.position(index + 1, of: count) : "")
                .accessibilityHint(isCentre ? CoverFlowStrings.showTracks : CoverFlowStrings.moveHere)
                .accessibilityAddTraits(.isButton)
                .accessibilitySortPriority(-Double(index))
                .accessibilityAction {
                    if index == controller.centre { actions.openFlip(index) } else {
                        controller.settleTo(index, initialVelocity: 0)
                    }
                }
                .accessibilityAdjustableAction { direction in
                    let c = controller.centre
                    switch direction {
                    case .increment: controller.settleTo(min(c + 1, max(count - 1, 0)), initialVelocity: 0)
                    case .decrement: controller.settleTo(max(c - 1, 0), initialVelocity: 0)
                    @unknown default: break
                    }
                }
                .accessibilityAction(named: CoverFlowStrings.next) {
                    controller.settleTo(min(controller.centre + 1, max(count - 1, 0)), initialVelocity: 0)
                }
                .accessibilityAction(named: CoverFlowStrings.previous) {
                    controller.settleTo(max(controller.centre - 1, 0), initialVelocity: 0)
                }
        }
    }
}

// MARK: - The card: front + reflection, or the back

/// A cover's card (S wide, cover + gap + reflection tall). Its inputs only change when the card flips round, so it is
/// not rebuilt while the carousel moves. The art is decoded once at S and shared by the front, the reflection and the
/// back's thumbnail (Android: one painter per cover).
private struct CoverFlowCard: View {
    let item: CoverFlowItem
    let size: CGFloat
    let cardHeight: CGFloat
    let showsBack: Bool
    let reflection: Bool
    let actions: CoverFlowActions

    @State private var image: ArtworkImage?

    var body: some View {
        let corner = size * CGFloat(CoverFlowMath.corner)
        VStack(spacing: 0) {
            if showsBack {
                CoverFlowBack(item: item, image: image, size: size, corner: corner, actions: actions)
                Color.clear.frame(height: cardHeight - size)
            } else {
                CoverFace(item: item, image: image, size: size, corner: corner)
                if reflection {
                    Color.clear.frame(height: size * CGFloat(CoverFlowMath.reflectionGap))
                    CoverReflection(item: item, image: image, size: size, corner: corner)
                } else {
                    Color.clear.frame(height: cardHeight - size)
                }
            }
        }
        .frame(width: size, height: cardHeight)
        .task(id: ArtKey(source: item.art, size: size)) { await loadArt() }
    }

    nonisolated private struct ArtKey: Hashable {
        var source: ArtworkSource?
        var size: CGFloat
    }

    private func loadArt() async {
        guard let source = item.art else {
            image = nil
            return
        }
        let pipeline = ArtworkPipeline.shared
        let pixels = ArtworkPipeline.displayPixelSize(forPoints: size)
        if let hit = pipeline.cachedImage(source, pixelSize: pixels) {
            image = hit
            return
        }
        if image == nil { image = pipeline.cachedImageOrVariant(source, pixelSize: pixels) }
        // Crossfade off (Android): the art just appears.
        let loaded = await pipeline.image(source, pixelSize: pixels)
        if !Task.isCancelled, let loaded { image = loaded }
    }
}

/// The cover itself: the art, or `surfaceContainerHigh` with the kind's symbol at 0.32 S.
private struct CoverFace: View {
    let item: CoverFlowItem
    let image: ArtworkImage?
    let size: CGFloat
    let corner: CGFloat

    @Environment(\.appTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            shape.fill(theme.surfaceContainerHigh)
            if let image {
                Image(decorative: image.cgImage, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                Image(systemName: item.kind.systemImage)
                    .font(.system(size: size * 0.32 * 0.8, weight: .regular))
                    .foregroundStyle(theme.onSurfaceVariant)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
    }
}

/// The soft reflection: the cover mirrored under itself, 0.30 S tall, fading from 32 % to nothing. Built once per
/// cover (and again when its art arrives); moving the carousel only moves the card.
private struct CoverReflection: View {
    let item: CoverFlowItem
    let image: ArtworkImage?
    let size: CGFloat
    let corner: CGFloat

    var body: some View {
        let height = size * CGFloat(CoverFlowMath.reflectionHeight)
        CoverFace(item: item, image: image, size: size, corner: corner)
            .scaleEffect(x: 1, y: -1, anchor: .center)
            .frame(width: size, height: height, alignment: .top)
            .clipped()
            .mask {
                LinearGradient(colors: [.white.opacity(CoverFlowMath.reflectionAlpha), .white.opacity(0)],
                               startPoint: .top, endPoint: .bottom)
            }
            .compositingGroup()
            .accessibilityHidden(true)
    }
}

/// The back of a flipped cover (Android `CoverBack`): a header that flips it back, Play and Shuffle, and the tracks.
/// Laid out at S and scaled with the card. Its panel is glass tinted `surfaceContainerHigh`; the controls on it are
/// fills (no glass on glass).
private struct CoverFlowBack: View {
    let item: CoverFlowItem
    let image: ArtworkImage?
    let size: CGFloat
    let corner: CGFloat
    let actions: CoverFlowActions

    @Environment(CoverFlowModel.self) private var model
    @Environment(PlaybackStore.self) private var playback
    @Environment(\.appTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let songs = model.backKey == item.key ? model.backSongs : nil
        let loading = songs == nil
        let list = songs ?? []
        VStack(spacing: 0) {
            header(count: loading ? item.songCount : list.count)
            Spacer().frame(height: 6)
            HStack(spacing: 6) {
                action(CoverFlowStrings.play, systemImage: "play.fill", fill: theme.primary, foreground: theme.onPrimary,
                       enabled: !list.isEmpty) { actions.play(item, list, nil, false) }
                    .accessibilityIdentifier("coverFlow.back.play")
                action(CoverFlowStrings.shuffle, systemImage: "shuffle", fill: theme.secondaryContainer,
                       foreground: theme.onSecondaryContainer, enabled: !list.isEmpty) { actions.play(item, list, nil, true) }
                    .accessibilityIdentifier("coverFlow.back.shuffle")
            }
            Spacer().frame(height: 4)
            if loading || list.isEmpty {
                Text(loading ? CoverFlowStrings.loading : CoverFlowStrings.noSongs)
                    .pixlFont(.custom(size: 14, weight: .medium, lineHeight: 20))
                    .foregroundStyle(theme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { offset, song in
                            CoverFlowTrackRow(number: offset + 1, song: song, isCurrent: song.id == playback.currentSongId) {
                                actions.play(item, list, song, false)
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: .infinity)
            }
        }
        .padding(10)
        .frame(width: size, height: size)
        .contentShape(shape)
        // Swallow taps on the card itself so they don't reach the "tap outside" handler.
        .onTapGesture {}
        .pixlGlass(in: shape, tint: theme.surfaceContainerHigh.opacity(GlassTint.surface))
        .accessibilityIdentifier("coverFlow.flipBack")
    }

    private func header(count: Int) -> some View {
        Button(action: actions.closeFlip) {
            HStack(spacing: 0) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.surfaceContainerHighest)
                    if let image {
                        Image(decorative: image.cgImage, scale: 1).resizable().interpolation(.high).scaledToFill()
                    } else {
                        Image(systemName: item.kind.systemImage)
                            .font(.system(size: 16))
                            .foregroundStyle(theme.onSurfaceVariant)
                    }
                }
                .frame(width: 36, height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                Spacer().frame(width: 8)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title)
                        .pixlFont(.custom(size: 14, weight: .medium, lineHeight: 20))
                        .foregroundStyle(theme.onSurface)
                        .lineLimit(1)
                    Text(CoverFlowStrings.songCount(count))
                        .pixlFont(.custom(size: 12, lineHeight: 16))
                        .foregroundStyle(theme.onSurfaceVariant)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.onSurfaceVariant)
                    .frame(width: 20, height: 20)
            }
            .padding(4)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.97))
        .accessibilityLabel(item.title)
        .accessibilityHint(CoverFlowStrings.flipBack)
        .accessibilityIdentifier("coverFlow.back.header")
    }

    private func action(_ label: String, systemImage: String, fill: Color, foreground: Color, enabled: Bool,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 4) {
                Image(systemName: systemImage).font(.system(size: 15, weight: .semibold))
                    .frame(width: 18, height: 18)
                Text(label).pixlFont(.custom(size: 14, weight: .medium, lineHeight: 20)).lineLimit(1)
            }
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(Capsule().fill(fill.opacity(enabled ? 1 : 0.5)))
            .contentShape(Capsule())
        }
        .buttonStyle(SpringyPressButtonStyle())
        .disabled(!enabled)
    }
}

/// A track on the back: number (24 pt column), title, duration; the playing song in `primary`.
private struct CoverFlowTrackRow: View {
    let number: Int
    let song: Song
    let isCurrent: Bool
    let action: () -> Void

    @Environment(\.appTheme) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                Text("\(number)")
                    .pixlFont(.custom(size: 13, weight: .medium, lineHeight: 18))
                    .foregroundStyle(isCurrent ? theme.primary : theme.onSurfaceVariant)
                    .frame(width: 24, alignment: .leading)
                Text(song.title)
                    .pixlFont(.custom(size: 14, weight: .medium, lineHeight: 20))
                    .foregroundStyle(isCurrent ? theme.primary : theme.onSurface)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Spacer().frame(width: 6)
                Text(CoverFlowDuration.format(song.duration))
                    .pixlTimeFont(.custom(size: 12, lineHeight: 16))
                    .foregroundStyle(theme.onSurfaceVariant)
            }
            .padding(.horizontal, 6)
            .frame(minHeight: 36)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.98))
        .accessibilityElement(children: .combine)
    }
}

/// Android's `formatDuration` here: m:ss.
nonisolated enum CoverFlowDuration {
    static func format(_ ms: Int64) -> String {
        let total = max(ms / 1000, 0)
        let m = total / 60
        let s = total % 60
        return s < 10 ? "\(m):0\(s)" : "\(m):\(s)"
    }
}

// MARK: - The flip

/// The middle cover turning round to show its tracks (Android's `flip` Animatable and `flipIndex`): 0 → 180° on a
/// spring (0.78 / 260), back the same way; Reduce Motion: a 220 ms cross-fade. `showsBack` (the swap at 90°) and
/// `index` are published only when they change; `angle` every frame while it turns.
@Observable
final class CoverFlowFlip {
    private(set) var angle: Double = 0
    /// The flipped cover's index, -1 when none (it stays set until a close has finished turning).
    private(set) var index = -1
    private(set) var showsBack = false

    @ObservationIgnored private var from: Double = 0
    @ObservationIgnored private var target: Double = 0
    /// The running turn's starting velocity (°/s), and the latest one (an interrupted turn keeps its swing).
    @ObservationIgnored private var startVelocity: Double = 0
    @ObservationIgnored private var currentVelocity: Double = 0
    @ObservationIgnored private var start: CFTimeInterval?
    @ObservationIgnored private var duration: Double = 0
    @ObservationIgnored private var onDone: (() -> Void)?
    @ObservationIgnored private var ticker: DisplayLinkTicker!
    let reduceMotion: Bool
    private let spec = FloatSpringSpec(dampingRatio: Float(CoverFlowMath.flipDamping),
                                       stiffness: Float(CoverFlowMath.flipStiffness))

    init(reduceMotion: Bool) {
        self.reduceMotion = reduceMotion
        ticker = DisplayLinkTicker { [weak self] link in self?.frame(link) }
    }

    var isFlipped: Bool { index >= 0 }

    /// Neighbours and the title fade to 18 % as the card turns.
    var dim: Double { 1 - (1 - CoverFlowMath.flippedDimAlpha) * min(max(angle / 180, 0), 1) }

    func open(_ index: Int) {
        self.index = index
        animate(to: 180, then: nil)
    }

    func close(then done: @escaping () -> Void) {
        guard isFlipped else { return }
        animate(to: 0) { [weak self] in
            self?.index = -1
            done()
        }
    }

    /// Straight back to the front (a new kind), no motion.
    func reset() {
        ticker.stop()
        onDone = nil
        currentVelocity = 0
        index = -1
        set(0)
    }

    private func animate(to value: Double, then done: (() -> Void)?) {
        from = angle
        target = value
        onDone = done
        start = nil
        startVelocity = reduceMotion ? 0 : currentVelocity
        if reduceMotion {
            duration = CoverFlowMath.reducedFlipMs / 1000
        } else {
            let nanos = spec.durationNanos(initialValue: Float(from), targetValue: Float(target),
                                           initialVelocity: Float(startVelocity))
            duration = Double(nanos) / 1e9
        }
        ticker.start()
    }

    private func frame(_ link: CADisplayLink) {
        let begin = start ?? link.timestamp
        start = begin
        let t = link.timestamp - begin
        if t >= duration {
            ticker.stop()
            currentVelocity = 0
            set(target)
            let done = onDone
            onDone = nil
            done?()
            return
        }
        if reduceMotion {
            let u = Float(min(max(t / duration, 0), 1))
            set(from + (target - from) * Double(Easings.fastOutSlowIn.transform(u)))
        } else {
            let m = spec.motion(atMillis: Int64(t * 1000), initialValue: Float(from), targetValue: Float(target),
                                initialVelocity: Float(startVelocity))
            set(Double(m.value))
            currentVelocity = Double(m.velocity)
        }
    }

    private func set(_ value: Double) {
        angle = value
        let back = index >= 0 && value >= 90
        if back != showsBack { showsBack = back }
    }
}
