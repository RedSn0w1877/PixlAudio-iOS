import PixlLibrary
import PixlModel
import SwiftUI
import UIKit

/// PixlAudio's Library (Android `LibraryScreen`, redesign 2 2026-11-25, mockup AndroidLibrary), ported with Liquid
/// Glass:
/// - a flat `surface` page; the header row ("Library" 36/44 bold, the tab's main action and Settings as 48 pt glass
///   squares) over one filter chip per tab plus the Edit chip (reorder sheet) — or, in compact navigation, the tab pill
///   over the pager dots;
/// - the tools row (sort text button + menu, the connected Locate / Instrumental / List | Grid | Cover Flow group — or
///   the selection row) and the swipeable tab pages (Songs, Albums grid / list / Cover Flow, Artists, Playlists, Liked);
///   with no Spotify account linked and nothing in the library, a Connect Spotify state instead;
/// - long press multi-selection for songs, albums (max 6) and playlists, with the floating count pill and the
///   selection sheets; the sort menu, the reorder sheet and the playlist creation flow.
struct LibraryView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(LibraryStore.self) private var library
    @Environment(PlaybackStore.self) private var playback
    @Environment(BlockedArtistsStore.self) private var blocked
    @Environment(Router.self) private var router
    @Environment(SettingsStore.self) private var settings
    @Environment(AccountsStore.self) private var accounts
    @Environment(\.appTheme) private var theme

    @State private var model = LibraryModel()
    @State private var selectedTab: LibraryTab?
    @State private var songSelection = OrderedSelection<String>()
    @State private var albumSelection = OrderedSelection<Int64>()
    @State private var playlistSelection = OrderedSelection<String>()
    @State private var sheet: LibrarySheet?
    @State private var likedAt: [String: Int64] = [:]
    @State private var instrumentalizedOnly = false
    @State private var mergeName = ""
    @State private var showsMergeDialog = false
    /// Locate taps per page (only the tapped page scrolls).
    @State private var locateRequests: [LibraryTab: Int] = [:]
    @State private var actions = LibraryActions()
    @State private var didApplyLaunchState = false
    /// The pager's scroll position (pages by tab id, or an offset while the pill is dragged).
    @State private var pagerScroll = ScrollPosition(idType: LibraryTab.self)
    /// The pill ↔ pager shared state (library-motion).
    @State private var pagerLink = LibraryPagerLink()

    private var prefs: LibraryPreferences { LibraryPreferences.shared(isUITest: env.launch.isUITest) }
    private var tab: LibraryTab { selectedTab ?? prefs.tabOrder.first ?? .songs }
    private var isSelecting: Bool {
        switch tab {
        case .playlists: playlistSelection.isActive
        case .albums: albumSelection.isActive
        case .artists: false
        case .songs, .liked, .folders: songSelection.isActive
        }
    }

    var body: some View {
        let prefs = self.prefs
        VStack(spacing: 0) {
            header(prefs)
            contentPanel(prefs)
        }
        .background(background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            configureActions()
            configurePager(prefs)
            applyLaunchState(prefs)
            actions.visibleTab = tab
        }
        .onChange(of: inputs(prefs), initial: true) { _, new in model.update(new) }
        .onChange(of: tab) { _, newTab in
            settings.library.lastLibraryTabIndex = prefs.tabOrder.firstIndex(of: newTab) ?? 0
            actions.pageChanged(to: newTab)
            clearSelections()
        }
        .task { likedAt = await env.libraryEditor.favoriteTimestamps() }
        .sheet(item: $sheet) { sheet in
            sheetContent(sheet, prefs: prefs)
        }
        .alert("Merge Playlists", isPresented: $showsMergeDialog) {
            TextField("Merged Playlist", text: $mergeName)
            Button("Merge") {
                guard !mergeName.isEmpty else { return }
                env.libraryEditor.mergePlaylists(playlistSelection.ids, name: mergeName)
                playlistSelection.clear()
                mergeName = ""
            }
            Button("Cancel", role: .cancel) { mergeName = "" }
        } message: {
            Text("Enter a name for the merged playlist. This will merge \(playlistSelection.count) selected playlists into one.")
        }
        .libraryToast()
        // Cover Flow: turning the phone to landscape on Library > Albums expands it full screen, like the iPod (Android
        // PR #78: only on the turn itself, only on phones, only on the Albums tab in any of its views, and not under
        // the open player).
        .opensCoverFlowOnRotation(isEligible: {
            router.selection == .library && router.libraryPath.isEmpty && router.cover == nil && router.sheet == nil
                && sheet == nil && tab == .albums && !env.playerSheet.isExpanded
                && UIApplication.shared.applicationState == .active
        }, open: {
            router.present(AppCover.coverFlow(rotated: true))
        })
        .accessibilityIdentifier("screen.library")
    }

    // MARK: Background and header

    /// Redesign 2: a flat `surface` everywhere (no tinted header band, no rounded content sheet).
    private var background: some View {
        theme.surface
    }

    /// Redesign 2 (Android `LibraryRedesignHeader` + `LibraryTabPill`, mockup AndroidLibrary): status bar + 12 pt,
    /// a 48 pt row in the 16 pt gutter — "Library" 36/44 bold, then the tab's main action (48 pt accent square: "+" New
    /// playlist on Playlists, Shuffle elsewhere) and Settings (neutral), 8 pt apart — 16 pt, then (library-motion) the
    /// 48 pt segmented track with the springy pill, the user's tab order, and the 48 pt round Edit button (the reorder
    /// sheet), then 8 pt. Settings › Library Navigation (`compact_pill`) keeps its pill and the pager dots there.
    private func header(_ prefs: LibraryPreferences) -> some View {
        let isCompact = settings.appearance.libraryNavigationMode == LibraryNavigationMode.compactPill
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                RedesignScreenTitle("Library")
                    .frame(maxWidth: .infinity, alignment: .leading)
                RedesignHeaderButton(systemImage: tab == .playlists ? "plus" : "shuffle",
                                     accessibilityLabel: tab == .playlists ? "Create new playlist" : "Shuffle Play",
                                     accent: true, action: mainAction)
                    .accessibilityIdentifier("library.mainAction")
                RedesignHeaderButton(systemImage: "gearshape", accessibilityLabel: "Settings") {
                    router.push(.settings)
                }
                .accessibilityIdentifier("library.settings")
            }
            .frame(height: Redesign.headerButtonSize)
            .padding(.horizontal, Redesign.gutter)
            Spacer().frame(height: 16)
            if isCompact {
                LibraryNavigationPill(tab: tab, tabs: prefs.tabOrder,
                                      onSelect: { newTab in selectTab(newTab, travel: false) },
                                      onReorder: { sheet = .reorderTabs })
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Redesign.gutter)
                CompactLibraryPagerIndicator(currentIndex: prefs.tabOrder.firstIndex(of: tab) ?? 0,
                                             pageCount: prefs.tabOrder.count)
                    .padding(.top, 8)
            } else {
                LibraryTabPill(tabs: prefs.tabOrder, selected: tab, link: pagerLink,
                               onEdit: { sheet = .reorderTabs })
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    // MARK: Content

    private func contentPanel(_ prefs: LibraryPreferences) -> some View {
        VStack(spacing: 0) {
            actionRow(prefs)
                .padding(.horizontal, Redesign.gutter)
                .frame(minHeight: 48)
            ZStack(alignment: .top) {
                if library.songs.isEmpty, !library.isLoading, accounts.needsSpotifyConnection {
                    ConnectSpotifyEmptyState()
                        .frame(maxHeight: .infinity)
                } else {
                    pager(prefs)
                }
                if isSelecting {
                    SelectionCountPill(count: selectionCount)
                        .transition(.move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.8)))
                }
            }
            .padding(.top, 8)
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: isSelecting)
        }
    }

    private var selectionCount: Int {
        switch tab {
        case .playlists: playlistSelection.count
        case .albums: albumSelection.count
        default: songSelection.count
        }
    }

    @ViewBuilder
    private func actionRow(_ prefs: LibraryPreferences) -> some View {
        ZStack {
            if isSelecting {
                LibrarySelectionActionRow(onSelectAll: selectAll, onDeselect: clearSelections,
                                          onOptions: openSelectionSheet)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            } else {
                let tab = self.tab
                LibraryLocateState(tab: tab, isInstrumentalizedOnly: instrumentalizedOnly,
                                   model: model, actions: actions) { showsLocate in
                    LibraryToolsRow(tab: tab,
                                    showsLocate: showsLocate,
                                    isInstrumentalizedOnly: instrumentalizedOnly,
                                    onLocate: { locateRequests[tab, default: 0] += 1 },
                                    onInstrumentalFilter: { instrumentalizedOnly.toggle() },
                                    prefs: prefs)
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.86), value: isSelecting)
    }


    // MARK: Pager

    /// The swipeable pages. Their scroll position is shared with the tab pill (`LibraryPagerLink`): every scroll frame
    /// moves the pill, the pill's drag scrolls the pages, and the selected tab follows the page under the middle of the
    /// screen (Android `currentPage`).
    ///
    /// No motion blur here, unlike Android: a `layerEffect` around UIKit-backed views (every scroll view in the pages, pull
    /// to refresh) takes them out of the live hierarchy even while it is disabled (`PlayerSheetMorph` found that out with
    /// the ⋯ menu), and Songs came up empty on the owner's phone (2026-12-30).
    private func pager(_ prefs: LibraryPreferences) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(prefs.tabOrder, id: \.self) { pageTab in
                    page(pageTab, prefs: prefs)
                        .containerRelativeFrame(.horizontal)
                        .id(pageTab)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition($pagerScroll)
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: LibraryPagerSample.self) { geometry in
            let width = geometry.containerSize.width
            return LibraryPagerSample(fraction: width > 0 ? Double(geometry.contentOffset.x / width) : 0, width: width)
        } action: { _, sample in
            pagerMoved(sample, prefs: prefs)
        }
        .onScrollPhaseChange { _, phase in
            switch phase {
            case .interacting:
                pagerLink.pendingIndex = nil
            case .idle:
                pagerLink.pendingIndex = nil
                pagerMoved(LibraryPagerSample(fraction: pagerLink.fraction, width: pagerLink.pageWidth), prefs: prefs)
            default:
                break
            }
        }
        .onAppear { scrollPagerToTab(prefs) }
        .onChange(of: didApplyLaunchState) { _, _ in scrollPagerToTab(prefs) }
        .onChange(of: prefs.tabOrder) { _, order in
            pagerLink.count = order.count
            scrollPagerToTab(prefs)
        }
    }

    /// The pager's position changed (every scroll frame): the pill follows, the pages on screen may start their row
    /// entrance, and the selected tab follows the nearest page — unless a tap's travel is under way.
    private func pagerMoved(_ sample: LibraryPagerSample, prefs: LibraryPreferences) {
        pagerLink.pagerMoved(to: sample.fraction, pageWidth: sample.width)
        let order = prefs.tabOrder
        guard !order.isEmpty else { return }
        let last = order.count - 1
        let f = sample.fraction
        LibraryStagger.clock(for: order[min(max(Int(f.rounded(.down)), 0), last)]).setVisible(true)
        LibraryStagger.clock(for: order[min(max(Int(f.rounded(.up)), 0), last)]).setVisible(true)
        guard pagerLink.pendingIndex == nil else { return }
        let index = min(max(Int((f + 0.5).rounded(.down)), 0), last)
        if selectedTab != order[index] { selectedTab = order[index] }
    }

    /// Selects a tab and travels the pages there (the pill's TRAVEL spring for a tap or release on the pill).
    private func selectTab(_ newTab: LibraryTab, travel: Bool) {
        pagerLink.pendingIndex = prefs.tabOrder.firstIndex(of: newTab)
        selectedTab = newTab
        withAnimation(travel ? LibraryPagerLink.travelAnimation : PixlMotion.state) { pagerScroll.scrollTo(id: newTab) }
    }

    /// Puts the pages on the selected tab without animation (appearing, the launch state, a reorder).
    private func scrollPagerToTab(_ prefs: LibraryPreferences) {
        let tab = self.tab
        pagerLink.pendingIndex = prefs.tabOrder.firstIndex(of: tab)
        LibraryStagger.clock(for: tab).setVisible(true)
        Task { @MainActor in pagerScroll.scrollTo(id: tab) }
    }

    /// The pill's actions on the pager, set once.
    private func configurePager(_ prefs: LibraryPreferences) {
        pagerLink.count = prefs.tabOrder.count
        pagerLink.travel = { index in
            let order = prefs.tabOrder
            guard order.indices.contains(index) else { return }
            selectTab(order[index], travel: true)
        }
        pagerLink.scrollTo = { x in pagerScroll.scrollTo(x: x) }
    }

    /// One page. Its inputs are plain values plus stable references (`selection`, `actions`): a page whose lists
    /// did not change skips its body when LibraryView re-renders.
    @ViewBuilder
    private func page(_ pageTab: LibraryTab, prefs: LibraryPreferences) -> some View {
        let context = LibraryPageContext(page: pageTab, showsScrollbarGap: settings.appearance.showScrollbar,
                                         locateRequest: locateRequests[pageTab] ?? 0)
        switch pageTab {
        case .songs:
            LibrarySongsPage(songs: instrumentalizedOnly ? [] : model.lists.songs, context: context,
                             selection: songSelection, emptyFilter: .all, isLiked: false,
                             isLoading: library.isLoading, actions: actions,
                             stagger: LibraryStagger.clock(for: .songs))
        case .liked:
            LibrarySongsPage(songs: model.lists.liked, context: context, selection: songSelection,
                             emptyFilter: .all, isLiked: true, isLoading: library.isLoading,
                             actions: actions)
        case .albums:
            if settings.library.isAlbumsCoverFlow {
                // Cover Flow inline (Android PR #78): under the header and the tab pill; 12 pt above the tab bar and
                // the mini player, whose room is this page's safe area. A drag on the carousel moves the covers, not
                // the pager: its exclusive `.gesture` wins over the paging scroll view's pan.
                CoverFlowAlbumsPage(bottomPadding: 12)
            } else {
                LibraryAlbumsPage(albums: model.lists.albums, isListView: settings.library.isAlbumsListView,
                                  selection: albumSelection, emptyFilter: .all,
                                  showsScrollbarGap: settings.appearance.showScrollbar, actions: actions,
                                  stagger: LibraryStagger.clock(for: .albums))
            }
        case .artists:
            LibraryArtistsPage(artists: model.lists.artists, emptyFilter: .all,
                               showsScrollbarGap: settings.appearance.showScrollbar, actions: actions,
                               stagger: LibraryStagger.clock(for: .artists))
        case .playlists:
            LibraryPlaylistsPage(playlists: model.lists.playlists, selection: playlistSelection,
                                 showsScrollbarGap: settings.appearance.showScrollbar, actions: actions)
        case .folders:
            // The Folders tab browsed the phone's own music folders; it is never in the tab order.
            EmptyView()
        }
    }

    /// The pages' actions, set once (they capture this view's stores and state, which live as long as it does).
    private func configureActions() {
        let prefs = self.prefs
        let blocked = self.blocked
        actions.play = { song, list in blocked.playTapped(song, in: list, using: playback) }
        actions.showSongOptions = { song in router.present(AppSheet.songInfo(songId: song.id)) }
        actions.openAlbum = { album in
            // Start decoding the header's cover now, so the page's first frames have it.
            if let source = ArtworkSource(uriString: album.albumArtUriString) {
                ArtworkPipeline.shared.prefetch(source, pixelSize: ArtworkPipeline.displayBuckets.last ?? 1320)
            }
            router.push(.albumDetail(albumId: album.id))
        }
        actions.toggleAlbum = { album in toggleAlbum(album) }
        actions.openArtist = { artist in router.push(.artistDetail(artistId: artist.id)) }
        actions.openPlaylist = { playlist in router.push(.playlistDetail(playlistId: playlist.id)) }
        actions.reorderPlaylists = { ids in
            env.libraryEditor.savePlaylistOrder(ids)
            prefs.playlistSort = .playlistCustomOrder
        }
    }

    /// Every song is a Spotify song now, so the storage filter is always "all".
    private func inputs(_ prefs: LibraryPreferences) -> LibraryModel.Inputs {
        LibraryModel.Inputs(snapshot: library.snapshot, songSort: prefs.songSort, albumSort: prefs.albumSort,
                            artistSort: prefs.artistSort, playlistSort: prefs.playlistSort,
                            likedSort: prefs.likedSort,
                            storageFilter: .all,
                            likedAt: likedAt, revision: library.revision,
                            minTracksPerAlbum: settings.library.minTracksPerAlbum)
    }

    // MARK: Actions

    /// Android `onMainActionClick`: new playlist on Playlists, else shuffle (liked songs, a random album / artist,
    /// or every song).
    private func mainAction() {
        switch tab {
        case .playlists: sheet = .createPlaylist
        case .liked: playback.playShuffled(model.lists.liked)
        case .albums:
            guard let album = model.lists.albums.randomElement() else { return }
            playback.playShuffled(library.songs.filter { $0.albumId == album.id })
        case .artists:
            guard let artist = model.lists.artists.randomElement() else { return }
            playback.playShuffled(library.songs.filter { song in
                song.artistId == artist.id || song.artists.contains { $0.id == artist.id }
            })
        case .songs, .folders: playback.playShuffled(model.lists.songs)
        }
    }

    private func toggleAlbum(_ album: Album) {
        if !albumSelection.contains(album.id) && albumSelection.count >= maxAlbumMultiSelection {
            LibraryToast.shared.show("You can select up to \(maxAlbumMultiSelection) albums")
            return
        }
        albumSelection.toggle(album.id)
    }

    private func selectAll() {
        switch tab {
        case .playlists: playlistSelection.selectAll(model.lists.playlists.map(\.id))
        case .albums:
            let remaining = maxAlbumMultiSelection - albumSelection.count
            guard remaining > 0 else {
                LibraryToast.shared.show("You can select up to \(maxAlbumMultiSelection) albums")
                return
            }
            let candidates = model.lists.albums.map(\.id).filter { !albumSelection.contains($0) }
            albumSelection.selectAll(Array(candidates.prefix(remaining)))
        case .liked: songSelection.selectAll(model.lists.liked.map(\.id))
        case .folders: break
        case .songs: songSelection.selectAll(model.lists.songs.map(\.id))
        case .artists: break
        }
    }

    private func clearSelections() {
        songSelection.clear()
        albumSelection.clear()
        playlistSelection.clear()
    }

    private func openSelectionSheet() {
        switch tab {
        case .playlists: sheet = .playlistSelection
        case .albums: sheet = .albumSelection
        default: sheet = .songSelection
        }
    }

    /// Restores the last tab; UI tests (`-screen libraryAlbums` …) open a tab, a sheet or a selection straight away.
    private func applyLaunchState(_ prefs: LibraryPreferences) {
        guard !didApplyLaunchState else { return }
        if selectedTab == nil {
            let index = settings.library.lastLibraryTabIndex
            selectedTab = prefs.tabOrder.indices.contains(index) ? prefs.tabOrder[index] : prefs.tabOrder.first
        }
        if let screen = env.launch.screen {
            let demo = DemoLibrary.snapshot
            switch screen {
            case .libraryAlbums:
                selectedTab = .albums
                settings.library.setAlbumsListView(false)
            case .libraryAlbumsList:
                selectedTab = .albums
                settings.library.setAlbumsListView(true)
            case .libraryAlbumsCoverFlow:
                selectedTab = .albums
                settings.library.isAlbumsCoverFlow = true
            case .libraryArtists: selectedTab = .artists
            case .libraryPlaylists: selectedTab = .playlists
            case .libraryLiked: selectedTab = .liked
            case .librarySelection:
                selectedTab = .songs
                for song in LibrarySorting.sortSongs(demo.songs, by: prefs.songSort).prefix(3) { songSelection.toggle(song.id) }
            case .librarySort:
                selectedTab = .songs
                sheet = .sort
            case .libraryReorderTabs: sheet = .reorderTabs
            case .libraryMultiSelection:
                selectedTab = .songs
                for song in LibrarySorting.sortSongs(demo.songs, by: prefs.songSort).prefix(4) { songSelection.toggle(song.id) }
                sheet = .songSelection
            case .libraryCreatePlaylist, .libraryCreatePlaylistOnDeviceOff:
                selectedTab = .playlists
                sheet = .createPlaylist
            case .libraryAddToPlaylist:
                selectedTab = .songs
                sheet = .addToPlaylist(songIds: demo.songs.prefix(2).map(\.id))
            case .libraryCompactNav:
                selectedTab = .albums
                settings.appearance.libraryNavigationMode = LibraryNavigationMode.compactPill
            default: break
            }
        }
        didApplyLaunchState = true
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: LibrarySheet, prefs: LibraryPreferences) -> some View {
        switch sheet {
        case .sort:
            LibrarySortSheet(tab: tab, prefs: prefs)
                .pixlSheet(detents: [.large])
        case .reorderTabs:
            ReorderTabsSheet(prefs: prefs)
                .pixlSheet(detents: [.large])
        case .songSelection:
            SongMultiSelectionSheet(songs: songSelection.ids.compactMap { library.song(id: $0) },
                                    onAddToPlaylist: { ids in self.sheet = .addToPlaylist(songIds: ids) },
                                    onDone: { songSelection.clear() })
                .pixlSheet(detents: [.medium, .large])
        case .albumSelection:
            AlbumMultiSelectionSheet(albums: albumSelection.ids.compactMap { library.album(id: $0) },
                                     onAddToPlaylist: { ids in self.sheet = .addToPlaylist(songIds: ids) },
                                     onDone: { albumSelection.clear() })
                .pixlSheet(detents: [.medium, .large])
        case .playlistSelection:
            PlaylistMultiSelectionSheet(playlists: playlistSelection.ids.compactMap { library.playlist(id: $0) },
                                        onMerge: {
                                            self.sheet = nil
                                            showsMergeDialog = true
                                        },
                                        onDone: { playlistSelection.clear() })
                .pixlSheet(detents: [.medium])
        case .addToPlaylist(let songIds):
            AddToPlaylistSheet(songIds: songIds)
                .pixlSheet(detents: [.large])
        case .createPlaylist:
            PlaylistCreationTypeSheet(onManual: {
                self.sheet = nil
                router.push(.playlistEditor(playlistId: nil))
            }, onSetupAI: {
                self.sheet = nil
                router.push(.settingsCategory(.ai))
            }, isAIEnabled: AIProviderStatus.isConfigured(env), onDeviceIssue: AIProviderStatus.onDeviceIssue(env), onAI: {
                self.sheet = nil
                // The Lab is full screen (Android `CreateAiPlaylistDialog`); present it once this sheet has gone.
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    router.present(AppCover.aiPlaylistLab)
                }
            })
            .pixlSheet(detents: [.medium])
        }
    }
}

