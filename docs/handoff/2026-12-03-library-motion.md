# Library pill + motion blur (iOS), 2026-12-03

Branch `library-motion` (from `everything`). Port of Android `library-motion` (`handoff/2026-12-03-library-motion.md`):
owner item 2 (tactile, springy Library tabs) and item 3 (motion blur, more animation). Every number is Android's; the
pure ones live in PixlFoundation and are tested (`PillMotionTests`, `MotionBlurMathTests`: Android's 19 + 3 iOS ones).

## What changed

- **PixlFoundation** `PillMotion.swift` (constants, slot interpolation, stretch / squash, snap, finger → tab,
  coverage, arrival, `slotWidths`, `SpringFollower`), `MotionBlurMath.swift` (`MotionBlurMath`, `MotionBlurProfile`
  standard / sheet / pill, `MotionBlurSampler` = Android's sampler loop, `FrameCheck`, `StaggerMotion`, `MiniArtLean`,
  `SpringyPress`, `ComposeSpring.response`).
- **`App/DesignSystem/Components/SegmentedPillTabs.swift`**: the track and pill. `PillTabsDriver` (Android
  `PillTabsDriver`), `SelectionPillDriver` (Search), `PillGeometry` (physical slots, RTL mirrored by hand: the track
  is forced left-to-right inside), `PillMotionModel` (@Observable; a `CADisplayLink` that runs only while the pill,
  its squash or its press moves; publishes `position`, `frame`, `blurBucket`, `focusTab` only on change),
  `PillLabelFaces` (5 cached faces, widths measured once at the widest face). The pill is interactive glass tinted
  `primary` over the glass track (`surfaceContainerHigh`): glass on glass, the same exception as the lens tab bar,
  per the brief ("the pill = tinted interactive glass capsule that morphs").
- **`App/DesignSystem/Motion/`**: `MotionBlur.metal` (`pixlMotionBlur`, 13-tap one-axis Gaussian, σ = radius / 2),
  `MotionBlur.swift` (`motionBlur(bucket:axis:)`, `scrollMotionBlur`, `MotionBlurProbe`), `MotionSupport.swift`
  (`DisplayLinkTicker`, `SpringyPressButtonStyle`, `StaggerClock` + `staggerIn`, `PillHaptics`).
- **Library**: `LibraryTabChips` replaced by `LibraryTabPill` (pill + 48 pt round glass Edit, 8 pt gap, 16 pt gutter;
  `library.tab.<Title>` / `library.tab.accessory` ids kept). The pager now uses `ScrollPosition` and reports its
  fractional position every frame (`onScrollGeometryChange`) to `LibraryPagerLink`, the shared state: the pill follows
  the pager, dragging the pill puts the pager at `fraction × width`, a tap / release travels with the TRAVEL spring
  (`withAnimation` around `scrollTo(id:)`). The selected tab follows the nearest page, except during a tap's travel
  (`pendingIndex`, so crossed pages don't select themselves and UI tests see the tab selected at once). Compact
  navigation is unchanged (`selectTab`). Pager blur: `scrollMotionBlur`.
- **Row entrance**: `LibraryStagger` clocks for Songs, Albums (list and grid), Artists; started when the page has
  content and is on screen (the pager marks the pages under its fraction); once per tab per launch (Android keeps it
  per navigation entry). Reduce Motion: none.
- **Search**: `SearchFilterChips` is the pill (10 pt padding), filter set on release.
- **Player**: mini cover lean + blur (`MiniArtLeanEffect`, Animatable so the spring back runs through it), player
  covers blur (`AlbumCarousel` `scrollMotionBlur`), sheet fling blur (`PlayerSheetMorph` samples the card's top; zero
  at 0 and 1).
- **Header buttons**: `RedesignHeaderButton` has the springy press; its glass moved into the label so the whole
  square scales.

## Haptics mapping

SegmentTick → `UIImpactFeedbackGenerator(.light)` at 0.7 (pill press, a non-selected label press); SegmentFrequentTick
→ `UISelectionFeedbackGenerator` (each tab crossed while engaged: a pill drag, or a tap's travel until it settles;
swiping pages gives none); Confirm → `.medium` impact at the landing (the squash moment). All respect Haptic feedback.

## Unverified on a phone (no device here; CI builds and runs unit tests only)

- Glass inside a `layerEffect`: the pager's rows, the pill and the player card are rasterised while their bucket is
  above 0 (only fast flings, a few frames). If glass renders oddly in those frames, drop the target's blur (one call
  each: `scrollMotionBlur` in `LibraryView.pager`, `.motionBlur` in `PillShape`, `sampleBlur` in `PlayerSheetMorph`).
- `ScrollPosition.scrollTo(x:)` on a `.paging` scroll view while the pill is dragged: if iOS snaps programmatic
  offsets to pages, the pages jump instead of gliding; the pill still follows the finger (its target is the finger
  while dragged).
- Pager fraction in right-to-left layouts (taken from `contentOffset.x` as is).
- The pill's grab area is the slot of the tab it heads for (+ 8 pt), not its exact live frame mid-travel.
- SF Pro has no custom weight in SwiftUI: the 5 faces step bold → heavy (custom widths 0 → 0.1 do interpolate).

## Not ported

`motion_long_frame` / `motion_frames` (iOS has no exportable performance report); `FrameCheck` is ported and tested
for when it does. Shared-element cover growth was skipped on Android too.
