import Foundation
import Observation
import PixlAudioCore
import PixlLibrary
import PixlModel
import PixlNet

/// Android preference keys (`data/preferences/UserPreferencesRepository.kt` `PreferencesKeys`,
/// `ThemePreferencesRepository`, `EqualizerPreferencesRepository`, `AiPreferencesRepository`). The iOS app stores
/// the same keys in `UserDefaults` so an Android backup's preferences restore by name (PixlBackup
/// `PreferencesModule`). Add new keys here, never inline.
nonisolated enum PreferenceKeys {
    // Theme / appearance
    static let appThemeMode = "app_theme_mode"
    static let playerThemePreference = "player_theme_preference_v2"
    static let albumArtPaletteStyle = "album_art_palette_style_v1"
    static let albumArtColorAccuracy = "album_art_color_accuracy_v1"
    static let showScrollbar = "show_scrollbar"
    static let carouselStyle = "carousel_style"
    static let playerAmbientStyle = "player_ambient_style"
    /// Animated covers in the full player: `always` / `wifi_only` (default) / `off` (Android `live-canvas`).
    static let animatedCoversMode = "animated_covers_mode"
    static let albumArtQuality = "album_art_quality"
    static let albumArtCacheLimitMb = "album_art_cache_limit_mb"
    static let collagePattern = "collage_pattern"
    static let collageAutoRotate = "collage_auto_rotate"
    // Behaviour
    static let hapticsEnabled = "haptics_enabled"
    static let tapBackgroundClosesPlayer = "tap_background_closes_player"
    static let launchTab = "launch_tab"
    static let initialSetupDone = "initial_setup_done"
    static let appRebrandDialogShown = "app_rebrand_dialog_shown"
    // Playback
    static let keepPlayingInBackground = "keep_playing_in_background"
    static let isCrossfadeEnabled = "is_crossfade_enabled"
    static let crossfadeDuration = "crossfade_duration"
    static let globalTransitionSettings = "global_transition_settings_json"
    static let repeatMode = "repeat_mode"
    static let isShuffleOn = "is_shuffle_on"
    static let persistentShuffleEnabled = "persistent_shuffle_enabled"
    static let resumeOnHeadsetReconnect = "resume_on_headset_reconnect"
    static let showQueueHistory = "show_queue_history"
    static let playbackQueueSnapshot = "playback_queue_snapshot_v1"
    static let replayGainEnabled = "replaygain_enabled"
    static let replayGainUseAlbumGain = "replaygain_use_album_gain"
    static let pauseOnVolumeZero = "pause_on_volume_zero"
    static let audioQuality = "audio_quality"
    static let hiFiModeEnabled = "hi_fi_mode_enabled"
    static let automaticInstrumentals = "automatic_instrumentals"
    static let taisVocalAttenuation = "tais_vocal_attenuation"
    // Full player
    static let fullPlayerShowFileInfo = "full_player_show_file_info"
    // Library
    static let allowedDirectories = "allowed_directories"
    static let blockedDirectories = "blocked_directories"
    static let minSongDurationMs = "min_song_duration_ms"
    static let minTracksPerAlbum = "min_tracks_per_album"
    static let artistDelimiters = "artist_delimiters"
    static let artistWordDelimiters = "artist_word_delimiters"
    static let extractArtistsFromTitle = "extract_artists_from_title"
    static let groupByAlbumArtist = "group_by_album_artist"
    static let artistSettingsRescanRequired = "artist_settings_rescan_required"
    static let songsSortOption = "songs_sort_option"
    static let albumsSortOption = "albums_sort_option"
    static let artistsSortOption = "artists_sort_option"
    static let playlistsSortOption = "playlists_sort_option"
    static let foldersSortOption = "folders_sort_option"
    static let likedSongsSortOption = "liked_songs_sort_option"
    static let lastLibraryTabIndex = "last_library_tab_index"
    static let libraryTabsOrder = "library_tabs_order"
    static let libraryNavigationMode = "library_navigation_mode"
    static let isAlbumsListView = "is_albums_list_view"
    /// Albums in Cover Flow (wins over list / grid while on; list / grid is kept for when it is off).
    static let isAlbumsCoverFlow = "is_albums_cover_flow"
    static let isGenreGridView = "is_genre_grid_view"
    static let isFoldersPlaylistView = "is_folders_playlist_view"
    static let isFolderFilterActive = "is_folder_filter_active"
    static let hideLocalMedia = "hide_local_media"
    static let foldersSource = "folders_source"
    static let folderBackGestureNavigation = "folder_back_gesture_navigation"
    static let lastStorageFilter = "last_storage_filter"
    static let customGenres = "custom_genres"
    static let customGenreIcons = "custom_genre_icons"
    static let lastSyncTimestamp = "last_sync_timestamp"
    // Home
    static let dailyMixSongIds = "daily_mix_song_ids"
    static let yourMixSongIds = "your_mix_song_ids"
    static let lastDailyMixUpdate = "last_daily_mix_update"
    static let homeGreetingText = "home_greeting_text"
    static let homeGreetingDate = "home_greeting_date"
    /// The local day (epoch day) on which the listener refined Daily Mix with AI: the brain keeps its hands off that day's Daily Mix.
    static let aiDailyMixEpochDay = "home_ai_daily_mix_epoch_day"
    /// The setup page's "Import your listening history" was tapped: Home opens the import once (docs/brain-spec.md, 8.10).
    static let pendingHistoryImport = "home_pending_history_import"
    // Lyrics
    static let automaticLyrics = "automatic_lyrics"
    static let lyricsSourcePreference = "lyrics_source_preference"
    static let autoScanLrcFiles = "auto_scan_lrc_files"
    static let lyricsSyncOffsets = "lyrics_sync_offsets_json"
    static let lyricsTapOffsetSpeakerMs = "lyrics_tap_offset_speaker_ms"
    static let lyricsTapOffsetBluetoothMs = "lyrics_tap_offset_bluetooth_ms"
    static let lyricsSyncDefaultSpeed = "lyrics_sync_default_speed"
    static let lyricsSyncHaptics = "lyrics_sync_haptics"
    static let lyricsSyncIntroSeenCount = "lyrics_sync_intro_seen_count"
    static let immersiveLyricsEnabled = "immersive_lyrics_enabled"
    static let immersiveLyricsTimeout = "immersive_lyrics_timeout"
    static let animatedLyricsBlurEnabled = "animated_lyrics_blur_enabled"
    static let animatedLyricsBlurStrength = "animated_lyrics_blur_strength"
    // Equalizer
    static let equalizerEnabled = "equalizer_enabled"
    static let equalizerPreset = "equalizer_preset"
    static let equalizerCustomBands = "equalizer_custom_bands"
    static let bassBoostEnabled = "bass_boost_enabled"
    static let bassBoostStrength = "bass_boost_strength"
    static let virtualizerEnabled = "virtualizer_enabled"
    static let virtualizerStrength = "virtualizer_strength"
    static let loudnessEnhancerEnabled = "loudness_enhancer_enabled"
    static let loudnessEnhancerStrength = "loudness_enhancer_strength"
    static let equalizerViewMode = "equalizer_view_mode"
    static let customPresets = "custom_presets_json"
    static let pinnedPresets = "pinned_presets_json"
    // AI
    static let aiProvider = "ai_provider"
    static let aiTemperature = "ai_temperature"
    static let aiTopP = "ai_top_p"
    static let aiTopK = "ai_top_k"
    static let aiMaxTokens = "ai_max_tokens"
    static let safeTokenLimit = "safe_token_limit"
    // Developer
    static let advancedPerformanceDiagnosticsEnabled = "advanced_performance_diagnostics_enabled"
    /// Settings › Developer mode (the last switch of the main list): shows the Developer and Device capabilities
    /// rows and every category's "Advanced" block. Per device: `AndroidPreferenceCatalog.deviceState`, so backups
    /// neither export nor reset it.
    static let developerMode = "developer_mode_enabled"

    // Stage 7d (settings screens) — appended, Android names and types.
    static let disableBlurAllOver = "disable_blur_all_over"
    static let navBarStyle = "nav_bar_style"
    static let navBarCompactMode = "nav_bar_compact_mode"
    static let folderBackGestureNavigationKey = "folder_back_gesture_navigation"
    static let lyricsSourcePreferenceKey = "lyrics_source_preference"
    static let backupInfoDismissed = "backup_info_dismissed"
    static let advancedPerformanceDiagnosticsStartedAt = "advanced_performance_diagnostics_started_at_epoch_ms"
    static let advancedPerformanceDiagnosticsExpiresAt = "advanced_performance_diagnostics_expires_at_epoch_ms"
    static let bassBoostDismissed = "bass_boost_dismissed"
    static let virtualizerDismissed = "virtualizer_dismissed"
    static let loudnessDismissed = "loudness_dismissed"
    static let aiPresencePenalty = "ai_presence_penalty"
    static let aiFrequencyPenalty = "ai_frequency_penalty"
    static let aiSampleSize = "ai_sample_size"
    static let aiDigestMode = "ai_digest_mode"
    static let aiIncludeExtendedFields = "ai_include_extended_fields"
    /// iOS only (2026-10-07): the cloud assistant Settings › AI features › "Use a cloud assistant" switches back to.
    static let aiCloudProvider = "ai_cloud_provider"
    /// iOS only (2026-10-07): the one-time switch of key-less Gemini users to the on-device model has run.
    static let aiProviderMigrated = "ai_provider_migrated_v1"
    /// iOS only (2026-10-07, local AI phase 2): Settings › AI features › "Use downloaded AI model" (off by default).
    /// Not in backups: the model itself isn't either. The name must not end in `_model` (or another per-provider
    /// suffix): the backup catalogue treats such keys as portable AI settings, so it would export the switch and
    /// clear it on every restore.
    static let aiUseDownloadedModel = "ai_downloaded_model_enabled"
    /// Claude everywhere (2026-10-23): the monthly cap of the built-in Claude key in dollars (developer mode, $0–$200,
    /// default $50) and this month's spend (`ClaudeBudgetStore`). Per device, never in backups.
    static let aiClaudeMonthlyCap = "ai_claude_cap_usd"
    static let aiClaudeSpendMonth = "ai_claude_spend_month"
    static let aiClaudeSpendUnits = "ai_claude_spend_units"
    /// Per-provider AI keys (Android `AiPreferencesRepository.Keys.get…`): `<provider lowercased>_model` etc.
    /// API keys themselves live in the Keychain under `<provider lowercased>_api_key`.
    static func aiModel(_ providerName: String) -> String { "\(providerName.lowercased())_model" }
    static func aiSystemPrompt(_ providerName: String) -> String { "\(providerName.lowercased())_system_prompt" }
    static func aiBaseUrl(_ providerName: String) -> String { "\(providerName.lowercased())_base_url" }
    static func aiApiKeyAccount(_ providerName: String) -> String { "\(providerName.lowercased())_api_key" }
    static let fullPlayerDelayAlbum = "full_player_delay_album"
    static let fullPlayerDelayMetadata = "full_player_delay_metadata"
    static let fullPlayerDelayProgress = "full_player_delay_progress"
    static let fullPlayerDelayControls = "full_player_delay_controls"
    static let fullPlayerPlaceholders = "full_player_placeholders"
    static let fullPlayerPlaceholderTransparent = "full_player_placeholder_transparent"
    static let fullPlayerPlaceholdersOnClose = "full_player_placeholders_on_close"
    static let fullPlayerSwitchOnDragRelease = "full_player_switch_on_drag_release"
    static let fullPlayerDelayThreshold = "full_player_delay_threshold_percent"
    static let fullPlayerCloseThreshold = "full_player_close_threshold_percent"
    static let taisRoformerBaseUrl = "tais_roformer_base_url"
    static let taisRoformerApiName = "tais_roformer_api_name"
    static let taisRoformerApiKey = "tais_roformer_api_key"
    static let taisRoformerExtraArg = "tais_roformer_extra_arg"
    static let taisRoformerBackendType = "tais_roformer_backend_type"
    /// Android `MusicTasteRepository` (its own DataStore): learning, discovery, exploration fraction.
    static let musicLearningEnabled = "learning_enabled"
    static let musicDiscoveryEnabled = "discovery_enabled"
    static let musicExplorationFraction = "exploration_fraction"
    /// The music brain (docs/brain-spec.md, 7.1, 12.3): whether YouTube Music may be asked for related music. Off,
    /// Autoplay continues from the library alone. No Settings row yet (Android `brain_youtube_source_enabled`).
    static let brainYouTubeSourceEnabled = "brain_youtube_source_enabled"
    /// The music brain, stage 2a (Developer mode): which engine ranks Daily Mix and Your Mix (`BrainEngineChoice`: 0
    /// the old one, 1 the new one, the default), and whether the once-a-day background search for new music runs
    /// (default on; the remote config can switch it off too). Android `brain_engine` / `brain_refresh_enabled`.
    static let brainEngine = "brain_engine"
    static let brainRefreshEnabled = "brain_refresh_enabled"
    /// "Let Taizo help the engine" (docs/brain-spec.md, 9.4, stage 4): the optional weekly batch jobs, OFF by default. Android
    /// `brain_assist_help_enabled`.
    static let brainAssistHelpEnabled = "brain_assist_help_enabled"
    /// "Use my Spotify music to shape picks" (docs/brain-spec.md, 13.1), default on. Android `brain_spotify_shapes_picks`.
    static let brainSpotifyShapesPicks = "brain_spotify_shapes_picks"
    /// The off switch of one open-data source the brain reads (docs/brain-spec.md, 3.7; Settings › Developer mode › Brain
    /// data), by the host's key (`deezer`, `musicbrainz`, ...). Default on. Android `brain_source_<key>_enabled`.
    static func brainSourceEnabled(_ key: String) -> String { "brain_source_\(key)_enabled" }
    /// The music brain (docs/brain-spec.md, 8.3): the station the queue is (one line of text, `Station.encode`) and
    /// the Familiar / Blend / Discover switch (0, 1, 2). Android `brain_station` / `brain_novelty`.
    static let brainStation = "brain_station"
    static let brainNovelty = "brain_novelty"
    /// Endless Listening: its introduction was shown once, and the host's notes between songs (default on). Android
    /// `endless_intro_seen` / `endless_host_notes`.
    static let endlessIntroSeen = "endless_intro_seen"
    static let endlessHostNotes = "endless_host_notes"
    /// The host says its notes aloud (default off). Android `endless_spoken_notes`.
    static let endlessSpokenNotes = "endless_spoken_notes"
    /// iOS only (2026-10-26): the one-time switch of learning and discovery to on, run when their Settings screen
    /// (Music intelligence) was removed, so a switch an older build left off cannot stay off with nowhere to undo it.
    static let smartFeaturesOnMigrated = "smart_features_on_v1"
    // iOS-only (owner requests). Backed up by name through PixlBackup's `AndroidPreferenceCatalog.iosOnly`.
    /// Settings › Appearance › Accent Color: a `"#RRGGBB"` seed, `""` = PixlAudio's violet (owner request 2026-10-07).
    /// A string, not an Int: an ARGB above `Int32.max` would flip sign as an Android `int` on a round trip.
    static let accentColor = "accent_color_v1"
    /// Blocked artists (Settings › Library & storage › Blocked artists): a JSON array of `BlockedArtist`.
    static let blockedArtists = "blocked_artists_json"
    // Gestures (Settings › Gestures & haptics). All on by default.
    static let gesturePlayerArtworkSwipe = "gesture_player_artwork_swipe"
    static let gesturePlayerArtworkDoubleTapLike = "gesture_player_artwork_double_tap_like"
    static let gesturePlayerArtworkLongPress = "gesture_player_artwork_long_press"
    static let gestureMiniSwipeSkip = "gesture_mini_swipe_skip"
    static let gestureMiniSwipeUpOpen = "gesture_mini_swipe_up_open"
    static let gestureMiniLongPress = "gesture_mini_long_press"
    static let gestureListSwipeQueue = "gesture_list_swipe_queue"
    // Music Haptics (Settings › Gestures & haptics › Vibrate with the music). Off by default.
    static let musicHapticsEnabled = "music_haptics_enabled"
    static let musicHapticsStrength = "music_haptics_strength"
    static let musicHapticsMode = "music_haptics_mode"
}

