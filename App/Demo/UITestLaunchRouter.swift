import Foundation
import SwiftUI

/// Every screen reachable straight from launch arguments (`-screen <id>`), for UI and screenshot tests. One case
/// per `AppRoute`, `AppSheet` and `AppCover`, plus the tab roots and shell states. Ids are stable — tests use them.
nonisolated enum DemoScreen: String, Sendable, CaseIterable {
    // Tab roots and shell states
    case home
    case search
    case searchResults
    case library
    /// Library with a vivid song playing, so the album-tinted mini player shows.
    case miniPlayer
    /// A pushed screen: bottom bar hidden, mini player alone at the bottom (32 pt corners).
    case miniPlayerAlone

    // Pushed routes
    case albumDetail, artistDetail, genreDetail, playlistDetail, playlistEditor
    case dailyMix, yourMix, recentlyPlayed, stats
    case settings
    case settingsLibrary = "settingsCategory.library"
    case settingsAppearance = "settingsCategory.appearance"
    case settingsPlayback = "settingsCategory.playback"
    case settingsEqualizer = "settingsCategory.equalizer"
    case settingsBehavior = "settingsCategory.behavior"
    case settingsLyrics = "settingsCategory.lyrics"
    case settingsSing = "settingsCategory.sing"
    case settingsSongTap = "settingsCategory.song_tap"
    case settingsListenParty = "settingsCategory.listen_party"
    case settingsAI = "settingsCategory.ai"
    /// AI features with a cloud assistant switched on (Gemini, the demo key): the optional "Cloud assistants" rows.
    case settingsAICloud = "settingsCategory.ai.cloud"
    /// AI features with "Use downloaded AI model" on and the model downloading (42 %).
    case settingsAILocalModel = "settingsCategory.ai.localModel"
    /// The same with the model downloaded (its size and Delete).
    case settingsAILocalModelReady = "settingsCategory.ai.localModelReady"
    /// The same after the download failed (no source, HTTP 404): the reason, "Try again" and "Delete download".
    case settingsAILocalModelFailed = "settingsCategory.ai.localModelFailed"
    case settingsBackupRestore = "settingsCategory.backup_restore"
    case settingsDeveloper = "settingsCategory.developer"
    case settingsDeviceCapabilities = "settingsCategory.device_capabilities"
    case settingsAbout = "settingsCategory.about"
    case paletteStyle, experimental, artistSettings, delimiterConfig, wordDelimiterConfig, equalizer, editTransition
    case deviceCapabilities, about, openSourceLicenses, easterEgg, quickFill, diagnostics
    /// Settings › Developer mode › Brain data (stage 2b): the atlas, what is known and each source, with demo counts.
    case brainData
    case accounts, spotifyDashboard, spotifyBrowse, youTubeLogin
    // Stage 11: YouTube sign-in states and the playback test
    case youTubeLoginCode, youTubeLoginCookie, youTubeLoginSignedIn, playbackDiagnostics, playbackDiagnosticsFailed
    /// Streaming speed (R12): the playback test with the Stream start timings card open (demo starts).
    case playbackDiagnosticsTimings

    // Sheets
    case queue, songInfo, sleepTimer, lyricsOptions, changelog, betaInfo, jobs
    // Active jobs (Home button + sheet): `jobs` shows the running fixture, `jobs.none` an empty sheet, `jobs.mixed` the
    // running rows plus what finished and what failed; `home.jobs` is Home with the button showing (`ActiveJobsDemo`);
    // `jobs.failed` is a few running rows and six finished ones, most of them failed, with Retry, Dismiss, Clear
    // finished and Cancel all.
    case homeJobs = "home.jobs", jobsNone = "jobs.none", jobsMixed = "jobs.mixed", jobsFailed = "jobs.failed"
    // Crash protection (2026-10-10): `home.safeMode` is Home after the app closed unexpectedly (the banner), and
    // `jobs.interrupted` the sheet with what was interrupted (Retry, Dismiss) next to what still runs.
    case homeSafeMode = "home.safeMode", jobsInterrupted = "jobs.interrupted"

    // Full-screen covers
    case nowPlaying, lyrics, lyricsSync, setup

    // Stage 7a: Library tabs, sheets and selection; playlist and genre detail states
    case libraryAlbums, libraryAlbumsList, libraryArtists, libraryPlaylists, libraryLiked
    /// Library > Albums in Cover Flow mode (2026-12-04): the carousel inline under the tab pill.
    case libraryAlbumsCoverFlow
    case librarySelection, librarySort, libraryReorderTabs, libraryMultiSelection, libraryCreatePlaylist
    case libraryAddToPlaylist, songOptionsInfo
    /// The creation sheet when the selected on-device model can't answer (its system switch is off).
    case libraryCreatePlaylistOnDeviceOff = "libraryCreatePlaylist.onDeviceOff"
    /// Library Navigation › Compact pill & grid (final review).
    case libraryCompactNav
    case playlistEdit, playlistAddSongs, playlistOptions, playlistReorder, genreSort
    // 2026-10-18 features: Find in playlist (open with a query / no matches), a playlist with a blocked artist, the
    // Blocked artists settings page (the gestures are switches of Settings › Gestures & haptics, `settingsBehavior`).
    case playlistFind, playlistFindEmpty, playlistBlocked, blockedArtists, blockedArtistsEmpty
    /// Listening history import (spec B2): the screen with a few demo imported plays.
    case listeningHistory
    /// Ask Taizo's taste changes: a few demo changes / none.
    case tasteChanges, tasteChangesEmpty

    // Stage 8: the player's sheets (presented over the expanded player) and the song editor
    case devices, artistPicker, editSong

    // Glass expansion (2026-10-07): the queue's Save as playlist cover (opened by the queue once it's up) and the
    // genre page's Quick Fill cover (opened by the page), for their floating glass bars
    case queueSaveAsPlaylist = "queue.saveAsPlaylist"
    case genreQuickFill = "genre.quickFill"

    // Spotify Connect output: the devices sheet on its DEVICES page with demo devices (idle, playing on the Echo,
    // linked before Connect's scopes, no devices), and the "Playing on" chip in the full and the mini player
    case devicesSpotifyConnect = "devices.spotifyConnect"
    case devicesSpotifyPlaying = "devices.spotifyPlaying"
    case devicesSpotifyReconnect = "devices.spotifyReconnect"
    case devicesSpotifyEmpty = "devices.spotifyEmpty"
    case nowPlayingSpotifyConnect = "nowPlaying.spotifyConnect"
    case miniPlayerSpotifyConnect = "miniPlayer.spotifyConnect"
    /// The full player playing to Bluetooth headphones ("AirPods Pro", `AudioRouteMonitor`'s demo route): the output
    /// pill shows the device's name (the simulator itself always plays to its speaker).
    case nowPlayingBluetooth = "nowPlaying.bluetooth"
    /// The sync editor opened while the Echo plays: it refuses with "Syncing only works on this iPhone…" and Close.
    case lyricsSyncSpotifyConnect = "lyricsSync.spotifyConnect"
    /// Connect volume buttons (2026-10-07): PixlAudio's volume pop-up after one press up on the Echo, over the full
    /// player and over the lyrics screen (a cover shows its own copy), pinned for the screenshot; and the Equalizer,
    /// whose volume card shows the Echo's volume while it plays.
    case nowPlayingSpotifyVolumeHUD = "nowPlaying.spotifyVolumeHUD"
    case lyricsSpotifyVolumeHUD = "lyrics.spotifyVolumeHUD"
    case equalizerSpotifyConnect = "equalizer.spotifyConnect"

    // Stage 12: account screens signed in with demo data (plain ids are signed out), dashboard with a playback test
    // report, browse drill-downs (search results, an artist, an album)
    case accountsSignedIn = "accounts.signedIn"
    case spotifyDashboardSignedIn = "spotifyDashboard.signedIn"
    case spotifyDashboardTested = "spotifyDashboard.tested"
    case spotifyBrowseResults = "spotifyBrowse.results"
    case spotifyBrowseArtist = "spotifyBrowse.artist"
    case spotifyBrowseAlbum = "spotifyBrowse.album"

    // Stage 13: AI playlist sheet (from Daily Mix), TAIS DJ chat (empty, and a scripted conversation), AI Playlist Lab
    case aiPlaylist, taisChat, taisChatConversation, aiPlaylistLab
    /// Song Tap (2026-11-20): the full-screen surface, switched off (the turn-on card).
    case songTap
    /// Listen Party (2026-12-27): a party nearby to join, hosting with three phones and one asking, being a guest, and after the end.
    case listenParty
    case listenPartyHost = "listenParty.host"
    case listenPartyGuest = "listenParty.guest"
    case listenPartyEnded = "listenParty.ended"
    case listenPartyInvited = "listenParty.invited"
    /// Redesign batch 3: Endless Listening's introduction (a cover). The station itself plays in the normal player (2026-12-03).
    case endlessIntro
    /// Cover Flow full screen (2026-12-03; since 2026-12-04 opened by turning the phone on Library > Albums): the
    /// carousel on the demo albums (a cover).
    case coverFlow
    /// Ask Taizo with the scripted Claude (`DemoClaudeClient`, 2026-10-23): a streamed answer citing a page, then a
    /// 60-song playlist waiting for its Confirm tap.
    case taisChatCloud

    // Stage 15: the setup pages (cover `setup` opened on a page) and the backup restore steps (cover `backupImport`)
    case setupBackup, setupTheme, setupLibraryLayout, setupSpotify, setupFinish
    case backupRestorePlan, backupImportReport

    // Stage 14: TAIS Studio — Experimental's "Make an instrumental" card and on-device models panel, the song sheet's card,
    // and the lyrics screen's instrumental UI (`TaisDemo` sets the job / model states)
    case taisStudio = "tais.studio", taisModels = "tais.models", taisSongSheet = "tais.songSheet"
    case taisInstrumental = "tais.instrumental", taisInstrumentalRendering = "tais.instrumentalRendering"
    case taisInstrumentalActive = "tais.instrumentalActive"
    // Sing's in-flight states on the lyrics screen (`TaisDemo`): the cloud making the instrumental, the cloud waiting
    // for Wi-Fi, and the switch waiting for a gap between sung words
    case taisSingPreparingCloud = "tais.singPreparingCloud", taisSingWaitingForWiFi = "tais.singWaitingForWiFi"
    case taisSingWaitingGap = "tais.singWaitingGap"

    // Cloud Studio (iOS-first): Cloud processing filled in with a passed Test connection and the queue in every state
    // (`CloudDemo`, no network); `cloud.settings.builtin` is the same screen in a build with PixlAudio's built-in
    // cloud keys (2026-10-08: no fields, "Use my own keys")
    case cloudSettings = "cloud.settings", cloudQueue = "cloud.queue"
    case cloudSettingsBuiltIn = "cloud.settings.builtin"

    // Spatial audio (2026-11-11, `SpatialDemo`): the sheet over the full player with Studio on the phone and the cloud
    // version on its way (`spatialAudio`), then one screen per status line of spec 6.5 and Off; the full player with a
    // profile on and held back (headphones only); Settings › Playback with Spatial's rows and demo numbers. The lines that
    // need cloud renders on also need `-cloud_studio_enabled YES` (see `SpatialDemo`).
    case spatialAudio
    case spatialAudioOff = "spatialAudio.off"
    case spatialAudioWaitingForWifi = "spatialAudio.waitingForWifi"
    case spatialAudioCloudLimit = "spatialAudio.cloudLimit"
    case spatialAudioGettingCloudVersion = "spatialAudio.gettingCloudVersion"
    case spatialAudioCloudVersion = "spatialAudio.cloudVersion"
    case spatialAudioOnPhoneOnly = "spatialAudio.onPhoneOnly"
    case spatialAudioCloudFailed = "spatialAudio.cloudFailed"
    case spatialAudioHeadphonesOnly = "spatialAudio.headphonesOnly"
    case spatialAudioPausedForSing = "spatialAudio.pausedForSing"
    case nowPlayingSpatial = "nowPlaying.spatial"
    case nowPlayingSpatialHeld = "nowPlaying.spatialHeld"
    case settingsPlaybackSpatial = "settingsCategory.playback.spatial"

    // The music brain (stage 1, docs/brain-spec.md 8.8 and 8.9): "How picks work", and "Why this song" for the first
    // demo song with a radio reason
    case howPicksWork, whyThisSong

    /// The accessibility identifier present once the screen is up (`screen.<id>`).
    var readyIdentifier: String {
        switch self {
        case .home: return "screen.home"
        case .search, .searchResults: return "screen.search"
        case .library, .miniPlayer, .miniPlayerSpotifyConnect: return "screen.library"
        case .libraryAlbums, .libraryAlbumsList, .libraryAlbumsCoverFlow, .libraryArtists, .libraryPlaylists, .libraryLiked,
             .librarySelection, .librarySort, .libraryReorderTabs, .libraryMultiSelection, .libraryCreatePlaylist,
             .libraryAddToPlaylist, .libraryCompactNav, .libraryCreatePlaylistOnDeviceOff:
            return "screen.library"
        case .songOptionsInfo: return "screen.songInfo"
        case .miniPlayerAlone: return "screen.albumDetail"
        case .aiPlaylist: return "screen.aiPlaylist"
        case .taisChat, .taisChatConversation, .taisChatCloud: return "screen.taisChat"
        case .aiPlaylistLab: return "screen.aiPlaylistLab"
        default:
            if let route { return "screen.\(route.screenID)" }
            if let sheet { return "screen.\(sheet.id.split(separator: ".").first ?? "")" }
            if let cover { return "screen.\(cover.id.split(separator: ".").first ?? "")" }
            return "screen.home"
        }
    }

    /// The route this screen pushes (on the tab that owns it), if any.
    var route: AppRoute? {
        let demo = DemoLibrary.snapshot
        switch self {
        case .home, .homeJobs, .homeSafeMode, .jobsNone, .jobsMixed, .jobsFailed, .jobsInterrupted, .search, .searchResults, .library, .miniPlayer,
             .miniPlayerSpotifyConnect:
            return nil
        case .devicesSpotifyConnect, .devicesSpotifyPlaying, .devicesSpotifyReconnect, .devicesSpotifyEmpty,
             .nowPlayingSpotifyConnect, .nowPlayingBluetooth, .lyricsSyncSpotifyConnect,
             .nowPlayingSpotifyVolumeHUD, .lyricsSpotifyVolumeHUD:
            return nil
        case .equalizerSpotifyConnect: return .equalizer
        case .libraryAlbums, .libraryAlbumsList, .libraryAlbumsCoverFlow, .libraryArtists, .libraryPlaylists, .libraryLiked,
             .librarySelection, .librarySort, .libraryReorderTabs, .libraryMultiSelection, .libraryCreatePlaylist,
             .libraryAddToPlaylist, .songOptionsInfo, .libraryCompactNav, .libraryCreatePlaylistOnDeviceOff:
            return nil
        case .playlistEdit: return .playlistEditor(playlistId: demo.playlists.first?.id)
        case .playlistAddSongs, .playlistOptions, .playlistReorder, .playlistFind, .playlistFindEmpty, .playlistBlocked:
            return .playlistDetail(playlistId: demo.playlists.first?.id ?? "")
        case .genreSort, .genreQuickFill: return .genreDetail(genreId: "Indie")
        case .miniPlayerAlone, .albumDetail: return .albumDetail(albumId: demo.albums.first?.id ?? 1)
        case .artistDetail: return .artistDetail(artistId: demo.artists.first?.id ?? 1)
        case .genreDetail: return .genreDetail(genreId: "Indie")
        case .playlistDetail: return .playlistDetail(playlistId: demo.playlists.first?.id ?? "")
        case .playlistEditor: return .playlistEditor(playlistId: nil)
        case .dailyMix: return .dailyMix
        case .yourMix: return .yourMix
        case .recentlyPlayed: return .recentlyPlayed
        case .stats: return .stats
        case .settings: return .settings
        case .settingsLibrary: return .settingsCategory(.library)
        case .settingsAppearance: return .settingsCategory(.appearance)
        case .settingsPlayback: return .settingsCategory(.playback)
        case .settingsEqualizer: return .settingsCategory(.equalizer)
        case .settingsBehavior: return .settingsCategory(.behavior)
        case .settingsLyrics: return .settingsCategory(.lyrics)
        case .settingsSing: return .settingsCategory(.sing)
        case .settingsSongTap: return .settingsCategory(.songTap)
        case .settingsListenParty: return .settingsCategory(.listenParty)
        case .settingsAI, .settingsAICloud, .settingsAILocalModel, .settingsAILocalModelReady,
             .settingsAILocalModelFailed:
            return .settingsCategory(.ai)
        case .settingsBackupRestore: return .settingsCategory(.backupRestore)
        case .settingsDeveloper: return .settingsCategory(.developer)
        case .settingsDeviceCapabilities: return .settingsCategory(.deviceCapabilities)
        case .settingsAbout: return .settingsCategory(.about)
        case .paletteStyle: return .paletteStyle
        case .experimental: return .experimental
        case .artistSettings: return .artistSettings
        case .blockedArtists, .blockedArtistsEmpty: return .blockedArtists
        case .listeningHistory: return .listeningHistory
        case .tasteChanges, .tasteChangesEmpty: return .tasteChanges
        case .delimiterConfig: return .delimiterConfig
        case .wordDelimiterConfig: return .wordDelimiterConfig
        case .equalizer: return .equalizer
        case .editTransition: return .editTransition(playlistId: nil)
        case .deviceCapabilities: return .deviceCapabilities
        case .about: return .about
        case .openSourceLicenses: return .openSourceLicenses
        case .easterEgg: return .easterEgg
        case .quickFill: return .quickFill
        case .diagnostics: return .diagnostics
        case .brainData: return .brainData
        case .accounts, .accountsSignedIn: return .accounts
        case .spotifyDashboard, .spotifyDashboardSignedIn, .spotifyDashboardTested: return .spotifyDashboard
        case .spotifyBrowseResults: return .spotifyBrowse(query: "Luma")
        case .spotifyBrowseArtist, .spotifyBrowseAlbum: return .spotifyBrowse(query: "")
        case .spotifyBrowse: return .spotifyBrowse(query: "")
        case .youTubeLogin, .youTubeLoginCode, .youTubeLoginCookie, .youTubeLoginSignedIn: return .youTubeLogin
        case .playbackDiagnostics, .playbackDiagnosticsFailed, .playbackDiagnosticsTimings: return .playbackDiagnostics
        case .queue, .songInfo, .sleepTimer, .lyricsOptions, .changelog, .betaInfo, .jobs,
             .nowPlaying, .lyrics, .lyricsSync, .setup, .devices, .artistPicker, .editSong, .queueSaveAsPlaylist:
            return nil
        case .aiPlaylist, .taisChat, .taisChatConversation, .taisChatCloud, .aiPlaylistLab: return nil
        case .setupBackup, .setupTheme, .setupLibraryLayout, .setupSpotify, .setupFinish:
            return nil
        // A full-screen cover: nothing needs to be pushed underneath (one destination per demo screen).
        case .backupRestorePlan, .backupImportReport: return nil
        case .taisStudio, .taisModels: return .experimental
        case .cloudSettings, .cloudSettingsBuiltIn: return .cloudProcessing
        case .cloudQueue: return .cloudQueue
        case .taisSongSheet, .taisInstrumental, .taisInstrumentalRendering, .taisInstrumentalActive,
             .taisSingPreparingCloud, .taisSingWaitingForWiFi, .taisSingWaitingGap:
            return nil
        case .spatialAudio, .spatialAudioOff, .spatialAudioWaitingForWifi, .spatialAudioCloudLimit,
             .spatialAudioGettingCloudVersion, .spatialAudioCloudVersion, .spatialAudioOnPhoneOnly,
             .spatialAudioCloudFailed, .spatialAudioHeadphonesOnly, .spatialAudioPausedForSing,
             .nowPlayingSpatial, .nowPlayingSpatialHeld:
            return nil
        case .settingsPlaybackSpatial: return .settingsCategory(.playback)
        case .howPicksWork, .whyThisSong: return nil
        case .songTap: return nil
        case .listenParty, .listenPartyHost, .listenPartyGuest, .listenPartyEnded, .listenPartyInvited: return nil
        case .endlessIntro: return nil
        case .coverFlow: return nil
        }
    }

    /// The tab whose stack holds `route` (settings and home screens from Home, details from Library).
    var tab: RootTab {
        switch self {
        case .search, .searchResults: .search
        case .library, .miniPlayer, .miniPlayerAlone, .albumDetail, .artistDetail, .genreDetail, .playlistDetail,
             .playlistEditor, .miniPlayerSpotifyConnect:
            .library
        case .libraryAlbums, .libraryAlbumsList, .libraryAlbumsCoverFlow, .libraryArtists, .libraryPlaylists, .libraryLiked,
             .librarySelection, .librarySort, .libraryReorderTabs, .libraryMultiSelection, .libraryCreatePlaylist,
             .libraryAddToPlaylist, .songOptionsInfo, .playlistEdit, .playlistAddSongs, .playlistOptions,
             .playlistReorder, .genreSort, .libraryCompactNav, .libraryCreatePlaylistOnDeviceOff, .genreQuickFill,
             .playlistFind, .playlistFindEmpty, .playlistBlocked:
            .library
        default: .home
        }
    }

    var sheet: AppSheet? {
        let songId = DemoLibrary.songs.first?.id ?? ""
        switch self {
        case .queue, .queueSaveAsPlaylist: return .queue
        case .songInfo, .songOptionsInfo, .taisSongSheet: return .songInfo(songId: songId)
        case .sleepTimer: return .sleepTimer
        case .lyricsOptions: return .lyricsOptions(songId: songId)
        case .changelog: return .changelog
        case .betaInfo: return .betaInfo
        case .jobs, .jobsNone, .jobsMixed, .jobsFailed, .jobsInterrupted: return .jobs
        case .devices, .devicesSpotifyConnect, .devicesSpotifyPlaying, .devicesSpotifyReconnect, .devicesSpotifyEmpty:
            return .devices
        case .artistPicker: return .artistPicker(songId: DemoLibrary.songs[DemoLibrary.featuredSongIndex].id)
        case .aiPlaylist: return .aiPlaylist
        case .taisChat, .taisChatConversation, .taisChatCloud: return .taisChat
        case .spatialAudio, .spatialAudioOff, .spatialAudioWaitingForWifi, .spatialAudioCloudLimit,
             .spatialAudioGettingCloudVersion, .spatialAudioCloudVersion, .spatialAudioOnPhoneOnly,
             .spatialAudioCloudFailed, .spatialAudioHeadphonesOnly, .spatialAudioPausedForSing:
            return .spatialAudio(fromPlayer: true)
        case .howPicksWork: return .howPicksWork
        case .whyThisSong:
            return .whyThisSong(songId: songId, whyKey: "radio_fans", whyArg: DemoLibrary.songs.first?.artist ?? "")
        default: return nil
        }
    }

    /// Stage 8: the player's sheets open over the expanded player, as on Android (`AppEnvironment` expands it).
    var opensOverPlayer: Bool {
        switch self {
        case .queue, .queueSaveAsPlaylist, .sleepTimer, .devices, .artistPicker: true
        case .devicesSpotifyConnect, .devicesSpotifyPlaying, .devicesSpotifyReconnect, .devicesSpotifyEmpty: true
        case .spatialAudio, .spatialAudioOff, .spatialAudioWaitingForWifi, .spatialAudioCloudLimit,
             .spatialAudioGettingCloudVersion, .spatialAudioCloudVersion, .spatialAudioOnPhoneOnly,
             .spatialAudioCloudFailed, .spatialAudioHeadphonesOnly, .spatialAudioPausedForSing:
            true
        default: false
        }
    }

    /// The devices sheet opens on its DEVICES page (where the Spotify Connect section is).
    var opensDevicesList: Bool {
        switch self {
        case .devicesSpotifyConnect, .devicesSpotifyPlaying, .devicesSpotifyReconnect, .devicesSpotifyEmpty: true
        default: false
        }
    }

    /// A demo Spotify Connect session plays on the Echo ("Playing on Kitchen Echo Show").
    var startsSpotifyConnectSession: Bool {
        switch self {
        case .devicesSpotifyPlaying, .nowPlayingSpotifyConnect, .miniPlayerSpotifyConnect, .lyricsSyncSpotifyConnect: true
        case .nowPlayingSpotifyVolumeHUD, .lyricsSpotifyVolumeHUD, .equalizerSpotifyConnect: true
        default: false
        }
    }

    /// The Connect volume pop-up shows, pinned (`SpotifyConnectController.startDemoSessionIfNeeded`).
    var showsSpotifyVolumeHUD: Bool {
        self == .nowPlayingSpotifyVolumeHUD || self == .lyricsSpotifyVolumeHUD
    }

    var cover: AppCover? {
        switch self {
        case .nowPlaying, .nowPlayingSpotifyConnect, .nowPlayingBluetooth, .nowPlayingSpotifyVolumeHUD: .nowPlaying
        case .nowPlayingSpatial, .nowPlayingSpatialHeld: .nowPlaying
        case .editSong: .editSong(songId: DemoLibrary.songs.first?.id ?? "")
        case .lyrics, .taisInstrumental, .taisInstrumentalRendering, .taisInstrumentalActive, .lyricsSpotifyVolumeHUD,
             .taisSingPreparingCloud, .taisSingWaitingForWiFi, .taisSingWaitingGap:
            .lyrics
        case .lyricsSync, .lyricsSyncSpotifyConnect: .lyricsSync(songId: DemoLibrary.songs.first?.id ?? "")
        case .setup, .setupBackup, .setupTheme, .setupLibraryLayout, .setupSpotify,
             .setupFinish:
            .setup
        case .aiPlaylistLab: .aiPlaylistLab
        case .songTap: .songTap
        case .listenParty, .listenPartyHost, .listenPartyGuest, .listenPartyEnded, .listenPartyInvited: .listenParty
        case .endlessIntro: .endlessIntro
        case .coverFlow: .coverFlow(rotated: false)
        case .backupRestorePlan, .backupImportReport: .backupImport
        default: nil
        }
    }
}

