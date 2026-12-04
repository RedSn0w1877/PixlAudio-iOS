# Full-bleed player cover + why animated covers never moved (iOS), 2026-12-04

Branch `player-fullbleed` (from `main`). Port of Android PR #77 (`handoff/2026-12-04-player-fullbleed.md`, merge
`23df3c1`). Owner: (a) "no album cover movement"; (b) "remove the blur ... replace the full screen thing and the bottom
part ... just seamlessly continue the song cover instead of faking it with blurred colors". No rounded card in portrait.

## What changed

### Player (portrait)

- **PixlFoundation `PlayerFullBleed`** (pure, `PlayerFullBleedTests`, Android's numbers): `aspectFill` (Kotlin integer
  maths), `videoShortSidePx`, `topScrimStops` / `bottomScrimStops` (smoothstep, 7 stops), `scrimAlphas` (dark
  0.40 / 0.56 / 0.80, light 0.32 / 0.50 / 0.74), `topScrimExtra` 48 pt, `bottomScrimLead` 140 pt, `gestureBand`.
- **`PlayerFullBleedCover.swift`** (new): `PlayerFullBleedCover` = `ArtworkView` aspect-filled over the whole player
  (status bar and top bar included) + `AnimatedCoverLayer` (the `AVPlayerLayer` is already `.resizeAspectFill`, so it
  crops the same way); `PlayerFullBleedScrim` (one black `LinearGradient` per size and theme, no hit testing);
  `PlayerFullBleedGestureArea` = the band between the top bar and the title, full width: swipe to skip, tap = album,
  double tap = like + heart, long press = quick actions, VoiceOver actions (identifier `player.cover`);
  `PlayerCoverDrag` (an `@Observable` x the band writes and only `CoverDragEffect` reads, so a drag frame re-renders
  one modifier, not the player or the artwork view).
- **`NowPlayingView`**: portrait = cover + top scrim in the background (fade from 8 %, like the old cover), bottom scrim
  as the song block's background (starts 140 pt above the title row, down to the bottom edge, fades from 8 %), gesture
  band where the card slot was. No ambient background in portrait (any style). Title, artist, seek bar and times use
  the album's tone 90 (`onBase`: dark `onPrimaryContainer`, light `primaryContainer`); controls unchanged.
- **Landscape is unchanged**: `width > height` keeps the old card slot (`PlayerCoverCard`, `PlayerCoverLayout.place`)
  over the picked ambient style, as Android keeps its landscape layout. iOS has no separate landscape player, so the
  card stays only for that case.

### Animated covers

- **ISRC from any row**: `SongISRC` reads `PersistenceActor.spotifyIsrcs(spotifyId:)` (every row of the track, first
  valid one), not `spotifySong(...).first`.
- **Search fallback**: PixlNet `CatalogIsrcSearch` (`/v1/catalog/us/search?term=<main artist> <title>&types=songs&limit=10`,
  same host / token / Origin as the lookup; strict match: normalised titles equal, featured credits and remaster /
  explicit / version tags dropped, live / remix / instrumental kept; main artist among the credits as whole names;
  lengths within 3 s; closest length wins) and `CanvasIsrcFinder` (actor: library first, search only when the network
  rule allows a lookup, 512 answers remembered per process, hits handed to `SongISRC.remember`, which fills
  `SpotifySongRecord.isrc` where empty via `PersistenceActor.setIsrcWhereMissing`; no schema change).
- **Rendition**: target = the drawn short side (`PlayerFullBleed.videoShortSidePx`, screen in pixels); when nothing is
  that large, `HlsVariantPicker` takes the cheapest of the largest (2 % size tolerance: 1078×1438 at 4 Mbps beats
  1080×1440 at 14 Mbps).
- **Reasons**: `CatalogTokenProvider.lastFailure` (`page HTTP 403`, `no script bundle in page`, `bundle HTTP 404`,
  `no web token in bundle`, or the transport error's kind); token failures start with `token: `
  (`CatalogCanvasSource.tokenPrefix`); the resolver's 2-minute rest keeps the failure's message.
- **`AnimatedCoverController`**: `Diagnostics.step` (`isrc`, `token`, `lookup`, `network`, `rendition`, `device`,
  `player`) and `isrcOrigin`; `gateReason` (`offline`, `Wi-Fi only, and this network is metered`, `Low Data Mode on a
  metered network`); `onDeviceBlock` (Low Power Mode / Reduce Motion), `onNoFirstFrame` (8 s watchdog in
  `CoverVideoUIView`, state buffering / ready / paused / idle), `onPlaybackError(detail:)` (the NSError domain and code,
  plus the underlying one). Failures go to the diagnostics log, category `AnimatedCover`, step and reason only.
- **Developer › Maintenance › "Animated cover"**: `status · stopped at <step> · reason · ISRC from library|search ·
  source · shape · rendition · cache hit|looked up now · video on disk`; steps `1 ISRC` .. `7 video player`.

## Tests

PixlFoundation `PlayerFullBleedTests` (11); PixlNet `CatalogIsrcSearchTests` (10), `CanvasIsrcFinderTests` (5),
`CatalogTokenProviderFailureTests` (3), plus the resolver's resting reason and the picker's full-bleed case in
`CanvasTests`. Recorded reply `Fixtures/canvas/search_songs_blinding_lights.json` copied from Android. All PixlNet and
PixlFoundation tests pass on Windows (`ci\swiftw.cmd test --filter PixlNetTests --filter PixlFoundationTests`).
Rows in `docs/test-parity.md`; parity table in `docs/parity.md`.

## Not done / to check on the phone

- Not seen on a phone: the full-bleed picture under the top bar's glass, the scrims' strength on very bright covers,
  the long-press preview on the clear gesture band (the system lifts a transparent shape), the decode size of the
  aspect-filled still (the screen's height in pixels, capped by Album art quality).
- Songs without art show `ArtworkView`'s placeholder note, scaled with the full-bleed square.
- Android's `CanvasLiveCheck` (live network) has no iOS twin.