/// Android `AppThemeMode`.
nonisolated enum AppThemeMode: String, Sendable, CaseIterable {
    case followSystem = "follow_system"
    case light = "light"
    case dark = "dark"
}

/// Android `ThemePreference` (`player_theme_preference_v2`): which scheme themes the player — and, for `global`,
/// the whole app. `dynamic` (Material You wallpaper colours on Android) has no iOS source: here it means the app's
/// accent scheme (Settings › Appearance › Accent Color; the option is labelled "Accent Color"), like `default`. The
/// stored value stays `dynamic` so backups keep their meaning on both platforms.
nonisolated enum PlayerThemePreference: String, Sendable, CaseIterable {
    case `default` = "default"
    case dynamic = "dynamic"
    case albumArt = "album_art"
    case global = "global"
}

/// Settings, one small `@Observable` object per category so a screen only observes what it shows. Values live in
/// `UserDefaults` under the Android keys, with Android's defaults. Stage 7d (settings screens) extends these.
@Observable
final class SettingsStore {
    let appearance: AppearanceSettings
    let behavior: BehaviorSettings
    let playback: PlaybackSettings
    let library: LibrarySettings
    let lyrics: LyricsSettings
    let equalizer: EqualizerPreferences
    /// Stage 7d: AI settings (Android `AiPreferencesRepository`).
    let ai: AISettings
    /// Stage 7d: Developer › Experimental (full-player loading tweaks, TAIS tools) and diagnostics.
    let experimental: ExperimentalSettings
    /// Blocked artists (iOS-first, 2026-10-18): the list, its matcher, and what the playback side is told.
    let blocked: BlockedArtistsStore

