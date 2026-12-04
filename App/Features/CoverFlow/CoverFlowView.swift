import PixlFoundation
import PixlLibrary
import PixlModel
import SwiftUI
import UIKit

/// Cover Flow (owner item 5, Android `CoverFlowScreen`, branch cover-flow): the iPod classic's carousel, ported with
/// Liquid Glass. Every number lives in `CoverFlowMath` (geometry, springs, timings) or below (layout pt);
/// docs/handoff/2026-12-03-cover-flow.md lists them all.
///
///  portrait   status bar + 8; 48 pt row (16 pt gutter): Back (48 pt glass circle), 12, "Cover Flow" 28/34 bold,
///             play / pause (48 pt glass circle) while something is loaded. 12; chips Albums / Playlists / Artists
///             (36 pt, 8 apart). The carousel fills the rest: S = min(0.66 W, 0.62 H), the cover's middle at 46 % of
///             the area. Under it: title 26/32 bold (fit wide-to-narrow on one line), subtitle 16/22, the brain's note
///             13/18 primary; 8; the scrubber (44 pt touch); 12; Shuffle (64 pt glass pill tinted primary, 26 pt icon,
///             18/24 semibold, min 200 wide); home indicator + 16.
///  landscape  one 48 pt top row (back, title, chips, play / pause); S = min(0.30 W, 0.66 H); title 22/28; the scrubber
///             and a 48 pt Shuffle pill share the bottom row.
///
/// Presented as a full-screen cover: no tab bar, no mini player (a play / pause sits in the top row instead).
struct CoverFlowView: View {
    /// Opened by turning the phone on Library: turning it back to portrait closes it.
    let openedByRotation: Bool

    @Environment(AppEnvironment.self) private var env
    @Environment(LibraryStore.self) private var library
    @Environment(PlaybackStore.self) private var playback
    @Environment(SettingsStore.self) private var settings
    @Environment(Router.self) private var router
    @Environment(\.appTheme) private var theme
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    @State private var model = CoverFlowModel()
    @State private var controller = CoverFlowController(reduceMotion: UIAccessibility.isReduceMotionEnabled)
    @State private var flip = CoverFlowFlip(reduceMotion: UIAccessibility.isReduceMotionEnabled)
    @State private var actions = CoverFlowActions()
    @State private var note: CoverFlowLandingNote?
    @State private var positionedKind: CoverFlowKind?
    /// Reflections are off with Reduce Motion and on phones short of memory (Android `isLowRamDevice`).
    private let reflections = !UIAccessibility.isReduceMotionEnabled && ProcessInfo.processInfo.physicalMemory >= 3 << 30

    private var landscape: Bool { verticalSizeClass == .compact }

