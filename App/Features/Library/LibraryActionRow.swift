import PixlFoundation
import PixlModel
import SwiftUI

/// Redesign 2 (Android `LibraryToolsRow`, mockup AndroidLibrary): the row under the tab chips, 48 pt tall inside the
/// 16 pt gutter. On the left the sort as a text button (40 pt, 20 pt corners, 8 / 12 pt padding, 20 dp sort icon,
/// 6 pt gap, the current sort's name 14/20 medium) that opens Sort by as a small system menu; on the right a connected
/// group of 44 × 40 pt buttons (20 / 6 pt corners, 2 pt apart): Locate (when the current song is off screen),
/// Instrumental-only (Songs), List | Grid | Cover Flow (Albums; Android PR #78). Each group button is tinted glass; the
/// selected one is `primary`. While Albums shows Cover Flow there is no sort (it is always A to Z, its scrubber's
/// letters).
struct LibraryToolsRow: View {
    let tab: LibraryTab
    let showsLocate: Bool
    let isInstrumentalizedOnly: Bool
    let onLocate: () -> Void
    let onInstrumentalFilter: () -> Void
    /// The tab's sort preferences, for the Sort by menu and its label.
    let prefs: LibraryPreferences

    @Environment(\.appTheme) private var theme
    @Environment(SettingsStore.self) private var settings

    private enum Kind: Hashable { case locate, instrumental, list, grid, coverFlow }

    /// Albums in Cover Flow: the third view wins over list / grid while on.
    private var isCoverFlow: Bool { tab == .albums && settings.library.isAlbumsCoverFlow }

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if isCoverFlow {
                    Color.clear.frame(height: 40)
                } else {
                    sortButton
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            let kinds = buttonKinds
            if !kinds.isEmpty {
                Spacer().frame(width: 8)
                GlassEffectContainer(spacing: 1) {
                    HStack(spacing: Redesign.groupGap) {
                        ForEach(Array(kinds.enumerated()), id: \.element) { index, kind in
                            groupButton(kind, position: .of(index, count: kinds.count))
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                }
            }
        }
        .frame(height: 48)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: showsLocate)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: tab)
    }

    private var buttonKinds: [Kind] {
        var kinds: [Kind] = []
        if showsLocate { kinds.append(.locate) }
        if tab == .songs { kinds.append(.instrumental) }
        if tab == .albums { kinds += [.list, .grid, .coverFlow] }
        return kinds
    }

    /// The sort as a text button; Sort by is a small system menu that morphs out of it (owner change 2026-10-02).
    private var sortButton: some View {
        let current = prefs.sort(for: tab)
        return Menu {
            LibrarySortMenuContent(tab: tab, prefs: prefs)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 20, height: 20)
                Text(current.displayName)
                    .pixlFont(.redesignLabel)
                    .lineLimit(1)
                    .frame(maxWidth: 200, alignment: .leading)
            }
            .foregroundStyle(theme.onSurface)
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .frame(height: 40)
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sort options, \(current.displayName)")
        .accessibilityIdentifier("library.sort")
    }

    private func groupButton(_ kind: Kind, position: GroupPosition) -> some View {
        let isListView = settings.library.isAlbumsListView
        let isCoverFlow = self.isCoverFlow
        let selected: Bool = switch kind {
        case .locate: false
        case .instrumental: isInstrumentalizedOnly
        case .list: isListView && !isCoverFlow
        case .grid: !isListView && !isCoverFlow
        case .coverFlow: isCoverFlow
        }
        return RedesignGroupButton(position: position, isSelected: selected, height: 40, inner: 6,
                                   horizontalPadding: 0, action: {
            switch kind {
            case .locate: onLocate()
            case .instrumental: onInstrumentalFilter()
            case .list: withAnimation(PixlMotion.state) { settings.library.setAlbumsListView(true) }
            case .grid: withAnimation(PixlMotion.state) { settings.library.setAlbumsListView(false) }
            case .coverFlow: withAnimation(PixlMotion.state) { settings.library.isAlbumsCoverFlow = true }
            }
        }) { tint in
            Image(systemName: symbol(kind))
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(tint)
        }
        .frame(width: 44)
        .accessibilityLabel(label(kind))
        .accessibilityIdentifier(identifier(kind))
    }

    private func symbol(_ kind: Kind) -> String {
        switch kind {
        case .locate: "scope"
        case .instrumental: "mic.slash"
        case .list: "list.bullet"
        case .grid: "square.grid.2x2"
        case .coverFlow: "rectangle.stack"
        }
    }

    private func label(_ kind: Kind) -> LocalizedStringKey {
        switch kind {
        case .locate: "Locate current song"
        case .instrumental: isInstrumentalizedOnly ? "Showing instrumentals only" : "Show instrumentals only"
        case .list: "List view"
        case .grid: "Grid view"
        case .coverFlow: LocalizedStringKey(CoverFlowStrings.viewMode)
        }
    }

    private func identifier(_ kind: Kind) -> String {
        switch kind {
        case .locate: "library.locate"
        case .instrumental: "library.instrumentalFilter"
        case .list: "library.view.list"
        case .grid: "library.view.grid"
        case .coverFlow: "library.view.coverFlow"
        }
    }
}