    init(defaults: UserDefaults = .standard) {
        appearance = AppearanceSettings(defaults: defaults)
        behavior = BehaviorSettings(defaults: defaults)
        playback = PlaybackSettings(defaults: defaults)
        library = LibrarySettings(defaults: defaults)
        lyrics = LyricsSettings(defaults: defaults)
        equalizer = EqualizerPreferences(defaults: defaults)
        ai = AISettings(defaults: defaults)
        experimental = ExperimentalSettings(defaults: defaults)
        blocked = BlockedArtistsStore(defaults: defaults)
    }

    /// An isolated store for UI tests and previews (its own suite, wiped on creation).
    static func ephemeral() -> SettingsStore {
        let name = "pixlaudio.uitest"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        let store = SettingsStore(defaults: defaults)
        // UI tests reach the Developer, Experimental, Diagnostics and cloud screens: developer mode starts on.
        store.experimental.developerMode = true
        return store
    }
}

// MARK: - Reading helpers (missing key → Android default)

nonisolated extension UserDefaults {
    func bool(_ key: String, default value: Bool) -> Bool { object(forKey: key) == nil ? value : bool(forKey: key) }
    func int(_ key: String, default value: Int) -> Int { object(forKey: key) == nil ? value : integer(forKey: key) }
    func double(_ key: String, default value: Double) -> Double { object(forKey: key) == nil ? value : double(forKey: key) }
    func string(_ key: String, default value: String) -> String { string(forKey: key) ?? value }
}

@Observable
final class AppearanceSettings {
    private let defaults: UserDefaults

    var appThemeMode: AppThemeMode { didSet { defaults.set(appThemeMode.rawValue, forKey: PreferenceKeys.appThemeMode) } }
    var playerTheme: PlayerThemePreference {
        didSet { defaults.set(playerTheme.rawValue, forKey: PreferenceKeys.playerThemePreference) }
    }
    var paletteStyle: ArtworkPaletteStyle {
        didSet { defaults.set(paletteStyle.storageKey, forKey: PreferenceKeys.albumArtPaletteStyle) }
    }
    var colorAccuracy: Int {
        didSet { defaults.set(ArtworkColorAccuracy.clamp(colorAccuracy), forKey: PreferenceKeys.albumArtColorAccuracy) }
    }
    /// Settings › Appearance › Accent Color (iOS-only): `"#RRGGBB"`, `""` = PixlAudio's violet. `ThemeStore` builds
    /// the app's scheme from it (`AccentPalette.seed(hex:)`); unreadable values fall back to the violet.
    var accentColor: String { didSet { defaults.set(accentColor, forKey: PreferenceKeys.accentColor) } }
    var showScrollbar: Bool { didSet { defaults.set(showScrollbar, forKey: PreferenceKeys.showScrollbar) } }
    var disableBlurAllOver: Bool {
        didSet { defaults.set(disableBlurAllOver, forKey: PreferenceKeys.disableBlurAllOver) }
    }
    /// Android `CarouselStyle` (`no_peek` default, `one_peek`, `two_peek`).
    var carouselStyle: String { didSet { defaults.set(carouselStyle, forKey: PreferenceKeys.carouselStyle) } }
    /// Settings › Appearance › Now playing › Animated covers (Android `AnimatedCoversMode`, `wifi_only` by default).
    var animatedCoversMode: AnimatedCoversMode {
        didSet { defaults.set(animatedCoversMode.storageKey, forKey: PreferenceKeys.animatedCoversMode) }
    }
    /// Android `NavBarStyle` (`default`, `full_width`).
    var navBarStyle: String { didSet { defaults.set(navBarStyle, forKey: PreferenceKeys.navBarStyle) } }
    var navBarCompactMode: Bool { didSet { defaults.set(navBarCompactMode, forKey: PreferenceKeys.navBarCompactMode) } }
    /// Android `CollagePattern.storageKey` (`cosmic_swirl` default).
    var collagePattern: String { didSet { defaults.set(collagePattern, forKey: PreferenceKeys.collagePattern) } }
    var collageAutoRotate: Bool { didSet { defaults.set(collageAutoRotate, forKey: PreferenceKeys.collageAutoRotate) } }
    /// Android `LibraryNavigationMode` (`tab_row` default, `compact_pill`).
    var libraryNavigationMode: String {
        didSet { defaults.set(libraryNavigationMode, forKey: PreferenceKeys.libraryNavigationMode) }
    }
    var fullPlayerShowFileInfo: Bool {
        didSet { defaults.set(fullPlayerShowFileInfo, forKey: PreferenceKeys.fullPlayerShowFileInfo) }
    }
    /// Android `AlbumArtQuality.name`. Default `ORIGINAL` since 2026-12-09 (owner: the crispest cover; it was `MEDIUM`): a
    /// stored choice is kept. Original is still capped by the view (the full player asks for at most the screen's longest
    /// side, 2048 px at most), so it costs no more memory than the screen can show.
    static let defaultAlbumArtQuality = "ORIGINAL"
    var albumArtQuality: String {
        didSet {
            defaults.set(albumArtQuality, forKey: PreferenceKeys.albumArtQuality)
            ArtworkPipeline.applyAlbumArtQuality(albumArtQuality)
        }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        disableBlurAllOver = defaults.bool(PreferenceKeys.disableBlurAllOver, default: false)
        carouselStyle = defaults.string(PreferenceKeys.carouselStyle, default: "no_peek")
        animatedCoversMode = AnimatedCoversMode.fromStorageKey(defaults.string(forKey: PreferenceKeys.animatedCoversMode))
        navBarStyle = defaults.string(PreferenceKeys.navBarStyle, default: "default")
        navBarCompactMode = defaults.bool(PreferenceKeys.navBarCompactMode, default: false)
        collagePattern = defaults.string(PreferenceKeys.collagePattern, default: "cosmic_swirl")
        collageAutoRotate = defaults.bool(PreferenceKeys.collageAutoRotate, default: false)
        libraryNavigationMode = defaults.string(PreferenceKeys.libraryNavigationMode, default: "tab_row")
        fullPlayerShowFileInfo = defaults.bool(PreferenceKeys.fullPlayerShowFileInfo, default: true)
        let quality = defaults.string(PreferenceKeys.albumArtQuality, default: Self.defaultAlbumArtQuality)
        albumArtQuality = quality
        ArtworkPipeline.applyAlbumArtQuality(quality)
        appThemeMode = AppThemeMode(rawValue: defaults.string(PreferenceKeys.appThemeMode, default: "")) ?? .followSystem
        playerTheme = PlayerThemePreference(rawValue: defaults.string(PreferenceKeys.playerThemePreference, default: ""))
            ?? .albumArt
        paletteStyle = ArtworkPaletteStyle.fromStorageKey(defaults.string(forKey: PreferenceKeys.albumArtPaletteStyle))
        colorAccuracy = ArtworkColorAccuracy.clamp(defaults.int(PreferenceKeys.albumArtColorAccuracy,
                                                                default: ArtworkColorAccuracy.default))
        accentColor = defaults.string(PreferenceKeys.accentColor, default: "")
        showScrollbar = defaults.bool(PreferenceKeys.showScrollbar, default: true)
    }
}

@Observable
final class BehaviorSettings {
    private let defaults: UserDefaults

    var hapticsEnabled: Bool {
        didSet {
            defaults.set(hapticsEnabled, forKey: PreferenceKeys.hapticsEnabled)
            HapticsPreference.isEnabled = hapticsEnabled
        }
    }
    var tapBackgroundClosesPlayer: Bool {
        didSet { defaults.set(tapBackgroundClosesPlayer, forKey: PreferenceKeys.tapBackgroundClosesPlayer) }
    }
    /// Android `LaunchTab` (`"Home"` default).
    var launchTab: RootTab { didSet { defaults.set(launchTab.launchTabKey, forKey: PreferenceKeys.launchTab) } }
    var initialSetupDone: Bool { didSet { defaults.set(initialSetupDone, forKey: PreferenceKeys.initialSetupDone) } }
    var folderBackGestureNavigation: Bool {
        didSet { defaults.set(folderBackGestureNavigation, forKey: PreferenceKeys.folderBackGestureNavigationKey) }
    }

