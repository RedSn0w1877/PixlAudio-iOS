import PixlFoundation
import PixlLibrary
import PixlModel
import SwiftUI
import UIKit

/// Cover Flow (owner item 5, Android `CoverFlowScreen`, PR #78 coverflow-albums): the iPod classic's carousel, ported
/// with Liquid Glass. Since 2026-12-04 it is a view mode of Library > Albums (owner: "the cover flow needs to be
/// integrated in the albums section"): the third button of the Albums tools row (List | Grid | Cover Flow), drawn
/// inline under the Library header and the tab pill (`CoverFlowAlbumsPage`). Turning the phone to landscape on the
/// Albums tab expands it full screen (`CoverFlowView`, a full-screen cover); turning it back closes it. Albums only.
/// Every number lives in `CoverFlowMath` (geometry, springs, timings) or below (layout pt);
/// docs/handoff/2026-12-04-coverflow-albums.md lists them all.
///
///  inline     the carousel fills the page: S = min(0.50 W, 0.60 H), the cover's middle at 46 % of the area. Under it:
///             title 22/28 bold (fit wide-to-narrow on one line), subtitle 14/20, the brain's note 13/18 primary; 4;
///             one row (16 pt gutter): the scrubber (flexible), 12, a 48 pt Shuffle pill; then 12 above the tab bar
///             and mini player (their room is the page's safe area, `BottomBarsClearance`).
///  full       landscape: status bar + 8; one 48 pt top row (Back, "Cover Flow", play / pause); S = min(0.30 W, 0.66 H);
///             the same title block and bottom row; home indicator + 8.

/// The album in the middle when Cover Flow was last on screen (Android `CoverFlowMemory`), so the inline page and the
/// full-screen view pick up where the other left off (for the process; a restart starts at the playing album again).
enum CoverFlowMemory {
    static var centreKey: String?
}

/// Full screen, opened by turning the phone to landscape on Library > Albums; turning it back closes it. Presented as a
/// full-screen cover: no tab bar, no mini player (a play / pause sits in the top row instead).
struct CoverFlowView: View {
    /// Opened by turning the phone on Library > Albums: turning it back to portrait closes it.
    let openedByRotation: Bool

    @Environment(Router.self) private var router
    @Environment(\.appTheme) private var theme
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var landscape: Bool { verticalSizeClass == .compact }

    var body: some View {
        CoverFlowAlbums(fullScreen: true, bottomPadding: 0, onExit: close)
            .background(theme.surface.ignoresSafeArea())
            .onAppear { InterfaceOrientationLock.coverFlowAppeared(rotated: openedByRotation) }
            .onDisappear { InterfaceOrientationLock.coverFlowDisappeared() }
            .onChange(of: landscape) { wasLandscape, isLandscape in
                // Opened by turning the phone: turning it back closes it, like the iPod.
                if openedByRotation && wasLandscape && !isLandscape { close() }
            }
            .accessibilityIdentifier("screen.coverFlow")
    }

    private func close() {
        if router.cover?.isCoverFlow == true { router.dismissCover() }
    }
}

/// Library > Albums in Cover Flow mode: the carousel inline in the page, above the tab bar and the mini player.
struct CoverFlowAlbumsPage: View {
    /// Room under the Shuffle row (Android: nav bar + mini player + 12; here the bars' room is the safe area).
    let bottomPadding: CGFloat
    /// A finger is on the carousel (Library holds its pager still meanwhile).
    var onTouch: ((Bool) -> Void)?

    var body: some View {
        CoverFlowAlbums(fullScreen: false, bottomPadding: bottomPadding, onExit: nil, onTouch: onTouch)
    }
}

/// The carousel, its title block and its bottom row: inline (`fullScreen` false) or full screen (with the top row).
private struct CoverFlowAlbums: View {
    let fullScreen: Bool
    let bottomPadding: CGFloat
    let onExit: (() -> Void)?
    var onTouch: ((Bool) -> Void)?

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
    @State private var positioned = false
    /// Reflections are off with Reduce Motion and on phones short of memory (Android `isLowRamDevice`).
    private let reflections = !UIAccessibility.isReduceMotionEnabled && ProcessInfo.processInfo.physicalMemory >= 3 << 30

    private var landscape: Bool { verticalSizeClass == .compact }