/// The Library's sheets (Android bottom sheets / dialogs of `LibraryScreen`).
nonisolated enum LibrarySheet: Identifiable, Hashable, Sendable {
    case sort
    case reorderTabs
    case songSelection
    case albumSelection
    case playlistSelection
    case addToPlaylist(songIds: [String])
    case createPlaylist

    var id: String {
        switch self {
        case .sort: "sort"
        case .reorderTabs: "reorderTabs"
        case .songSelection: "songSelection"
        case .albumSelection: "albumSelection"
        case .playlistSelection: "playlistSelection"
        case .addToPlaylist(let ids): "addToPlaylist.\(ids.joined(separator: ","))"
        case .createPlaylist: "createPlaylist"
        }
    }
}

extension LibraryTab {
    /// English titles (Android `library_tab_*`); localised titles arrive with the String Catalog.
    var tabTitle: String {
        switch self {
        case .songs: "Songs"
        case .albums: "Albums"
        case .artists: "Artists"
        case .playlists: "Playlists"
        case .folders: "Folders"
        case .liked: "Liked"
        }
    }
}

/// Whether the action row's locate button shows: the current song is in the visible list and its row is off screen.
/// Computed here rather than in LibraryView, so the current song and its row's visibility re-run only the action row.
private struct LibraryLocateState<Content: View>: View {
    let tab: LibraryTab
    let isInstrumentalizedOnly: Bool
    let model: LibraryModel
    let actions: LibraryActions
    @ViewBuilder let content: (Bool) -> Content