    // Gestures (iOS-first, 2026-10-18): one switch each, all on by default.
    var gesturePlayerArtworkSwipe: Bool {
        didSet { defaults.set(gesturePlayerArtworkSwipe, forKey: PreferenceKeys.gesturePlayerArtworkSwipe) }
    }
    var gesturePlayerArtworkDoubleTapLike: Bool {
        didSet { defaults.set(gesturePlayerArtworkDoubleTapLike, forKey: PreferenceKeys.gesturePlayerArtworkDoubleTapLike) }
    }
    var gesturePlayerArtworkLongPress: Bool {
        didSet { defaults.set(gesturePlayerArtworkLongPress, forKey: PreferenceKeys.gesturePlayerArtworkLongPress) }
    }
    var gestureMiniSwipeSkip: Bool {
        didSet { defaults.set(gestureMiniSwipeSkip, forKey: PreferenceKeys.gestureMiniSwipeSkip) }
    }
    var gestureMiniSwipeUpOpen: Bool {
        didSet { defaults.set(gestureMiniSwipeUpOpen, forKey: PreferenceKeys.gestureMiniSwipeUpOpen) }
    }
    var gestureMiniLongPress: Bool {
        didSet { defaults.set(gestureMiniLongPress, forKey: PreferenceKeys.gestureMiniLongPress) }
    }
    var gestureListSwipeQueue: Bool {
        didSet { defaults.set(gestureListSwipeQueue, forKey: PreferenceKeys.gestureListSwipeQueue) }
    }

    // Music Haptics (iOS-first, 2026-10-18): off by default.
    var musicHapticsEnabled: Bool {
        didSet { defaults.set(musicHapticsEnabled, forKey: PreferenceKeys.musicHapticsEnabled) }
    }
    /// 20…200 %, 100 default.
    var musicHapticsStrength: Int {
        didSet { defaults.set(MusicHapticsMapper.clampedStrength(musicHapticsStrength), forKey: PreferenceKeys.musicHapticsStrength) }
    }
    var musicHapticsMode: MusicHapticsMode {
        didSet { defaults.set(musicHapticsMode.rawValue, forKey: PreferenceKeys.musicHapticsMode) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        folderBackGestureNavigation = defaults.bool(PreferenceKeys.folderBackGestureNavigationKey, default: true)
        gesturePlayerArtworkSwipe = defaults.bool(PreferenceKeys.gesturePlayerArtworkSwipe, default: true)
        gesturePlayerArtworkDoubleTapLike = defaults.bool(PreferenceKeys.gesturePlayerArtworkDoubleTapLike, default: true)
        gesturePlayerArtworkLongPress = defaults.bool(PreferenceKeys.gesturePlayerArtworkLongPress, default: true)
        gestureMiniSwipeSkip = defaults.bool(PreferenceKeys.gestureMiniSwipeSkip, default: true)
        gestureMiniSwipeUpOpen = defaults.bool(PreferenceKeys.gestureMiniSwipeUpOpen, default: true)
        gestureMiniLongPress = defaults.bool(PreferenceKeys.gestureMiniLongPress, default: true)
        gestureListSwipeQueue = defaults.bool(PreferenceKeys.gestureListSwipeQueue, default: true)
        musicHapticsEnabled = defaults.bool(PreferenceKeys.musicHapticsEnabled, default: false)
        musicHapticsStrength = MusicHapticsMapper.clampedStrength(
            defaults.int(PreferenceKeys.musicHapticsStrength, default: MusicHapticsMapper.defaultStrength))
        musicHapticsMode = MusicHapticsMode(rawValue: defaults.string(PreferenceKeys.musicHapticsMode, default: "everything"))
            ?? .everything
        let haptics = defaults.bool(PreferenceKeys.hapticsEnabled, default: true)
        hapticsEnabled = haptics
        HapticsPreference.isEnabled = haptics
        tapBackgroundClosesPlayer = defaults.bool(PreferenceKeys.tapBackgroundClosesPlayer, default: false)
        let tab = defaults.string(PreferenceKeys.launchTab, default: "Home")
        launchTab = RootTab.allCases.first { $0.launchTabKey.caseInsensitiveCompare(tab) == .orderedSame } ?? .home
        initialSetupDone = defaults.bool(PreferenceKeys.initialSetupDone, default: false)
    }
}

@Observable
final class PlaybackSettings {
    private let defaults: UserDefaults

    var keepPlayingInBackground: Bool {
        didSet { defaults.set(keepPlayingInBackground, forKey: PreferenceKeys.keepPlayingInBackground) }
    }
    var isCrossfadeEnabled: Bool { didSet { defaults.set(isCrossfadeEnabled, forKey: PreferenceKeys.isCrossfadeEnabled) } }
    /// Milliseconds (Android default 2000).
    var crossfadeDurationMs: Int { didSet { defaults.set(crossfadeDurationMs, forKey: PreferenceKeys.crossfadeDuration) } }
    var repeatMode: RepeatMode { didSet { defaults.set(repeatMode.rawValue, forKey: PreferenceKeys.repeatMode) } }
    var isShuffleOn: Bool { didSet { defaults.set(isShuffleOn, forKey: PreferenceKeys.isShuffleOn) } }
    var persistentShuffleEnabled: Bool {
        didSet { defaults.set(persistentShuffleEnabled, forKey: PreferenceKeys.persistentShuffleEnabled) }
    }
    var resumeOnHeadsetReconnect: Bool {
        didSet { defaults.set(resumeOnHeadsetReconnect, forKey: PreferenceKeys.resumeOnHeadsetReconnect) }
    }
    var showQueueHistory: Bool { didSet { defaults.set(showQueueHistory, forKey: PreferenceKeys.showQueueHistory) } }
    var replayGainEnabled: Bool { didSet { defaults.set(replayGainEnabled, forKey: PreferenceKeys.replayGainEnabled) } }
    var replayGainUseAlbumGain: Bool {
        didSet { defaults.set(replayGainUseAlbumGain, forKey: PreferenceKeys.replayGainUseAlbumGain) }
    }
    var pauseOnVolumeZero: Bool { didSet { defaults.set(pauseOnVolumeZero, forKey: PreferenceKeys.pauseOnVolumeZero) } }
    var automaticInstrumentals: Bool {
        didSet { defaults.set(automaticInstrumentals, forKey: PreferenceKeys.automaticInstrumentals) }
    }
    var hiFiModeEnabled: Bool { didSet { defaults.set(hiFiModeEnabled, forKey: PreferenceKeys.hiFiModeEnabled) } }
    /// Android `AudioQuality.name`: `LOW`, `MEDIUM`, `HIGH`, `PRO` (default) or `STUDIO_PRO` (`StreamingAudioQuality`;
    /// the old `STANDARD` and `ULTRASOUND` are read as Medium and Pro).
    var audioQuality: String { didSet { defaults.set(audioQuality, forKey: PreferenceKeys.audioQuality) } }
    /// Android `PlayerAmbientStyle.name` (`BLENDED_COVER` default).
    var playerAmbientStyle: String {
        didSet { defaults.set(playerAmbientStyle, forKey: PreferenceKeys.playerAmbientStyle) }
    }
    /// Stage 7d: Android `global_transition_settings_json` (TransitionSettings JSON; its duration comes from
    /// `crossfade_duration`, clamped to 1…12 s — Android `globalTransitionSettingsFlow`).
    var globalTransitionSettingsJSON: String? {
        didSet { defaults.set(globalTransitionSettingsJSON, forKey: PreferenceKeys.globalTransitionSettings) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        globalTransitionSettingsJSON = defaults.string(forKey: PreferenceKeys.globalTransitionSettings)
        hiFiModeEnabled = defaults.bool(PreferenceKeys.hiFiModeEnabled, default: false)
        audioQuality = StreamingAudioQuality.from(stored: defaults.string(forKey: PreferenceKeys.audioQuality)).rawValue
        playerAmbientStyle = defaults.string(PreferenceKeys.playerAmbientStyle, default: "BLENDED_COVER")
        keepPlayingInBackground = defaults.bool(PreferenceKeys.keepPlayingInBackground, default: true)
        isCrossfadeEnabled = defaults.bool(PreferenceKeys.isCrossfadeEnabled, default: false)
        crossfadeDurationMs = defaults.int(PreferenceKeys.crossfadeDuration, default: 2000)
        repeatMode = RepeatMode(rawValue: defaults.int(PreferenceKeys.repeatMode, default: 0)) ?? .off
        isShuffleOn = defaults.bool(PreferenceKeys.isShuffleOn, default: false)
        persistentShuffleEnabled = defaults.bool(PreferenceKeys.persistentShuffleEnabled, default: false)
        resumeOnHeadsetReconnect = defaults.bool(PreferenceKeys.resumeOnHeadsetReconnect, default: false)
        showQueueHistory = defaults.bool(PreferenceKeys.showQueueHistory, default: false)
        replayGainEnabled = defaults.bool(PreferenceKeys.replayGainEnabled, default: false)
        replayGainUseAlbumGain = defaults.bool(PreferenceKeys.replayGainUseAlbumGain, default: false)
        pauseOnVolumeZero = defaults.bool(PreferenceKeys.pauseOnVolumeZero, default: false)
        automaticInstrumentals = defaults.bool(PreferenceKeys.automaticInstrumentals, default: true)
    }
}

@Observable
final class LibrarySettings {
    private let defaults: UserDefaults