    var body: some View {
        let landscape = self.landscape
        VStack(spacing: 0) {
            if fullScreen {
                Spacer().frame(height: 8)
                topRow
            }
            GeometryReader { proxy in
                let geometry = CoverFlowGeometry(area: proxy.size, landscape: landscape)
                if model.items.isEmpty {
                    if !model.loading {
                        Text(CoverFlowKind.albums.emptyText)
                            .pixlFont(.custom(size: 14, lineHeight: 20))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    CoverFlowCarousel(model: model, controller: controller, flip: flip, actions: actions,
                                      geometry: geometry, reflections: reflections, onTouch: onTouch)
                        .accessibilityIdentifier("coverFlow.carousel")
                }
            }
            CoverFlowTitleBlock(model: model, controller: controller, note: note)
                .padding(.horizontal, Redesign.gutter)
                .modifier(FlipDimmed(flip: flip))
            Spacer().frame(height: 4)
            HStack(spacing: 12) {
                CoverFlowScrubber(model: model, controller: controller, enabled: !flip.isFlipped)
                shuffleButton
            }
            .padding(.horizontal, Redesign.gutter)
            Spacer().frame(height: fullScreen ? 8 : bottomPadding)
        }
        .environment(model)
        .onAppear {
            configureActions()
            model.load(.albums, library: library, brain: env.brain, brainEngine: settings.ai.brainEngine)
        }
        .onDisappear {
            controller.stop()
            flip.reset()
        }
        .onChange(of: library.revision) { _, _ in
            model.load(.albums, library: library, brain: env.brain, brainEngine: settings.ai.brainEngine)
        }
        .onChange(of: model.itemsRevision) { _, _ in positionAfterLoad() }
        .onChange(of: controller.centre) { _, centre in remember(centre) }
        .onChange(of: router.cover?.isCoverFlow == true) { _, coverOpen in
            // Inline: the full-screen view (over this page) went away, so pick up the album it left in the middle.
            if !fullScreen && !coverOpen { restoreFromMemory() }
        }
        .accessibilityAction(.escape) { back() }
    }

    // MARK: Top row (full screen only)

    private var topRow: some View {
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
            Spacer(minLength: 0)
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

    // MARK: Shuffle

    /// Android `ShuffleButton`: 48 pt tall, 24 pt corners, 18 pt sides, primary; 22 pt icon, 8, "Shuffle" 16/22
    /// semibold onPrimary; springy press. A glass pill tinted primary (prominent).
    private var shuffleButton: some View {
        let enabled = !flip.isFlipped && !model.items.isEmpty
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return Button(action: shuffle) {
            HStack(spacing: 8) {
                Image(systemName: "shuffle")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 22, height: 22)
                Text(CoverFlowStrings.shuffle)
                    .pixlFont(.custom(size: 16, weight: .semibold, lineHeight: 22))
                    .lineLimit(1)
            }
            .foregroundStyle(theme.onPrimary)
            .padding(.horizontal, 18)
            .frame(height: 48)
            .contentShape(shape)
            .pixlGlass(in: shape, tint: theme.primary.opacity(GlassTint.prominent), interactive: true)
        }
        .buttonStyle(SpringyPressButtonStyle())
        .fixedSize()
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

    // MARK: Where it starts

    /// The album last in the middle (inline or full screen), else the playing album, else the first; a shorter list
    /// clamps.
    private func positionAfterLoad() {
        let items = model.items
        controller.count = items.count
        guard !items.isEmpty else { return }
        if !positioned {
            positioned = true
            controller.snapTo(startIndex(items))
            remember(controller.centre)
        } else if controller.position > Double(items.count - 1) {
            controller.snapTo(items.count - 1)
        }
    }

    private func startIndex(_ items: [CoverFlowItem]) -> Int {
        if let key = CoverFlowMemory.centreKey, let remembered = items.firstIndex(where: { $0.key == key }) {
            return remembered
        }
        if let song = playback.current, let playing = items.firstIndex(where: { $0.id == String(song.albumId) }) {
            return playing
        }
        return 0
    }

    /// Remembers the album in the middle, for the other view (inline or full screen).
    private func remember(_ centre: Int) {
        guard positioned, model.items.indices.contains(centre) else { return }
        CoverFlowMemory.centreKey = model.items[centre].key
    }

    private func restoreFromMemory() {
        let items = model.items
        guard positioned, !items.isEmpty, let key = CoverFlowMemory.centreKey,
              let index = items.firstIndex(where: { $0.key == key }), index != controller.centre else { return }
        flip.reset()
        model.closeBack()
        note = nil
        controller.snapTo(index)
    }

    private func back() {
        if flip.isFlipped { closeFlip() } else { onExit?() }
    }
}

/// The title, subtitle and the brain's note under the carousel (Android: the `Column` under the `BoxWithConstraints`).
/// Reads only the middle cover, so it changes when that does.
private struct CoverFlowTitleBlock: View {
    let model: CoverFlowModel
    let controller: CoverFlowController
    let note: CoverFlowLandingNote?

    @Environment(\.appTheme) private var theme

    var body: some View {
        let items = model.items
        let c = controller.centre
        VStack(spacing: 0) {
            if items.indices.contains(c) {
                let item = items[c]
                FitWidthTitle(text: item.title,
                              face: ExpressiveFace(size: 22, weight: .bold, width: .expanded, tracking: -0.2),
                              narrowest: .compressed, lines: 1, alignment: .center)
                    .foregroundStyle(theme.onSurface)
                    .frame(minHeight: 28)
                    .accessibilityIdentifier("coverFlow.title")
                Text(item.displaySubtitle)
                    .pixlFont(.custom(size: 14, lineHeight: 20))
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
