# Design — a port of PixlAudio, with Liquid Glass in place of Material

**The port rule (owner decision 10, 2026-09-30 — overrides everything older):** every iOS screen reproduces the
Android PixlAudio screen — layout, structure, order, sizes, spacing, corner radii, content, behaviour and
album-art colour theming. **Only the Material elements change**, into Apple's real Liquid Glass. SF Pro (the system
font) at PixlAudio's sizes and weights. Owner: *"I want the layouts and design to look exactly like PixlAudio.
nothing change. but the material elements are replaced with liquid glass… that's why I'm calling it a port not a
remake."* Reviewers compare every screen side by side with Android: *same layout as PixlAudio, glass instead of
Material, nothing else changed.*

Sources of truth, in order: the Compose code under the Android repo's `presentation/**` and `ui/theme/**` (exact dp
and sp: 1 dp = 1 pt, 1 sp = 1 pt), then the screenshots in [`design-refs/`](design-refs/) (real Android PixlAudio,
Beta 2: `pp_*.png`; current Library › Songs: `owner-library-songs-2026-09-30.png`).

## Material → Liquid Glass mapping

| PixlAudio (Material 3) | iOS port | Design system |
|---|---|---|
| Pill / chip / quick-action button, Beta chip, Shuffle pill | Glass capsule (`glassEffect` in `Capsule`, interactive); tinted when Android filled it | `GlassPillButton` |
| Tabs / segmented buttons / filter chips (Library tabs) | Row of glass capsules; the selected one is tinted glass that glides (`glassEffectID` in a `GlassEffectContainer`). **library-motion (2026-12-03):** the Library tabs and Search filters are one 48 pt glass track with a springy `primary` interactive glass pill that stretches, squashes and can be dragged (glass on glass, like the lens tab bar) | `GlassPillRow`, `SegmentedPillTabs` |
| `FilledIconButton` / `FilledTonalIconButton` / icon buttons | Glass circle, interactive | `GlassCircleButton` |
| FAB / big circular play button | `.glassProminent` / strongly tinted glass circle (the one primary action) | `GlassCircleButton(tint:)` |
| `Card`, `Surface`, greeting card, mix cards, settings groups | Rounded glass panel, same radius; Android's fill colour becomes the glass tint | `GlassCard` |
| Song list item (`EnhancedSongListItem`) | Glass rounded card, same geometry; playing = capsule + brighter `primaryContainer` glass | `SongCard` |
| `TopAppBar` with large title + actions | Same title in SF Pro + glass action circles | `LargeHeader` |
| Section title + subtitle (+ refresh button) | Same text styles, optional glass circle | `SectionHeader` |
| Bottom `NavigationBar` (custom compact bar, 3 icons) | **New UI 2026-11-16:** the split pill — a big see-through glass capsule (Home + Library, gliding tonal selection) and a glass circle (Search); on Search they flip into a Home circle and the search field (see Shell › Split-pill bar). Earlier: the liquid-lens capsule (2026-10-02) | `GlassNavBar` |
| Full player cover, portrait (`PlayerFullBleedCover`, player-fullbleed 2026-12-04: the cover fills the whole player, two neutral black scrims) | The same: the art and the animated cover fill the player edge to edge (aspect fill), two black `LinearGradient` scrims for legibility only (not glass, not a fake of it); the top bar's glass sits over the picture | `PlayerFullBleedCover`, `PlayerFullBleedScrim` |
| Full player cover card, landscape (`PlayerCoverCard`, live-canvas 2026-12-03: a 32 dp rounded card on `surfaceContainerHigh`, centred in the space above the title) | The same card (32 pt continuous corners, 24 pt sides, `PlayerCoverLayout`); its `surfaceContainerHigh` fill is clear glass tinted at `GlassTint.surface`, under the art and the animated cover | `PlayerCoverCard` |
| Mini player (player sheet, collapsed) | **New UI 2026-11-16:** a see-through glass pill floating 12 pt above the split-pill bar, lightly tinted with the album's `primaryContainer` (`GlassTint.miniPlayer`); **redesign 2 (2026-11-25):** the progress is a 3 pt line near the pill's bottom (the ring round play / pause is gone; see Redesign batch 2). Earlier: glass bar tinted at `container` | `MiniPlayerBar` |
| `ModalBottomSheet` | System sheet (glass by itself) + PixlAudio's sheet layout inside | `SheetScaffold` + `.pixlSheet()` |
| Ripple, state layers | Glass `.interactive()` highlight; `PressScaleButtonStyle` for fills sitting on glass | `GlassStyle.swift` |
| Tonal elevation, shadows | None (glass depth) | — |
| Material shapes (cookie / squircle morphs), Material motion | Rounded/continuous shapes, interruptible springs; **redesign 2:** the `MaterialShapes` badges behind icons and covers (Cookie9, Sunny, Flower, Clover4, SoftBurst, Cookie6) are drawn as the same outlines (`ExpressiveBadgeShape`, fills, never glass) | `PixlMotion`, `RedesignKit` |
| Material You dynamic colour (wallpaper) | PixlAudio's brand scheme (`ArtworkTheme.brandPair`, from `0xFF6C4FF5`) — iOS has no wallpaper colours | `ThemeColors.brand` |
| Album-art colour scheme (`ColorSchemeProcessor`) | Same algorithm, ported bit-exact (`PixlLibrary/ArtworkTheme`) | `ThemeStore`, `ColorExtractor` |

Forbidden in `App/` (CI, `ci/check-forbidden.sh`): Material / Compose names as identifiers (`Ripple…`,
`FloatingActionButton`, `FAB…`, `…TonalElevation`, `MaterialTheme`, `Material3`, `Material…` types) and fake glass
(`.ultraThinMaterial`, `.thinMaterial`, `.regularMaterial`, `.thickMaterial`, `.ultraThickMaterial`, `.bar`,
`UIBlurEffect`, `UIVisualEffectView`). Palette role names (`primaryContainer`, …) are PixlAudio's and fine.

## Colour