    /// Milliseconds (Android default 10 000).
    var minSongDurationMs: Int { didSet { defaults.set(minSongDurationMs, forKey: PreferenceKeys.minSongDurationMs) } }
    var minTracksPerAlbum: Int { didSet { defaults.set(minTracksPerAlbum, forKey: PreferenceKeys.minTracksPerAlbum) } }
    var extractArtistsFromTitle: Bool {
        didSet { defaults.set(extractArtistsFromTitle, forKey: PreferenceKeys.extractArtistsFromTitle) }
    }
    var groupByAlbumArtist: Bool { didSet { defaults.set(groupByAlbumArtist, forKey: PreferenceKeys.groupByAlbumArtist) } }
    var lastLibraryTabIndex: Int {
        didSet { defaults.set(lastLibraryTabIndex, forKey: PreferenceKeys.lastLibraryTabIndex) }
    }
    var isAlbumsListView: Bool { didSet { defaults.set(isAlbumsListView, forKey: PreferenceKeys.isAlbumsListView) } }
    /// Library > Albums shows Cover Flow (Android `is_albums_cover_flow`; wins over `isAlbumsListView`).
    var isAlbumsCoverFlow: Bool { didSet { defaults.set(isAlbumsCoverFlow, forKey: PreferenceKeys.isAlbumsCoverFlow) } }
    /// List or grid (Android `setAlbumsListView`: it turns Cover Flow off).
    func setAlbumsListView(_ isList: Bool) {
        isAlbumsListView = isList
        if isAlbumsCoverFlow { isAlbumsCoverFlow = false }
    }
    var isGenreGridView: Bool { didSet { defaults.set(isGenreGridView, forKey: PreferenceKeys.isGenreGridView) } }
    var hideLocalMedia: Bool { didSet { defaults.set(hideLocalMedia, forKey: PreferenceKeys.hideLocalMedia) } }
    /// Android `album_art_cache_limit_mb` (default 200, 50…1500).
    var albumArtCacheLimitMb: Int {
        didSet {
            defaults.set(albumArtCacheLimitMb, forKey: PreferenceKeys.albumArtCacheLimitMb)
            let limit = Int64(albumArtCacheLimitMb) * 1_048_576
            Task.detached(priority: .background) { ArtworkPipeline.trimDiskCache(limitBytes: limit) }
        }
    }
    /// Character delimiters, stored as Android does: a JSON string array (`json.encodeToString`).
    var artistDelimiters: [String] {
        didSet { defaults.set(Self.encodeJSON(artistDelimiters), forKey: PreferenceKeys.artistDelimiters) }
    }
    var artistWordDelimiters: [String] {
        didSet { defaults.set(Self.encodeJSON(artistWordDelimiters), forKey: PreferenceKeys.artistWordDelimiters) }
    }
    var artistSettingsRescanRequired: Bool {
        didSet { defaults.set(artistSettingsRescanRequired, forKey: PreferenceKeys.artistSettingsRescanRequired) }
    }
    /// Android `allowed_directories` / `blocked_directories` (string sets) as library paths `/<folder>/<sub>`.
    var allowedDirectories: [String] {
        didSet { defaults.set(allowedDirectories, forKey: PreferenceKeys.allowedDirectories) }
    }
    var blockedDirectories: [String] {
        didSet { defaults.set(blockedDirectories, forKey: PreferenceKeys.blockedDirectories) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        albumArtCacheLimitMb = defaults.int(PreferenceKeys.albumArtCacheLimitMb, default: 200)
        artistDelimiters = ArtistParsing.normalizeLegacyDefaultArtistDelimiters(
            Self.stringList(defaults, PreferenceKeys.artistDelimiters) ?? ArtistParsing.defaultArtistDelimiters)
        artistWordDelimiters = Self.stringList(defaults, PreferenceKeys.artistWordDelimiters)
            ?? ArtistParsing.defaultWordDelimiters
        artistSettingsRescanRequired = defaults.bool(PreferenceKeys.artistSettingsRescanRequired, default: false)
        allowedDirectories = Self.stringList(defaults, PreferenceKeys.allowedDirectories) ?? []
        blockedDirectories = Self.stringList(defaults, PreferenceKeys.blockedDirectories) ?? []
        minSongDurationMs = defaults.int(PreferenceKeys.minSongDurationMs, default: 10_000)
        minTracksPerAlbum = defaults.int(PreferenceKeys.minTracksPerAlbum, default: 1)
        extractArtistsFromTitle = defaults.bool(PreferenceKeys.extractArtistsFromTitle, default: true)
        groupByAlbumArtist = defaults.bool(PreferenceKeys.groupByAlbumArtist, default: false)
        lastLibraryTabIndex = defaults.int(PreferenceKeys.lastLibraryTabIndex, default: 0)
        isAlbumsListView = defaults.bool(PreferenceKeys.isAlbumsListView, default: false)
        isAlbumsCoverFlow = defaults.bool(PreferenceKeys.isAlbumsCoverFlow, default: false)
        isGenreGridView = defaults.bool(PreferenceKeys.isGenreGridView, default: true)
        hideLocalMedia = defaults.bool(PreferenceKeys.hideLocalMedia, default: false)
    }

    /// A `[String]`, or a JSON array encoded as a string (Android's DataStore format, also after a backup restore).
    nonisolated static func stringList(_ defaults: UserDefaults, _ key: String) -> [String]? {
        if let array = defaults.stringArray(forKey: key) { return array }
        if let json = defaults.string(forKey: key), let data = json.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String].self, from: data) {
            return decoded
        }
        return nil
    }

    nonisolated static func encodeJSON(_ list: [String]) -> String {
        (try? JSONEncoder().encode(list)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }
}

@Observable
final class LyricsSettings {
    private let defaults: UserDefaults

    var automaticLyrics: Bool { didSet { defaults.set(automaticLyrics, forKey: PreferenceKeys.automaticLyrics) } }
    var autoScanLrcFiles: Bool { didSet { defaults.set(autoScanLrcFiles, forKey: PreferenceKeys.autoScanLrcFiles) } }
    var immersiveLyricsEnabled: Bool {
        didSet { defaults.set(immersiveLyricsEnabled, forKey: PreferenceKeys.immersiveLyricsEnabled) }
    }
    /// Milliseconds (Android default 4000).
    var immersiveLyricsTimeoutMs: Int {
        didSet { defaults.set(immersiveLyricsTimeoutMs, forKey: PreferenceKeys.immersiveLyricsTimeout) }
    }
    var animatedBlurEnabled: Bool {
        didSet { defaults.set(animatedBlurEnabled, forKey: PreferenceKeys.animatedLyricsBlurEnabled) }
    }
    var animatedBlurStrength: Double {
        didSet { defaults.set(animatedBlurStrength, forKey: PreferenceKeys.animatedLyricsBlurStrength) }
    }
    var tapOffsetSpeakerMs: Int {
        didSet { defaults.set(tapOffsetSpeakerMs, forKey: PreferenceKeys.lyricsTapOffsetSpeakerMs) }
    }
    var tapOffsetBluetoothMs: Int {
        didSet { defaults.set(tapOffsetBluetoothMs, forKey: PreferenceKeys.lyricsTapOffsetBluetoothMs) }
    }
    var syncDefaultSpeed: Double {
        didSet { defaults.set(syncDefaultSpeed, forKey: PreferenceKeys.lyricsSyncDefaultSpeed) }
    }
    var syncHaptics: Bool { didSet { defaults.set(syncHaptics, forKey: PreferenceKeys.lyricsSyncHaptics) } }
    /// Android `LyricsSourcePreference.name` (`EMBEDDED_FIRST` default, `API_FIRST`, `LOCAL_FIRST`).
    var sourcePreference: String {
        didSet { defaults.set(sourcePreference, forKey: PreferenceKeys.lyricsSourcePreferenceKey) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        sourcePreference = defaults.string(PreferenceKeys.lyricsSourcePreferenceKey, default: "EMBEDDED_FIRST")
        automaticLyrics = defaults.bool(PreferenceKeys.automaticLyrics, default: true)
        autoScanLrcFiles = defaults.bool(PreferenceKeys.autoScanLrcFiles, default: false)
        immersiveLyricsEnabled = defaults.bool(PreferenceKeys.immersiveLyricsEnabled, default: false)
        immersiveLyricsTimeoutMs = defaults.int(PreferenceKeys.immersiveLyricsTimeout, default: 4000)
        animatedBlurEnabled = defaults.bool(PreferenceKeys.animatedLyricsBlurEnabled, default: true)
        animatedBlurStrength = defaults.double(PreferenceKeys.animatedLyricsBlurStrength, default: 1.2)
        tapOffsetSpeakerMs = defaults.int(PreferenceKeys.lyricsTapOffsetSpeakerMs, default: 100)
        tapOffsetBluetoothMs = defaults.int(PreferenceKeys.lyricsTapOffsetBluetoothMs, default: 180)
        syncDefaultSpeed = defaults.double(PreferenceKeys.lyricsSyncDefaultSpeed, default: 1)
        syncHaptics = defaults.bool(PreferenceKeys.lyricsSyncHaptics, default: true)
    }
}

/// Named `EqualizerPreferences` (PixlAudioCore already has an `EqualizerSettings` value type).
@Observable
final class EqualizerPreferences {
    private let defaults: UserDefaults