    var body: some View {
        let landscape = self.landscape
        VStack(spacing: 0) {
            Spacer().frame(height: 8)
            topRow(landscape: landscape)
            if !landscape {
                Spacer().frame(height: 12)
                chips
                    .padding(.horizontal, Redesign.gutter)
            }
            GeometryReader { proxy in
                let geometry = CoverFlowGeometry(area: proxy.size, landscape: landscape)
                if model.items.isEmpty {
                    if !model.loading {
                        Text(model.kind.emptyText)
                            .pixlFont(.custom(size: 16, lineHeight: 22))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    CoverFlowCarousel(model: model, controller: controller, flip: flip, actions: actions,
                                      geometry: geometry, reflections: reflections)
                        .accessibilityIdentifier("coverFlow.carousel")
                }
            }
            CoverFlowTitleBlock(model: model, controller: controller, note: note, landscape: landscape)
                .padding(.horizontal, Redesign.gutter)
                .modifier(FlipDimmed(flip: flip))
            Spacer().frame(height: landscape ? 4 : 8)
            if landscape {
                HStack(spacing: 16) {
                    CoverFlowScrubber(model: model, controller: controller, enabled: !flip.isFlipped)
                    shuffleButton(compact: true)
                }
                .padding(.horizontal, Redesign.gutter)
                Spacer().frame(height: 8)
            } else {
                CoverFlowScrubber(model: model, controller: controller, enabled: !flip.isFlipped)
                    .padding(.horizontal, Redesign.gutter)
                Spacer().frame(height: 12)
                shuffleButton(compact: false)
                Spacer().frame(height: 16)
            }
        }
        .background(theme.surface.ignoresSafeArea())
        .environment(model)
        .onAppear {
            configureActions()
            InterfaceOrientationLock.coverFlowAppeared(rotated: openedByRotation)
            model.load(model.kind, library: library, brain: env.brain, brainEngine: settings.ai.brainEngine)
        }
        .onDisappear {
            controller.stop()
            flip.reset()
            InterfaceOrientationLock.coverFlowDisappeared()
        }
        .onChange(of: library.revision) { _, _ in
            model.load(model.kind, library: library, brain: env.brain, brainEngine: settings.ai.brainEngine)
        }
        .onChange(of: model.itemsRevision) { _, _ in positionAfterLoad() }
        .onChange(of: landscape) { wasLandscape, isLandscape in
            // Opened by turning the phone: turning it back closes it, like the iPod.
            if openedByRotation && wasLandscape && !isLandscape { close() }
        }
        .accessibilityAction(.escape) { back() }
        // A container, so the screen id doesn't replace its controls' own (`coverFlow.carousel`, `coverFlow.back`,
        // `coverFlow.flipBack`): set on a plain stack it was copied onto every child (CI run 47299689878).
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.coverFlow")
    }

    // MARK: Top row and chips

    private func topRow(landscape: Bool) -> some View {
        HStack(spacing: 0) {
            GlassCircleButton(systemImage: "arrow.left", accessibilityLabel: LocalizedStringKey(CoverFlowStrings.back),
                              size: Redesign.headerButtonSize, iconSize: 20,
                              tint: theme.surfaceContainerHigh.opacity(GlassTint.surface), foreground: theme.onSurface,
                              action: back)
                .accessibilityIdentifier("coverFlow.back")
            Spacer().frame(width: 12)
            Text(CoverFlowStrings.title)
                .pixlFont(.redesignCompactTitle)
                .foregroundStyle(theme.onSurface)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            if landscape {
                Spacer().frame(width: 16)
                chips
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }
            if playback.hasItem {
                Spacer().frame(width: 8)
                GlassCircleButton(systemImage: playback.isPlaying ? "pause.fill" : "play.fill",
                                  accessibilityLabel: LocalizedStringKey(CoverFlowStrings.playPause),
                                  size: Redesign.headerButtonSize, iconSize: 20,
                                  tint: theme.surfaceContainerHigh.opacity(GlassTint.surface), foreground: theme.onSurface) {
                    playback.togglePlayPause()
                }
                .accessibilityIdentifier("coverFlow.playPause")
            }
        }
        .frame(height: Redesign.headerButtonSize)
        .padding(.horizontal, Redesign.gutter)
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(CoverFlowKind.allCases, id: \.self) { kind in
                    RedesignFilterChip(label: kind.title, isSelected: kind == model.kind) { select(kind) }
                        .accessibilityIdentifier("coverFlow.kind.\(kind.rawValue)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    // MARK: Shuffle

    private func shuffleButton(compact: Bool) -> some View {
        let enabled = !flip.isFlipped && !model.items.isEmpty
        let shape = RoundedRectangle(cornerRadius: compact ? 24 : 32, style: .continuous)
        return Button(action: shuffle) {
            HStack(spacing: 10) {
                Image(systemName: "shuffle")
                    .font(.system(size: compact ? 18 : 21, weight: .semibold))
                    .frame(width: compact ? 22 : 26, height: compact ? 22 : 26)
                Text(CoverFlowStrings.shuffle)
                    .pixlFont(.custom(size: 18, weight: .semibold, lineHeight: 24))
                    .lineLimit(1)
            }
            .foregroundStyle(theme.onPrimary)
            .padding(.horizontal, compact ? 18 : 28)
            .frame(minWidth: compact ? nil : 200)
            .frame(height: compact ? 48 : 64)
            .contentShape(shape)
            .pixlGlass(in: shape, tint: theme.primary.opacity(GlassTint.prominent), interactive: true)
        }
        .buttonStyle(SpringyPressButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityLabel(CoverFlowStrings.shuffleHint)
        .accessibilityIdentifier("coverFlow.shuffle")
    }

    private func shuffle() {
        guard !controller.spinning, !model.items.isEmpty, !flip.isFlipped else { return }
        CoverFlowHaptics.shared.shufflePressed()
        note = nil
        let current = controller.centre
        Task {
            guard let choice = await model.pickShuffle(current: current) else { return }
            let list = model.items
            controller.spinTo(choice.index) {
                CoverFlowHaptics.shared.landed()
                if choice.reason != .none { note = CoverFlowLandingNote(index: choice.index, reason: choice.reason) }
                guard list.indices.contains(choice.index) else { return }
                let item = list[choice.index]
                play(item, songs: model.songs(of: item, library: library), start: nil, shuffled: true)
            }
        }
    }

    // MARK: Actions

    private func configureActions() {
        actions.openFlip = { index in openFlip(index) }
        actions.closeFlip = { closeFlip() }
        actions.play = { item, songs, start, shuffled in play(item, songs: songs, start: start, shuffled: shuffled) }
    }

    private func play(_ item: CoverFlowItem, songs: [Song], start: Song?, shuffled: Bool) {
        guard !songs.isEmpty else { return }
        if shuffled {
            playback.playShuffled(songs)
            return
        }
        if playback.isShuffleEnabled { playback.setShuffleEnabled(false) }
        let source: BrainItemTag = switch item.kind {
        case .albums: .album
        case .artists: .artist
        case .playlists: .playlist(id: item.id)
        }
        playback.play(start ?? songs[0], in: songs, source: source)
    }

    private func openFlip(_ index: Int) {
        let items = model.items
        guard items.indices.contains(index), !controller.spinning else { return }
        controller.snapTo(index)
        model.openBack(items[index], library: library)
        CoverFlowHaptics.shared.flip()
        flip.open(index)
    }

    private func closeFlip() {
        guard flip.isFlipped else { return }
        CoverFlowHaptics.shared.flip()
        flip.close { model.closeBack() }
    }

    private func select(_ kind: CoverFlowKind) {
        guard kind != model.kind else { return }
        flip.reset()
        note = nil
        controller.stop()
        model.load(kind, library: library, brain: env.brain, brainEngine: settings.ai.brainEngine)
    }

    /// Where a list starts: the playing album / artist when there is one, else the first; a shorter list clamps.
    private func positionAfterLoad() {
        let items = model.items
        controller.count = items.count
        guard !items.isEmpty else { return }
        if positionedKind != model.kind {
            positionedKind = model.kind
            let song = playback.current
            let start: Int = switch model.kind {
            case .albums: song.flatMap { s in items.firstIndex { $0.id == String(s.albumId) } } ?? 0
            case .artists: song.flatMap { s in items.firstIndex { $0.id == String(s.artistId) } } ?? 0
            case .playlists: 0
            }
            controller.snapTo(start)
        } else if controller.position > Double(items.count - 1) {
            controller.snapTo(items.count - 1)
        }
    }

    private func back() {
        if flip.isFlipped { closeFlip() } else { close() }
    }

    private func close() {
        if router.cover?.isCoverFlow == true { router.dismissCover() }
    }
}

/// The title, subtitle and the brain's note under the carousel (Android: the `Column` under the `BoxWithConstraints`).
/// Reads only the middle cover, so it changes when that does.
private struct CoverFlowTitleBlock: View {
    let model: CoverFlowModel
    let controller: CoverFlowController
    let note: CoverFlowLandingNote?
    let landscape: Bool

    @Environment(\.appTheme) private var theme

    var body: some View {
        let items = model.items
        let c = controller.centre
        VStack(spacing: 0) {
            if items.indices.contains(c) {
                let item = items[c]
                FitWidthTitle(text: item.title,
                              face: ExpressiveFace(size: landscape ? 22 : 26, weight: .bold, width: .expanded,
                                                   tracking: landscape ? -0.2 : -0.3),
                              narrowest: .compressed, lines: 1, alignment: .center)
                    .foregroundStyle(theme.onSurface)
                    .frame(minHeight: landscape ? 28 : 32)
                    .accessibilityIdentifier("coverFlow.title")
                Text(item.displaySubtitle)
                    .pixlFont(.custom(size: 16, lineHeight: 22))
                    .foregroundStyle(theme.onSurfaceVariant)
                    .lineLimit(1)
                    .multilineTextAlignment(.center)
                ZStack {
                    if let note, note.index == c {
                        Text(CoverFlowStrings.note(note.reason))
                            .pixlFont(.custom(size: 13, weight: .medium, lineHeight: 18))
                            .foregroundStyle(theme.primary)
                            .lineLimit(1)
                            .accessibilityIdentifier("coverFlow.note")
                    }
                }
                .frame(minHeight: 18)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Fades with the flip (only this modifier follows the angle).
private struct FlipDimmed: ViewModifier {
    let flip: CoverFlowFlip

    func body(content: Content) -> some View {
        content.opacity(flip.dim)
    }
}