/// Android `SelectionActionRow` (44 pt): the connected All (`secondaryContainer`) + Deselect (`secondary`) pair,
/// 3 pt apart, and the ⋮ options pill (`primaryContainer`, 36 pt wide) on the trailing side.
struct LibrarySelectionActionRow: View {
    let onSelectAll: () -> Void
    let onDeselect: () -> Void
    let onOptions: () -> Void

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack {
            GlassEffectContainer(spacing: 1) {
                HStack(spacing: 3) {
                    SegmentedGlassButton(title: "All", systemImage: "checklist", accessibilityLabel: "Select all",
                                         leading: 26, trailing: 8, height: 44, horizontalPadding: 14, iconSize: 18,
                                         tint: theme.secondaryContainer.opacity(GlassTint.prominent),
                                         foreground: theme.onSecondaryContainer, action: onSelectAll)
                        .accessibilityIdentifier("selection.all")
                    SegmentedGlassButton(title: "Deselect", systemImage: "checklist.unchecked",
                                         accessibilityLabel: "Deselect", leading: 8, trailing: 26, height: 44,
                                         horizontalPadding: 14, iconSize: 18,
                                         tint: theme.secondary.opacity(GlassTint.prominent),
                                         foreground: theme.onSecondary, action: onDeselect)
                        .accessibilityIdentifier("selection.deselect")
                }
            }
            Spacer()
            SegmentedGlassButton(systemImage: "ellipsis", accessibilityLabel: "More options", leading: 26, trailing: 26,
                                 height: 44, minWidth: 36, tint: theme.primaryContainer.opacity(GlassTint.prominent),
                                 foreground: theme.onPrimaryContainer, iconRotation: 90, action: onOptions)
                .frame(width: 36)
                .accessibilityIdentifier("selection.options")
        }
        .padding(.horizontal, 4)
    }
}

/// Library branch library-motion (Android `LibraryTabPill`, owner item 2): the library tabs as one segmented track with
/// the springy selection pill (`SegmentedPillTabs`), sharing its state with the pager through `LibraryPagerLink`; then,
/// 8 pt on, a 48 pt round glass Edit button (`surfaceContainerHigh`, 22 dp pencil in `onSurfaceVariant`, springy press)
/// that opens the reorder sheet. 16 pt gutter.
struct LibraryTabPill: View {
    let tabs: [LibraryTab]
    let selected: LibraryTab
    let link: LibraryPagerLink
    let onEdit: () -> Void

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 8) {
            SegmentedPillTabs(titles: tabs.map(\.tabTitle), selectedIndex: tabs.firstIndex(of: selected) ?? 0,
                              driver: link, identifiers: tabs.map { "library.tab.\($0.tabTitle)" })
            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(theme.onSurfaceVariant)
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
                    .pixlGlass(in: Circle(), tint: theme.surfaceContainerHigh.opacity(GlassTint.surface), interactive: true)
            }
            .buttonStyle(SpringyPressButtonStyle())
            .accessibilityLabel("Reorder tabs")
            .accessibilityIdentifier("library.tab.accessory")
        }
        .padding(.horizontal, Redesign.gutter)
    }
}

/// The pill and the Library pager share one state (Android `PagerPillDriver`): the pill follows the pager's fractional
/// position (so swiping the pages moves it live), dragging the pill scrolls the pager under the finger, and a tap or a
/// release travels the pager there with the TRAVEL spring (420 / 0.78). LibraryView feeds `pagerMoved` from the pager's
/// scroll geometry and supplies the two scroll actions.
final class LibraryPagerLink: PillTabsDriver {
    var count = 0
    /// The pager's position in pages (0 = first tab), every scroll frame.
    private(set) var fraction = 0.0
    /// The page width (pt), for dragging the pager under the finger.
    private(set) var pageWidth: CGFloat = 0
    /// A tab chosen by a tap or a release that the pager is travelling to: the selection is already there, so the pages
    /// crossed on the way don't select themselves. Cleared on arrival, on a user scroll and when the scroll goes idle.
    var pendingIndex: Int?
    private var dragging = false
    private var dragPosition = 0.0

    var onTargetChange: (() -> Void)?
    /// Travels the pager to a page (animated with the TRAVEL spring).
    var travel: (Int) -> Void = { _ in }
    /// Puts the pager at an offset (pt), no animation.
    var scrollTo: (CGFloat) -> Void = { _ in }

    /// The TRAVEL spring as a SwiftUI animation.
    static let travelAnimation = Animation.spring(response: ComposeSpring.response(stiffness: PillMotion.travelStiffness),
                                                  dampingFraction: PillMotion.travelDamping)

    func target() -> Double {
        guard count > 1 else { return 0 }
        // While dragged the pill follows the finger (the pager follows it too, a frame behind).
        return min(max(dragging ? dragPosition : fraction, 0), Double(count - 1))
    }

    func pagerMoved(to fraction: Double, pageWidth: CGFloat) {
        self.pageWidth = pageWidth
        guard fraction != self.fraction else { return }
        self.fraction = fraction
        if let pendingIndex, abs(fraction - Double(pendingIndex)) < 0.01 { self.pendingIndex = nil }
        onTargetChange?()
    }

    func tap(_ index: Int) {
        dragging = false
        travel(index)
    }

    func dragStarted() {
        pendingIndex = nil
        dragPosition = fraction
        dragging = true
        onTargetChange?()
    }

    func dragged(to position: Double) {
        dragPosition = position
        if pageWidth > 0 { scrollTo(CGFloat(position) * pageWidth) }
        onTargetChange?()
    }

    func dragEnded(snap: Int) {
        dragging = false
        travel(snap)
        onTargetChange?()
    }
}