    var isEnabled: Bool { didSet { defaults.set(isEnabled, forKey: PreferenceKeys.equalizerEnabled) } }
    var presetName: String { didSet { defaults.set(presetName, forKey: PreferenceKeys.equalizerPreset) } }
    var bassBoostEnabled: Bool { didSet { defaults.set(bassBoostEnabled, forKey: PreferenceKeys.bassBoostEnabled) } }
    var bassBoostStrength: Int { didSet { defaults.set(bassBoostStrength, forKey: PreferenceKeys.bassBoostStrength) } }
    var virtualizerEnabled: Bool { didSet { defaults.set(virtualizerEnabled, forKey: PreferenceKeys.virtualizerEnabled) } }
    var virtualizerStrength: Int {
        didSet { defaults.set(virtualizerStrength, forKey: PreferenceKeys.virtualizerStrength) }
    }
    /// The "custom" band levels (Android `equalizer_custom_bands`, a JSON int list).
    var customBands: [Int] {
        didSet { defaults.set(Self.encodeInts(customBands), forKey: PreferenceKeys.equalizerCustomBands) }
    }
    var loudnessEnhancerEnabled: Bool {
        didSet { defaults.set(loudnessEnhancerEnabled, forKey: PreferenceKeys.loudnessEnhancerEnabled) }
    }
    var loudnessEnhancerStrength: Int {
        didSet { defaults.set(loudnessEnhancerStrength, forKey: PreferenceKeys.loudnessEnhancerStrength) }
    }
    var bassBoostDismissed: Bool { didSet { defaults.set(bassBoostDismissed, forKey: PreferenceKeys.bassBoostDismissed) } }
    var virtualizerDismissed: Bool {
        didSet { defaults.set(virtualizerDismissed, forKey: PreferenceKeys.virtualizerDismissed) }
    }
    var loudnessDismissed: Bool { didSet { defaults.set(loudnessDismissed, forKey: PreferenceKeys.loudnessDismissed) } }
    /// Android `EqualizerViewMode.name` (`SLIDERS` default, `GRAPH`, `HYBRID`).
    var viewMode: String { didSet { defaults.set(viewMode, forKey: PreferenceKeys.equalizerViewMode) } }
    /// Android `custom_presets_json` (a JSON list of `EqualizerPreset`), kept raw; the equalizer screen decodes it.
    var customPresetsJSON: String? { didSet { defaults.set(customPresetsJSON, forKey: PreferenceKeys.customPresets) } }
    @ObservationIgnored private var decodedPresetsJSON: String?
    @ObservationIgnored private var decodedPresets: [EqualizerPreset] = []

    /// Decode only after a restore or a save. Dragging a band reads the same array on the UI and engine paths.
    var savedPresets: [EqualizerPreset] {
        guard let json = customPresetsJSON else { return [] }
        if decodedPresetsJSON != json {
            let presets = (try? JSONDecoder().decode([EqualizerPreset].self, from: Data(json.utf8))) ?? []
            var names = Set(EqualizerPreset.allPresets.map(\.name) + ["custom"])
            decodedPresets = presets.map { preset in
                var saved = preset
                // Older builds allowed repeated names and names shared with built-ins. Preserve each curve.
                while !names.insert(saved.name).inserted {
                    saved.name += " (saved)"
                    saved.displayName = saved.name
                }
                saved.isCustom = true
                saved.bandLevels = Self.normalizedBands(saved.bandLevels)
                return saved
            }
            decodedPresetsJSON = json
        }
        return decodedPresets
    }

    /// Android `pinned_presets_json` (a JSON list of preset names); nil = every built-in preset.
    var pinnedPresetsJSON: String? { didSet { defaults.set(pinnedPresetsJSON, forKey: PreferenceKeys.pinnedPresets) } }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        customBands = Self.decodeInts(defaults.string(forKey: PreferenceKeys.equalizerCustomBands))
        loudnessEnhancerEnabled = defaults.bool(PreferenceKeys.loudnessEnhancerEnabled, default: false)
        loudnessEnhancerStrength = min(max(defaults.int(PreferenceKeys.loudnessEnhancerStrength, default: 0), 0), 1000)
        bassBoostDismissed = defaults.bool(PreferenceKeys.bassBoostDismissed, default: false)
        virtualizerDismissed = defaults.bool(PreferenceKeys.virtualizerDismissed, default: false)
        loudnessDismissed = defaults.bool(PreferenceKeys.loudnessDismissed, default: false)
        viewMode = defaults.string(PreferenceKeys.equalizerViewMode, default: "SLIDERS")
        customPresetsJSON = defaults.string(forKey: PreferenceKeys.customPresets)
        pinnedPresetsJSON = defaults.string(forKey: PreferenceKeys.pinnedPresets)
        isEnabled = defaults.bool(PreferenceKeys.equalizerEnabled, default: false)
        presetName = defaults.string(PreferenceKeys.equalizerPreset, default: "flat")
        bassBoostEnabled = defaults.bool(PreferenceKeys.bassBoostEnabled, default: false)
        bassBoostStrength = min(max(defaults.int(PreferenceKeys.bassBoostStrength, default: 0), 0), 1000)
        virtualizerEnabled = defaults.bool(PreferenceKeys.virtualizerEnabled, default: false)
        virtualizerStrength = min(max(defaults.int(PreferenceKeys.virtualizerStrength, default: 0), 0), 1000)
    }
}

// MARK: - Stage 7d helpers and categories

extension EqualizerPreferences {
    /// Android `setEqualizerCustomBands` normalises to 10 levels clamped to −15…15.
    nonisolated static func normalizedBands(_ bands: [Int]) -> [Int] {
        EqualizerPreset.bandFrequencies.indices.map { i in
            i < bands.count ? min(max(bands[i], EqualizerPreset.minLevel), EqualizerPreset.maxLevel) : 0
        }
    }

    nonisolated static func encodeInts(_ bands: [Int]) -> String {
        "[" + normalizedBands(bands).map(String.init).joined(separator: ",") + "]"
    }

    nonisolated static func decodeInts(_ json: String?) -> [Int] {
        let bands = json.flatMap { try? JSONDecoder().decode([Int].self, from: Data($0.utf8)) }
        return normalizedBands(bands ?? [])
    }
}

/// Android `AiPreferencesRepository`: provider, safety limit, generation parameters and per-provider model, prompt
/// and base URL (API keys go to the Keychain). Defaults are Android's, except the provider: the on-device model is
/// the default on iOS (owner decision 2026-10-07; cloud assistants are optional and off by default).
@Observable
final class AISettings {
    private let defaults: UserDefaults

