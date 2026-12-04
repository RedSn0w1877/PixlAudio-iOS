# Cover Flow (iOS), 2026-12-03

Branch `cover-flow` (from `main`). Port of Android `cover-flow` (`handoff/2026-12-03-cover-flow.md`): owner item 5,
"implement iPod style carousel / shuffling screen". Every number is Android's; the pure ones live in PixlCore and are
tested (`CoverFlowMathTests` 13, `CoverFlowPickTests` 8 + 1, Android's 21).

## What changed

- **PixlFoundation** `CoverFlowMath.swift`: geometry, feel, spin, scrubber, sort key and scrub letter (Double; `decayTau`
  returns nil where Kotlin returns NaN).
- **PixlLibrary** `BrainStore/CoverFlowPick.swift`: the two-lane landing pick, its weighted-random fallback, the per-item
  stats (`CoverFlowPick.stats`, Android `brainStats`) and `BrainEngine.coverFlowStats` (under 10 heard tracks: nil).
- **`App/Features/CoverFlow/`**
  - `CoverFlowController` the one number of state (`position`) and every motion: drag, fling (decay retimed onto a cover,
    then the 420 / 0.62 spring), tap / settle / scrub springs, the shuffle spin (wind-up, quartic run, 260 / 0.38
    landing). Segments run on one `DisplayLinkTicker` (only while something moves) with Compose's `FloatSpringSpec`.
    Publishes `centre` and `blurBucket` only on change. `CoverFlowHaptics` lives here too.
  - `CoverFlowModel` the covers (albums / playlists / artists, sorted off the main actor by `sortKey`), the flipped
    cover's songs, the brain's stats (computed in the background once per list from `stage2b.parts.libraryRids`) and the
    pick (waits up to 1.2 s for the stats).
  - `CoverFlowCarousel` the window of 9 covers (keyed by item), one `projectionEffect` each (camera 14 × 72 pt), the
    reflection, the back (`CoverFlowBack`), the flip driver `CoverFlowFlip`, the drag / tap gesture and VoiceOver.
  - `CoverFlowScrubber` Canvas track + thumb, glass letter bubble, adjustable.
  - `CoverFlowView` the screen (portrait and landscape layouts, chips, title block, Shuffle, playback glue).
  - `CoverFlowOrientation` `InterfaceOrientationLock`, `PixlAppDelegate`, `opensCoverFlowOnRotation`.
- `AppCover.coverFlow(rotated:)` + `CoverDestination`; `PixlAudioApp` gets the delegate adaptor; `project.yml` lists the
  two landscape orientations (the delegate keeps the app portrait outside Cover Flow).
- Library header: `library.coverFlow` (48 pt neutral glass square, `rectangle.stack`) before Settings, not on Playlists;
  Library opens Cover Flow when the device turns to landscape (`opensCoverFlowOnRotation`).
- Demo screen `-screen coverFlow`; shots `coverFlow-light`, `coverFlow-dark`, `coverFlow-light-flipped`
  (`LibraryScreenshotTests`).
- Docs: parity section, test-parity rows, API ledger, design.md screen map.

## Mapping (Material → glass)

Back and play / pause: 48 pt glass circles tinted `surfaceContainerHigh`. Chips: `RedesignFilterChip`. Shuffle: glass pill
tinted `primary` (prominent), springy press. Letter bubble: glass circle tinted `primary`. Flipped card: a glass panel
tinted `surfaceContainerHigh`; Play / Shuffle on it are fills (`primary`, `secondaryContainer`), no glass on glass. Covers,
reflections, the scrubber line: plain fills, as on Android.

## Haptics

SegmentFrequentTick → `UISelectionFeedbackGenerator` (middle cover changes, ≤ 1 per 28 ms); ContextClick → rigid impact
at 0.6 (flip open / close); SegmentTick → light impact (Shuffle press, `PillHaptics`); Confirm → medium impact (landing).
All respect Haptic feedback.

## Unverified on a phone (no device here; CI builds and runs unit tests only)

- **Turn direction**: Android's positive `rotationY` brings a layer's right edge forward; the projection negates the
  angle for Core Animation's convention. Look: right-hand covers must show their OUTER (right) edge nearer, inner edge
  further back. If they face away, flip the sign in `coverProjection` (one line).
- Glass under a `projectionEffect` (the flipped card while it turns). At rest the card has no rotation, only scale. If
  the glass renders flat or blank mid-turn, swap `pixlGlass` on `CoverFlowBack` for a `surfaceContainerHigh` fill.
- Orientation: `requestGeometryUpdate` after widening the mask; the presented cover's hosting controller is asked to
  update too. If the cover does not turn by itself when opened by rotation, it still turns on the next device move.
- Hit testing on the flipped card's buttons and list through `projectionEffect` (identity rotation at rest).
- The motion blur `layerEffect` rasterises the carousel for a few frames of a spin; the flipped card's glass is never
  blurred (the shuffle and drags are off while flipped).

## Not done / notes

- No shared-element growth from the Library grid (Android has none either).
- iOS queues carry no name, so a shuffle doesn't name the queue after the item (Android does).
- `motion_long_frame` / `motion_frames` metrics: iOS has no performance report.
- Reflections are off below 3 GB of memory (Android `isLowRamDevice`); every iPhone on iOS 26 has more.