- `ThemeColors` (`DesignSystem/Theme.swift`) exposes all 48 PixlAudio palette roles as `Color`
  (`theme.onPrimaryContainer`), backed by PixlLibrary's `ColorRoles`. Two environment values:
  - `\.appTheme` — the app chrome (Android's `MaterialTheme.colorScheme` outside the player): the **accent
    scheme** (Settings › Appearance › Accent Color, iOS-only; PixlAudio's violet `brandPair` by default), or the
    album scheme when *player theme = Global*;
  - `\.playerTheme` — the current song's album scheme (Android `LocalMaterialTheme` in the player / mini player);
    equals `appTheme` when nothing plays or album theming is off (Player Theme "Accent Color", stored `dynamic`).
- The accent (owner request 2026-10-07, see § Accent colour): a picked colour becomes
  `ArtworkTheme.accentPair(seed:)` — TonalSpot's surfaces, secondary, tertiary and role tones with the primary at
  the pick's own chroma (≥ 36), so the primary family is vivid in light mode and pastel (tone 80) in dark mode, and
  surfaces / icons take a faint cast of its hue as with the violet. Album schemes are unchanged. Never hard-code the
  violet: read `theme.primary` & co.
- `ThemeStore` follows the current song (`.task(id:)` in the shell) and `player_theme_preference_v2`,
  `album_art_palette_style_v1`, `album_art_color_accuracy_v1`; `ColorExtractor` decodes the art at 128 px and runs
  the ported seed selection + scheme generation off the main thread, cached in memory and `ArtworkThemeRecord`
  (key `<artwork>|<style>|accuracy_<n>|algo_v7`, like Android).
- Where Android **filled** a surface with a role, the port **tints glass** with it, at the strength in `GlassTint`:
  `prominent` 0.85 (primary action / selected item), `container` 0.62 (album-coloured panels: mini player, playing
  song, mix cards), `surface` 0.28 (neutral panels), `bar` 0.6 (the bottom bar, which content scrolls under). Text keeps Android's `on…` role.
- Light and dark as Android: schemes come in pairs; `app_theme_mode` forces one. Lyrics and the player background
  follow their own rules (always dark lyrics).

## Type

`PixlTextStyle` (`DesignSystem/Typography.swift`) mirrors `ui/theme/Type.kt` in SF Pro: same size, weight, line
height and tracking; apply with `.pixlFont(.bodyLarge)` / `.pixlFont(.bodyLarge, weight: .semibold)` /
`.pixlFont(.custom(size: 15, weight: .semibold, tracking: -0.2))`. Names match the Compose roles so calls port 1:1.
Text scales with Dynamic Type (like sp), capped at 1.6× to keep fixed bars intact.

| Role | pt | weight | line | tracking |
|---|---|---|---|---|
| displayLarge / Medium / Small | 48 / 36 / 30 | bold / bold / regular | 56 / 44 / 38 | 0 |
| headlineLarge / Medium / Small | 32 / 28 / 24 | semibold | 40 / 36 / 32 | 0 |
| titleLarge / Medium / Small | 22 / 18 / 14 | regular / medium / medium | 28 / 24 / 20 | 0 / 0.15 / 0.1 |
| bodyLarge / Medium / Small | 16 / 14 / 12 | regular | 24 / 20 / 16 | 0.5 / 0.25 / 0.4 |
| labelLarge / Medium / Small | 16 / 14 / 11 | medium | 20 / 16 / 16 | 0.1 / 0.5 / 0.5 |

Icons: a Material 24 dp icon ≈ an SF Symbol at 20 pt.

### Expressive type (weight × width)

Android plays Google Sans Flex's axes; iOS plays SF Pro's: nine weights and a width axis (compressed, condensed,
standard, expanded), optical sizes built in. `DesignSystem/ExpressiveType.swift` is the toolkit (pure decisions in
PixlFoundation `ExpressiveType.swift`, unit-tested):

- **Fit by width** — `FitWidthTitle(text:face:narrowest:lines:)` keeps a hero title's size and takes the widest
  width at which it fits without breaking a word (`.artistHero` 46 pt black, `.playlistHero` 34 pt heavy,
  `.playerTitle` 26 pt heavy, all from expanded down). Measured with UIKit once per text × width × Dynamic Type size.
- **Emphasis** — `.expressiveEmphasis(isSelected, .navLabel)` on a `Text` moves weight and width together
  (`.navLabel`, `.chip`, `.tab`); `.contentTransition(.interpolate)` morphs the variable font instead of
  cross-fading. Toggle selection inside `withAnimation` so the container moves with the label.
- **Collapsing title** — a `CollapsingTitleState` fed by `.trackingTitleCollapse(state, distance:)` on the page's
  scroll view; `FitWidthTitle(…, collapse: state)` morphs narrower and lighter per stop (`CollapseRamp`) while its
  resting face holds the layout, and `CollapsedBarTitle(text:state:)` (17 pt bold condensed) fades into the top bar
  on the last stop. Only those two views observe the state, a few times per collapse; the page never re-renders
  while scrolling.
- **Times** — `.pixlTimeFont(style)` or `ExpressiveFace.time` (tabular digits).

Hero faces are drawn at the weight given (already heavy); `ExpressiveFace(style:width:)` applies `PixlWeightBoost`
to build a face from a Type.kt role. Reduce Motion drops the morph animations.

## Spacing, radii, geometry

`Tokens` (`DesignSystem/Tokens.swift`) holds the values used across screens, each naming its Compose source:
spacing, `Shapes` radii (8/16/24) plus card 28, mix card 32, content panel 34, quick action 20; the shell geometry;
mini player, song card, top bar and tab-row metrics. Add screen-specific values next to the screen, with the
Compose file they come from.

## Glass usage

- Real Liquid Glass only: `glassEffect(_:in:)`, `Glass.regular` / `.clear`, `.tint`, `.interactive`,
  `GlassEffectContainer`, `glassEffectID`, `glassEffectUnion`, `.buttonStyle(.glass / .glassProminent)`.
  `pixlGlass(in:tint:interactive:)` is the house helper.
- One variant per context: `.regular` everywhere; `.clear` only over media (player/lyrics backgrounds) with ~35 %
  dimming when the art is bright (`relativeLuminance > 0.6`).
- No glass on glass inside one element: a control sitting on a glass card/bar is a fill with `PressScaleButtonStyle`
  (mini-player transport, the song card's ⋮), or joins the card with `glassEffectUnion`. (The lens tab bar's
  accent glass pill was an owner-requested exception, as is the springy tab pill on its track (`SegmentedPillTabs`);
  the split-pill bar's selection is a fill.)
- Clusters of separate glass shapes share a `GlassEffectContainer` whose `spacing` is **smaller than the gap**
  between them, so they render together but never blend at rest.
- Sheets use the system presentation; never override `presentationBackground`.
- Accessibility: standard glass adapts to Reduce Transparency / Increase Contrast / Reduce Motion; every icon-only
  button has an accessibility label; 44 pt targets where Android had 48 dp.

## Performance with glass

Rows and cards are glass here, so: lazy stacks (`LazyVStack` / `LazyVGrid`), **one** glass layer per row and no
container per row, art decoded off the main thread at display size (`ArtworkView` → `ArtworkPipeline`, memory hit
on the first frame), no per-frame state in rows (playing indicator = system symbol effect), no sorting/formatting
in `body`. Playback position is never observable (`PlaybackStore.positionMs()` on demand).

Transitions (tab switches, pushes, sheets, the player sheet) have their own rules — what was slow on the first
install and what prevents it now: [`docs/performance.md`](performance.md).

## Shell (stage 4)

PixlAudio's layout (Android `MainActivity.MainUI`, default nav style, compact bar), `Shell/RootView.swift`:

- Content: the selected tab's `NavigationStack`, full screen. All three stacks stay alive (scroll state kept).
- Bottom, inset 16 pt from the sides and sitting on the home-indicator safe area: the **mini player** (64 pt
  capsule, 32 pt corners, glass tinted with the album's `primaryContainer`) floating **8 pt** above the **tab bar**.
- Tab bar (owner change 2026-10-01: "just an ios liquid navbar just with the accent color as the gliding glass
  pill"): a floating `.regular` glass capsule, 62 pt (54 pt in compact mode), Home, Search, Library evenly spread —
  19 pt semibold symbol over a 10 pt semibold label (`.primary`), symbols only (21 pt) in compact mode. Behind the
  selected tab, inset 4 pt, a capsule pill of glass tinted with the accent (`primary` at `GlassTint.prominent`); the
  selected symbol is filled and `onPrimary`. The pill glides to a tapped tab (`PixlMotion.selection`); press and drag
  along the bar and it follows the finger (interactive spring), swells 1.12× while held, lights the tab under the
  finger with a selection haptic, and settles on the nearest tab on release. Reduce Motion: no swell, short ease.
  Re-tapping the selected tab pops it to its root. Android's NavBar Style (default / full width) setting is gone;
  compact mode remains. Not the system `TabView` bar: its selection platter can't take the accent colour and the
  player sheet expands from the mini player slot above the bar.
- **2026-10-02 (owner: "the pill doesnt go clear or expand, and it doesnt refract text underneath. use like a demo
  thing online"):** the bar is now built on the system's liquid lens, following the open-source FabBar (MIT,
  github.com/ryanashcraft/FabBar). Outside UITabBar, only UISegmentedControl has that lens, so `LiquidTabBar` puts a
  segmented control in a capsule of interactive `UIGlassEffect` (2 pt padding).
  - **Glyphs:** the segments' labels and background images are hidden. PixlAudio's glyphs (18 pt semibold symbol over
    a 10 pt semibold label; 21 pt symbol alone in compact mode) are drawn inside each segment view, so the lens
    magnifies them.
  - **Pill and lens colour:** `selectedSegmentTintColor` is the accent (`primary` at `GlassTint.prominent`), the
    resting pill. A filled, accent-tinted copy of each glyph is masked to the lens' presentation frame by a display
    link that pauses after three still frames. That copy is `onPrimary` at rest and `primary` while the finger is
    down, when the lens is clear.
  - **Touch:** the lens moves on touch down and the selection changes on touch up; a re-tap pops the tab to its root.
  - **Fragility:** segments and lens are found by class name (`UISegment`, `_UILiquidLensView`). If iOS changes
    that hierarchy, the glyphs aren't injected and the control falls back to its own segment titles.
- **2026-10-03 (owner: "an auto compact version that removes the labels and shrinks the distance between the icons
  and makes it smaller and … a bit shorter as well when the user scrolls"):** scrolling a tab root down 36 pt
  minimizes the bar. The labels cross-fade out (21 pt symbols alone) and the capsule narrows to 58 pt per tab and
  lowers to 48 pt, centred, on a UIKit spring (0.5 s, bounce 0.2). The mini player follows it down. Scrolling 36 pt back
  up, coming within 24 pt of the top, switching tabs, pushing or popping restores it. The minimized bar
  stays fully interactive (lens and all). Reduce Motion: the shape changes without the spring.
  (`MinimizesTabBarOnScroll`, `Router.isTabBarMinimized`, `LiquidLensBarView.setShape`.)
- **Split-pill bar (new UI stage 2, 2026-11-16; supersedes the single lens capsule above):** see Shell › Split-pill bar below.
- **Song picker LOCAL / CLOUD (2026-10-03, owner: "the same liquid magnifying mechanism as the main home screen"):**
  `LiquidSegmentedPicker` puts the same lens in a 56 pt glass capsule, with inline glyphs (16 pt symbol beside a 14 pt
  bold label) in `onSurface`, and the accent pill with `onPrimary` glyphs.
- **Sheet tab capsules on the lens (2026-10-03, owner: "the navbar here isn't Liquid Glass sliding implemented"):**
  the song options OPTIONS / INFO, devices CONTROLS / DEVICES and song picker LOCAL / CLOUD capsules are one
  `LiquidTabCapsule` (56 pt, accent pill, `onSurface` glyphs, filled symbol inside the lens, selection haptic).
- **Full player chrome (2026-10-03, owner: "make the 2 buttons at the top like liquid transparent buttons and the …
  shuffle repeat etc buttons … be liquidified"):**
  - The collapse, output, queue, lyrics and AI DJ buttons are clear glass with `onPrimary` at
    `GlassTint.playerChrome` (0.14), down from 70–80 %, which read as solid.
  - The toggle row lost its cream capsule. Each segment is its own interactive clear-glass shape in one
    `GlassEffectContainer`: off is lightly tinted with an 18 pt corner radius; on is filled with its fixed role and becomes a pill.
- The bars float over the tabs as an overlay (no layout space, docs/performance.md); content scrolls under the
  see-through glass, and every tab root and route reserves the bars' room inside its own stack
  (`BottomBarsClearance`: tab bar + mini player + 12 pt on a root, the mini player + 12 pt on a pushed screen, as
  Android pads by `bottomBarHeight + MiniPlayerHeight`), so the last rows scroll up above the bars. Android's bottom
  gradients behind its bar (Home, Search) are gone.
- The bar shows only at a tab's root — every pushed screen hides it (Android `routesWithHiddenNavigationBar`); the
  mini player then sits alone with 32 pt corners.
- The mini player is the collapsed player sheet (stage 8): tap or drag it up to expand (see Stage 8 notes).
- Root screens draw their own PixlAudio headers (system navigation bar hidden); pushed placeholders use the
  system bar for now — stages replacing them with PixlAudio's top bars must keep the back swipe working.

### Split-pill bar (new UI stage 2, 2026-11-16)

Owner decision on the approved mockups (`iOSHome`, `iOSLibrary`, `iOSSearch`): one big pill and one small pill side
by side, floating at the bottom, see-through glass (no heavy frosting). `GlassNavBar` (SwiftUI; the lens bar's
UIKit `LiquidTabBar` is gone, `LiquidSegmentedPicker` / `LiquidTabCapsule` keep the lens for sheet tabs). Pure
rules in PixlFoundation `SplitPillNav` (tested).

- **Geometry:** 64 pt tall (54 compact, 48 minimized), 16 pt from the screen sides, 10 pt between the shapes; the
  circle is as wide as it is tall. Both are `Glass.regular.interactive()` in one `GlassEffectContainer` (spacing
  4 pt, below the gap), untinted.
- **Home / Library:** the big capsule holds the two segments 5 pt in, 4 pt apart: symbol beside a 15 pt label
  (`EmphasisFaces.navInline`: medium standard → heavy expanded on the selected one, morphing the variable font). The
  selected segment takes a 1.3 : 1 share (`SplitPillNav.emphasisWeight`, mockup flex) and sits in a tonal capsule
  (`primaryContainer` at `GlassTint.container` with a hairline; glyph `onPrimaryContainer`, filled symbol). A custom
  `Layout` (`NavSegmentsLayout`) places the segments and the capsule from the same spans, so a change glides the
  capsule and resizes the segments in one animated layout pass (`PixlMotion.selection`). The circle is Search.
- **Touch (the lens' behaviour, kept):** a finger down lifts the selection — the capsule swells 1.06×, clears to
  30 % and the label under it turns `primary` — and it follows the finger from segment to segment (the wide
  segment under the finger gives the drag hysteresis at a boundary). The tab changes on release; releasing on the
  selected tab pops it to its root and restores a minimized bar (`Router.select`). A cancelled touch drops the lift
  (`@GestureState`). Selection haptic on every change.
- **Search (the flip):** the shapes keep their glass and ids and swap sizes: the big capsule shrinks into the Home
  circle, the circle grows into the search field. Contents cross-fade (`PixlMotion.selection`), so it reads as one
  liquid morph. The field is the one that used to sit at the top of the Search page: bound to `Router.searchText`,
  `primary` search symbol and placeholder, clear button once there is text, search key → `Router.submitSearch()` →
  the page records the query (`searchSubmission`). The Search page now shows a large "Search" title with the
  settings circle. No voice button: the app has no speech search.
- **Keyboard:** the bars step aside for the keyboard as before, except on Search, where the bar is the field and
  rides 8 pt above the keyboard (the mini player still steps aside; the page keeps room for the bar). Keyed to the
  tab, not to focus: focus drops a moment before the keyboard's hide notification on submit.
- **Minimized on scroll:** labels go; the big capsule narrows to 58 pt per segment (`SplitPillNav.minimizedWidth`)
  and both shapes lower to 48 pt, the pair centred; on Search the field just lowers. Compact mode: symbols only,
  54 pt, full width.
- **Accessibility:** each segment is a button (`navBar.home`, `navBar.library`; selected trait); the circles are
  `navBar.search` / `navBar.home`; the field is `search.field`, its clear button `search.clear`. Under the expanded
  player the bar leaves the accessibility tree and takes no touches. Reduce Motion: no swell, short eases, no font
  morph.
- **Performance:** only `NavTabsPill` re-renders while a finger moves, and only when the segment under it changes;
  the hit test is arithmetic on a width measured once per size. The field's keystrokes re-render the bar alone (the
  shell passes a binding and never reads the text).

### Now playing and mini player (new UI stage 3, 2026-11-16)

Owner decisions on the approved mockups (`iOSPlayer`, `iOSPlayerMenu`, `iOSHome`'s mini player); they override the
mockups where they differ (the mockup's square cover became full bleed). Pure rules in PixlFoundation
`ProgressiveHero` / `ProgressRing` (tested).

- **Hero (`ProgressiveBlurHero`'s layers round the carousel; the artist and playlist pages use the view itself with
  `HeroGradients.header`):** the queue's covers fill the top edge to edge, sized to the screen rather than the cover
  (`ProgressiveHero.playerLayout`: the blurred copy is fully in where the title starts, at 70 % of the hero, and the
  hero runs on about 200 pt below it, to the transport — about 85 % of the screen; the sharp part is `blurEnd` of it
  and the square cover is scaled to fill it, cutting a little of its sides). `AlbumCarousel(fullBleed: CarouselHero)`:
  no corners, no gaps, no shrink while paused; swipe, tap for the album, double-tap to like and the long-press quick
  actions all stay. Sharp at the top; from 54 % of the hero (near the screen's middle) one pre-blurred copy of the
  cover (`BlurredArtworkCache`, the blended-cover background's 128 px Core Image blur, deduplicated in flight) fades in
  along a smootherstep mask and covers it from 70 % (where the sharp art is cut by a plain clip, never masked); the
  copy is mirrored below the square to reach the hero's bottom. Every carousel page — and so the scroll view — is as
  tall as the whole hero: the sharp cover at its top (the only part that takes the page's taps) and, on the focused
  page and its two neighbours, its own copy (`HeroBlurredCopy`, flattened with `drawingGroup`) down to the hero's
  bottom, so a swipe moves one melting picture; while the player is collapsed only the focused page has one (no blur
  jobs or flattened layers for prefetched pages or a hidden screen). Nothing of the hero is drawn outside its frame
  (2026-11-16 fix: the copies used to overflow pages only as tall as the sharp part and were cut at their bottom edge,
  a hard line right above the title). One static veil of the album's `primaryContainer` (`HeroVeil`) rises with the
  blur to 45 % so the title reads, and from 75 % everything — copy, fallback and veil — melts along smootherstep to
  exactly nothing at the hero's bottom edge (about 175 pt, under the title, the seek bar and the transport), so the hero
  dissolves into the card's fill and whatever ambient background is on, with no line. A 32 % black scrim behind the
  status bar and the top bar, eased to nothing, keeps the clear-glass chrome legible over bright art. Without a copy
  (no art, not blurred yet, the blur failed) the page colour takes its place under the same mask, as a plain masked
  fill outside the flattened layer (the album colour animates on every song change, and it must not redraw the big
  texture); pages further from the focused one carry that fallback too, so a jump across several songs never scrolls a
  bare cut past. A swap (new copy, copy ↔ fallback) fades the incoming layer in over 0.3 s while the outgoing one stays
  opaque, then fades that out (`ProgressiveHero.swapOpacities`): a plain cross-fade left the opaque band 75 % covered
  half way and showed the cut for 0.3 s. No live blur and no per-frame work: the gradients are static (`HeroGradients.player`, 16 stops per eased
  band). The seams are tested in PixlFoundation (`ProgressiveHeroSeamTests`: every layer 0 at the bottom edge, the cut
  only where the copy is opaque, no step in the composite). The carousel style setting (peeks) can't apply to a
  full-bleed hero, so its Settings › Appearance row is gone (the value stays stored for backups).
- **Top bar:** collapse circle; output pill joined to the ⋯ menu (`PlayerMoreMenu`, the queue pill's place and shape).
- **⋯ menu (system liquid menu):** Listen — Spatial audio (opens the Spatial audio sheet; subtitle: the profile, or
  "… Not playing right now."), Sing (the lyrics screen's request: vocals off / on through the instrumental, subtitle
  its state; off while switching or on Spotify Connect), Ask Taizo; the song — Add to playlist, Go to album, Go to
  artist (picker for several), Share; Sleep timer, Song details. Spatial audio and Sing are gone from the player's
  visible controls (the lyrics screen keeps its own Sing segment).
- **Title row:** `FitWidthTitle(.playerTitle)` — 26 pt heavy SF Pro at the widest width that fits one line (expanded
  → compressed, then truncation), re-measured only when the song, width or text size changes; the artist at 18 pt
  medium (tap: artist / picker; long press: the primary artist); a 48 pt clear-glass Queue circle (`player.queue`)
  where the like button was; while a song is prepared its icon gives way to a spinner (the title's width never
  changes for it).
- **Seek bar, quality label and transport:** unchanged (`PlayerSeekBar`, `AnimatedPlaybackControls`).
- **Bottom split pills (`PlayerActionPills`):** the bar's pair at the player's bottom, 16 pt from the sides, 10 pt
  apart, 64 pt tall: a big clear-glass capsule with Shuffle · Repeat · Like (equal segments 5 pt in, 4 pt apart; an
  "on" segment sits in a tonal capsule — `primaryFixed` / `secondaryFixed` / `tertiaryFixed` at `prominent` — that
  fades and swells in; ids `player.shuffle` / `player.repeat` / `player.favorite`, selected trait) and a Lyrics circle
  (`player.lyrics`, opens the lyrics screen). The lyrics More sheet keeps `PlayerToggleRow`.
- **Lyrics toolbar:** the lyrics themselves are unchanged; only the bottom toolbar takes the split pills — a big
  clear-glass capsule with Translate · Sing · options (`Tokens.PlayerPills` metrics, the active segment in a tonal
  accent capsule) and a Back circle where the player's Lyrics circle sits.
- **Mini player:** floats as its own pill 12 pt above the bar (`Tokens.Shell.miniPlayerSpacing`, was 8), see-through
  (`GlassTint.miniPlayer` 0.5 since 2026-12-30, was 0.34, first `container` 0.62). Play / pause shrinks to a 34 pt glyph button on the pill's glass
  (`onPrimaryContainer` glyph on an 8 % wash of it, not a `primary` disc: the mockup's bare glyph) inside a 44 pt,
  2.5 pt ring (`MiniPlayerProgressRing`: `onPrimaryContainer` 18 % track, `primary` arc from 12 o'clock, round cap), so
  the ring is the one `primary` mark there. Previous and next keep their fills. The ring
  samples the clock on a `TimelineView` only while playing and on screen, as often as the arc's end moves about a point
  (`ProgressRing.tickInterval`, 0.25–2 s: ~1.3 s for a 3-minute song); paused it draws once (and again after a seek).

### Artist page (new UI stage 4, 2026-11-16)

Owner decisions on the approved `iOSArtist` mockup (they override it where they differ). Pure rules in PixlFoundation
`HeroHeader` (tested): hero height, the title's collapse window, the overscroll / parallax response, the header and
play-count texts.

- **Hero (`ProgressiveBlurHero`, `HeroGradients.header`):** the artist image (else the first song's cover, else a
  placeholder glyph) fills the top edge to edge, `HeroHeader.height`: width ÷ 0.92 on a portrait phone (390 → 424 pt,
  the mockup's 360 pt plus the status bar), at most 60 % of the screen, at least 300 pt. Sharp at the top, blurred from
  36 % down (one pre-blurred copy, `BlurredArtworkCache`), veiled with the page's `surface` to 45 % and melted into the
  page from 78 % to nothing at its bottom edge (smootherstep). A 32 % scrim sits behind the status bar and the bar.
  Pulled down, it stretches from its bottom edge by exactly the pull; scrolled, it trails the page by 30 % (`visualEffect`, render phase, no state).
- **Title block on the blurred part, 16 pt in:** the name in `FitWidthTitle(.artistHero)` — 46 pt black SF Pro at the
  widest width that fits two lines (expanded → compressed), with a soft `surface` shadow; as it scrolls under the bar
  it morphs narrower and lighter on three stops (`CollapsingTitleState`, fed by `trackingTitleCollapse`; the window
  runs from 48 pt before the name reaches the bar until it is under it), and on the last stop the bar shows the
  condensed name (`CollapsedBarTitle`) over a page-coloured fade. Then "N Songs · M Albums" (15 pt, 80 %) — the app has
  no monthly listeners, so that line carries the counts — ending in "· Following" when the last listening-history
  sync's Spotify follows include the artist (`ImportedPlayIdentity.isFollowed`, whole normalised name). Then Play (a
  52 pt prominent glass capsule tinted `primary`; plays every song in order and turns shuffle off when playback starts,
  like the playlist's Play — a blocked artist's page asks "Play anyway?" first and leaves shuffle alone) and Shuffle (a
  52 pt clear glass circle, `detail.shuffle`), one `GlassEffectContainer`. **No Follow toggle yet (needs the owner):**
  the follows are read-only (`user-follow-read`); following or unfollowing needs the `user-follow-modify` scope (every
  linked account reconnects once) and a Spotify artist id, which library artists don't keep.
- **Bar (pinned):** back circle (`detail.back`), the collapsed name, the ⋯ menu (`artist.more`): Choose artist image /
  Choose a new image (`artist.editImage`, the photo picker — Android's pencil), Remove custom image (when one is set),
  Block / Unblock artist. The pencil circle and the image confirmation dialog are gone; their actions are in the menu.
- **Most played** (the old section, the mockup's "Popular"): the artist's five most played songs as grouped
  `SongCard`s with art; the second line is the play count ("12 plays", `HeroHeader.plays`) instead of the artist
  (`SongCard.subtitle`). The play circle plays them. Hidden when nothing has been played.
- **Albums:** a horizontal shelf of 132 pt covers (18 pt corners), title and year (else the song count); tap opens the
  album (or plays it when the library has no album page for it), the context menu has Play and Go to album.
- **All songs:** the page's original list, unchanged — one collapsible glass section per album, newest year first,
  rows without art in the 50 % `surfaceContainerLow` group.
- **Performance:** the page body re-renders only when the library, play counts or a measured height change; scrolling
  re-renders only the name's morphing layer and the bar title, a few times per collapse; the hero's stretch and
  parallax run in `visualEffect`.

### Playlist page (new UI stage 5, 2026-11-16)

Owner decisions on the approved `iOSPlaylist` mockup (they override it where they differ). Pure rules in PixlFoundation
`PlaylistHero` and `PullToFind` (tested); the hero geometry is the artist page's (`HeroHeader`, `Tokens.PageHero`).

- **Hero (`ProgressiveBlurHero`, `HeroGradients.header`), same treatment as the artist page:** the playlist's own
  image, else its colour cover (the colour edge to edge with its icon large in the sharp part), else the first song's
  cover in the playlist's own order (`PlaylistHero.art`; re-sorting the list never swaps it), else a placeholder glyph.
  The page is themed from that art (`ArtworkThemed`). Overscroll stretch and 30 % parallax in `visualEffect`.
- **Title block on the blurred part, 16 pt in:** the name in `FitWidthTitle(.playlistHero)` (34 pt heavy SF Pro at the
  widest width that fits two lines, collapsing narrower and lighter under the bar, where `CollapsedBarTitle` takes
  over). Then the meta line (15 pt medium, 80 %): "Made by Taizo · N Songs · 1 h 52 min" — the owner only for generated
  playlists (`isAiGenerated`, with the sparkles badge) or imported ones ("From Spotify", the disc badge); the user's own
  playlists show just the count and duration. Then Play (prominent glass capsule tinted `primary`, `playlist.play`;
  turns shuffle off, as before) and Shuffle (clear glass capsule, `playlist.shuffle`), equal widths, one container.
  **No "Edit with Taizo":** Ask Taizo (`AppSheet.taisChat`) opens without context, so there is no way yet to hand it a
  playlist. **No description line:** playlists have none.
- **Bar (pinned, the shared `HeroTopBar`):** back (`detail.back`), the collapsed name, Sort Songs (`playlist.sort`) and
  ⋯ (`playlist.more`) — system menus, left out of a glass container like the old bar. The ⋯ menu is unchanged (Find,
  Edit, Set default transition, Export, Download all, Process all on-device / in cloud, Delete). The mockup's download
  circle stays in the menu.
- **Songs:** a `surfaceContainerHigh` card (8 pt in, 28 pt corners) under the hero: the edit row first (Add, Remove,
  Reorder — unchanged, the inactive modes now `surfaceContainerHighest` so they read on the card), then the
  `PlaylistSongRow`s as before (glass rows, drag handles and drop-to-reorder, remove buttons, swipe to queue, ⋯ → song
  info, blocked-artist dimming). Each row is its own item of the page's lazy stack.
- **Find in playlist:** pulling the page down past its top (72 pt) opens it (not while reordering / removing); the
  field pins under the bar on the page colour and the hero gives way to the matching songs (the keyboard would cover
  them below the hero). Scrolling 60 pt with nothing typed puts it away; Cancel brings the page back. The scroll
  observer works on zones (`PullToFind.zone`), so it acts only when a threshold is crossed.
- **Performance:** the page body re-renders on library / sort / mode / Find changes, not on scroll; scrolling re-renders
  only the name's morphing layer and the bar title (a few times per collapse); one pre-blurred layer for the hero.

## Screen map (Android → iOS)

| Android screen / sheet | iOS route / presentation | View (file) | Stage |
|---|---|---|---|
| Home | tab `.home` root | `HomeView` (Features/Home/HomeView.swift) | 7b |
| Daily Mix / Your Mix / Recently Played / Stats | `.dailyMix` `.yourMix` `.recentlyPlayed` `.stats` | `DailyMixView` `YourMixView` (Features/Mixes), `RecentlyPlayedView` (Features/Home), `StatsView` (Features/Stats) | 7b |
| Beta info / Changelog / Jobs sheets | `AppSheet.betaInfo/.changelog/.jobs` | `HomeInfoSheet` (Features/Home) | 7b |
| Search | tab `.search` root | `SearchView` (Features/Search) | 7c |
| Library (tabs, action row, songs/albums/artists/playlists/folders/liked) | tab `.library` root | `LibraryView` (Features/Library) | 7a |
| Album / Artist / Genre / Playlist detail | `.albumDetail` `.artistDetail` `.genreDetail` `.playlistDetail` | Features/Detail/*View.swift | 7a |
| Create / edit playlist | `.playlistEditor(playlistId:)` | `PlaylistEditorView` (Features/Playlists) | 7a |
| Settings + categories | `.settings`, `.settingsCategory(_:)` | `SettingsView`, `SettingsCategoryView` (Features/Settings) | 7d |
| Palette style, Experimental, Artist settings, Device capabilities, About, Licences, Easter egg, Quick fill | `.paletteStyle` … `.quickFill` | Features/Settings/*View.swift | 7d |
| Delimiters / word delimiters | `.delimiterConfig`, `.wordDelimiterConfig` | Features/Delimiters | 7d |
| Equalizer | `.equalizer` | `EqualizerView` (Features/Equalizer) | 7d |
| Transitions | `.editTransition(playlistId:)` | `EditTransitionView` (Features/Transitions) | 7d |
| Diagnostics (iOS only) | `.diagnostics` | `DiagnosticsView` (Features/Developer) | done |
| Player sheet (expanded) | `AppCover.nowPlaying` | `NowPlayingView` (Features/NowPlaying) | 8 |
| Queue / Song info / Sleep timer | `AppSheet.queue/.songInfo/.sleepTimer` | `QueueSheet`, `SongInfoSheet`, `SleepTimerSheet` | 8 |
| Karaoke lyrics / lyrics options | `AppCover.lyrics`, `AppSheet.lyricsOptions` | `LyricsView`, `LyricsOptionsSheet` (Features/Lyrics) | 9 |
| Lyrics sync editor | a cover nested in `LyricsView` / `EditSongSheet` (`LyricsSyncRequest`); `AppCover.lyricsSync(songId:)` only for `-screen lyricsSync` UI tests | `LyricsSyncEditorView` (Features/LyricsSync) | 10 |
| YouTube login (+ device-code dialog, cookie paste) | `.youTubeLogin` | `YouTubeLoginView` (Features/YouTube) | 11 |
| Playback test ("Test playback" / "Deep probe", Android: Spotify dashboard cards) | `.playbackDiagnostics` | `PlaybackDiagnosticsView` (Features/YouTube) | 11 |
| Offline download card (song sheet) | inside `SongOptionsSheet` | `OfflineDownloadCard` (Features/YouTube) | 11 |
| Spotify dashboard / browse | `.spotifyDashboard`, `.spotifyBrowse(query:)` | Features/Spotify | 12 |
| Accounts | `.accounts` | `AccountsView` (Features/Accounts) | 12 (Spotify card), 11 (YouTube links) |
| AI playlist sheet (Daily Mix sparkle button) | `AppSheet.aiPlaylist` | `AiPlaylistSheet` (Features/AI) | 13 |
| AI Playlist Lab (Library › Create playlist › With AI) | `AppCover.aiPlaylistLab` | `AiPlaylistLabView` (Features/AI) | 13 |
| TAIS DJ chat (Experimental › TAIS DJ; player's Taizo button) | `AppSheet.taisChat` | `TaisChatSheet` (Features/AI) | 13 |
| Setup | `AppCover.setup` | `SetupView` (Features/Onboarding) | 15 |
| TAIS Studio "Make an instrumental" card (was "Remaster Song"; Experimental, song sheet), on-device models panel (iOS only) | inside `ExperimentalSettingsView` / `SongOptionsSheet` | `TaisStudioProgressCard`, `OnDeviceModelsPanel` (Features/Tais) | 14 |
| Lyrics screen instrumental card + the toolbar's Sing segment (replaced the floating instrumental toggle, owner 2026-10-07) | inside `LyricsView` | `InstrumentalRenderAction` (Features/Tais), `LyricsSingSegment` (Features/Lyrics/LyricsChrome) | 14, lyrics page |
| Backup export / restore | `AppCover.backupExport`, `.backupImport` | `BackupExportCover`, `BackupImportCover` (Features/Backup) | 15 |
| Cover Flow: a view of Library › Albums (tools row List \| Grid \| Cover Flow, inline `CoverFlowAlbumsPage`); full screen by turning the phone on Albums | `AppCover.coverFlow(rotated:)` | `CoverFlowView` (Features/CoverFlow) | cover-flow, coverflow-albums |
| Plus / license debug, nav-bar corner radius | — (dropped: everything unlocked; Material-only setting) | — | — |

Stage 7d notes: settings rows are glass shapes inside a group clipped to 24 pt (the Compose `clip` on the
group), 2 pt apart (`Features/Settings/Components/SettingsRows.swift`); every settings screen uses
`SettingsScaffold` (Android `CollapsibleCommonTopBar`). Dropped as Material-only or Android-only, each noted in
its view: album-art palette style, nav-bar corner radius, smooth corners, the visual-style switch, the Plus card and
licence debug tools, battery optimisation, Chromecast autoplay, Hi-Fi float output, offload-ready formats and the
ExoPlayer tile. TAIS tools in Experimental are UI shells until the TAIS stages.

Settings reorganisation (owner request 2026-10-22, both apps, same structure and texts): the main list is Accounts,
Appearance, Playback, Equalizer, Lyrics, Sing, Gestures & haptics (`behavior`), Library & storage (`library`), AI
features, Backup & Restore, About — then a last group with the **Developer mode** switch
(`ExperimentalSettings.developerMode`, key `developer_mode_enabled`, per device and out of backups) and, while it is on,
the Developer and Device capabilities rows. `SettingsMainEntry.everyday` / `.developerOnly` /
`ordered(developerMode:)` give the order. A category's technical rows form an "Advanced" block at its bottom
(`SettingsAdvancedSubsection`, or `SettingsAdvancedHeader` + its own groups on AI features), drawn only in developer
mode and never resetting what it holds; the same switch gates the Spotify dashboard's testing side, About's build
line, the lyrics sheet's "Lyrics debug info", the player's file-info text, the backup picker's technical sections and
the restore "Schema" line. The Gestures page is gone (its switches are inline, under Android's wording); Lyrics and
Sing are categories of their own (`LyricsSettingsSection`, `SingSettingsSection`); texts are the NEW keys of
`SettingsReorgStrings.swift`. `SettingsStore.ephemeral()` (UI tests) starts with developer mode on.

Dropped settings (final review, 2026-10-03), because iOS can't honour them:
- Playback › "Keep playing after closing": iOS ends the app — and its playback — when it is swiped away from the app
  switcher, so neither choice could be kept; background audio plays on otherwise. The key stays for backups.
- AI › Music intelligence › "Discover beyond my library": on Android it adds online catalog songs to Home's
  discovery shelves; the iOS Home has no catalog source. The key stays for backups.
- Appearance › App Language shows only when the app has more than one localisation (English only for now).
Kept as on Android although unused there too: the Home collage pattern and auto-rotate rows; the Experimental
full-player loading steps. "Auto-scan .lrc files" stays as it is (sidecar lyrics are always read at play time, as
on Android).

## Seams — who owns what

Shared files (stage 4; change only with a reason, in a small commit, and say so in the stage report):
`Core/Routes.swift` (all routes), `Shell/*` (router, root, destinations), `DesignSystem/*`, `Stores/*`,
`Persistence/SchemaV1.swift`, `AppEnvironment.swift`, `Demo/UITestLaunchRouter.swift`.

Parallel stages **own and replace** only these:

- **Stage 5 (playback):** `App/Playback/**` — a `PlaybackEngine` implementation (dual-deck AVPlayer), audio session,
  Now Playing; one line in `AppEnvironment.init` swaps `DemoPlaybackEngine` for it on non-UI-test launches.
- **Stage 6 (library import):** `App/Library/**` — a `LibraryImporting` implementation writing through
  `PersistenceActor` (add queries in `extension PersistenceActor` files there), `ArtworkPipeline.embeddedArtworkLoader`;
  one line in `AppEnvironment.init` passes the importer to `LibraryStore`.
- **Stage 7a:** `Features/Library/**`, `Features/Detail/**`, `Features/Playlists/**`.
- **Stage 7b:** `Features/Home/**`, `Features/Mixes/**`, `Features/Stats/**` (Home, mixes, recently played, stats, home
  sheets). `HomeStore` (in `AppEnvironment.home`) owns `ListeningHistoryStore` — the `playback_history.json` events
  behind Recently Played, Stats, the greeting and the recommendations. Stage 5's `ListeningStatsTracker` reports each finished
  listening span there through `PlaybackServices.recordHistory`, wired in `AppEnvironment` (Android
  `PlaybackStatsRepository.recordPlayback`); stage 15's backup restore calls `importEvents(_:)`.
- **Stage 7c:** `Features/Search/**` and `LibrarySearchProvider` (on `SearchIndex`; `SearchModel` re-indexes it on
  every library snapshot).
- **Stage 7d:** `Features/Settings/**`, `Features/Delimiters/**`, `Features/Equalizer/**`, `Features/Transitions/**`;
  extends the category objects in `Stores/SettingsStore.swift` (append keys to `PreferenceKeys`).
- **Stage 8:** `Features/NowPlaying/**`, `Features/Queue/**`, `Features/SongInfo/**`.
- **Stage 9:** `Features/Lyrics/**`, drives `LyricsStore`. **Stage 10:** `Features/LyricsSync/**`.
- **Stages 11 / 12 / 15:** `Features/YouTube/**`, `Features/Spotify/**`, `Features/Accounts/**` +
  `Features/Onboarding/**`; they update `AccountsStore`.
- **Stage 13 (AI):** `Services/AI/**`, `Features/AI/**`; `env.ai` (`AIService`, built on first use) holds the
  orchestrator, the AI playlist state (`AIPlaylistController`) and the DJ chat (`TaisChatModel`). Lyric translation is
  the `LyricsTranslating` seam (`Core/LyricsTranslating.swift`, `env.ai.lyricsTranslator`) for stage 9's lyrics
  options. The DJ's catalogue fallback uses the Search seam's Spotify / YouTube Music providers (stages 11/12).

Rules for stages: keep each placeholder view's **type name and initialiser** (the router calls them); build from
the design-system components (extend them rather than forking); put new tokens next to their screen; add a
`-screen` id per new screen state only through `DemoScreen` (one line each); every Apple API used for the first time
goes into `docs/api-notes.md`.

## Screenshot ids (UI tests)

`-uiTest -screen <id> -appearance light|dark [-song n] [-paused] [-noSong]`. Every `AppRoute`, `AppSheet` and
`AppCover` has an id (`DemoScreen`, App/Demo/UITestLaunchRouter.swift; e.g. `albumDetail`,
`settingsCategory.appearance`, `queue`, `nowPlaying`), plus `home`, `search`, `searchResults`, `library`,
`miniPlayer` (library with a vivid song: album-tinted mini player) and `miniPlayerAlone` (pushed screen: bar
hidden). The ready element of each is `screen.<id>`. Stage 4 shots: home, library, miniPlayer, miniPlayerAlone in
light + dark; search, settings, nowPlaying, diagnostics.

`-accent RRGGBB` (UI tests only) starts any screen with that accent colour (Settings › Appearance › Accent Color);
shots taken with it carry a suffix (`settingsCategory.appearance-dark-accentRed`, `home-dark-accentGreen`). Accent
swatches are `settings.accent.<preset id>` / `settings.accent.custom`, the row `settings.accentColor`.

Stage 7a ids (Library tab on screen, ready `screen.library` plus the page/sheet id): `libraryPlaylists`,
`libraryAlbums` (grid), `libraryAlbumsList`, `libraryAlbumsCoverFlow` (Cover Flow inline), `libraryArtists`, `libraryLiked`, `librarySelection`
(three songs selected), `librarySort`, `libraryReorderTabs`, `libraryMultiSelection`, `libraryCreatePlaylist`,
`libraryAddToPlaylist`; `songOptionsInfo` (the ⋮ sheet on its Info page); `playlistEdit` (editor on the first demo
playlist, Icon tab with a star), `playlistAddSongs`, `playlistOptions`, `playlistReorder` (reorder + remove modes),
`genreSort`. Shots: `UITests/LibraryScreenshotTests` (CI runs every `PixlAudioUITests` class).

## Stage 7a notes (Library, details, playlists)

- Library state lives in the screen: `LibraryModel` (sorted lists, recomputed off the main thread for large
  libraries), `LibraryPreferences` (Android keys: `library_tabs_order`, `*_sort_option`, `last_storage_filter`,
  `is_folders_playlist_view`, `playlist_song_order_modes`), `OrderedSelection` (multi-selection in selection order).
- Edits go through `LibraryEditor` (`env.libraryEditor`): the snapshot updates at once, then `PersistenceActor`
  writes and the launch cache is refreshed.
- Every song ⋮ opens `AppSheet.songInfo`, whose body is the ported `SongOptionsSheet` (Android `SongInfoBottomSheet`);
  other stages can present it the same way.
- Queue insertions (`playNext`, `addToQueue`) re-set the queue through the `PlaybackEngine` seam at the current
  position until stage 5 adds native inserts.

Stage 7c adds `-searchFilter all|songs|albums|artists|playlists`
(with `-screen search -searchQuery <q>`) and the shots searchEmpty, searchTyping, searchAll, searchSongs, searchAlbums,
searchArtists, searchPlaylists, searchNoResults (light + dark; `UITests/SearchScreenshotTests.swift`).

## Integration notes (run 3: stages 5, 6, 7a–7d merged)

How the stages meet now that they share one `main`:

- **Queue inserts:** `PlaybackStore.playNext` / `addToQueue` call the engine's native inserts (stage 5) and start
  playback when nothing is loaded; stage 7a's re-set-the-queue fallbacks were removed. `DemoPlaybackEngine` implements
  the inserts too, so UI tests see the queue change.
- **Listening history:** one owner of `playback_history.json` — Home's `ListeningHistoryStore`. The engine's sessions
  reach it through `PlaybackServices.recordHistory` (its own `PlaybackHistoryStore` is only the fallback when nothing is
  wired). The store reads the file before its first write, so a session recorded at launch never truncates history.
- **Equalizer and transitions:** `PlaybackServices.applySettings` uses stage 7d's `EqualizerPreferences.engineSettings`
  (saved custom presets, loudness) and the observed `globalTransitionSettingsJSON`; saving a playlist rule calls
  `PlaybackServices.reloadTransitionRules()`.
- **Music folders:** removed. The app is Spotify-only — nothing scans the phone, so Settings › Library & storage has
  no folder, rescan or excluded-directory rows and `LibraryIdentity.parentDirectory` is all that is left of the
  library-path helpers (a downloaded song's `parentDirectory` column).
- **Pill row accessory:** `GlassPillRow(accessory:)` is the one trailing action capsule (Library's Edit tab, the
  equalizer's Edit presets).
- **CI:** the shots job runs every `PixlAudioUITests` class (111 screenshots, ~42 min; timeout 90 min).
  `ci/export-shots.sh` keeps `.png` on ids containing a dot and strips Xcode's `_<n>_<UUID>` suffix wherever it
  lands (`settingsCategory.about-dark.png`).

### Visual review (run 3, `int-stage07` shots vs `docs/design-refs`)
Same layout, order and geometry as PixlAudio on Home, Library (all tabs), details, Search, Settings and its
categories, sheets; glass in place of Material; text legible in light and dark. Known differences, not bugs:
- **Type weight:** the Android screenshots render Google Sans Flex (rounded) much heavier than SF Pro at the same
  Type.kt weights, so iOS titles, tab labels and card text read lighter. Matching them would mean an optical weight
  bump in `Typography.swift` — an owner decision (decision 3 says "SF Pro at PixlAudio's sizes and weights").
- **Surface strength:** Material's solid containers (the orange "Comfort zone" mix card, the Play tile, the stats
  card) are tinted glass, so they read paler and see-through; list content shows through the mini player and the
  bottom bar while scrolling.
- **Demo data:** the screenshots use the generated demo library (placeholder art, a lavender seed), not real covers.
- **Now Playing** is still the stage-4 placeholder (stage 8).

## Stage 8 notes (player sheet, full player, queue, timer, song editor, devices)

- **One card, mini ↔ full** (Android `UnifiedPlayerSheetV2`): the shell keeps a `MiniPlayerSlot` where the mini player
  sits and draws `PlayerSheetHost` as a sibling above everything. The card interpolates from the slot (16 pt insets,
  64 pt, 32 / 10 pt corners) to the screen (no corners) with the expansion fraction in `PlayerSheetController`
  (`env.playerSheet`). `PlayerSheetMorph` is `Animatable`, so the springs (Android's expressive spatial spec to expand;
  stiffness 200 with fraction-dependent damping to collapse, plus the 0.97 squash) drive every derived value; the layers
  read the fraction from `\.playerSheetMetrics` in tiny fade modifiers, so neither a drag nor a spring re-renders the
  full player. Collapsed, the card is the album-tinted glass mini player; the glass fades out over the first 25 % and
  `primaryContainer` fades in (Android's glass mode).
- **Gestures:** drag the mini player up / the full player down (axis-locked, follows the finger, Android's 5 pt / 55 pt/s
  release rules), tap the mini player, the collapse circle, VoiceOver escape, or swipe in from the leading edge
  (predictive back). An upward flick on the expanded player opens the queue.
- **`AppCover.nowPlaying` is a request** the sheet consumes (the shell's cover binding skips it): every existing
  `router.present(AppCover.nowPlaying)` still opens the player. Lyrics (`AppCover.lyrics`) opens above the expanded
  player and returns to it; the sync editor opens in its own cover over the lyrics screen and returns there.
- **Full player** (`NowPlayingView`, Android `FullPlayerContent`): top bar, carousel (`carousel_style` peek styles),
  title/artist (+ artist picker for several credits), lyrics and AI DJ circles, `PlayerSeekBar` (≤ 4 Hz from
  `PlaybackStore.clock`), `AnimatedPlaybackControls` (weighted glass pills), `PlayerToggleRow`, the
  `player_ambient_style` background. Controls are clear glass tinted with the album roles (`playerGlass`).
- **Sheets:** `AppSheet.queue` (large; see-through `tallGlass` since 2026-10-07), `.sleepTimer`, `.devices`, `.artistPicker(songId:)`, `.taisChat` (stage 13's

- **Player changes (owner overrides of parity, Hoa 2026-10-07):**
  - *Top bar:* no "Now Playing" title and no cloud for streamed songs (Android shows them unless it casts). The output
    pill names the output for anything but the phone's own speaker (Spotify Connect, AirPlay, Bluetooth, wired, car;
    the kind, e.g. "Bluetooth audio", when the route has no name) and stays icon only on the speaker. It hugs its
    content (50 pt icon only, like Android's wrapped pill and the queue pill; no 190 pt cap) and the right-hand cluster
    has `layoutPriority(1)` over the bar's `Spacer`, so a name may use about width − 146 pt before it truncates at the
    tail. The dot marks only outputs that play elsewhere (Connect, AirPlay); "Connecting…" with a spinner while a
    Connect session starts. It springs on the name itself. VoiceOver: "Playing on <device>" / "Playing on this
    phone". `PlayerTopBar` no longer takes the song.
  - *Transport:* previous / next settle back 220 ms after the tap, like play/pause (Android holds a skip 600 ms).
  - *Favourite hearts* (full player, song sheet, lyrics More sheet) read `LibraryStore.observedSong(id:)` in their own
    small views (`PlayerToggles`, `SongFavoriteTile`, the More sheet's body): the library's song lookup is
    `@ObservationIgnored`, so a heart read through `song(id:)` stayed stale until something else redrew the view.
    `observedSong` also reads `revision`: use it only in small views, never in list rows, `NowPlayingView.body` or
    `LyricsView`. The lock screen's Like toggles the same favourite and follows edits made in the app.
  - *Tab bar under the expanded player (main health, 2026-10-07):* the bar's tabs are UIKit segments
    (`LiquidTabBar`), which SwiftUI's `accessibilityHidden` around the bar doesn't reach. They stayed in the
    accessibility tree under the toggle row and answered accessibility hit tests there (UI tests then tapped each
    toggle at its top-left corner, outside a toggle that is on). `HiddenWhilePlayerExpanded` now also sets
    `\.tabBarAccessibilityHidden`, and `LiquidTabBar` turns it into `accessibilityElementsHidden` on its view.
- **Sheets:** `AppSheet.queue` (large), `.sleepTimer`, `.devices`, `.artistPicker(songId:)`, `.taisChat` (stage 13's
  TAIS DJ chat, from the sparkles circle); `AppCover.editSong(songId:)`. The queue presents the song sheet, the timer and Save as
  playlist itself. The song sheet's edit button (`SongOptionsSheet(onEdit:)`) opens `EditSongSheet`.
- **Shared-file changes (all additive):** `Shell/RootView.swift` (slot + host, cover binding), `Core/Routes.swift`
  and `Shell/RouteDestinations.swift` (new cases, queue/timer detents), `AppEnvironment.swift` (`playerSheet`,
  `sleepTimer`), `DesignSystem/Components/MiniPlayerBar.swift` (`drawsGlass`), `Demo/*` (screen ids, demo engine queue
  edits, one featured credit on "Slow Burn"), `Features/Library/SongOptionsSheet.swift` (`onEdit`),
  `Library/TagOverrides.swift` (`artworkUri`). The file write-back (`TagWriteBack`) went with the local library: an
  edit is saved as a tag override only.

Stage 8 screenshot ids (`UITests/PlayerScreenshotTests`): `miniPlayer` (collapsed), `nowPlaying` (expanded; `-paused`
for pp_full), `queue`, `sleepTimer`, `songInfo`, `editSong`, `artistPicker` (song 16, two credits), `devices` —
the player's sheets open over the expanded player. Gesture tests: drag up from the mini player, collapse circle.
`nowPlaying.bluetooth` (2026-10-07): the expanded player with `AudioRouteMonitor`'s demo route ("AirPods Pro"; the
simulator always plays to its speaker), for the named output pill. Favourite tests tap the liked heart in
`nowPlaying`, `songInfo` and `lyricsOptions` and expect it to flip at once.

## Stage 9 notes (karaoke lyrics, lyrics services)

Port of Android `presentation/lyrics/**` + `components/LyricsSheet.kt` (`AppCover.lyrics` → `LyricsView`). Files:
`Features/Lyrics/` (screen, chrome, karaoke view, renderer, driver, background, More sheet, fetch dialog, demo content)
and `Services/Lyrics*.swift` + `Services/CJKRomanization.swift`.

- **Engine and driver:** PixlLyrics' ported `LyricsEngine` is stepped by `LyricsDriver`'s `CADisplayLink` (60–120 Hz)
  with `t = player position + sync offset`; only changed per-row values are written into `LyricRowState`s (y, scale,
  σ, alpha, activeness, hot, expand, culled). Hot rows (normally one or two) also read `LyricsHotClock.nowMs`, so a
  tick re-renders just those. The link pauses while playback is paused and the engine is at rest (a 150 ms poll
  notices outside seeks meanwhile). Signpost interval `LyricsEngine.step` (target < 0.5 ms).
- **Rows:** one `ZStack` of every row placed by `.offset(y:)` from the engine (no scroll view), `.scaleEffect` about
  the engine's pivot, `.blur(radius: σ)`, opacity = depth × presence (0 when culled). Heights come from
  `onGeometryChange` once per song / width. Word fill: each syllable (or emphasis grapheme) is a `Text` run tagged
  with `KaraokePieceAttribute`; `KaraokeTextRenderer` draws sung / unsung runs at their alphas, the active one through
  a destination-in ramp half a line height wide, with lift × activeness and the emphasis scale/spread/hop/glow.
  The whole layer is one compositing group blended `.plusLighter` (normal over bright art / increased contrast) and
  masked by the 10 %/12 % edge fade (top below the header + 48 pt, bottom above the controls + 96 pt).
  The renderer's `displayPadding` is vertical only: SwiftUI lays the drawn text out as wide as the box plus any
  horizontal padding, so trailing (duet) text drew ~20 pt towards the end, and start-aligned lines whose rows nearly
  filled the width drew one row fewer than their measured height (a row-tall gap under them).
- **Background:** `ArtworkSpriteBaker` (actor, LRU 4) bakes the four blurred sprites from the 96 px art into one 2×2
  atlas; `LyricsScene.metal` (twist, composite, grade, overlays, dither) fills the screen from a
  `TimelineView(.animation(minimumInterval: 1/30, paused:))`; 1.7 s crossfade; paused when hidden, in Low Power Mode
  or with a frozen UI-test clock. CI downloads the Metal toolchain when a runner lacks it (`ci/select-xcode.sh`).
- **Chrome:** Android's Material-mode cluster, each Material element as glass over the scrim: track pill (spinning
  54 pt art, playing bars), play/pause (78 pt, squircle ↔ circle, `tertiaryFixedDim` tinted glass), seek-bar pill
  (50 pt, wavy track), back · Translate · Sing · more (40 pt circles, 50 pt segments: capsule when active, 8 pt corners
  when not; Synced · Static until 2026-10-07), the sync-offset buttons, immersive "show controls" disc, sync chip. Over
  bright art the clear glass takes a 35 % black tint. Since 2026-10-07 the passive glass takes the full player's
  chrome breath and the cluster shares one container (see "Lyrics page" below).
- **Always dark, palette included:** the lyrics screen and the sync editor apply `alwaysDarkTheme(_:)` (Theme.swift),
  which forces `.dark` *and* re-resolves `appTheme` / `playerTheme` for dark. `preferredColorScheme(.dark)` alone left
  the palette the shell resolved for the system scheme, so with the phone in light mode the More sheet (and the fetch
  dialog) drew light-scheme roles — near-black `onSurface` rows, cream fills — on the dark system sheet (fixed
  2026-10-03; shots `lyricsMoreSheet.lightApp`, `lyricsMoreSheet.lightAppBottom`, `lyricsFetchDialog.lightApp`). The
  shuffle / repeat / favourite row at the sheet's end is the sheet's own (Android `BottomToggleRow`), not the screen's.
- **Sheets:** the More sheet is a system sheet with PixlAudio's groups as fills (inside glass), at half height since
  2026-10-07 so iOS draws it as floating glass; the fetch dialog is a centred glass card (32 pt) over a dim backdrop. Save Lyrics exports `.lrc` with `fileExporter`; import goes through
  `LyricsImportSecurity`.
- **Services:** `LyricsService` (actor): memory → stored row (`LyricsRecord.docJSON` holds Android's raw lyrics
  content) → JSON cache (`Application Support/lyrics/<id>.json`, Android `LyricsData`) → the song's scanned text, then
  the sources in the user's order (embedded tags incl. SYLT, AMLL + NetEase + LRCLIB in parallel, sidecar `.lrc`).
  `LyricsController` (main actor, `env.lyricsController`) drives `LyricsStore`, builds `PreparedLyrics` off the main
  thread, keeps per-song offsets (`lyrics_sync_offsets_json`) and runs the fetch dialog. UI tests never touch the
  network: the current song gets `LyricsDemoContent`.

Screenshot ids (`UITests/LyricsScreenshotTests`, `-screen lyrics` + `-lyricsDemo words|duet|lines|plain|none`,
`-lyricsFreezeMs <ms>`, `-lyricsBrightArt`, `-lyricsHighContrast`, `-lyricsImmersive`): lyricsWordFill (42 300),
lyricsEmphasis (47 600), lyricsInterlude (61 000), lyricsDuet, lyricsBrightArt, lyricsHighContrast, lyricsLineSynced,
lyricsPlain, lyricsNone, lyricsImmersive, lyricsLight, lyricsMoreSheet, lyricsFetchDialog, lyricsOptions,
lyricsCascade.f0…f7 (first-show cascade frames, live clock); since 2026-10-07 also lyricsSingActive and
lyricsSingRendering (`-screen tais.instrumentalActive|tais.instrumentalRendering -lyricsDemo words`); since
2026-10-22 also lyricsSingPreparingCloud, lyricsSingWaitingForWiFi and lyricsSingWaitingGap (`-screen
tais.singPreparingCloud|tais.singWaitingForWiFi|tais.singWaitingGap -lyricsDemo words`, `UITests/LyricsSingStatesTests`),
lyricsTranslateMenu (Translate held) and lyricsAdjustSyncLocked (2026-10-26: replaced lyricsShowAsPlainText).

### Lyrics page (2026-10-07, owner items 1 + 11; branch `s16-lyrics-page`)

Owner decisions (`docs/handoff/2026-10-07-plans/DECISIONS.md` › Lyrics page); every point departs from Android on
purpose and is listed in `docs/parity.md` row 25.

- **Translate · Sing replace Synced · Static.** Synced vs plain is automatic (synced when there is synced text); the
  More sheet's **Show as plain text** switch overrides it for the current song (the same `syncedOverride` /
  `overrideSongId` state the segments used; a new song resets it).
  - *Translate* (`LyricsTranslateSegment`): active while translations show. A tap shows / hides the lyrics'
    translations, or, when they have none, translates the synced lines on this iPhone into the phone's language
    (the system translator, `translationTask`; a spinner while it runs, cleared before the song guard so a song
    change can't leave it on). Plain-only lyrics: the segment looks dimmed and a tap explains that on-device
    translation needs synced lyrics. Touch and hold: **Translate via AI** (`env.ai.lyricsTranslator`, so the provider
    can change underneath) and **Show romanization** when the lyrics have it. The segment is a
    `Menu(content:label:primaryAction:)` (the tap is the primary action): a `contextMenu` on the glass button never
    opened inside the cluster's container on CI. The menu morphs out of the segment's glass, like `ShapedGlassMenu`.
  - *Sing* (`LyricsSingSegment`): the vocals off / on through the song's studio instrumental
    (`InstrumentalController.toggle()`, the in-sync 700 ms crossfade). Active ("Vocals off") while the instrumental
    plays. Without a render a tap starts the MDX-Net job ("Removing vocals 48 %" without the mic symbol, so it fits; the progress filling the segment
    under the label, content on the glass) and switches to the instrumental when it lands if the song is still on;
    a failure shows the job's reason in the toast. Off while the player switches and while Spotify Connect plays.
    Per song: a new song starts with its vocals. It replaces Android's `FloatingInstrumentalToggle`
    (`InstrumentalLyricsToggle` is deleted). With no lyrics the segments' slot stays empty and the empty state's
    instrumental card does the job, as before.
  - Each segment reads the controller / studio in its own small view, so a translation or a job's progress redraws
    only that segment. VoiceOver: fixed labels "Translate" / "Sing", the state as the value.
- **Keep screen on: always**, while the lyrics screen is open, paused too (`ScreenAwake.set(true, for: .lyrics)` on
  appear and when the app becomes active again, released on disappear). The switch is gone from the More sheet and
  from `LyricsViewPreferences` (the stored `keep_screen_on_lyrics` is removed at launch). In backups the key is
  `androidOnly` now: an old backup restores cleanly and lists it under skipped settings; it is never written or
  exported.
- **"0 liquid glass", the screen:** the passive glass (track pill, seek bar, Back / More circles, inactive segments,
  the sync-offset buttons) is tinted like the full player's chrome (`onPrimary` × `GlassTint.playerChrome`, 14 %)
  instead of the album container at about 34 %, which read as dark plastic; Increase Contrast keeps the container,
  and bright art keeps the 35 % black. Play/pause, the active segment and the discs stay at `GlassTint.prominent`,
  as strong as the full player's transport and active toggles. Play/pause, the seek bar, the toolbar and the sync
  row share **one** `GlassEffectContainer(spacing: 3)` so they sample the artwork together.
  The sync-offset row is built like the toolbar under it (new UI): one clear interactive glass capsule of
  `Tokens.PlayerPills` metrics (64 pt, 5 pt inset, 4 pt between segments), five equal columns that are the
  toolbar segments' 54 pt tap targets, labels in the segments' type (`bodyMedium` bold, SF Pro widths, tabular
  digits). Inactive segments have no fill of their own; the centre one is a sync-accent capsule while an
  offset is set (always mounted, fading and swelling in at `GlassTint.prominent` on the toolbar's spring), and
  displays and resets the per-song offset, one real minus (U+2212) in every value and label. 10 pt above the
  play/pause row (Android's `LyricsPillGap`; the seek row to toolbar gap stays 16 pt), in the cluster's
  one container; it materialises unless Reduce Motion is on. Controls stay visible while adjusting.
  "Add lyrics and sync them" got its own clear glass capsule. The fetch dialog's card is tinted 45 % (was 62 %) over
  a 35 % dim (was 45 %).
- **"0 liquid glass", the More sheet:** it opens at half height (`[.medium, .tallGlass]`), where iOS draws a sheet as
  floating Liquid Glass; at `.large` it turned opaque (the old `lyricsMoreSheet` shot). Rows stay soft `onSurface`
  8 % fills on that glass (no glass on glass), each group clipped to its outer corners like `SettingsGroup` (8 pt
  inside), so the first and last rows get the round corners whichever rows show. The alignment picker is the
  liquid lens (`LiquidTabCapsule`, Left / Center / Right, 56 pt; Android's buttons are 48; given the sheet's player
  palette, so the route-level copy over the app doesn't mix in the app accent), and shuffle / repeat /
  favourite is the full player's `PlayerToggleRow` (its heart reads `liked`, the observed lookup from the player fix).
  The Controls caption hides when no control row shows.
- **Kept on purpose:** lyric lines still fade out before the bars (no scroll-under; owner); the karaoke view's engine
  constants are untouched (AGENTS rule 7); the seek bar's glass stays non-interactive (an interactive glass scales
  under the finger and could pull the thumb away from it; the plan left this to a phone check); the track pill
  stays outside the container (inside it the outgoing and incoming pills could merge on a song change).

## Stage 10 notes (lyrics sync editor)

Port of Android `presentation/lyrics/sync/**` + `LyricsSyncEditorStateHolder` (`AppCover.lyricsSync` →
`LyricsSyncEditorView`), on PixlLyrics' `LyricsTapSync` / `LyricsExport` / `LyricsSyncDraftStore`.

- **Session** (`LyricsSyncSession`, created when the editor appears, closed with `.viewGone` when it disappears): phases
  Loading → Resume / Words / Intro / Manage → Tap (and Fix a line) → Preview, Android's dialogs as system alerts,
  notices as a glass pill. While open it
  pauses, suspends crossfades (`DualDeckEngine.suspendTransitions(owner: "lyrics_sync")`) and opens an exact-timing
  session (`beginExactTimingSession`: no hand-over; at the end of the song the engine pauses on it → "The song ended
  before the last N words"); `close()` restores the rate and both. Drafts autosave 1 s after a change to
  `Application Support/lyrics_sync_drafts` (Android's files), are flushed on close / background / song change and
  deleted after Save. Save stores `LyricsDocCodec.encode(doc)` with source `"user"` through `LyricsService.save`
  (user-synced lyrics win over every fetcher), learns the reaction offset from the nudge, and returns to the lyrics
  screen with Android's toast. Reaction offsets: Settings › Lyrics (100 ms speaker / 180 ms Bluetooth, chosen by the
  route at open).
- **Tap pad:** a UIKit touch surface under the SwiftUI pad stamps on touch *down* with `UITouch.timestamp` (latency
  removed from the player position); a hold ≥ 350 ms marks the word's end; extra fingers are taps; scale 0.97 + glow +
  `sensoryFeedback(.impact(weight: .light))` (the haptics setting). Speeds 1 / 0.75 / 0.5 use the engine's
  pitch-preserving rate.
- **Word marks** (Android's latest): the word being sung has a white 1.5 pt box with a spring pop (1.06 → 1, damping
  0.6 / stiffness 900); tapped words fill with the accent from the first to the last letter in 260 ms (right to left
  for RTL words, `TextScripts.isRtlWord`); the next word white; later words 40 %. Music breaks (> 5 s to the next
  anchor) swap the context for a countdown ring that reads the position per frame only while shown.
- **Glass:** Android's Liquid Glass palette as clear glass over the artwork — chips / ✕ / secondary buttons white 12 %,
  the pad white 16 % (36 pt corners), the preview panel black 32 % (32 pt corners), the accent (album `primary` when
  luminous enough, else `inversePrimary`) at `GlassTint.prominent` for Start / Save / the selected speed / the intro
  icons; 35 % black over bright art. Buttons inside the panel are fills. Preview uses the real `KaraokeLyricsView` with
  its own `LyricsDriver` on the editor's clock and the lyrics screen's appearance preferences.
- **Entry points** (reworked 2026-10-07, below): the lyrics More sheet's first row, the empty-state button and the sync
  chip open the editor over the lyrics screen; Edit song's "Change the words" (`.words`) and "Fix timing"
  (`.fixTiming`) open it over Edit song. Both start the song paused if another one is playing.
- **Shared-file changes (additive):** `Playback/DualDeckEngine.swift` (exact-timing session), `Stores/PlaybackStore.swift`
  (explicit `resume()` / `pause()`), `Services/LyricsController.swift` (`lyricsService`, shared with stage 14), `Features/Lyrics/LyricsView.swift`
  and `Features/SongInfo/EditSongSheet.swift` (each presents the editor in its own nested cover).

### Sync editor entry fix (2026-10-07)

Owner report from the phone: tap sync → "Getting the song ready…" → the editor disappears → nothing. Cause: the editor
replaced the lyrics screen in the app's single root `fullScreenCover(item:)` slot (`router.present(.lyricsSync)` while
`.lyrics` showed). Changing the item tears the shown cover down, and the editor's teardown navigated: its
`onDisappear` closed the session, and `close()` always called `onClosed`, which swapped the root cover or dismissed it
(through static "return to lyrics" flags shared by every instance). `close()` set `.closed`, which draws the spinner,
then the navigation took the editor away; on re-appear `guard session == nil` stopped any recovery. CI never saw it:
every editor test launched straight into `-screen lyricsSync`.

- **The editor is a nested cover.** `LyricsView` and `EditSongSheet` own `@State syncRequest: LyricsSyncRequest?` and
  `.fullScreenCover(item: $syncRequest)` → `LyricsSyncEditorView(songId:entry:onClose:)`; `onClose` clears the
  request. Android shows the editor as an overlay inside the full player (`LyricsSyncEditorOverlay`): one present
  animation, and closing lands on the same lyrics instance. The static `open(…)` and its flags are gone.
  `AppCover.lyricsSync` stays only for `-screen lyricsSync` UI tests (`CoverDestination` passes
  `router.dismissCover()`).
- **The More sheet row only records the request** (`syncAfterMoreSheet`); the sheet's `onDismiss` moves it into
  `syncRequest`, so the editor never presents while the sheet is still dismissing. Edit song no longer dismisses
  itself or asks the root for a cover while the song sheet below it is up (SwiftUI would hold the cover until that
  sheet closed).
- **Teardown never navigates.** `close(_ reason: SyncCloseReason)` (`user`, `saved`, `removed`, `songChanged`,
  `viewGone`): every reason restores the player, only `viewGone` skips `onClosed`. The view's `onDisappear` runs
  `close(.viewGone)` and drops the session, so a later appearance starts a fresh one. `onClosed` still runs once.
- **Errors instead of silent closes** (a screen with Close, Android's `Error` phase): opening while Spotify Connect
  plays ("Syncing only works on this iPhone. Switch playback back to this iPhone first.", Android `lyrics_sync_casting`;
  checked before anything is sent to the device), a Connect device taking over mid-session (taps kept as a draft, no
  pause, which would stop the speaker; `onChange(of: playback.remoteOutputName)`), a load longer than
  `openWaitMs` (8 s: "Couldn't get the song ready. Close and try again."), and the player unloading for more than
  600 ms ("Playback stopped."). The session stays open behind an error, so Close still restores the player.
- **Keep screen on:** `ScreenAwake` keeps one claim per owner (`.lyrics`, `.lyricsSync`) on the app-wide
  `isIdleTimerDisabled`, so the editor closing over the lyrics screen never lets the screen lock under it. While the
  editor is up the lyrics screen stops its display link and pauses its Metal background (the editor draws its own).
- **Notice pill:** it sits over the bottom of the tap pad (Android's 92 pt), so it lets taps through unless it offers
  Undo, and its text never takes them (owner decision; Android makes only the Undo box clickable).
- **Not changed:** the words screen's container tap gesture (plan item, unverified on device) and the full-player /
  lyrics chrome. Stage 2 of the batch (the lyrics page) made the lyrics screen's `ScreenAwake` claim unconditional
  (see Stage 9 notes › Lyrics page).

Screenshot ids (`UITests/LyricsSyncScreenshotTests`, `-screen lyricsSync -syncStep <step>`; ready `screen.lyricsSync`):
syncIntro, syncWords, syncResume, syncManage, syncTap, syncTapReady, syncTapBreak, syncTapNotice, syncTapEnded,
syncFixLine, syncPreview, syncPreviewFixLine, syncTapLight, syncSpeedMenu, syncLiveIntro / syncLiveTapped (a live run
on the demo engine).

Entry tests (`UITests/LyricsSyncEntryTests`, from `-screen lyrics -lyricsDemo lines|words`): the chip (twice), Lyrics
options → "Sync the words yourself" (line- and word-synced), each still open 3 s later and closing back to
`screen.lyrics`; Leave through the alert back to lyrics; `-screen lyricsSync.spotifyConnect` (the demo Echo plays) shows
the Connect message and Close dismisses it. Shots: syncEntryChip, syncEntryMoreSheet, syncEntryWordSynced,
syncConnectBlocked. Test ids: `lyrics.syncChip`, `lyricsMore.syncYourself`, `sync.error`, `sync.error.close`.

## Stage 11 notes (YouTube playback)

- **Services** live in `App/Services/YouTube/` and are built once as `AppEnvironment.youtube` (`YouTubeServices`; a demo
  variant without any network object in UI tests). `InnerTubeService` resolves a video id: the remote client table
  (`remote/config.json`, fetched ≤ every 6 h, parsed by PixlNet's `RemoteClientConfig` which keeps the no-cookie and host
  invariants) drives PixlNet's `ChainedYouTubeStreamResolver` — VISIONOS first with a fresh visitorData and no cookie, the
  other pre-signed clients, the deciphered ones (JavaScriptCore, base.js cached per player version) — then Piped. AAC only.
- **Streaming:** songs whose item URL is `pixlstream://<videoId>` (YouTube Music `yt:` songs; stage 12 can point matched
  Spotify songs there too) are served by `YouTubeResourceLoader`, registered with `StreamingResourceLoaderRegistry`. It answers
  from `StreamCache` (sparse file + `ByteRangeSet`, `Library/Caches/YouTube/streams`, 1 GB LRU) and fetches gaps with
  `StreamFetcher` (ranged GETs, the client's User-Agent only, 403 → re-resolve; since 2026-10-07 a 128 KiB first GET and
  growing fetches, Android's retry rules — see "Streaming speed" below). The resolver (`StreamingPlayableURLResolver`,
  wrapping the engine's default) plays downloaded files first, then fully cached files. `YouTubePrefetcher` (fed by
  `PlaybackServices.onUpcomingChanged` / `onPlayStateChanged`) prepares the next streamed songs while music plays and
  caches the next one's first MiB 30 s before the end.
- **PoToken:** `PoTokenGenerator` runs `po_token.html` (copied from the Android assets) in a 1×1 `WKWebView` with
  `callAsyncJavaScript`; PixlNet asks for a token only for the signed-in WEB_REMIX fallback (VISIONOS needs none).
- **Sign-in:** the web page (Android's flow) with two glass-capsule fallbacks under it — the device-code flow (Android's
  `YouTubeSignInDialog`, as a sheet; the token authenticates TVHTML5 through `GoogleBearerHTTPClient`) and a pasted cookie.
  Signed in, the screen shows Android's `YouTubeAccountCard` (from the Spotify dashboard) + "Test playback". Until the
  Accounts screen (stage 15) exists, Settings › Developer (developer mode) has rows for both screens.
- **Downloads:** `DownloadManager` (background `URLSession`; foreground ranged fallback; complete cache files are copied),
  files in `Application Support/Downloads/<videoId>.m4a`. UI: `OfflineDownloadCard` in the song sheet, the playlist sheet's
  "Download all songs". Song rows (`SongCard`) show Android's `SongAvailabilityBadge` (downloaded / downloading / failed)
  from `DownloadBadges`, injected at the root — kind only, so progress ticks never re-render the lists.
- **Screenshot ids:** `youTubeLogin`, `youTubeLoginCode`, `youTubeLoginCookie`, `youTubeLoginSignedIn`, `playbackDiagnostics`
  (all steps green), `playbackDiagnosticsFailed` (audio step red), `playbackDiagnosticsTimings` (the Stream start
  timings card, 2026-10-07) — `UITests/YouTubeScreenshotTests`, light + dark.

## Stage 12 notes (Spotify)

- **Screens:** `AccountsView` (Android `AccountsScreen`, on `SettingsScaffold`), `SpotifyDashboardView` and
  `SpotifyBrowseView` (Android `SpotifyDashboardScreen` / `SpotifyBrowseScreen`, on `SpotifyScaffold` — the plain
  64 pt `TopAppBar` with the glass back circle, glass filling in once content scrolls under it). Cards are glass in
  Android's radii (30/28/24/20/16) tinted with their `surfaceContainer*` role (`GlassTint.surface`) or
  `errorContainer`/`secondaryContainer` (`GlassTint.container`); tiles, chips and buttons sitting on a card are fills
  (`SpotifyFilledButton`, `SpotifyOutlinedButton`); standalone buttons (Browse, Add whole album) are green glass
  capsules. Spotify green `0xFF1DB954` and YouTube red stay as on Android.
- **Seams:** `SpotifyService` (in `AppEnvironment.spotify`) owns the state and updates `AccountsStore.spotify`.
  YouTube goes through `SpotifyYouTubeBridge` (search for the matcher, the URL for a matched video, a stream
  resolution for "Test playback"); `PixlNetYouTubeBridge` works alone (anonymous InnerTube, pre-signed client chain);
  since the wave-A merge the app passes stage 11's `InnerTubeSpotifyBridge` instead. `SpotifyPlayableURLResolver` wraps the engine's resolver (keep it outermost): a
  `spotify://<id>` song plays its matched video as a `yt:<videoId>` song (`pixlstream://<videoId>`) through the inner
  resolver, else a direct pre-signed URL. Search's Spotify section is `SpotifyCatalogSearchProvider`.
- **Data:** the Spotify tables are `SpotifySongRecord` / `SpotifyPlaylistRecord` (SchemaV1, unchanged);
  `PersistenceActor` implements PixlNet's `SpotifyLibraryStore` and writes the unified rows (`sp:<id>` songs, albums /
  artists in Android's negative id bands, `spotify_playlist:<id>` playlists with source `SPOTIFY`) after every sync
  flush; local rescans never touch them.
- **Background:** `.backgroundTask(.appRefresh("io.github.redsn0w1877.pixlaudio.spotify-sync"))` in `PixlAudioApp`:
  a resumable sync slice when the last complete sync is > 12 h old, then a matching slice (~22 s in all).

Stage 12 screenshot ids (signed out on the plain ids; demo data, no network): `accounts`, `accounts.signedIn`,
`spotifyDashboard`, `spotifyDashboard.signedIn`, `spotifyDashboard.tested` (with a playback test report),
`spotifyBrowse` (home: top artists and songs), `spotifyBrowse.results` (query "Luma"), `spotifyBrowse.artist`,
`spotifyBrowse.album`. Shots: `UITests/SpotifyScreenshotTests`.

## Stage 13 notes (AI)

- Providers: Gemini and every OpenAI-compatible provider through PixlNet's `AiOrchestrator` (provider chain,
  cooldowns, 30-minute cache in `AICacheRecord`, model recovery, usage in `AIUsageRecord`); settings come from the
  Android keys in UserDefaults and the Keychain (`AISettingsBridge`). Ollama / custom base URLs may be plain HTTP on the
  LAN. The on-device provider is the system language model (`OnDeviceAiClient`), availability-gated, with guided
  generation for playlist ids.
- AI playlist sheet: Android's layout; the badge, size card, prompt field, error / success cards and the morphing
  generate button are tinted glass; the min / max fields inside the size card are fills. A generated mix replaces
  today's Daily Mix (`HomeStore.setDailyMix`), starts playing and opens the player once the sheet has gone.
- AI Playlist Lab: Android's full-screen dialog as a cover; cards are glass, chips / segments / fields inside them are
  fills; Generate saves an AI playlist (`LibraryEditor.createPlaylist(isAiGenerated:)`) and closes.
- TAIS DJ chat: bubbles in Android's shapes as glass (user = `primary`, Taizo = `surfaceContainerHigh`, errors =
  `errorContainer`), suggestion chips as glass capsules, the bulk buttons and song rows inside a bubble as fills. Taizo's
  avatar keeps Android's `primary → tertiary` gradient (a mark, not a Material surface). Online (catalogue) results
  import through `SearchProviding.importAndPlay` on tap. The sheet uses the large detent: Android caps the column at 620 dp, but the system's
  partial-height sheet floats with clearer glass, and the Home content behind made the chat hard to read.
  (2026-10-07: Hoa asked for the see-through glass after all; it now uses `tallGlass`, see Glass expansion.)
- **Taizo redesign (owner request 2026-10-03, "make taizo up much better and more beautiful"; the port rule is relaxed
  for this sheet only).** Empty: `TaizoOrb` — a 3×3 `MeshGradient` of the theme's fixed roles (same in light and dark)
  with a specular highlight, rim and glow, drifting at ≤ 24 fps (paused off screen / sheet gone / background / Reduce
  Motion / UI tests) — over a time-of-day greeting, a one-line subtitle and the suggestion chips: glass capsules with a
  faint mood tint and a mood-coloured symbol disc, centred in `AIFlowLayout`, led by the listener's top artist and genre
  from Home's stats overview when known. Conversation: the orb flies into the header (`matchedGeometryEffect`; one
  identity) and stirs while a prompt is in flight ("Thinking…"); bubbles grow in from their corner; a media answer is
  `TaizoQueueCard` (cover mosaic on a fanned stack, mix name from the prompt, count · duration, Play / Add to Queue fills,
  the songs, "Show all" past five). The composer is one glass capsule in a bottom `safeAreaBar` with the send button
  inside it as a fill (accent with text, dimmed and disabled when empty) — a glass button inside the glass capsule would
  be glass on glass. Shots: `taisChat`, `taisChat-typing`, `taisChat-conversation`, `taisChat-queueCard`.
- UI tests use the scripted provider (`DemoAiClient`): playlist prompts get every other candidate id, Taizo gets a
  fixed intro and answer, a prompt containing `#demo-error` fails like a rejected key.

Stage 13 ids: `aiPlaylist` (sheet over Home), `taisChat` (empty), `taisChatConversation` (a scripted genre request
and question; ready `screen.taisChat`), `aiPlaylistLab` (cover). Shots: `UITests/AIScreenshotTests`.
Ask Taizo (2026-10-23, Claude everywhere): `taisChatCloud` — the same sheet driven by the scripted Claude
(`DemoClaudeClient`): a streamed answer with a source link, then a 60-song playlist waiting on its Confirm card
(ids `ai.taizo.confirm.approve` / `.cancel`, `ai.taizo.menu`, `ai.taizo.newChat`, `ai.taizo.source`). Entry points:
Home's sparkles circle (`ai.taizo.home`), the full player's sparkles circle (`player.aiDJ`, unchanged) and Settings › AI
features › Assistant (`ai.taizo.settings`).

### On-device AI by default (2026-10-07, local AI phase 1; owner decisions, a departure from Android)

- **Default and fallback.** The on-device model (Foundation Models) is the default assistant for every AI feature.
  Cloud providers are optional and off by default; an on-device selection never falls back to a cloud provider
  (`AISettingsBridge.providerChain` → the orchestrator's new `providerChain`). Key-less Gemini users move to on-device
  once at launch (`ai_provider_migrated_v1`) and again after a restore.
- **Settings › AI features:** an "Assistant" group with the on-device model row (in use / not on this iPhone / turned
  off / downloading / language; a checkmark when it is the assistant; always "ready" in UI tests), then "Cloud
  assistants (optional)": a "Use a cloud assistant" switch (off by default) that reveals the cloud provider picker
  (Android's order, no "(Free)" label), Save on usage, sign-in, model and base URL. Advanced shows only Temperature
  on-device (the on-device paths size their own prompts and answers); the whole Android block for a cloud assistant.
  Rows stay settings glass rows; nothing new is glass on glass.
- **On-device paths** (`App/Services/AI`): `OnDeviceAI` (the sessions, serialised per feature, prewarmed when the AI
  sheets open), `OnDevicePlaylistCurator` + `OnDeviceCuration` (numbered pool without ids, dynamic schema, budget
  ladder; Lab requests over 40 songs are planned, filled from the library, the first 40 ordered), Taizo's chat with
  memory and the `searchLibrary` tool (`LibraryLookup`), `OnDeviceLyricsTranslator` (behind `AILyricsTranslator`; the
  lyrics UI is unchanged), Home's AI greeting (`HomeAIGreeter`). Pure parts live in files without Foundation Models
  (`OnDevicePrompts`, `OnDeviceCuration`, `OnDeviceLyricsTranslation`) so AppTests cover them; `OnDeviceModel`
  maps every error (iOS 27's types through `Compat27`). None of it runs in UI tests (CI simulators have no model).
- **Taizo:** an on-device media answer shows its queue card at once; the intro line fills in when the model has
  written it (`TaisChatModel.setIntro`). UI tests keep the synchronous scripted intro.
- **Home greeting card:** Android's AI headline (once a day, cached in `home_greeting_text` / `home_greeting_date`)
  replaces the local one with the existing crossfade; expanding the card asks for the AI insight, with a small
  spinner while it is written (the chevron is disabled meanwhile, as on Android) and the local insight as fallback.
- **Library › Create playlist › With AI:** while the selected on-device model can't answer, the card says why
  ("Needs on-device AI · Turned off in system settings.", `cpu` symbol) and the button reads "Open AI settings".

Ids: `settingsCategory.ai.cloud` (AI features with the cloud assistant switched on; ready
`screen.settingsCategory.ai`), `libraryCreatePlaylist.onDeviceOff` (the creation sheet with the on-device model
turned off; ready `sheet.createPlaylist`). Shots: `SettingsScreenshotTests.testAICategoryCloudLight/Dark`,
`testAICategoryAdvancedOnDeviceLight`, `LibraryScreenshotTests.testLibraryCreatePlaylistOnDeviceOffDark`; the existing
`settingsCategory.ai` shots now show the on-device default.

### Downloadable local AI model (2026-10-07, local AI phase 2; owner request, iOS-only for now)

- **Settings › AI features › Assistant:** under the on-device model row, a "Use downloaded AI model" switch (off by
  default) and, while it is on or the model is on the phone, the model's row: "Qwen2.5 1.5B Instruct", its state
  (size and "Wi-Fi recommended" / "Downloading — 42% of 896.3 MB" with a progress bar / "Checking and installing…" /
  "Downloaded · 898.7 MB on this iPhone" plus the last answer's speed) and one fill button (Download or Retry, Cancel,
  Delete with a confirmation, which also turns the switch off). Turning the switch on never starts the download by
  itself. With the switch on, the
  system model's row loses its checkmark ("Turn off "Use downloaded AI model" to use it instead"). Both are ordinary
  settings glass rows; the buttons are fills (no glass on glass). The state comes from `ModelManager`, which updates
  once per whole percent; nothing ticks while idle.
- **What it changes:** every on-device feature (AI playlists and the Lab, Daily Mix refine, Taizo's chat and intro,
  "Translate via AI", Home's greeting, Library's "With AI" card) runs on `LocalModelAI` instead of the system model,
  through the phase-1 seams (`OnDeviceContext.usesDownloadedModel`). Without the model, they say so ("The downloaded
  AI model isn't on this iPhone yet…").
- **Engine:** `LocalModelRuntime` owns the tokenizer, the Core ML model and its `MLState` on one serial queue; prompts
  are ChatML, sized to a 3,072-token budget of the 4,096-token window; Taizo's turns reuse the cached prefix, so only
  the new message is computed. Released after 3 minutes idle, on a memory warning, when the app goes to the
  background (so a ~1 GB model never puts background playback at risk), when the switch goes off or the model is
  deleted.

Ids: `settingsCategory.ai.localModel` (switch on, downloading 42 %; ready `screen.settingsCategory.ai`),
`settingsCategory.ai.localModelReady` (installed). Rows: `settings.ai.localModel`, `.status`, `.download`, `.cancel`,
`.delete`. Shots: `SettingsScreenshotTests.testAICategoryLocalModel*`, `AIScreenshotTests.testAiPlaylistLocalModelMissingLight`.

## Stage 15 notes (backup, setup, updates, localisation)

- **Backup** (`App/Services/Backup`, `Features/Backup`): `env.backup` (`BackupService`) exports, inspects and restores on
  PixlBackup. Settings › Backup & Restore opens one root cover per flow (`AppCover.backupExport` / `.backupImport`,
  so the flows never hang off Settings' lazy list): export = `BackupSectionPicker` → progress →
  `fileExporter`; restore = `BackupImportPicker` → `BackupRestorePlanView` (Android `BackupModuleSelectionDialog`) →
  progress (`BackupTransferProgressView`, Android's dialog as a glass card over a scrim) → `BackupImportReportView`.
  The report is iOS's addition: per module what was restored and how many entries matched no song — Android backups
  describe songs only inside playlists, so favourites / plays / history / lyrics / rules of other songs can't be
  matched, and the report says so. Settings go to `UserDefaults` under the Android keys (typed by Android's declared
  key types on export), API keys to the Keychain; `SettingsStore.reload(from:)` refreshes the observable stores.
- **Setup** (`Features/Onboarding`, revamped 2026-10-26): a glass-first pager. `SetupBackdrop` (a drifting mesh at 20 fps
  plus three glows that move per page; flat tint under Reduce Transparency, still under Reduce Motion and in UI
  tests), a back button and `SetupProgress` (segmented, springs) on top, `SetupPageScroll` pages in the middle
  (staggered `setupReveal`, `SetupHero` glass tile, `setupGlassCard`), and one wide glass `SetupFilledButton`
  (`setup.next`) at the bottom that reads "Skip for now" where the page has its own action. `WelcomeArt` (the Android
  vector drawable's paths filled with palette roles) and the logo open the welcome page. Order: welcome, Spotify,
  backup, theme, library layout, finish. The page is remembered in UserDefaults (`setup_resume_page`) so a killed app
  resumes; `AppEnvironment.start()` presents it while `initial_setup_done` is false.
- **Updates**: `env.updates` (`UpdateNotifier`) checks GitHub at most every 12 h; `RootView` shows the banner.
- **Localisation — English only for now (owner decision 12):** `App/Resources/Localizable.xcstrings` holds only the
  English source strings (the 11 Android locales stage 15 converted were stripped when it merged; `project.yml`
  declares no other regions). `tools/localization/android_strings_to_xcstrings.py <android res>` regenerates the
  English catalog; adding `--with-translations` brings Android's 11 locales back in one step when languages return.
  New strings: English only, `String(localized: "<android key>", defaultValue: "<English>")` (Android's key when
  Android has the string).
- Screenshot ids: `setup`, `setupBackup`, `setupTheme`, `setupLibraryLayout`,
  `setupSpotify`, `setupFinish` (ready `screen.setup`); `backupRestorePlan` (ready `screen.backupRestorePlan`) and
  `backupImportReport` (ready `screen.backupReport`), both on the `backupImport` cover. Class:
  `UITests/BackupOnboardingScreenshotTests`.

## Stage 14 notes (on-device ML: lyric sync, instrumentals)

- **Models** (`App/Services/ML/`): `.github/workflows/ml-convert.yml` (manual, macOS runner, build-time Python only)
  converts facebook/wav2vec2-base-960h from PyTorch to a Core ML ML Program — fp16 weights with fp32 reductions
  ("mixed"), fixed 10 s input — and gates it against PyTorch (frame agreement ≥ 97 %, identical greedy transcript, CTC
  word starts within one frame); it also converts UVR-MDX-NET-Voc_FT (ONNX → onnx2torch → Core ML fp16) gated against
  ONNX Runtime (instrumental SNR ≥ 30 dB). Both passed and are assets of the prerelease `models-v1` (tars of the
  `.mlpackage`s + `models-v1.json` + reports). `ModelCatalog` pins each tar's size and SHA-256 — re-running the
  workflow never replaces an asset unless `replace` is ticked, and then the catalog must change too.
  `ModelManager` downloads on demand (background `URLSession`, whole-percent progress), verifies, extracts with
  PixlFoundation's `UstarExtractor`, `MLModel.compileModel`s, and stores `Application Support/Models/<id>/` (excluded
  from backups). Both models run `.cpuOnly` (what the gate measured; works in the background).
- **TAIS Studio** (`TaisStudio`, `env.tais.studio`): one serial job lane, like Android's shared engine lane — lyric
  sync (`TaisStudioWorker`: catalogs first, user sync kept unless "Replace", then `Wav2Vec2Aligner` →
  `TaisLyricsAlignment.assemble` → a `LyricsDoc` with source `tais` saved through `LyricsService`), the on-device
  instrumental (`StemSeparatorWorker` → `MdxStemSeparator`), the BS-RoFormer render (`BsRoformerRenderWorker` → PixlNet's
  Gradio / direct-POST clients; also the instrumental job's fallback when the model can't be had). Streamed songs are
  downloaded first (`DownloadManager`). A run is a `BGContinuedProcessingTask` (iOS 26): it keeps going in the
  background with the system's progress Live Activity, which can cancel it; every row can cancel too.
- **Instrumental switch** (`InstrumentalController`, `env.tais.instrumental`; `DualDeckEngine+Instrumental.swift`): the
  render is loaded on the idle deck 0.5 s ahead of the playhead, prerolled, started on the host clock at that exact
  media time (`Deck.start(rate:at:atHostTime:)`), both taps run a 700 ms linear crossfade, the decks swap — same queue
  entry, so Now Playing, the queue and the lyrics don't change. A new song starts with its own audio. Magic
  Instrumentalize (Experimental slider) drives the tap's mid/side reducer (`PlaybackServices.applySettings`).
- **UI** (`App/Features/Tais/`): `TaisStudioProgressCard` (Android's, a 10 pt `surfaceContainer` glass panel; bars,
  buttons and dividers are fills) in Experimental (with the BS-RoFormer row) and in the song sheet above the offline
  card. Since 2026-10-22 it reads "Make an instrumental" — "Cloud yields better results but requires a Wi-Fi
  connection." — over two equal buttons, "Process on-device" (`studio.start(.instrumental)`) and "Process in cloud"
  (`CloudStudio.startNow`, always shown; with the cloud off it says "Cloud processing is off. Turn it on in Settings ›
  Sing › Cloud processing."); the on-device job's progress and the song's "Cloud: …" line sit under them. The "Sync /
  resync lyrics" row is gone (lyric sync stays in the studio lane for the automatic runner and Active jobs).
  `OnDeviceModelsPanel` (iOS only, under it in Experimental): each model's state, size, Download / Cancel /
  Remove, and the rendered instrumentals' size with Delete; the lyrics screen's `InstrumentalRenderAction` (no lyrics:
  Render → Rendering… → Play instrumental → Play original, on the 28 pt clear-glass card) and Android's
  `FloatingInstrumentalToggle` (44 pt clear-glass circle growing to a 172 pt "Instrumental" pill) above the controls —
  since 2026-10-07 the toolbar's Sing segment instead (owner; Stage 9 notes › Lyrics page).
- **Shared-file changes (additive):** `AppEnvironment` (`tais`, started after YouTube), `Playback/Deck.swift`
  (`makeItem(for:overrideURL:)`, `start(rate:at:atHostTime:)`), `Playback/PlaybackServices.swift` (vocal attenuation),
  `Services/LyricsController.swift` (`lyricsService`), `Features/Lyrics/LyricsStaticContent.swift` + `LyricsView.swift`
  (the real card and the toggle), `Features/Settings/ExperimentalSettingsView.swift` (the shell panel replaced),
  `Features/Library/SongOptionsSheet.swift` (the card), `Demo/UITestLaunchRouter.swift` + `Demo/TaisDemo.swift`,
  `project.yml` (`BGTaskSchedulerPermittedIdentifiers` += `io.github.redsn0w1877.pixlaudio.tais-studio`).

Stage 14 screenshot ids (`UITests/TaisScreenshotTests`; demo states, no network or Core ML): `tais.studio`
(Experimental scrolled to the instrumental card: on-device render running, BS-RoFormer failed), `tais.models`
(the models panel with wav2vec2 downloading), `tais.songSheet` (the song sheet's card mid-render),
`tais.instrumental`, `tais.instrumentalRendering`, `tais.instrumentalActive` (the lyrics screen with `-lyricsDemo none`;
no floating toggle since 2026-10-07 — with lyrics, the same states show the Sing segment: lyricsSingActive,
lyricsSingRendering), and since 2026-10-22 `tais.singPreparingCloud`, `tais.singWaitingForWiFi`, `tais.singWaitingGap`
(Sing's cloud and gap-waiting states; the button's label stays "Sing", its value carries the state).

## Integration notes (wave A: stages 8, 9, 11, 12, 13, 15 merged — tag `stage-13`)

How the stages meet on `main`:

- **Player ↔ lyrics ↔ AI DJ:** the full player's lyrics circle presents `AppCover.lyrics` (stage 9's `LyricsView`,
  above the expanded player, which it returns to); the sparkles circle presents `AppSheet.taisChat` (stage 13's DJ
  chat). Stage 8's `AIDJSheet` placeholder and its `AppSheet.aiDJ` route are gone.
- **Lyrics ↔ AI translation:** the lyrics More sheet has Android's "Translate via AI" (after Save Lyrics):
  `LyricsController.translateViaAI` sends the song's scanned lyrics, else the LRC of what the screen shows, through
  `env.ai.lyricsTranslator` in the device language, and imports a valid reply like a file (each translation pairs with
  its line by timestamp; the toast is Android's message). Stage 9's on-device translation stays below it, renamed "Translate on device" (character-bubble icon) so the two rows read apart.
- **Lyrics ↔ sync editor:** "Sync the words yourself" / the sync chip present stage 10's editor in a cover nested in
  the lyrics screen (see Stage 10 notes › Sync editor entry fix).
- **Spotify ↔ YouTube:** `AppEnvironment` builds `SpotifyService` after `YouTubeServices` and passes
  `InnerTubeSpotifyBridge` (App/Services/Spotify): the matcher searches through stage 11's InnerTube session, matched
  videos resolve through stage 11's `StreamingPlayableURLResolver` (download → complete cache file →
  `pixlstream://`), and "Test playback" reports the same chain the player uses (remote client table, JavaScriptCore
  cipher, Piped). Resolver order, inner to outer: the engine's file resolver → stage 11's streaming resolver →
  `SpotifyPlayableURLResolver`.
- **Launch order** (`AppEnvironment.start()`): first-run setup cover → playback → YouTube (account state, downloads,
  cache trim) → Spotify attach → library load → queue restore → auto refresh → backup pending-playlist retry →
  Spotify start (match counters, pending matches, BG refresh) → the update check.
- **Opening files:** `.onOpenURL` → `AppEnvironment.open(_:)`: a `.pxpl` (or the Android app's legacy `.json.gz`)
  opened from Files / the share sheet is inspected and opens the restore flow (`AppCover.backupImport` starting at the
  module dialog); ignored while the first-run setup is showing (it has its own restore page).
- **English only** (decision 12): see Stage 15 notes › Localisation.

### Visual review (wave A, `int-wave-a` shots vs `docs/design-refs` + Compose)
208 shots, light + dark. Same layout as PixlAudio on the full player (pp_full: top bar with collapse circle, output
and queue buttons; cover; title/artist with the lyrics and AI DJ circles; seek bar with the quality pill; weighted
prev / play / next; shuffle / repeat / favourite row), the mini player (pp_player), the lyrics screen (pp_lyr: track
pill, play square + seek capsule, back · Synced · Static · more), the song sheet (pp_sheet: Play / ♥ / share,
Add to queue / Next, Playlist / Delete, OPTIONS · INFO bar), queue, timer, devices, editor, AI sheets, Spotify,
YouTube, backup and setup screens. Glass in place of Material; text legible in light and dark; coloured blocks keep
the light tint (decision 11). Fixed in review:
- Sleep timer: the disabled "Cancel timer" kept full red glass with a 38 % label (unreadable in dark) — now Android's
  disabled button (faint `onSurface` container, 38 % label), red only while a timer runs.
- Player top bar: the queue button uses `music.note.list` (Android `rounded_queue_music_24`), not a bullet list.
- Lyrics More sheet: the two translate rows read apart ("Translate via AI" / "Translate on device").
Known differences, not bugs: the song sheet has no Remaster card (instrumental / word sync arrive with stage 14) and
no "Set as sound" (iOS apps can't set ringtones), so the large sheet shows empty space below the buttons; the devices
hero's `MPVolumeView` is empty in the Simulator; screenshots use the demo library's placeholder art.
Final check on `main` 3a376e8 (CI run 36934265005, all classes, 208 shots green), re-reviewed side by side: player,
queue, timer, lyrics, Spotify, AI, setup, backup, YouTube and devices screens all match the review above. Left for
their owners: Settings › Library › Music folders (stage 7d) drew its "Excluded Directories" title under the `+`
button (fixed in the final review: the title is centred between the buttons); `ci/export-shots.sh` names the backup probe's text attachment `public.plain-text.txt.png` (it is text, not
an image).

## Integration notes (Integrate B: stages 10 and 14 merged — tag `stage-15`)

- **Lyrics ↔ sync editor:** the lyrics More sheet's first row, the empty-state button and the line-synced chip open
  stage 10's editor; Edit song's "Change the words" / "Fix timing" open it at the words / fix-timing entries. The
  placeholder is gone. (Since 2026-10-07 each of them presents the editor in its own nested cover, the More sheet's row
  from the sheet's `onDismiss`; the root-cover swap through `LyricsSyncEditorView.open(…, fromLyrics:)` tore the
  lyrics screen and the editor down on the phone. See Stage 10 notes › Sync editor entry fix.)
- **Sync editor ↔ instrumental:** `LyricsSyncPlayer` suspends stage 14's `InstrumentalController` for the session
  (owner `lyrics_sync`, Android `InstrumentalCrossfadeController.suspend`): an instrumental that was playing switches back
  to the song's own audio so the person hears the vocals they are timing, and returns when the editor closes. Crossfades
  and the hand-over stay suspended through the engine's exact-timing session as before.
- **One lyrics service accessor:** both stages had added one (`syncService`, `lyricsService`) to `LyricsController`;
  they are now the single `lyricsService`, used by the editor (stored lyrics, Save as source `user`, Find lyrics online)
  and TAIS Studio (catalog check, Save as source `tais`, "Replace" for a user sync). A TAIS save reloads the lyrics
  screen when it shows that song.
- **Song sheet:** the Remaster Song card (stage 14) now fills the space wave A's review noted under the buttons.
- **Playlist:** "Sync lyrics for all songs" / "Instrumentalize all" and `PlaylistLyricSyncCard` run on TAIS Studio's lane
  (2026-10-22: the lyric sync and its card are gone; the menu offers "Process all on-device" and "Process all in
  cloud").


### Visual review (Integrate B, `main` 1d22211, CI run 37008732905: 235 shots, every class green)
Compared side by side with the Compose code (`presentation/lyrics/sync/**`, `components/tais/**`) and `pp_card` /
`pp_sheet`. Same layout as PixlAudio, glass in place of Material, legible in light and dark, coloured blocks keep the
light tint (decision 11):
- **Sync editor** (syncIntro … syncLiveTapped): `SyncCardScreen`'s top bar (✕ circle, title, speed pill), centred
  30 pt title / 16 pt body, the three numbered step rows with 44 pt accent circles, the Normal / Slower / Slowest
  capsules, Start + "Got it" at the bottom; the tap screen's progress line, context lines, boxed sung word, NEXT word,
  36 pt pad and Undo / Pause / Back 5 s; the preview's karaoke view under the 32 pt panel (Earlier · offset · Later, Fix a
  line, Keep tapping, share, Save); the words screen's title, body and field (Android repeats the body as the field's
  placeholder too); manage; the system glass alerts and speed menu (documented deviations). Light appearance stays dark,
  as Android's editor does.
- **TAIS** (tais.*): Remaster Song card in the song sheet matches `pp_card` (sparkles, title, description, Render
  Instrumental, divider, Sync / resync lyrics; progress bar + Cancel while running) and fills the space wave A noted
  under the buttons; Experimental's card with the BS-RoFormer row, the models panel; the lyrics screen's instrumental
  card and floating Instrumental pill.
Nothing needed fixing. Known differences, not bugs: no Offline card under Remaster on the demo song (it is a local file;
Android shows it for streamable songs), no "Set as sound" (iOS can't set ringtones).

## Small menus (owner change 2026-10-02)

Hoa asked for "the exploding liquid menus that pop out from [the button's] original position", meaning the system's
own menu morph, checked against a recording of Messages' Edit menu:
- the glass swells and bursts into a lens-like blob, with the menu inside it magnified and blurred;
- the blob settles into the panel, and the text shrinks and sharpens (about 0.3 s).

Hoa wants it "on things that don't need the entire screen like small menus, filter songs, etc" — not on full-screen
surfaces such as the queue. So small menus are SwiftUI `Menu`s, and the system draws the morph:
- `GlassCircleMenu`: Apple's `.glass` / `.glassProminent` button style in a circle. Used by the playlist's Sort Songs
  and ⋯ options.
- `ShapedGlassMenu`: a `Menu` on PixlAudio's own glass shape. Used by Library › Sort by (a segment of the action row)
  and the genre page's Sort & Play.
- Content: `SortMenuSections` (Sort by and Order as inline pickers) and `LibrarySortMenuContent` (plus View / Playlist
  View / Cloud Only), the playlist options (edit, transition, export, batch actions, delete), and Sort & Play
  (Shuffle, Quick Fill, Sort By).
- The queue keeps its own menu. The Android sort and options sheets stay, for UI-test launch states. (2026-10-07:
  the queue's ⋯ circle now liquid-morphs into its menu's pills, see Glass expansion; still not a system `Menu`.)
- `[record:Class]` in a commit message films that UI test class on CI (`MenuRecordingTests` opens these menus slowly),
  so the morph can be compared frame by frame with the reference recording.

## Glass expansion (owner change 2026-10-07)

Hoa asked for more Liquid Glass, starting with the queue, which read as "not glass": the sheet turned opaque at full
height, its toolbar circles were opaque fills on a glass capsule, and the ⋯ menu slid in on its own. These are the
plan's options A + B plus the floating-bar pills (owner decisions). The lyrics page and the full player's top bar
belong to other work and are untouched.

- **See-through tall sheets.** `PresentationDetent.tallGlass` (`SheetScaffold.swift`) is one `.fraction(0.92)`
  detent. iOS 26 draws a partial-detent sheet as inset Liquid Glass and turns a `.large` one opaque. The queue, the
  song sheet (from any row, and from the queue), the AI Daily Mix sheet and Taizo's chat use it, so the player or the
  page shows around and through them. `presentationBackground` is never touched. Trade-offs:
  - one detent, so there is no dragging to full height (dragging down still dismisses);
  - lower contrast over bright art;
  - the player keeps rendering beneath (the ambient styles at their 30 Hz);
  - Taizo's chat had moved to `.large` in stage 13 because the floating glass over Home was hard to read, so check
    it in the shots;
  - Apple documents no threshold for the glass look, so CI shots must confirm that 0.92 still renders inset and
    translucent (0.85 otherwise).
- **Queue toolbar.** Shuffle, repeat and the timer are each their own interactive glass circle: `primary` at
  prominent when on, a hint of `surfaceContainer` when off, the symbol replaced with a content transition. There is no
  backing capsule: Android puts glass circles on a glass capsule, which iOS can't stack (the same call as
  `PlayerToggleRow`). The capsule's padding stays, so nothing moves.
- **Queue ⋯ menu morph.** The toolbar and the open menu share one `GlassEffectContainer(spacing: 8)`. It never
  leaves the tree; only its content switches between the toolbar and the pills.
  - The ⋯ circle and "Save as playlist" carry the same `glassEffectID`, so the circle morphs into that pill and back.
  - The toolbar circles and Locate / Clear use `glassEffectTransition(.materialize)`: they fade rather than being
    pulled into the Save pill, which overlaps the toolbar's area.
  - The toolbar leaves while the menu is open, because overlapping shapes in one container would blend. The undo
    bar stays outside the container for the same reason.
  - It runs on `PixlMotion.selection` through `withAnimation`. The root no longer carries an implicit animation on
    `isMenuExpanded`, which would flatten the spring.
  - Android's 0.55 scrim and the gradient stay.
  - VoiceOver: `.isModal`, the escape action and `queue.menu` sit on the pills' VStack, which exists only while the
    menu is open. On a wrapper around the container they would trap VoiceOver in the closed toolbar and swallow the
    escape that dismisses the sheet.
  - Fallback if the shared-id morph looks wrong on the phone: put the toolbar back outside, give the pills their own
    container under the scrim and restore the slide-in (`.move(edge: .bottom)`). Never keep the pills and a visible
    toolbar in one container.
- **Floating bars: the primary button is its own glass pill.** This covers Save as playlist, Edit song, the Library
  tab order and genre Quick Fill. A glass button can't sit on a glass bar, so each bar's backing glass is gone and its
  controls are separate glass shapes in one container, with spacing below their gaps:
  - Save as playlist: the summary capsule (`secondaryContainer`) and Save (`primary`), both 56 pt.
  - Edit song: Cancel (`secondaryContainer` at container) and Save (`primary` at prominent), where the capsule held
    them.
  - Tab order: Reset becomes a glass circle beside Done (`primaryContainer` at prominent).
  - Quick Fill: the Select all · Clear pair, a status capsule (`surfaceContainerHighest`) and Next / Quick Fill
    (`primary`). On the genre step the pair leaves and the status capsule takes its room; Android keeps its panel and
    hides the pair.
  - Main health (2026-10-07): the pills keep their one-line width (`fixedSize`). Quick Fill's songs step leaves the
    gap between Select all · Clear and Next empty, as Android does (a status capsule there had about 40 pt and showed
    a lone count); the genre step keeps its status capsule. Save as playlist's top bar is Android's two-row
    `MediumTopAppBar`: close circle and Select all / Deselect all on a 64 pt row, the title (`headlineMedium`
    semibold, 20 pt in) on a 48 pt row below. On one row the title truncated beside "Deselect all" at every style.
- **Listening Stats header.** It uses the `SettingsScaffold` glass bar (`surfaceContainerHigh` at `GlassTint.bar`,
  fading in over the first half of the collapse) instead of the solid band. The circles and the pill row sit on it,
  as Settings' back circle does.
- **Missed decision-10 conversions (parity).**
  - Full player: the loading chip becomes clear glass inside the lyrics / AI circles' container, and the format pill
    under the seek bar becomes clear glass (both Material Surfaces on Android).
  - Genre page: the artist group header becomes glass (a Surface), and the album play button a glass circle (an
    IconButton).
- **Also glass.**
  - The playlist editor's collage placeholder and Pick Image tile, tinted at `GlassTint.container`: the flat page
    gives them nothing to refract.
  - For performance only: the sleep timer's surfaces and the Save as playlist fields now share a container each.
- **Left alone on purpose.**
  - The queue's swipe-to-remove reveal: glass there would add a second glass layer to a lazy row, mid-gesture.
  - The row ⋮ fills, and the content panels behind glass rows.
  - The playlist editor's top bar: nothing scrolls under it.
  - The devices sheet's tiles: their tap target is a UIKit route picker, untested inside a container.
- **Screenshot ids.**
  - `queue.saveAsPlaylist`: the queue opens Save as playlist after 0.7 s; ready `sheet.saveQueue`.
  - `genre.quickFill`: the genre page opens Quick Fill; ready `screen.quickFill.genre`.
- **Tests.**
  - `PlayerScreenshotTests`: `testQueueMenuDark`, `testSaveQueueLight` / `Dark`.
  - `LibraryScreenshotTests`: `testGenreQuickFillLight`, `testGenreQuickFillGenreStepDark`.
  - `GlassAccessibilityTests/testQueueControlsKeepButtonTraits`.
  - `MenuRecordingTests/testQueueMenuMorph`, filmed with `[record:MenuRecordingTests]`.

## Spotify Connect output (2026-10-03, branch `spotify-connect`; shared spec with Android)

Hoa wants to "beam music" to Spotify Connect speakers (an Echo Show) instead of Bluetooth. The device streams from
Spotify; PixlAudio sends what to play through the Web API's Player endpoints and stays the remote. Facts and limits:
docs/api-notes.md › Spotify Connect output.

- **Where:** the devices sheet's DEVICES page, below the AirPlay rows — header "Spotify Connect" + a refresh glass
  circle (as the route-picker circle), then one `DeviceRow` per device (the sheet's own glass capsule rows, now a
  shared view: SF Symbol for `type`, status badge "Playing here" / "Active in Spotify" / "Available" /
  "Can't be controlled"). Pull to refresh; the list is fetched again whenever the sheet opens. Empty: the sheet's
  empty card with "Devices appear when they're online and signed in to your Spotify. For an Echo, link Spotify in the
  Alexa app." Hidden while Spotify isn't linked; a pre-Connect login shows only "Reconnect Spotify to use Connect".
  While a device plays, "Stop playing on <device>" heads the list and the CONTROLS hero shows the device (icon, name,
  "Spotify Connect • Playing") with its volume slider when `supports_volume` (else a note) instead of the phone's.
- **Chip:** the full player's output pill shows the device's symbol and name, like any other named output (since
  2026-10-07 the pill names AirPlay, Bluetooth, wired and car outputs too and may use the width the removed "Now
  Playing" title left; VoiceOver: "Playing on <device>"; long press: Stop playing on <device>); the mini player's
  artist line becomes "Playing on <device>" with a small speaker icon.
- **Toasts:** Connect has its own `LibraryToast` instance, shown by `RootView` above the bars and inside the devices
  sheet (skipped songs once per resolution pass, takeovers, errors).
- **Seam:** `RemotePlaybackOutput` (`App/Core`). While attached, `PlaybackStore` sends play / pause / next / previous /
  seek / pick-an-entry / repeat there and reports queue edits; the engine stays paused with its queue (no teardown);
  `isPlaying`, `positionMs()` and `PlaybackClock` read the remote. `remoteMoved(toQueueIndex:)` moves the local model
  when the device advances (loaded paused); `resumeLocally` hands back at the device's song and position.
  `NowPlayingController.remote` routes the lock-screen commands and publishes the device's position/rate.
- **Order and windows:** PixlAudio's queue is the order. Up to 100 URIs from the current entry per `play`; the next
  window is sent when the device reaches the window's last entry, or (after background resolution found more) at the
  next track change so nothing jumps mid-song. Shuffle reorders PixlAudio's queue and re-sends (Spotify's shuffle is
  set off); repeat-one is Spotify's `track`; repeat-all wraps in PixlAudio. Picking another song or editing/reordering
  the queue re-sends `play` from the current entry at the current position — except when the device's remaining list
  is unchanged or only grew at the end ("Add to queue"), which just re-indexes.
- **Performance:** networking, JSON and search in PixlNet actors; the main actor runs the reducer only. Polling exists
  only during a session (1 s foreground, 5 s background, Retry-After honoured); the reducer interpolates progress and
  reports "no change" when a poll matches, so nothing observable is written; the device list assigns only on change.
- **Screenshot ids** (`UITests/SpotifyConnectScreenshotTests`, demo devices, no network): `devices.spotifyConnect`,
  `devices.spotifyPlaying`, `devices.spotifyReconnect`, `devices.spotifyEmpty` (the sheet opens on DEVICES),
  `nowPlaying.spotifyConnect`, `miniPlayer.spotifyConnect`.
- **Volume buttons (2026-10-07, owner request):** while a speaker that takes volume commands plays, the phone's
  volume buttons step it 5 % (foreground only; never for Smartphone/Tablet devices). The system pop-up is kept away
  and PixlAudio shows its own (`SpotifyConnectVolumeHUD`): a top-centre glass capsule, 6 pt below the safe area,
  264 pt wide (it fits between the full player's collapse and queue buttons), `pixlGlass` tinted `surfaceContainerHigh`
  at `GlassTint.prominent` like Connect's toasts (it floats over the full player's output pill and the lyrics header;
  lighter tints let their text show through) — the level's speaker symbol in `primary`
  (`symbolEffect(.replace)` between slash / 1 / 2 / 3 waves), the device name (`labelMedium`, one line, tail
  truncation), a 144 × 4 pt track (plain capsule fills, `onSurface` 14 % and `primary`; no glass on glass) and the
  percentage (`labelLarge`, monospaced digits, 48 pt so "100%" never widens it). It slides down from the top with `PixlMotion.bars` (opacity only with
  Reduce Motion), never takes touches, hides 1.5 s after the last press (a cancelled `Task`, nothing ticks while
  idle) and VoiceOver hears "<device> volume N%" once when a burst ends. Only the overlay modifier reads its model, so
  a press redraws the capsule and nothing under it. Placement: the shell covers the tabs and the full player; each
  sheet and cover shows its own copy (the shell's steps aside while one is up); it stays away while the devices sheet
  is open, whose hero slider already moves. The devices hero and the Equalizer's volume card share
  `SpotifyConnectVolumeSlider`, which follows the device except under the user's finger. While Connect plays, the
  Equalizer's volume card shows the device (its symbol, "<device> • Spotify Connect", its slider and percentage, or
  "This device sets its own volume") instead of the phone's system slider. Screenshot ids:
  `nowPlaying.spotifyVolumeHUD`, `lyrics.spotifyVolumeHUD`, `equalizer.spotifyConnect`.

## Streaming speed (2026-10-07, branch `wt/stream`; iOS first, Android later)

Hoa asked for streamed songs (YouTube Music, Spotify matched to YouTube) to start faster on tap and on skip. Plan:
`plans/streaming-speed.json` (R-numbers below); owner decisions: measure first, then R2, R3, R4, R5a, R7, R11; R8
behind a remote flag that defaults off; R5b and the client order unchanged. Divergences: docs/parity.md › iOS-first
divergences.

- **Measure (R12).** `PlaybackStartTimings` (App/Playback, no YouTube code: the streaming layer reports by the item
  URL's text `pixlstream://<videoId>`) keeps the last 8 starts: tap → URL (Spotify matched, file or stream chosen) →
  audio track loaded → item built → first `.playing`, plus the resolution (time, client, attempt detail, whether the
  URL carries `n`, remote-config wait), the loader's requests (content-info / to-end) and cancellations, the network
  fetches (first chunk time and size) and the first `respond(with:)`, all within the start's first 10 s. One `Mutex`;
  never touched by the processing tap. Signposts: category "Streaming". **Where Hoa reads it:** Settings › Developer ›
  Test playback › "Stream start timings" (a `DeepProbeCard` under its own title, Copy / Close; a snapshot per tap) and
  the deep probe's "Last start" and "Overlapping clients" lines; the newest start also shows in Settings › Developer ›
  Diagnostics › "Last Song Start" (a plain `Form` section, read when the screen appears; shot `diagnostics`). A skip into a prepared song reads "(skip into the
  prepared song)"; a prefetched resolution "done before the tap (prefetch)".
- **First fetch (R2).** PixlNet `StreamChunkPolicy`: AVFoundation's first loading request (content info + bytes 0–1)
  is answered by a GET of the first 128 KiB, so the next request starts from disk; each loading request's network
  fetches then grow 128 KiB → 512 KiB → 2 MiB (cache hits don't advance the ramp; cache reads up to 2 MiB). Prefetch
  and downloads use 2 MiB fetches.
- **Prepare ahead (R3).** `YouTubePrefetcher` v2, one task re-planned on queue / track / play-state changes, cancelled on
  pause: 1.5 s after playback starts, the next songs in skip order (2 on Wi-Fi or Ethernet, 1 on cellular or a
  metered path, none in Low Data Mode — `NetworkConditionsMonitor`, an `NWPathMonitor` started the first time music
  plays) go through the engine's full resolver (Spotify songs are matched on the way) and get their URL resolved;
  once the current song has played 3 s, their first 512 KiB are cached with `allowsConstrainedNetworkAccess = false`;
  30 s before the end the next song's first MiB as before. Off the main actor (`@concurrent`). In Low Data Mode only
  the near-end top-up runs (it was there before, and the gapless hand-over needs those bytes seconds later anyway).
- **Client table (R4).** Resolution never awaits `remote/config.json`; a due refresh starts in the background at
  utility priority, and the saved file's modification date gates the six-hour refresh across relaunches.
- **Retries (R5a).** PixlNet `StreamRetryPolicy` (Android oct3 `CloudStreamProxy.fetch`): four attempts; the first
  401/403/404/410 resolves again with the same client (an IP change), later ones move past it, never once bytes of the
  file are cached (another client may serve another itag → `formatChanged` → skip); 429/5xx wait 250 ms × attempt.
- **HTTP/3 (R6).** `assumesHTTP3Capable` on `*.googlevideo.com` range requests (QUIC racing; TCP fallback).
- **Skip into the prepared song (R7).** `DualDeckEngine.jump` takes over `preparedIncoming` when it is exactly the
  target (crossfade on: from ~1.5 s into the song; gapless: the last ~4.5 s): the incoming deck is captured before the
  swap, the scheduled hand-over cancelled, a crossfade's zero-gain ramp cleared, the transition reported as manual.
- **Overlapping clients (R8, off).** `ChainedYouTubeStreamResolver` hedging (next client after 1.5 s or at once on a
  failure, 8 s per client, first URL wins) runs only when `remote/config.json` sets `innertube.hedge.enabled` — turn
  it on there (no release needed) if the timings show slow or failing VISIONOS. Android's sequential chain is the
  default and its parity tests are unchanged.
- **Matching (R11).** `TrackMatcher.findMatchFanOut` for on-demand matches (play time and R3's pre-matching): after
  the first song search, the rest at once, folded in `findMatch`'s order — same video. The background
  `SpotifyMatchRunner` keeps `findMatch`.
- **Left out:** R9 (cipher / JavaScriptCore warm-up — only if the timings show `n` on VISIONOS URLs), R10 (delegate
  streaming — only if first-byte latency remains), R5b (persisted URLs, owner: not now).


## Accent colour (owner request 2026-10-07; iOS-only, no Android counterpart)

Hoa asked for an app-wide accent: presets plus a custom colour, applied to every tint and Liquid Glass tint, saved
and backed up, updating live. Decisions (DECISIONS.md › Accent colour): option A "seed chroma, vivid"; the player
keeps album colours; the unused Player Theme "System Dynamic" option is renamed "Accent Color"; the default stays
today's soft violet; presets Blue, Indigo, Purple, Pink, Red, Orange, Yellow, Green, Mint, Graphite (grey), Custom.

- **Where:** Settings › Appearance › Global Theme, right after App Theme: `AccentColorRow` — `ThemeSelectorRow`'s
  layout (24 pt `paintpalette` icon in `secondary`, `titleMedium` title, `bodyMedium` description, 16 pt padding,
  `settingsRowGlass()`), with two rows of six 44 pt cells where the value capsule was: PixlAudio (the default), the
  ten presets, then Custom. Six cells fit the narrowest text column (375 pt phone: 271 pt); wider phones spread them.
- **Swatches** are plain 32 pt circle fills on the row's glass (no glass on glass) with `PressScaleButtonStyle`;
  selected = a 42 pt `onSurface` ring (2.5 pt) and a 13 pt bold check, white on the swatch unless that falls below
  3:1, then black. A swatch shows the *named* colour (its seed), not the scheme tone: the dark-mode tones are
  pastel and nearly equal for Red / Pink and Blue / Indigo, and the light tones turn Yellow and Orange into olive
  and brown, so the seeds are what tells the choices apart. The app itself shows the scheme's tone.
- **Custom** is the system `ColorPicker` (`supportsOpacity: false`), its well ringed while a custom colour is the
  accent. The picker reports every drag step; the row commits 180 ms after the last one, never the value it was
  seeded with (opening the page never saves the violet's seed over the default `""`).
- **Scheme:** `ArtworkTheme.accentPair(seed:)` (PixlLibrary): TonalSpot palettes and role tones with the primary
  palette at max(36, seed chroma). Light primaries: Red #BD0E12, Blue #005DB8, Green #006E28, Yellow #705D00 (the
  same numbers as Google's reference utilities); dark ones stay pastel (Red #FFB4AA, Blue #AAC7FF). Contrast comes
  from the fixed role tones: ≥ 4.5:1 for `onPrimary` on `primary`, `primary` on the background and
  `onPrimaryContainer` on `primaryContainer`, for every preset and a sweep of custom picks (`AccentPairTests`).
  Near-grey picks (Graphite) are pure greys at the exact role tones (#5E5E5E / #C6C6C6), error stays red.
- **Applied:** `ThemeStore.accentPair` (memoised per stored value; reading it observes the setting) replaces the brand
  pair in `colors(for:)`, so `appTheme`, the shell's `.tint`, the tab bar pill, sheet tab capsules, selected pills,
  the playing song card, toggles, sliders, captions, icons (secondary) and row glass (surfaceContainer) all follow.
  Sheets and covers re-apply `.tint` (they used to fall back to the static `AccentColor` asset), `alwaysDarkTheme`
  tints with the dark tone, and the windows' `tintColor` follows the accent (`WindowTint`) for UIKit alerts,
  dialogs and menus. The accent snaps (no animation: the root `.animation` is keyed to album colours only, so the
  three tab stacks never cross-fade a re-theme).
- **Player:** Album Art (default) keeps album colours in the mini and full player and the lyrics; with no artwork
  or nothing playing, the player takes the accent. "Accent Color" (stored `dynamic`, Android's "System Dynamic")
  puts the accent on the player too. Album / artist pages with art keep their art colours (`ArtworkThemed`).
- **Storage:** `accent_color_v1` in `UserDefaults`, a `"#RRGGBB"` string (`""` = violet; an Int would flip sign as an
  Android `int`). Backed up in the global-settings module through PixlBackup's `AndroidPreferenceCatalog.iosOnly`;
  restored live (`SettingsReload`). A backup without the key (older iOS, Android) restores cleanly and resets the
  accent to the violet, like any setting a backup doesn't carry.
- **Not done (follow-ups):** Increase Contrast could build the pair with `contrastLevel` 0.5 / 1.0 (the static asset
  has a high-contrast variant, the accent scheme doesn't yet); the launch screen and anything UIKit draws before
  the first frame still use the static `AccentColor` asset.

## Brand mark: app icon, logo glyph, launch screen (2026-10-07, branch `wt/logo`)

Hoa chose logo concept C, "Glyph", as the universal PixlAudio logo for both apps: the Android launcher icon's
monochrome silhouette (play triangle, lens cut-out, note) as a white frosted-glass glyph on a sky-to-violet gradient
(`#7CCBFF → #6F8EFF → #6C4FF5`, the brand seed, `→ #5634D2`).

- **Single source:** `ci/make-icon.py` (Pillow, build time only) holds the geometry and colours and writes every
  asset below; rerun `python3 ci/make-icon.py` after a change, never edit its outputs. `--preview sheet.png` renders a
  contact sheet (Home Screen sizes, dark, tinted, the About circle, the launch screen) to check before committing. It
  also traces the glyph into a vector path, so the SVG (and Android's vector drawables) match the icon exactly.
- **App icon:** `AppIcon.appiconset`, one 1024 px image per appearance (Xcode's "Single Size"): Any is opaque, Dark
  has a transparent background (the system draws its dark tile), Tinted is opaque grayscale. Baked effects are kept
  subtle because the system adds its own edge light. An Icon Composer `.icon` (real Liquid Glass, refraction on
  iOS 27) is a later step (owner decision); it would replace this catalog icon.
- **`BrandGlyph`** (`DesignSystem/BrandMark.swift`): the one-colour glyph, a template SVG (`BrandGlyph.imageset`,
  `preserves-vector-representation`) tinted with `foregroundStyle`. Its square box has the margins of Android's
  `pixelplay_base_monochrome` (the glyph fills 88.5 % of the height), so Android sizes port 1:1. About uses it as
  Android does: 28 pt, 10 pt padding, in a `primaryContainer` circle, `onPrimaryContainer`.
- **`BrandMark`**: the full-colour icon tile (continuous corners), light and dark variants, 120 pt @2x/@3x. It is the
  launch-screen image; in-app it is available for logo spots but not used yet (the welcome page has no logo, as on
  Android: owner decision). Raster, so re-render larger before showing it above 120 pt.
- **Launch screen:** `UILaunchScreen` shows `BrandMark` centred on `LaunchBackground` (`#FDF8FF` light, `#141318`
  dark: the brand scheme's `background`, so the first frame matches), like Android 12+'s system splash.
- Both marks are artwork, not glass: never a container background, never under `glassEffect` (no glass on glass).

## Cloud Studio screens (2026-10-07, branch `s20-cloud-studio`; iOS-first, no Android screen to copy)
Android has no RunPod screens, so these use the settings design system as it is (decision 10 still holds: nothing
Material, glass where Android would fill a surface).

- **Cloud processing** (`CloudProcessingSettingsView`, route `.cloudProcessing`, from Settings › Sing; it was
  Experimental's panel until 2026-10-22): `SettingsScaffold` + `SettingsSubsection`s. Everyone sees Consent (the
  switch "Process songs in the cloud" — "Nothing leaves this phone until you tap Process in cloud or Sing, or turn on
  Prepare songs ahead." — and one plain panel), Network ("Use cellular data"), Notifications and Queue (a chevron
  row). Developer mode adds the rest: the
  keys-missing banner, Keys / "Use my own keys", RunPod (Endpoint ID, Restricted key), Storage (R2 endpoint or account
  ID with the detected account under it, bucket, access key ID, secret), Test connection (what is still missing, the
  filled button, one `CloudCheckLine` per check, the tonal selftest button), Outputs (three switches + a two-pill
  Standard/Best `GlassPillRow`), Cost (price, cap, "This month: …"), the promise text and a destructive "Forget
  keys". Fields are `SettingsTextField`s on a `SettingsPanel` (fills on one glass row; no glass on glass).
- **Cloud queue** (`CloudQueueView`, route `.cloudQueue`): an optional notice panel (error / tertiary container tint),
  in developer mode the three Add rows (each sends at once and toasts the outcome), then "On its way", "Needs you",
  "Done" groups of `CloudJobRow`s (one glass row each in the scaffold's lazy stack; state symbol, title, artist, a
  primary-coloured status line, a detail line; trailing: a plain-fill cancel circle, a tonal Retry, or nothing),
  "Clear done", the promise (and, in developer mode, the month line).
- **Starting a batch** (2026-10-22): the "Send to the cloud" confirm sheet (`CloudConfirmSheet`,
  `AppSheet.cloudConfirm`) is gone. "Process in cloud" on the song card, "Process all in cloud" in the playlist menu
  and the queue's Add rows call `CloudStudio.startNow`, which keeps what the sheet gated — consent on, something to
  send, inside the month's cap — and answers with a `CloudStartOutcome` the caller shows as a toast ("Processing N
  songs in the cloud — it uploads when you're on Wi-Fi.", the cloud-off hint, the first skip reason, the used-up
  budget). `preview(songs:title:)` and `send(_:)` stay for the orchestrator's tests.
- Performance: nothing is formatted or sorted in `body` beyond the store's small filters; upload/download progress
  reaches the rows at whole percents (`CloudTransfers.onProgress`); worker progress only from `/status` every ≥ 15 s
  while jobs are at RunPod; no timer runs while nothing is in flight; hashing, decoding and file checks are detached
  or `@concurrent`.

## Redesign batch 2 (2026-11-25, branch `redesign-2`)

Android's redesign batch 2 (`handoff/2026-11-25-redesign-2.md` in the Android repo, mockups `project/Android*.dc.html`)
ported to Library, Search, Queue, Ask Taizo, Settings and the mini player. The values are Android's; the shared pieces
live in `DesignSystem/Components/RedesignKit.swift`, the port of `RedesignKit.kt`.

- **Glass mapping of the kit:** a filled header square, chip, connected-group segment, grouped row, card or pill is one
  glass shape tinted with Android's fill role (`prominent` for `primary*` / `secondaryContainer` accents, `container` for
  `tertiaryContainer` cards, `surface` for `surfaceContainer*`); an unselected outlined chip is clear glass with a 1 pt
  `outline` border. Controls sitting on those shapes (toolbar buttons on the queue pill, the queue card's play square,
  the mini player's transport, Taizo's send circle, shape badges) are fills. Groups and chip rows share a
  `GlassEffectContainer` whose spacing is below their gap.
- **Expressive shapes:** `ExpressiveBadgeShape` draws `MaterialShapes`' badges as polar outlines (lobes × valley depth ×
  sharpness), sampled once per kind into a unit path and scaled per rect; no trigonometry per frame.
- **Type:** SF Pro at Android's sizes (`PixlTextStyle.redesignScreenTitle` 36/44 bold −0.5, `redesignCompactTitle`
  28/34 bold −0.3, row 16/22 medium, subtitle 13/18, label 14/20 medium, section 18/22 bold).
- **Mini player:** Android's layout (48 pt Cookie9 cover, bare previous / next, 48 pt `primary` play / pause whose
  corners spring 16 pt ↔ round) and the owner's thin progress line (3 pt, 24 pt in, 5 pt up, track `onPrimaryContainer`
  16 %). `MiniPlayerProgressLine` samples the clock on a `TimelineView` only while playing and on screen, about once per
  point the line's end moves; only it redraws.

## Redesign batch 3 (2026-11-25, branch `redesign-3`)

Android's batch 3 (Home, the mix pages, Endless Listening's intro, station and host; Android `handoff/2026-11-25-redesign-2.md` ›
Batch 3) on iOS. Values are Android's (1 dp = 1 pt); the pieces are `Features/Home/HomeRedesign.swift`, `Features/Mixes/MixPage.swift`,
`Features/Brain/EndlessIntroView.swift` and the host views in `EndlessHostViews.swift` (the station screen, `EndlessStationView.swift`, was
removed on 2026-12-03: Endless Listening plays in the normal player; docs/handoff/2026-12-03-endless-player.md).

- **Type:** Android's "wide" (Google Sans Flex wdth 125, w800) is SF Pro `.expanded` heavy and "narrow" (wdth 75) is `.compressed`
  heavy (`HomeFaces`). `TwoToneTitle` is one `AttributedString` (wide run + accent run), so it wraps and truncates as one text; the
  greeting's two lines are `FitWidthTitle`s (narrowed to fit, two lines at most).
- **Glass mapping:** every filled card, pill, chip and circle Android draws is one glass shape tinted with that role — `prominent`
  for `primary*`, `secondaryContainer`, `tertiaryContainer` accents (Endless pill, Ask Taizo card, Next pill, station play button, host
  note, Ask the host pill), `container` for the decorated cards (Your mix hero, mix squares), `surface` for `surfaceContainer*` (time
  chip, Rewind tiles, Why these?, circle buttons, now-playing strip). Outlined chips (footer links, quick asks, host chips) are clear
  glass with a 1 pt `outline` border. What sits on a glass card is a fill: the hero's play square, the tag pills, the Endless pill's
  circle and the mic circle, the decoration shapes (`ExpressiveBadgeShape`, clipped to the card).
- **Drawings stay drawings:** the mix page's 400 pt cover and the intro's stage (loop, riders, note cards, bubbles, chips) are fills —
  they stand in for artwork, not for Material components.
- **Collapsed header:** Android draws `surface` at 94 % with no blur; iOS does the same (no fake glass), with the glass buttons on it.
- **Motion:** the intro's loop is one `TimelineView` moving four shapes by transform, only on page 1, on screen, app active, no Reduce
  Motion; cards are dealt in with one spring each (0.12 s stagger). The collapsed header springs in (fade + 24 pt). The station's
  progress row samples the clock at most 4 Hz while playing; the host strip's line at 2 Hz.

## Owner's screenshots, 2026-12-30

Decisions that depart from Android or change an earlier rule. Causes and checks: `docs/handoff/2026-12-30-screenshot-fixes-and-party.md`.

- **Controls on the player's dark scrim** (portrait) take the album's dark palette and the dark colour scheme in both themes. The top bar
  keeps the theme's own palette: it sits on the picture.
- **Colours inside a `GlassEffectContainer` are fills when they differ** (the transport pills, the player's party button): iOS 27 painted
  every shape of the container in one tint. Things that stick out of a glass shape (badges) belong to its content, never to an overlay
  outside `glassEffect`: the container draws its glass over them.
- **Under the floating bars** a tab root fades into its own `surface` (`BottomBarsFade`), one static gradient. The bars stay clear glass.
- **Your mix hero** shows the mix's own covers in the two shapes, sized to stay clear of the words. **Mix cards** with covers have no
  26 pt shape badge any more.
- **Never a `layerEffect` around scroll views or controls** (Library pager), not even a disabled one.
- **Listen Party:** Home's card is the Endless pill in `secondaryContainer`, live while a party is on or open nearby; the player's button is
  the middle segment of the top bar's trailing group (output, party, menu; 6 pt inner corners); the join question is one
  `primaryContainer` glass panel over the shell with fills on it. The party itself is four seats in expressive shapes (`PartySeats`).