    /// `AiProvider.name`: `ON_DEVICE` by default (Android: `GEMINI`). Picking a cloud provider also remembers it as
    /// `cloudProvider`.
    var provider: String {
        didSet {
            defaults.set(provider, forKey: PreferenceKeys.aiProvider)
            if AiProvider.fromString(provider) != .onDevice, cloudProvider != provider { cloudProvider = provider }
        }
    }
    /// The cloud assistant "Use a cloud assistant" turns on (the last one picked; Gemini at first).
    var cloudProvider: String { didSet { defaults.set(cloudProvider, forKey: PreferenceKeys.aiCloudProvider) } }
    /// Whether key-less Gemini users were moved to the on-device model (once; `AIProviderStatus`).
    var providerMigrated: Bool { didSet { defaults.set(providerMigrated, forKey: PreferenceKeys.aiProviderMigrated) } }
    /// The on-device features run on the downloaded model (`LocalModelAI`) instead of the system's (off by default).
    var useDownloadedModel: Bool {
        didSet { defaults.set(useDownloadedModel, forKey: PreferenceKeys.aiUseDownloadedModel) }
    }
    var safeTokenLimit: Bool { didSet { defaults.set(safeTokenLimit, forKey: PreferenceKeys.safeTokenLimit) } }
    var temperature: Double { didSet { defaults.set(temperature, forKey: PreferenceKeys.aiTemperature) } }
    var topP: Double { didSet { defaults.set(topP, forKey: PreferenceKeys.aiTopP) } }
    var topK: Int { didSet { defaults.set(topK, forKey: PreferenceKeys.aiTopK) } }
    var maxTokens: Int { didSet { defaults.set(maxTokens, forKey: PreferenceKeys.aiMaxTokens) } }
    var presencePenalty: Double { didSet { defaults.set(presencePenalty, forKey: PreferenceKeys.aiPresencePenalty) } }
    var frequencyPenalty: Double { didSet { defaults.set(frequencyPenalty, forKey: PreferenceKeys.aiFrequencyPenalty) } }
    var sampleSize: Int { didSet { defaults.set(sampleSize, forKey: PreferenceKeys.aiSampleSize) } }
    /// `safe` (default) or `full`.
    var digestMode: String { didSet { defaults.set(digestMode, forKey: PreferenceKeys.aiDigestMode) } }
    var includeExtendedFields: Bool {
        didSet { defaults.set(includeExtendedFields, forKey: PreferenceKeys.aiIncludeExtendedFields) }
    }
    var musicLearningEnabled: Bool {
        didSet { defaults.set(musicLearningEnabled, forKey: PreferenceKeys.musicLearningEnabled) }
    }
    /// The Autoplay switch of the queue (docs/brain-spec.md, 7.1): when the queue runs out, related music follows.
    var musicDiscoveryEnabled: Bool {
        didSet { defaults.set(musicDiscoveryEnabled, forKey: PreferenceKeys.musicDiscoveryEnabled) }
    }
    /// Whether Autoplay may ask YouTube Music for related music (on by default; off = from the library alone).
    var brainYouTubeSourceEnabled: Bool {
        didSet { defaults.set(brainYouTubeSourceEnabled, forKey: PreferenceKeys.brainYouTubeSourceEnabled) }
    }
    /// Which engine ranks Daily Mix and Your Mix: `BrainEngineChoice.brain` (the default) or `.legacy`. A Developer mode
    /// switch; the listener never sees the choice.
    var brainEngine: Int {
        didSet { defaults.set(BrainEngineChoice.clamp(brainEngine), forKey: PreferenceKeys.brainEngine) }
    }
    /// Whether the once-a-day background search for new music runs (Developer mode).
    var brainRefreshEnabled: Bool {
        didSet { defaults.set(brainRefreshEnabled, forKey: PreferenceKeys.brainRefreshEnabled) }
    }
    /// "Let Taizo help the engine": the optional weekly jobs (island names, genres for songs no source knows, artists to try) run inside the
    /// refresh, behind the assistant's monthly budget. Off by default (Settings › AI features).
    var brainAssistHelp: Bool {
        didSet { defaults.set(brainAssistHelp, forKey: PreferenceKeys.brainAssistHelpEnabled) }
    }
    /// Whether the listener's Spotify likes, top lists and history count towards the picks (Developer mode, default on).
    /// Off, the next rebuild leaves them out and what the sync kept is cleared.
    var brainSpotifyShapesPicks: Bool {
        didSet {
            defaults.set(brainSpotifyShapesPicks, forKey: PreferenceKeys.brainSpotifyShapesPicks)
            if !brainSpotifyShapesPicks { onBrainSpotifyShapesOff?() }
        }
    }
    /// Set by `AppEnvironment`: clears what the Spotify sync kept for the brain.
    @ObservationIgnored var onBrainSpotifyShapesOff: (() -> Void)?
    /// 0…0.6 (Android `exploration_fraction`).
    var musicExploration: Double {
        didSet { defaults.set(musicExploration, forKey: PreferenceKeys.musicExplorationFraction) }
    }
    /// The built-in Claude key's monthly cap in dollars (developer mode slider, $0–$200; default $50).
    var claudeMonthlyCap: Double {
        didSet { defaults.set(ClaudeBudget.clampCap(claudeMonthlyCap), forKey: PreferenceKeys.aiClaudeMonthlyCap) }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        // Smart features are on (owner, 2026-10-26). Their Settings screen is gone, so once, a switch an older build
        // left off is turned back on; the defaults below are on already for a new install, and setup never touches them.
        if !defaults.bool(forKey: PreferenceKeys.smartFeaturesOnMigrated) {
            defaults.set(true, forKey: PreferenceKeys.musicLearningEnabled)
            defaults.set(true, forKey: PreferenceKeys.musicDiscoveryEnabled)
            defaults.set(true, forKey: PreferenceKeys.smartFeaturesOnMigrated)
        }
        let provider = defaults.string(PreferenceKeys.aiProvider, default: AiProvider.onDevice.rawValue)
        self.provider = provider
        cloudProvider = defaults.string(forKey: PreferenceKeys.aiCloudProvider)
            ?? (AiProvider.fromString(provider) == .onDevice ? AiProvider.gemini.rawValue : provider)
        providerMigrated = defaults.bool(PreferenceKeys.aiProviderMigrated, default: false)
        useDownloadedModel = defaults.bool(PreferenceKeys.aiUseDownloadedModel, default: false)
        safeTokenLimit = defaults.bool(PreferenceKeys.safeTokenLimit, default: true)
        temperature = defaults.double(PreferenceKeys.aiTemperature, default: 0.7)
        topP = defaults.double(PreferenceKeys.aiTopP, default: 0.95)
        topK = defaults.int(PreferenceKeys.aiTopK, default: 64)
        maxTokens = defaults.int(PreferenceKeys.aiMaxTokens, default: 4096)
        presencePenalty = defaults.double(PreferenceKeys.aiPresencePenalty, default: 0)
        frequencyPenalty = defaults.double(PreferenceKeys.aiFrequencyPenalty, default: 0)
        sampleSize = defaults.int(PreferenceKeys.aiSampleSize, default: 40)
        digestMode = defaults.string(PreferenceKeys.aiDigestMode, default: "safe")
        includeExtendedFields = defaults.bool(PreferenceKeys.aiIncludeExtendedFields, default: false)
        musicLearningEnabled = defaults.bool(PreferenceKeys.musicLearningEnabled, default: true)
        musicDiscoveryEnabled = defaults.bool(PreferenceKeys.musicDiscoveryEnabled, default: true)
        brainYouTubeSourceEnabled = defaults.bool(PreferenceKeys.brainYouTubeSourceEnabled, default: true)
        brainEngine = defaults.object(forKey: PreferenceKeys.brainEngine) == nil
            ? BrainEngineChoice.brain : BrainEngineChoice.clamp(defaults.integer(forKey: PreferenceKeys.brainEngine))
        brainRefreshEnabled = defaults.bool(PreferenceKeys.brainRefreshEnabled, default: true)
        brainAssistHelp = defaults.bool(PreferenceKeys.brainAssistHelpEnabled, default: false)
        brainSpotifyShapesPicks = defaults.bool(PreferenceKeys.brainSpotifyShapesPicks, default: true)
        musicExploration = defaults.double(PreferenceKeys.musicExplorationFraction, default: 0.25)
        claudeMonthlyCap = ClaudeBudget.clampCap(defaults.double(PreferenceKeys.aiClaudeMonthlyCap,
                                                                 default: ClaudeBudget.defaultCapDollars))
    }

    func model(for providerName: String) -> String { defaults.string(PreferenceKeys.aiModel(providerName), default: "") }

    func setModel(_ model: String, for providerName: String) {
        defaults.set(model, forKey: PreferenceKeys.aiModel(providerName))
    }

    /// nil = the default prompt (Android falls back to `DEFAULT_SYSTEM_PROMPT`).
    func systemPrompt(for providerName: String) -> String? {
        defaults.string(forKey: PreferenceKeys.aiSystemPrompt(providerName))
    }

    func setSystemPrompt(_ prompt: String?, for providerName: String) {
        defaults.set(prompt, forKey: PreferenceKeys.aiSystemPrompt(providerName))
    }

    func baseUrl(for providerName: String) -> String { defaults.string(PreferenceKeys.aiBaseUrl(providerName), default: "") }

    func setBaseUrl(_ url: String, for providerName: String) {
        defaults.set(url, forKey: PreferenceKeys.aiBaseUrl(providerName))
    }

    /// A cloud provider is selected (Settings › AI features › "Use a cloud assistant" is on).
    var usesCloudAssistant: Bool { AiProvider.fromString(provider) != .onDevice }

    /// The switch: on selects the remembered cloud provider, off the on-device model.
    func setUsesCloudAssistant(_ on: Bool) {
        if on {
            let cloud = AiProvider.fromString(cloudProvider)
            provider = (cloud == .onDevice ? AiProvider.gemini : cloud).rawValue
        } else {
            provider = AiProvider.onDevice.rawValue
        }
    }
}

/// Developer › Experimental (Android `FullPlayerLoadingTweaks`, TAIS tools) plus the diagnostics session, the
/// backup notice and developer mode. Defaults are Android's.
@Observable
final class ExperimentalSettings {
    private let defaults: UserDefaults

