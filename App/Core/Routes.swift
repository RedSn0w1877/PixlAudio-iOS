import Foundation

// Every destination of the app, mirroring Android's `presentation/navigation/Screen.kt` plus the sheets and full-screen
// players Android opens without a nav route. The router (`Shell/Router.swift`) pushes `AppRoute`s on the current tab's
// stack and presents `AppSheet` / `AppCover`; `Shell/RouteDestinations.swift` maps each case to the view that owns it.
// Parallel stages replace those views' bodies — they never need to edit these enums.

/// The three tabs of PixlAudio's bottom bar, in Android order (Home, Search, Library).
nonisolated enum RootTab: String, Hashable, Sendable, CaseIterable, Identifiable {
    case home
    case search
    case library

    var id: String { rawValue }

    /// Android `BottomNavItem` label (used for accessibility; the bar shows icons only).
    var title: String {
        switch self {
        case .home: "Home"
        case .search: "Search"
        case .library: "Library"
        }
    }

    /// SF Symbols matching Android's `rounded_home_24` / `rounded_search_24` / `rounded_library_music_24`
    /// (outline) and their filled selected variants.
    var systemImage: String {
        switch self {
        case .home: "house"
        case .search: "magnifyingglass"
        case .library: "music.note.square.stack"
        }
    }

    var selectedSystemImage: String {
        switch self {
        case .home: "house.fill"
        case .search: "magnifyingglass"
        case .library: "music.note.square.stack.fill"
        }
    }

    /// Android `LaunchTab` storage values (`launch_tab` preference).
    var launchTabKey: String {
        switch self {
        case .home: "Home"
        case .search: "Search"
        case .library: "Library"
        }
    }
}

/// Settings categories (Android `presentation/model/SettingsCategory.kt`, same ids and order).
nonisolated enum SettingsCategory: String, Hashable, Sendable, CaseIterable, Identifiable {
    case library = "library"
    case appearance = "appearance"
    case playback = "playback"
    case equalizer = "equalizer"
    /// Lyrics and Sing (2026-10-22 settings reorganisation): categories of their own, on Android too.
    case lyrics = "lyrics"
    case sing = "sing"
    /// Song Tap (2026-11-20): send the song that is playing to a phone nearby; its own category, after Sing, on Android too.
    case songTap = "song_tap"
    /// Listen Party (2026-12-27): two to four phones in one room play one song together; after Song Tap, on Android too.
    case listenParty = "listen_party"
    case behavior = "behavior"
    case ai = "ai"
    /// Endless Listening's own small category (host notes, how it works): shown without developer mode.
    case endless = "endless"
    case backupRestore = "backup_restore"
    case developer = "developer"
    case deviceCapabilities = "device_capabilities"
    case about = "about"

    var id: String { rawValue }

    /// Android `settings_category_*_title` (the ids `library` and `behavior` keep their keys: Library & storage,
    /// Gestures & haptics).
    var title: String {
        switch self {
        case .library: "Library & storage"
        case .appearance: "Appearance"
        case .playback: "Playback"
        case .equalizer: "Equalizer"
        case .lyrics: "Lyrics"
        case .sing: "Sing"
        case .songTap: "Song Tap"
        case .listenParty: "Listen Party"
        case .behavior: "Gestures & haptics"
        case .ai: "AI features"
        case .endless: "Endless Listening"
        case .backupRestore: "Backup & Restore"
        case .developer: "Developer"
        case .deviceCapabilities: "Device capabilities"
        case .about: "About"
        }
    }

    /// SF Symbols for Android's category icons (LibraryMusic, Palette, MusicNote, GraphicEq, touch_app, …).
    var systemImage: String {
        switch self {
        case .library: "music.note.house"
        case .appearance: "paintpalette"
        case .playback: "music.note"
        case .equalizer: "waveform"
        case .lyrics: "quote.bubble"
        case .sing: "music.mic"
        case .songTap: "iphone.radiowaves.left.and.right"
        case .listenParty: "hifispeaker.2"
        case .behavior: "hand.tap"
        case .ai: "sparkles"
        case .endless: "infinity"
        case .backupRestore: "externaldrive"
        case .developer: "hammer"
        case .deviceCapabilities: "iphone.gen3"
        case .about: "info.circle"
        }
    }
}