    @Environment(PlaybackStore.self) private var playback

    var body: some View {
        content(showsLocate)
    }

    private var showsLocate: Bool {
        guard let current = playback.currentSongId, !actions.currentSongVisible else { return false }
        switch tab {
        case .songs: return !isInstrumentalizedOnly && model.lists.songIds.contains(current)
        case .liked: return model.lists.likedIds.contains(current)
        default: return false
        }
    }
}

/// One sample of the pager's scroll geometry: its position in pages and the page width.
nonisolated struct LibraryPagerSample: Equatable, Sendable {
    var fraction: Double
    var width: CGFloat
}

/// The row entrance clock of each Library tab (Android `rememberFirstAppearanceStagger`, saved across page disposal and
/// navigation): Songs, Albums (list and grid) and Artists; Playlists (drag-reorder list), Liked and Folders are left
/// alone. Once per tab per launch.
enum LibraryStagger {
    private static var clocks: [LibraryTab: StaggerClock] = [:]

    static func clock(for tab: LibraryTab) -> StaggerClock {
        if let clock = clocks[tab] { return clock }
        // Tabs without an entrance get a clock that has already played.
        let staggered: Set<LibraryTab> = [.songs, .albums, .artists]
        let clock = StaggerClock(skip: !staggered.contains(tab) || UIAccessibility.isReduceMotionEnabled)
        clocks[tab] = clock
        return clock
    }
}