    /// Developer mode (off by default, per device): the advanced settings and testing tools. Turning it off hides
    /// them; it never resets what they set.
    var developerMode: Bool { didSet { defaults.set(developerMode, forKey: PreferenceKeys.developerMode) } }
    var delayAlbumCarousel: Bool { didSet { defaults.set(delayAlbumCarousel, forKey: PreferenceKeys.fullPlayerDelayAlbum) } }
    var delaySongMetadata: Bool { didSet { defaults.set(delaySongMetadata, forKey: PreferenceKeys.fullPlayerDelayMetadata) } }
    var delayProgressBar: Bool { didSet { defaults.set(delayProgressBar, forKey: PreferenceKeys.fullPlayerDelayProgress) } }
    var delayControls: Bool { didSet { defaults.set(delayControls, forKey: PreferenceKeys.fullPlayerDelayControls) } }
    var showPlaceholders: Bool { didSet { defaults.set(showPlaceholders, forKey: PreferenceKeys.fullPlayerPlaceholders) } }
    var transparentPlaceholders: Bool {
        didSet { defaults.set(transparentPlaceholders, forKey: PreferenceKeys.fullPlayerPlaceholderTransparent) }
    }
    var applyPlaceholdersOnClose: Bool {
        didSet { defaults.set(applyPlaceholdersOnClose, forKey: PreferenceKeys.fullPlayerPlaceholdersOnClose) }
    }
    var switchOnDragRelease: Bool {
        didSet { defaults.set(switchOnDragRelease, forKey: PreferenceKeys.fullPlayerSwitchOnDragRelease) }
    }
    var appearThresholdPercent: Int {
        didSet { defaults.set(appearThresholdPercent, forKey: PreferenceKeys.fullPlayerDelayThreshold) }
    }
    var closeThresholdPercent: Int {
        didSet { defaults.set(closeThresholdPercent, forKey: PreferenceKeys.fullPlayerCloseThreshold) }
    }
    /// 0…1 (Android `tais_vocal_attenuation`).
    var vocalAttenuation: Double { didSet { defaults.set(vocalAttenuation, forKey: PreferenceKeys.taisVocalAttenuation) } }
    var roformerBaseUrl: String { didSet { defaults.set(roformerBaseUrl, forKey: PreferenceKeys.taisRoformerBaseUrl) } }
    var roformerApiName: String { didSet { defaults.set(roformerApiName, forKey: PreferenceKeys.taisRoformerApiName) } }
    /// The BS-RoFormer backend's API key: a secret, so it lives in the Keychain (account `tais_roformer_api_key`),
    /// like the AI providers' keys. It is read on first use (`loadSecretsIfNeeded`), not at launch. Stores on another
    /// defaults suite (tests, UI tests) keep it in that suite instead.
    var roformerApiKey: String {
        didSet {
            guard !isLoadingSecrets else { return }
            if usesKeychain {
                _ = SettingsBackup.setKeychainString(PreferenceKeys.taisRoformerApiKey, roformerApiKey)
            } else {
                defaults.set(roformerApiKey, forKey: PreferenceKeys.taisRoformerApiKey)
            }
        }
    }
    /// Secrets go to the Keychain only for the app's own settings (`UserDefaults.standard`).
    let usesKeychain: Bool
    @ObservationIgnored private var secretsLoaded = false
    @ObservationIgnored private var isLoadingSecrets = false
    var roformerExtraArg: String { didSet { defaults.set(roformerExtraArg, forKey: PreferenceKeys.taisRoformerExtraArg) } }
    /// `GRADIO_SPACE` (default) or `DIRECT_POST`.
    var roformerBackendType: String {
        didSet { defaults.set(roformerBackendType, forKey: PreferenceKeys.taisRoformerBackendType) }
    }
    var backupInfoDismissed: Bool { didSet { defaults.set(backupInfoDismissed, forKey: PreferenceKeys.backupInfoDismissed) } }
    private(set) var advancedDiagnosticsEnabled: Bool
    private(set) var advancedDiagnosticsExpiresAtMs: Int64?

    /// Android `delayAll` = every part delayed.
    var delayAll: Bool { delayAlbumCarousel && delaySongMetadata && delayProgressBar && delayControls }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        developerMode = defaults.bool(PreferenceKeys.developerMode, default: false)
        delayAlbumCarousel = defaults.bool(PreferenceKeys.fullPlayerDelayAlbum, default: true)
        delaySongMetadata = defaults.bool(PreferenceKeys.fullPlayerDelayMetadata, default: true)
        delayProgressBar = defaults.bool(PreferenceKeys.fullPlayerDelayProgress, default: true)
        delayControls = defaults.bool(PreferenceKeys.fullPlayerDelayControls, default: true)
        showPlaceholders = defaults.bool(PreferenceKeys.fullPlayerPlaceholders, default: true)
        transparentPlaceholders = defaults.bool(PreferenceKeys.fullPlayerPlaceholderTransparent, default: false)
        applyPlaceholdersOnClose = defaults.bool(PreferenceKeys.fullPlayerPlaceholdersOnClose, default: false)
        switchOnDragRelease = defaults.bool(PreferenceKeys.fullPlayerSwitchOnDragRelease, default: true)
        appearThresholdPercent = defaults.int(PreferenceKeys.fullPlayerDelayThreshold, default: 98)
        closeThresholdPercent = defaults.int(PreferenceKeys.fullPlayerCloseThreshold, default: 0)
        vocalAttenuation = min(max(defaults.double(PreferenceKeys.taisVocalAttenuation, default: 0), 0), 1)
        roformerBaseUrl = defaults.string(PreferenceKeys.taisRoformerBaseUrl, default: "")
        roformerApiName = defaults.string(PreferenceKeys.taisRoformerApiName, default: "")
        let keychain = defaults === UserDefaults.standard
        usesKeychain = keychain
        roformerApiKey = keychain ? "" : defaults.string(PreferenceKeys.taisRoformerApiKey, default: "")
        roformerExtraArg = defaults.string(PreferenceKeys.taisRoformerExtraArg, default: "")
        roformerBackendType = defaults.string(PreferenceKeys.taisRoformerBackendType, default: "GRADIO_SPACE")
        backupInfoDismissed = defaults.bool(PreferenceKeys.backupInfoDismissed, default: false)
        advancedDiagnosticsEnabled = defaults.bool(PreferenceKeys.advancedPerformanceDiagnosticsEnabled, default: false)
        advancedDiagnosticsExpiresAtMs = (defaults.object(forKey: PreferenceKeys.advancedPerformanceDiagnosticsExpiresAt)
            as? NSNumber)?.int64Value
    }

    /// Reads the Keychain secrets once (the Experimental screen and the BS-RoFormer job call it before using the
    /// key). A key an older build left in `UserDefaults` moves into the Keychain here.
    func loadSecretsIfNeeded() {
        guard usesKeychain, !secretsLoaded else { return }
        secretsLoaded = true
        let account = PreferenceKeys.taisRoformerApiKey
        var key = SettingsBackup.keychainString(account) ?? ""
        if let legacy = defaults.string(forKey: account) {
            if key.isEmpty, !legacy.isEmpty, SettingsBackup.setKeychainString(account, legacy) { key = legacy }
            defaults.removeObject(forKey: account)
        }
        isLoadingSecrets = true
        roformerApiKey = key
        isLoadingSecrets = false
    }

    /// After a settings restore: the Keychain may hold a new key.
    func reloadSecrets() {
        secretsLoaded = false
        loadSecretsIfNeeded()
    }

    /// Android `setDelayAllFullPlayerContent`.
    func setDelayAll(_ enabled: Bool) {
        delayAlbumCarousel = enabled
        delaySongMetadata = enabled
        delayProgressBar = enabled
        delayControls = enabled
    }

    /// Android `setAdvancedPerformanceDiagnosticsEnabled`: a 24-hour session.
    func setAdvancedDiagnostics(_ enabled: Bool, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        advancedDiagnosticsEnabled = enabled
        defaults.set(enabled, forKey: PreferenceKeys.advancedPerformanceDiagnosticsEnabled)
        if enabled {
            let expires = nowMs + 24 * 60 * 60 * 1000
            advancedDiagnosticsExpiresAtMs = expires
            defaults.set(nowMs, forKey: PreferenceKeys.advancedPerformanceDiagnosticsStartedAt)
            defaults.set(expires, forKey: PreferenceKeys.advancedPerformanceDiagnosticsExpiresAt)
        } else {
            advancedDiagnosticsExpiresAtMs = nil
            defaults.removeObject(forKey: PreferenceKeys.advancedPerformanceDiagnosticsStartedAt)
            defaults.removeObject(forKey: PreferenceKeys.advancedPerformanceDiagnosticsExpiresAt)
        }
    }
}