/// A pushed destination (Android `Screen` routes). Values are `nonisolated` so `Hashable` isn't main-actor isolated.
nonisolated enum AppRoute: Hashable, Sendable {
    // Library and details
    case albumDetail(albumId: Int64)
    case artistDetail(artistId: Int64)
    case genreDetail(genreId: String)
    case playlistDetail(playlistId: String)
    /// Create (`nil`) or edit a playlist (Android `CreatePlaylistScreen` / playlist dialogs).
    case playlistEditor(playlistId: String?)

    // Home
    case dailyMix
    case yourMix
    /// A made-for-you list other than Daily Mix 1 and Your Mix (docs/brain-spec.md, 8.2): the id is `MixSpec.surfaceId`.
    case mixDetail(mixId: String)
    /// "Pick three artists you love" (8.10): the way in for a thin or empty library.
    case artistPicker
    case recentlyPlayed
    case stats

    // Settings
    case settings
    case settingsCategory(SettingsCategory)
    case paletteStyle
    case experimental
    case artistSettings
    /// Blocked artists (iOS-first, 2026-10-18): a page of Settings › Library & storage. The Gestures page is gone: its
    /// switches sit in Settings › Gestures & haptics.
    case blockedArtists
    /// Listening history (spec B2): Settings › Library & storage › Import from a file, and Home's one-time card.
    case listeningHistory
    /// Ask Taizo's taste changes (Settings › Library & storage › Listening history): the list, with Remove and Clear all.
    case tasteChanges
    case delimiterConfig
    case wordDelimiterConfig
    case equalizer
    /// Transition rules (Android `edit_transition?playlistId=`), global when `nil`.
    case editTransition(playlistId: String?)
    case deviceCapabilities
    case about
    case openSourceLicenses
    case easterEgg
    case quickFill
    case diagnostics
    /// Settings › Developer mode › Brain data (docs/brain-spec.md, 3.7, stage 2b): the genre atlas, what is known about the
    /// listener's tracks and each open-data source with its switch.
    case brainData
    /// Your sound (docs/brain-spec.md, 8.6, stage 3): Settings › Library & storage › Listening history, and the page of a genre
    /// reached from it (8.7).
    case yourSound
    case genrePage(atlasId: Int)
    /// Cloud Studio (iOS-first, design §7.2): Settings › Sing › Cloud processing, and its queue.
    case cloudProcessing
    case cloudQueue
    /// Song Tap diagnostics (Developer mode, Settings › Song Tap): the live numbers behind the tap detector.
    case songTapDiagnostics
    /// Ring code diagnostics (Developer mode, Settings › Song Tap): the scanner's picture and numbers, and the code at this phone's colour.
    case ringCodeDiagnostics

    // Accounts
    case accounts
    case spotifyDashboard
    case spotifyBrowse(query: String)
    case youTubeLogin
    /// The YouTube playback test (Android: the Spotify dashboard's "Test playback" card).
    case playbackDiagnostics

    /// Android hides the bottom bar on almost every pushed screen (`routesWithHiddenNavigationBar` in
    /// MainActivity); the iOS shell does the same for every pushed route. The mini player stays.
    var hidesNavigationBar: Bool { true }

    /// A stable identifier (UI tests, logs).
    var screenID: String {
        switch self {
        case .albumDetail: "albumDetail"
        case .artistDetail: "artistDetail"
        case .genreDetail: "genreDetail"
        case .playlistDetail: "playlistDetail"
        case .playlistEditor: "playlistEditor"
        case .dailyMix: "dailyMix"
        case .yourMix: "yourMix"
        case .mixDetail: "mixDetail"
        case .artistPicker: "artistPicker"
        case .recentlyPlayed: "recentlyPlayed"
        case .stats: "stats"
        case .settings: "settings"
        case .settingsCategory(let c): "settingsCategory.\(c.rawValue)"
        case .paletteStyle: "paletteStyle"
        case .experimental: "experimental"
        case .artistSettings: "artistSettings"
        case .blockedArtists: "blockedArtists"
        case .listeningHistory: "listeningHistory"
        case .tasteChanges: "tasteChanges"
        case .delimiterConfig: "delimiterConfig"
        case .wordDelimiterConfig: "wordDelimiterConfig"
        case .equalizer: "equalizer"
        case .editTransition: "editTransition"
        case .deviceCapabilities: "deviceCapabilities"
        case .about: "about"
        case .openSourceLicenses: "openSourceLicenses"
        case .easterEgg: "easterEgg"
        case .quickFill: "quickFill"
        case .diagnostics: "diagnostics"
        case .brainData: "brainData"
        case .yourSound: "yourSound"
        case .genrePage: "genrePage"
        case .cloudProcessing: "cloudProcessing"
        case .cloudQueue: "cloudQueue"
        case .songTapDiagnostics: "songTapDiagnostics"
        case .ringCodeDiagnostics: "ringCodeDiagnostics"
        case .accounts: "accounts"
        case .spotifyDashboard: "spotifyDashboard"
        case .spotifyBrowse: "spotifyBrowse"
        case .youTubeLogin: "youTubeLogin"
        case .playbackDiagnostics: "playbackDiagnostics"
        }
    }
}

