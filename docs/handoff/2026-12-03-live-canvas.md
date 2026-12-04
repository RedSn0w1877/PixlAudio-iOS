# Animated covers (live canvas) + player cover card (iOS), 2026-12-03

Branch `live-canvas` (from `everything`). Port of Android `live-canvas` (`handoff/2026-12-03-live-canvas.md`): owner's
"properly implement a live canvas pipeline, and remove the colorful blur near the bottom, and bring the song cover down
halfway". User-visible name: **"Animated covers"**; never name where the videos come from (no "Apple" anywhere in UI
strings, CI checks).

## What changed

- **PixlNet `Canvas/`** (pure, tested on Windows and CI): `CanvasModels` (shape, cover, lookup, resolution, cached row,
  `CanvasCachePolicy` 30 d / 7 d / 2 min / 1 d skew), `CanvasResolver` (actor; cache → sources, first find wins, shared
  in-flight lookups), `CatalogCanvasSource` (the one `songs?filter[isrc]` request, album and video choice, host allow-list,
  401/403 retry once, configured-token fallback to the web host), `CatalogTokenProvider` (actor; configured token, else
  the scraped `AMPWebPlay` JWT, 300 s margin, one scrape at a time), `HlsVariantPicker` (Android's rule) and
  `HlsMediaPlaylist` (iOS: a variant as one file), `CanvasGate` (`AnimatedCoversMode` + Android's table).
- **PixlFoundation `PlayerCoverLayout`**: `place` (Android's integer maths), `verticalBias = 0.5` (the one "how far down"
  knob), 24 pt gutter, 16 pt min gap, 32 pt corners, `dragOffset` / `dragAlpha` (Android `PlayerHeroMath.dragOffset`),
  `commitDirection` (64 pt), fade 0.45 s, release 15 s, `targetShortSidePx`.
- **App `Services/Canvas/`**: `AnimatedCoverController` (Android `AnimatedCoverStateHolder`: `playable`, `diagnostics`,
  `follow`, `prepareVideo`, `onFirstFrame`, `onPlaybackError`, next-song prefetch), `CanvasVideoCache`,
  `FileCanvasCacheStore` + `DefaultsCanvasTokenStore`, `SongISRC` (the lyrics lookup's ISRC logic, now shared;
  `LyricsService` calls it). Wired in `AppEnvironment.animatedCovers` (one ephemeral, cookie-less `URLSession`); followed
  from `RootView` (`.task` keyed on the song id and the setting, so a queue edit never resets the cover).
- **Player** (`NowPlayingView`): the full-bleed `AlbumCarousel` hero, its blurred copies and veil are gone from the
  player; the cover is `PlayerCoverCard` in the free space between the top bar and the title (a `GeometryReader` slot,
  laid out once per size). The Blended cover ambient style draws nothing in the player now (`NowPlayingView.ambientStyle`);
  the other styles stay. `AlbumCarousel` / `ProgressiveBlurHero` are still in the tree (the artist and playlist headers use
  the hero; the carousel is unused now and can go).
- **Card** (`PlayerCoverCard.swift`): art + `AnimatedCoverLayer` + heart burst, clipped to the 32 pt shape, on clear glass
  tinted `surfaceContainerHigh`. Gestures: the shared `HorizontalPanRecognizer` (now reporting the raw release distance,
  `onRelease`) for the rubber-banded skip, tap / double tap / long press / VoiceOver actions as before.
- **Video**: `CoverVideoUIView` (an `AVPlayerLayer` view; muted `AVQueuePlayer` + `AVPlayerLooper`, aspect fill, no display
  sleep hold, background policy `.pauses`). Invisible until `isReadyForDisplay`, then a 0.45 s fade; a new song snaps back
  to the still; any failure hides it, drops the file and its mark. Plays only while the sheet is expanded and no cover
  (lyrics, sync editor) is over the player, the scene is active, the setting is on, no Low Power Mode, no Reduce Motion.
  Kept 15 s after it stops, then released.
- **Settings**: Appearance › Now playing › "Animated covers" (Always / Wi-Fi only / Off) after Player background
  (`animated_covers_mode`, `AppearanceSettings.animatedCoversMode`, backup type table, restore reload). Developer ›
  Maintenance › "Animated cover" under "Tempo and loudness" (`AnimatedCoverDiagnosticsRow`).

## Where iOS differs from Android, and why

- **Answers in a cache file, not the database.** `Caches/animated_covers/answers.json`: a SwiftData model needs a
  `SchemaV3` + migration that can't be tried without a phone, and a failed migration loses the library (same reasoning
  as `BlockedArtistsStore`). Losing the file costs only lookups.
- **Video = one file per rendition, not a segment cache.** AVFoundation can't route HLS segments through an app cache
  (resource loaders see playlists and keys only). The catalog's renditions are one fragmented MP4 addressed by byte
  ranges (checked live 2026-12-03, fixture `hls_tall_variant_664x886.m3u8`), so `CanvasVideoCache` fetches it in one
  ranged request and the looper plays the local file. To keep Android's data rules, nothing is fetched until the card
  wants to play (or the next-song prefetch is allowed): the first play waits for the file (still cover meanwhile), then
  every loop and replay is offline. A rendition that is not one fMP4 (TS, encrypted, separate files are joined) streams
  as HLS and is not cached. 150 MB LRU by last use (modification date touched on use).
- **Gating words**: Wi-Fi only = Wi-Fi or Ethernet, not a hotspot (`isExpensive`), not Low Data Mode; Data Saver = Low
  Data Mode; battery saver = Low Power Mode; remove animations = Reduce Motion; "started" = scene active.
- **Configured token**: read from Info.plist `PixlCatalogToken` (not set in `project.yml`; add a build setting if one is
  ever wanted). Without it the web token is used, as on Android by default.

## Tests

PixlNet `CanvasTests.swift` (42: gate, resolver, source, token, variant picker, one-file plan) and PixlFoundation
`PlayerCoverLayoutTests` (8) — all of Android's cases on its recorded fixtures (`Fixtures/canvas/`), plus iOS ones. Passed
locally (`ci\swiftw.cmd test --filter Canvas --filter Hls --filter CatalogToken --filter PlayerCoverLayout`). Rows in
`docs/test-parity.md`.

## Not done / to check on the phone

- Not run on a phone: the first-frame fade, the looper on a local fMP4, the card's pan next to the sheet's drag, and the
  Low Power / Reduce Motion stops want a look.
- Same gaps as Android: no title/artist search for songs without an ISRC, no lock-screen animated artwork, no server kill
  switch. The risk note on the web token (Android `builds/animated-artwork-research.md` §7) applies here too.
- No UI-test demo state plays a video (UI tests never look anything up; the card shows the still).
