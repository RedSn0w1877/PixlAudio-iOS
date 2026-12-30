import PixlFoundation
import PixlModel
import PixlNet
import SwiftUI

/// The full player (Android `FullPlayerContent`, portrait), drawn inside the player sheet's card
/// (`PlayerSheetHost`) over the album's `primaryContainer`. New UI (owner decisions, 2026-11-16; mockup `iOSPlayer`):
/// - the cover (player-fullbleed, 2026-12-04; owner: "remove the blur ... just seamlessly continue the song cover instead
///   of faking it with blurred colors"): in portrait it fills the whole player edge to edge, the top bar included,
///   aspect fill and centre-cropped (`PlayerFullBleedCover`), and plays the song's animated cover when there is one
///   (`AnimatedCoverController`). No card, no blurred copy, no colour band, no ambient background: only two neutral dark
///   scrims for legibility (`PlayerFullBleedScrim`), one under the top bar and one rising behind the song block, whose
///   text (title, artist, seek bar, times) takes the album's light tone (tone 90) in both themes. Swipe to skip, tap for
///   the album, double-tap to like and the long-press quick actions live on the picture between the top bar and the
///   title (`PlayerFullBleedGestureArea`). Landscape is unchanged: the rounded card (`PlayerCoverCard`) in the free
///   space between the top bar and the title, over the picked ambient style;
/// - at the top, the top bar (64 pt): the collapse circle (42 pt), and on the right the output pill (the output's icon,
///   plus the device's name for any output other than this phone), Listen Party (`PlayerPartyButton`, 2026-12-30) and the
///   ⋯ menu (`PlayerMoreMenu`: Spatial
///   audio, Sing, Ask Taizo and the song's actions), 6 pt apart;
/// - at the bottom: the title (SF Pro at the widest width that fits, `FitWidthTitle`) and artist with the Lyrics circle
///   where the like button was, the seek bar with times and the quality label, the transport (80 pt, the press-to-bounce
///   group, unchanged), and the split pills — Shuffle · Repeat · Like in the big capsule, Queue in the small circle
///   (`PlayerActionPills`; owner 2026-12-09: Queue and Lyrics swapped places, as on Android).
/// Each section fades in at Android's thresholds as the sheet expands (top bar from 0, cover and seek bar from 8 %,
/// metadata from 20 % with a 24 pt slide, controls from 42 %). Material fills become tinted clear glass (the player sits
/// over media); colours are the album palette (`playerTheme`).
struct NowPlayingView: View {
    var safeArea: EdgeInsets
    /// The screen width the player is laid out at (0 = unknown): seeds the transport with its final width, so a fresh
    /// build lays out once instead of measuring first.
    var width: CGFloat
    /// The screen height the player is laid out at (0 = unknown). With `width`, tells portrait (the full-bleed cover)
    /// from landscape (the cover card).
    var height: CGFloat

    init(safeArea: EdgeInsets = EdgeInsets(), width: CGFloat = 0, height: CGFloat = 0) {
        self.safeArea = safeArea
        self.width = width
        self.height = height
    }