/// A bottom sheet (Android `ModalBottomSheet`s): presented with the system sheet, PixlAudio's layout inside.
nonisolated enum AppSheet: Hashable, Sendable, Identifiable {
    case queue
    case songInfo(songId: String)
    case sleepTimer
    case lyricsOptions(songId: String)
    case changelog
    case betaInfo
    case jobs
    /// Stage 8: "AirPlay & devices" from the player's output pill (Android `CastBottomSheet`).
    case devices
    /// Stage 8: "Pick an Artist" from the player's artist line (Android `PlayerArtistPickerBottomSheet`).
    case artistPicker(songId: String)

    /// Stage 13: the AI playlist sheet (Android `AiPlaylistSheet`, Daily Mix's sparkle button).
    case aiPlaylist
    /// Stage 13: the TAIS DJ chat (Android `TaisChatSheet`), Ask Taizo since 2026-10-23 — from Home's sparkles button,
    /// the player's sparkles circle, Settings › AI features and Experimental.
    case taisChat
    /// Spatial audio (2026-11-11, cloud audio spec 6.5): the profiles and the playing song's status line, from the full
    /// player's button (album colours) or from Settings › Playback › Sound (the app's).
    case spatialAudio(fromPlayer: Bool)
    /// The music brain (docs/brain-spec.md, 8.9): the promises the picks keep, the Autoplay switch, Taste changes.
    /// The queue and "Why this song" present it themselves, over their own sheet.
    case howPicksWork
    /// The music brain (docs/brain-spec.md, 8.8): the sheet behind a pick's reason line. The queue presents it itself.
    case whyThisSong(songId: String, whyKey: String, whyArg: String)
    /// Endless Listening, "Ask the host" (Ask Taizo in host mode), from the player. The queue presents it itself, over its own sheet.
    case askHost

    var id: String {
        switch self {
        case .queue: "queue"
        case .songInfo(let id): "songInfo.\(id)"
        case .sleepTimer: "sleepTimer"
        case .lyricsOptions(let id): "lyricsOptions.\(id)"
        case .changelog: "changelog"
        case .betaInfo: "betaInfo"
        case .jobs: "jobs"
        case .devices: "devices"
        case .artistPicker(let id): "artistPicker.\(id)"
        case .aiPlaylist: "aiPlaylist"
        case .taisChat: "taisChat"
        case .spatialAudio(let fromPlayer): fromPlayer ? "spatialAudio.player" : "spatialAudio.settings"
        case .howPicksWork: "howPicksWork"
        case .whyThisSong(let id, _, _): "whyThisSong.\(id)"
        case .askHost: "askHost"
        }
    }
}

/// A full-screen presentation (the expanded player sheet, the karaoke lyrics, the sync editor, first-run setup).
/// `.nowPlaying` is a request: the player sheet (stage 8, `PlayerSheetHost`) takes it and expands in place.
nonisolated enum AppCover: Hashable, Sendable, Identifiable {
    case nowPlaying
    case lyrics
    /// The sync editor straight from launch (`-screen lyricsSync` UI tests). The app presents the editor from inside
    /// the lyrics screen and Edit song instead (`LyricsSyncRequest`), never by swapping the root cover.
    case lyricsSync(songId: String)
    case setup
    /// Stage 8: "Edit song" (Android `EditSongSheet`, a full-screen dialog).
    case editSong(songId: String)

    /// Stage 13: AI Playlist Lab (Android `CreateAiPlaylistDialog`, a full-screen dialog).
    case aiPlaylistLab

    /// Stage 15: the restore and export flows of Settings › Backup & Restore, presented from the root.
    case backupImport
    case backupExport
    /// Endless Listening's three-page introduction (first open of its card, the card's menu, Settings).
    case endlessIntro
    /// Song Tap (2026-11-20, Android `Screen.SongTap`): send the song that is playing to a phone nearby, or take one.
    case songTap
    /// Listen Party (2026-12-27, Android `Screen.ListenParty`): host one, or join one nearby.
    case listenParty
    /// Cover Flow (2026-12-03, Android `Screen.CoverFlow`): the iPod-style carousel and shuffle, from Library's header
    /// button or by turning the phone on Library (`rotated`: then turning it back closes it).
    case coverFlow(rotated: Bool)

    var id: String {
        switch self {
        case .nowPlaying: "nowPlaying"
        case .lyrics: "lyrics"
        case .lyricsSync(let id): "lyricsSync.\(id)"
        case .setup: "setup"
        case .editSong(let id): "editSong.\(id)"
        case .aiPlaylistLab: "aiPlaylistLab"
        case .backupImport: "backupImport"
        case .backupExport: "backupExport"
        case .endlessIntro: "endlessIntro"
        case .songTap: "songTap"
        case .listenParty: "listenParty"
        case .coverFlow: "coverFlow"
        }
    }

    var isCoverFlow: Bool {
        if case .coverFlow = self { return true }
        return false
    }
}