/// Parsed launch arguments.
///
///     -uiTest                      demo data, in-memory store, no side effects (no audio, no network)
///     -screen <DemoScreen>         route straight to a screen
///     -appearance light|dark       force the colour scheme
///     -searchQuery <text>          prefill the search query (searchResults uses a default)
///     -song <index>                the demo song that is current (default 0; miniPlayer uses a vivid one)
///     -paused                      start paused (default: playing)
///     -noSong                      nothing playing (no mini player)
///     -demoScale <n>               repeat the demo library n times (performance tests: a library of real size)
///     -accent RRGGBB               UI tests only: start with this accent colour (Settings › Appearance › Accent Color)
nonisolated struct LaunchConfiguration: Equatable, Sendable {
    nonisolated enum Appearance: String, Sendable {
        case system, light, dark
    }

    var isUITest: Bool
    var screen: DemoScreen?
    var appearance: Appearance
    var searchQuery: String?
    var songIndex: Int
    var startsPlaying: Bool
    var hasSong: Bool
    /// How many copies of the demo library to load (1 = the screenshot library).
    var demoScale: Int
    /// `-cloudFilter`: the song picker shows its LOCAL / CLOUD switch although the demo library has no streamed songs.
    var forcesCloudFilter: Bool
    /// `-accent RRGGBB` (UI tests only, `#` optional): the accent the ephemeral settings start with, for the accent
    /// screenshots. The raw value; `AppEnvironment` normalises it (and ignores anything unreadable).
    var accentHex: String?

    init(arguments: [String]) {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
                return nil
            }
            return arguments[index + 1]
        }
        isUITest = arguments.contains("-uiTest")
        screen = value(after: "-screen").flatMap(DemoScreen.init(rawValue:))
        appearance = value(after: "-appearance").flatMap(Appearance.init(rawValue:)) ?? .system
        searchQuery = value(after: "-searchQuery")
        let vivid = screen == .miniPlayer || screen == .miniPlayerAlone || screen == .miniPlayerSpotifyConnect
        let defaultSong = screen == .artistPicker ? DemoLibrary.featuredSongIndex
            : (vivid ? UITestLaunchRouter.vividSongIndex : 0)
        songIndex = value(after: "-song").flatMap(Int.init) ?? defaultSong
        startsPlaying = !arguments.contains("-paused")
        hasSong = !arguments.contains("-noSong")
        demoScale = min(max(value(after: "-demoScale").flatMap(Int.init) ?? 1, 1), 400)
        forcesCloudFilter = isUITest && arguments.contains("-cloudFilter")
        accentHex = isUITest ? value(after: "-accent") : nil
    }

    /// The configuration of this process.
    static let current = LaunchConfiguration(arguments: ProcessInfo.processInfo.arguments)

    var colorScheme: ColorScheme? {
        switch appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Maps a launch configuration to the shell's initial navigation state.
nonisolated enum UITestLaunchRouter {
    nonisolated struct InitialState: Equatable, Sendable {
        var tab: RootTab = .home
        var homePath: [AppRoute] = []
        var searchPath: [AppRoute] = []
        var libraryPath: [AppRoute] = []
        var sheet: AppSheet?
        var cover: AppCover?
        var searchText: String = ""
    }

    static let defaultSearchQuery = "Luma"
    /// A demo song whose generated art is strongly coloured (the album-tint screenshot).
    static let vividSongIndex = 2

    /// Settings screens open on top of Settings (and the account screens on top of Accounts), as when navigated.
    private static let underSettings: Set<String> = [
        "paletteStyle", "experimental", "artistSettings", "blockedArtists", "listeningHistory", "tasteChanges", "delimiterConfig",
        "wordDelimiterConfig", "equalizer",
        "editTransition", "deviceCapabilities", "about", "openSourceLicenses", "easterEgg", "quickFill",
        "diagnostics", "brainData", "accounts", "cloudProcessing", "cloudQueue",
    ]
    private static let underAccounts: Set<String> = ["spotifyDashboard", "spotifyBrowse", "youTubeLogin", "playbackDiagnostics"]

    static func initialState(for launch: LaunchConfiguration) -> InitialState {
        var state = InitialState()
        state.searchText = launch.searchQuery ?? ""
        guard let screen = launch.screen else { return state }
        state.tab = screen.tab
        if screen == .searchResults, state.searchText.isEmpty { state.searchText = defaultSearchQuery }
        if let route = screen.route {
            var path: [AppRoute] = []
            if case .settingsCategory = route { path.append(.settings) }
            if underSettings.contains(route.screenID) { path.append(.settings) }
            if underAccounts.contains(route.screenID) { path.append(contentsOf: [.settings, .accounts]) }
            path.append(route)
            switch screen.tab {
            case .home: state.homePath = path
            case .search: state.searchPath = path
            case .library: state.libraryPath = path
            }
        }
        state.sheet = screen.sheet
        state.cover = screen.cover
        return state
    }
}