    @Environment(AppEnvironment.self) private var env
    @Environment(PlaybackStore.self) private var playback
    @Environment(SettingsStore.self) private var settings
    @Environment(Router.self) private var router
    @Environment(LibraryStore.self) private var library
    @Environment(ThemeStore.self) private var themeStore
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.playerTheme) private var theme
    /// The full-bleed cover's sideways drag, shared by the gesture band (writes) and the picture (reads).
    @State private var coverDrag = PlayerCoverDrag()

    var body: some View {
        if let song = playback.current {
            content(song)
        } else {
            Color.clear.accessibilityIdentifier("screen.nowPlaying")
        }
    }

    private func content(_ song: Song) -> some View {
        let isVisible = env.playerSheet.isExpanded || env.playerSheet.isDragging
        let landscape = width > height && height > 0
        // Portrait: the song block sits on the dark scrim over the cover, so its text is the album's light tone in both
        // themes (dark: onPrimaryContainer, light: primaryContainer, the same tone 90 of the album palette), and its controls
        // take the album's dark palette in both. With the light one, light mode drew shuffle, repeat, like, lyrics and queue
        // nearly black on that dark scrim (owner's screenshot, 2026-12-30). Landscape keeps the plain background and its
        // usual colours.
        let onScrim = landscape ? theme : themeStore.colors(for: .dark).player
        let onBase = landscape || theme.isDark ? theme.onPrimaryContainer : theme.primaryContainer
        // Android `FullPlayerHeroPortraitContent` (player-fullbleed, 2026-12-04): the song block (title, seek bar,
        // transport, pills) sits at the bottom as before; the picture between the top bar and the title takes the
        // cover's gestures, the cover itself fills the whole player behind everything.
        return VStack(spacing: 0) {
            PlayerTopBar(song: song)
                .padding(.top, safeArea.top)
                .playerSectionFade(start: 0)
            Group {
                if landscape {
                    coverSlot(song)
                } else {
                    PlayerFullBleedGestureArea(song: song, drag: coverDrag,
                                               onAlbumTap: { openAlbum($0) },
                                               onSkip: { next in if next { playback.skipToNext() } else { playback.skipToPrevious() } },
                                               onToggleLike: { toggleLike(song) })
                }
            }
            .playerSectionFade(start: 0.08)
            // The fling blur (`SheetFlingBlur`) covers the song block and the controls, SwiftUI only. The top bar holds
            // the ⋯ menu (a UIKit-backed button) and the full-bleed cover behind everything the animated cover's video
            // (a platform view): a layer effect around either takes them out of the live hierarchy, so they stay sharp,
            // and so do the cover's gesture area and the scrims.
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    PlayerMetadataRow(song: song, onBase: onBase)
                        .playerSectionFade(start: 0.20, slide: 24)
                    PlayerSeekBar(song: song, isPlaying: playback.isPlaying, isActive: isVisible,
                                  clock: playback.clock,
                                  onSeek: { playback.seek(toMs: $0) },
                                  onScrubbingChange: { env.playerSheet.isScrubbing = $0 },
                                  onBase: onBase)
                        .playerSectionFade(start: 0.08)
                }
                .padding(.horizontal, 24)
                controls(song)
                    .playerSectionFade(start: 0.42)
            }
            .padding(.bottom, safeArea.bottom)
            .environment(\.playerTheme, onScrim)
            .environment(\.appTheme, onScrim)
            .environment(\.colorScheme, landscape ? colorScheme : .dark)
            .modifier(SheetFlingBlur())
            .background(alignment: .bottom) {
                // The scrim behind the song block: clear 140 pt above the title row, then darker to the bottom edge.
                if !landscape {
                    PlayerFullBleedScrim(top: false, darkTheme: theme.isDark)
                        .padding(.top, -PlayerFullBleed.bottomScrimLead)
                        .playerSectionFade(start: 0.08)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack(alignment: .top) {
                if landscape {
                    // The blended (blurred) cover is not drawn behind the player (owner, 2026-12-03: "remove the
                    // colorful blur near the bottom"); the other ambient styles are explicit picks and stay.
                    PlayerAmbientBackground(song: song, style: Self.ambientStyle(settings.playback.playerAmbientStyle),
                                            isPlaying: playback.isPlaying, isVisible: isVisible)
                } else {
                    GeometryReader { proxy in
                        PlayerFullBleedCover(song: song, size: proxy.size,
                                             videoActive: env.playerSheet.isExpanded && !isCovered, drag: coverDrag)
                    }
                    .playerSectionFade(start: 0.08)
                    // The scrim under the top bar: from the top edge to 48 pt below the bar.
                    PlayerFullBleedScrim(top: true, darkTheme: theme.isDark)
                        .frame(height: safeArea.top + Self.topBarHeight + PlayerFullBleed.topScrimExtra)
                        .playerSectionFade(start: 0.08)
                }
            }
            .contentShape(.rect)
            .onTapGesture {
                if settings.behavior.tapBackgroundClosesPlayer { env.playerSheet.collapse() }
            }
        }
        .environment(\.appTheme, theme)
        // The full player is built ahead of its first expand: compile the lyrics shader then, while nothing moves.
        .onAppear { LyricsShaderWarmup.prepare() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.nowPlaying")
        // A modal screen for VoiceOver while it is up: swipes stay inside the player (the shell under it is hidden as
        // well). Only while expanded — the pre-warmed player stays in the hierarchy, hidden, while collapsed, and a
        // modal element must not linger there.
        .modifier(ModalWhileExpanded())
        .accessibilityAction(.escape) { env.playerSheet.collapse() }
    }

    /// The top bar's height (`PlayerTopBar`, Android's `TopAppBar`).
    static let topBarHeight: CGFloat = 64

    /// The portrait player's ambient style: Blended cover draws nothing now (Android `drawAmbient`).
    static func ambientStyle(_ storageKey: String) -> PlayerAmbientStyle {
        let style = PlayerAmbientStyle(storageKey: storageKey)
        return style == .blendedCover ? .off : style
    }

    /// Landscape: the free space between the top bar and the title, with the cover card placed in it by
    /// `PlayerCoverLayout` (24 pt sides, at least 16 pt above and below, centred by `verticalBias`). Measured once per
    /// size; nothing moves per frame.
    private func coverSlot(_ song: Song) -> some View {
        GeometryReader { proxy in
            let p = PlayerCoverLayout.place(width: Int(proxy.size.width), top: 0, bottom: Int(proxy.size.height),
                                            gutter: Int(PlayerCoverLayout.sideGutter),
                                            minGap: Int(PlayerCoverLayout.minVerticalGap))
            let size = CGFloat(p.size)
            if size > 0 {
                PlayerCoverCard(song: song, size: size, videoActive: env.playerSheet.isExpanded && !isCovered,
                                onAlbumTap: { openAlbum($0) },
                                onSkip: { next in if next { playback.skipToNext() } else { playback.skipToPrevious() } },
                                onToggleLike: { toggleLike(song) })
                    .position(x: CGFloat(p.x) + size / 2, y: CGFloat(p.y) + size / 2)
            }
        }
    }

    /// The lyrics screen or the sync editor is over the player (Android `playerCovered`).
    private var isCovered: Bool {
        guard let cover = router.cover else { return false }
        return cover != .nowPlaying
    }

    private func controls(_ song: Song) -> some View {
        VStack(spacing: 0) {
            // Unchanged (owner, 2026-11-16): the press-to-bounce previous / play-pause / next group.
            AnimatedPlaybackControls(isPlaying: playback.isPlaying,
                                     onPrevious: { playback.skipToPrevious() },
                                     onPlayPause: { playback.togglePlayPause() },
                                     onNext: { playback.skipToNext() },
                                     initialWidth: max(width - 72, 0))
                .padding(.horizontal, 36)
                .padding(.vertical, 8)
            Spacer().frame(height: 14)
            PlayerToggles(song: song)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
        }
    }

    /// Double-tap on the cover (and VoiceOver's "Like or unlike"): toggles the favourite; returns whether it is liked
    /// now (the heart the card's burst draws).
    private func toggleLike(_ song: Song) -> Bool {
        let wasFavorite = library.song(id: song.id)?.isFavorite ?? song.isFavorite
        env.libraryEditor.toggleFavorite(song.id)
        return !wasFavorite
    }

    /// Android `cycleRepeatMode`: off → all → one → off.
    static func nextRepeatMode(after mode: RepeatMode) -> RepeatMode {
        switch mode {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }

    /// Android `triggerAlbumNavigationFromPlayer`: collapse the sheet, then open the album (once the collapse is
    /// nearly done, so the push and the collapse don't share their frames).
    private func openAlbum(_ song: Song) {
        // A song from outside the library may name an album the library has no page for.
        guard library.album(id: song.albumId) != nil else { return }
        let router = self.router
        env.playerSheet.collapse { router.push(.albumDetail(albumId: song.albumId)) }
    }
}

/// `.isModal` for the full player only while the sheet is expanded. Its own small view, so the expand / collapse
/// flips re-run this modifier and not the player's body.
private struct ModalWhileExpanded: ViewModifier {
    @Environment(AppEnvironment.self) private var env

    func body(content: Content) -> some View {
        content.accessibilityAddTraits(env.playerSheet.isExpanded ? .isModal : [])
    }
}

/// The player's top bar (Android `FullPlayerContent` `TopAppBar`), without Android's "Now Playing" title and its cloud
/// for streamed songs (Hoa, 2026-10-07): the collapse circle on the left; on the right the output pill, which names
/// the output and may grow into the freed width, joined to the ⋯ menu (new UI, 2026-11-16: the queue pill moved to the
/// title row as a circle, and the ⋯ menu took its place and shape).
private struct PlayerTopBar: View {
    let song: Song

    @Environment(AppEnvironment.self) private var env
    @Environment(Router.self) private var router
    @Environment(\.playerTheme) private var theme

    private var route: AudioRouteMonitor { AudioRouteMonitor.shared }

    var body: some View {
        // The three glass shapes render together (spacing below the pills' 6 pt gap: nothing blends at rest).
        GlassEffectContainer(spacing: 3) {
            topBar
        }
    }

    private var topBar: some View {
        HStack(spacing: 0) {
            // Navigation slot: 56 pt wide, the 42 pt circle at its end (after TopAppBar's 4 pt inset).
            ZStack(alignment: .trailing) {
                Button { env.playerSheet.collapse() } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(theme.primary)
                        .frame(width: 42, height: 42)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .playerGlass(in: Circle(), tint: theme.onPrimary.opacity(GlassTint.playerChrome))
                .accessibilityLabel("Collapse player")
                .accessibilityIdentifier("player.collapse")
            }
            .frame(width: 56, height: 42)
            .padding(.leading, 4)
            Spacer(minLength: 12)
            HStack(spacing: 6) {
                outputPill
                PlayerPartyButton()
                PlayerMoreMenu(song: song,
                               shape: UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6,
                                                             bottomTrailingRadius: 21, topTrailingRadius: 21,
                                                             style: .continuous))
            }
            .padding(.trailing, 18)
            // Ahead of the Spacer, so a long name can use all the width the collapse circle leaves (about width −
            // 146 pt) instead of splitting the free width with the Spacer and truncating at half of it.
            .layoutPriority(1)
        }
        .frame(height: NowPlayingView.topBarHeight)
    }

    /// The output pill (Android's cast button): the output's icon, plus its name for any output other than this
    /// phone's speaker — a Spotify Connect device, AirPlay, Bluetooth, wired headphones, a car (Hoa, 2026-10-07; Android
    /// names only a cast device). It hugs its content (icon only: 50 pt, like the ⋯ pill) and grows with the name
    /// up to the collapse circle, truncating at the tail. A dot marks an output that plays elsewhere (Connect,
    /// AirPlay), as Android's does while casting; "Connecting…" and a spinner while a Connect session starts. Long
    /// press while Connect plays: stop playing there.
    private var outputPill: some View {
        let connect = env.spotifyConnect.active
        let connectingId = connect == nil ? env.spotifyConnect.connectingDeviceId : nil
        let connecting = connectingId.flatMap { id in env.spotifyConnect.devices.first { $0.deviceId == id } }
        let name: String? = connect?.name ?? route.deviceName
        let label: String? = connectingId != nil ? String(localized: "Connecting…") : name
        let isRemote = connect != nil || route.isRemote
        let trailing: CGFloat = 6
        let spoken: String = if connectingId != nil {
            String(localized: "Connecting to a Spotify Connect device")
        } else if let name {
            String(localized: "Playing on \(name)")
        } else {
            String(localized: "Playing on this phone")
        }
        return Button { router.present(AppSheet.devices) } label: {
            HStack(spacing: 8) {
                Image(systemName: connect?.symbolName ?? connecting?.symbolName ?? route.systemImage)
                    .font(.system(size: 18, weight: .semibold))
                if let label {
                    Text(label)
                        .pixlFont(.labelMedium)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .contentTransition(.opacity)
                    if connectingId != nil {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(theme.primary)
                    } else if isRemote {
                        Circle().fill(theme.onTertiaryContainer).frame(width: 8, height: 8)
                    }
                }
            }
            .foregroundStyle(theme.primary)
            .padding(.leading, 14)
            .padding(.trailing, label != nil ? 16 : 14)
            // Only a minimum: the pill hugs its content instead of taking the offered width.
            .frame(minWidth: 50, minHeight: 42, maxHeight: 42, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .playerGlass(in: UnevenRoundedRectangle(topLeadingRadius: 21, bottomLeadingRadius: 21,
                                                bottomTrailingRadius: trailing, topTrailingRadius: trailing,
                                                style: .continuous),
                     tint: theme.onPrimary.opacity(GlassTint.playerChrome))
        .contextMenu {
            if let connect {
                Button(String(localized: "Stop playing on \(connect.name)"), systemImage: "stop.circle") {
                    env.spotifyConnect.disconnect()
                }
            }
        }
        // On the name itself, so a switch from one device to another re-sizes smoothly too.
        .animation(.spring(response: 0.5, dampingFraction: 0.6), value: label)
        .accessibilityLabel(spoken)
        .accessibilityHint("Opens the devices sheet")
        .accessibilityIdentifier("player.devices")
    }
}

/// The bottom split pills (shuffle · repeat · favourite, and the queue) with their state read here, so a favourite edit or
/// a shuffle / repeat change redraws these pills only, not the whole full player. The favourite goes through `observedSong(id:)`: the library's song
/// lookup is not observed, and reading it in the player's body left the heart stale until something else (shuffle,
/// repeat, play / pause) redrew the player.
private struct PlayerToggles: View {
    let song: Song

    @Environment(AppEnvironment.self) private var env
    @Environment(PlaybackStore.self) private var playback
    @Environment(LibraryStore.self) private var library
    @Environment(Router.self) private var router

    var body: some View {
        let isFavorite = library.observedSong(id: song.id)?.isFavorite ?? song.isFavorite
        PlayerActionPills(isShuffleOn: playback.isShuffleEnabled, repeatMode: playback.repeatMode,
                          isFavorite: isFavorite,
                          onShuffle: { playback.setShuffleEnabled(!playback.isShuffleEnabled) },
                          onRepeat: { playback.setRepeatMode(NowPlayingView.nextRepeatMode(after: playback.repeatMode)) },
                          onFavorite: { env.libraryEditor.toggleFavorite(song.id) },
                          onQueue: { router.present(AppSheet.queue) })
    }
}

/// Title, artist and the Lyrics circle (Android `SongMetadataDisplaySection` + `PlayerSongInfo`; new UI, 2026-11-16: the
/// circle sits where the like button was, and Ask Taizo, Spatial audio and Sing moved to the ⋯ menu; owner 2026-12-09:
/// Lyrics is this circle now and Queue the small bottom pill, they swapped places, each slot keeping its shape). The title is SF Pro at the widest width that fits one line (`FitWidthTitle`, `.playerTitle`: heavy,
/// expanded down to compressed), re-measured only when the song or the width changes.
private struct PlayerMetadataRow: View {
    let song: Song
    /// The title's and artist's colour: the album's light tone on the full-bleed scrim (portrait), else
    /// `onPrimaryContainer`.
    let onBase: Color

    @Environment(AppEnvironment.self) private var env
    @Environment(PlaybackStore.self) private var playback
    @Environment(Router.self) private var router
    @Environment(\.playerTheme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                FitWidthTitle(text: song.title, face: .playerTitle, narrowest: .compressed, lines: 1)
                    .foregroundStyle(onBase)
                Text(song.displayArtist)
                    .pixlFont(.custom(size: 18, weight: .medium, lineHeight: 24))
                    .foregroundStyle(onBase.opacity(0.7))
                    .lineLimit(1)
                    .contentShape(.rect)
                    .onTapGesture { openArtist() }
                    .onLongPressGesture(minimumDuration: 0.5) { navigateToArtist(song.primaryArtist.id) }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Opens the artist")
                // The note, and "Ask the host" with it (Endless Listening: only while that station is the queue).
                PlayerSetNoteLine(color: onBase.opacity(0.7),
                                  onAskHost: env.brain.autoplay.isEndless ? { router.present(AppSheet.askHost) } : nil)
            }
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Android's loading chip (a circle beside this button) became the circle's own spinner: a chip inserted
            // next to the title changed the title's width as each song started and finished preparing, and re-fitted
            // it twice per song. The title's width now depends on the song and the screen only.
            // Android rounded_lyrics_24.
            circle(systemImage: "quote.bubble", label: "Lyrics", identifier: "player.lyrics",
                   isBusy: playback.isPreparing) {
                router.present(AppCover.lyrics)
            }
        }
        .frame(minHeight: 70)
        .animation(.easeOut(duration: 0.3), value: playback.isPreparing)
    }

    /// `isBusy`: the song is still being prepared — the icon gives way to a spinner (the button still works).
    private func circle(systemImage: String, label: LocalizedStringKey, identifier: String, iconSize: CGFloat = 22,
                        isBusy: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Image(systemName: systemImage)
                    .font(.system(size: iconSize, weight: .semibold))
                    .foregroundStyle(theme.primary)
                    .opacity(isBusy ? 0 : 1)
                    .scaleEffect(isBusy ? 0.85 : 1)
                if isBusy {
                    ProgressView()
                        .controlSize(.regular)
                        .tint(theme.primary)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .frame(width: 48, height: 48)
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .playerGlass(in: Circle(), tint: theme.onPrimary.opacity(GlassTint.playerChrome))
        .accessibilityLabel(label)
        .accessibilityValue(isBusy ? Text("Preparing") : Text(""))
        .accessibilityIdentifier(identifier)
    }

    /// Android `onSongMetadataArtistClick`: several artists open the picker, one goes straight to its page.
    private func openArtist() {
        if song.artists.count > 1 {
            router.present(AppSheet.artistPicker(songId: song.id))
        } else {
            navigateToArtist(song.primaryArtist.id)
        }
    }

    /// Android `triggerArtistNavigationFromPlayer`: collapse, then push once the collapse is nearly done.
    private func navigateToArtist(_ artistId: Int64) {
        // A song from outside the library may name an artist the library has no page for.
        guard env.library.artist(id: artistId) != nil else { return }
        let router = self.router
        env.playerSheet.collapse { router.push(.artistDetail(artistId: artistId)) }
    }
}

extension View {
    /// Glass for the player's controls: the clear variant (the player sits over media), tinted with the palette role
    /// Android filled the control with, interactive.
    func playerGlass<S: Shape>(in shape: S, tint: Color) -> some View {
        glassEffect(Glass.clear.tint(tint).interactive(), in: shape)
    }
}
