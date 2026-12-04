# Cover Flow inside Albums + the iPod motion (iOS), 2026-12-04

Branch `coverflow-albums` (from `main`). Port of Android PR #78 (`coverflow-albums`, merge 621be64,
`handoff/2026-12-04-coverflow-albums.md`). Owner, after the 2026-12-03 build: "the cover flow needs to be integrated in
the albums section and it doesn't look right: the covers are facing the side; when it comes it should turn towards the
middle, then move itself, hide itself, making a stack to the left". Builds on `2026-12-03-cover-flow.md`: everything
there still holds unless this note says otherwise.

## Where it lives now

- A view mode of **Library > Albums**: the tools row's connected group is `List | Grid | Cover Flow` (44 × 40 glass
  buttons, `rectangle.stack`, label "Cover Flow", id `library.view.coverFlow`). Remembered in `LibrarySettings.
  isAlbumsCoverFlow` (`is_albums_cover_flow`; it wins over `isAlbumsListView`, which is kept for when Cover Flow is off;
  `setAlbumsListView(_:)` turns it off, used by the tools row, the sort sheet and the sort menu). Not in the backup key
  list (Android's backup does not carry it either).
- While on, the tools row has no sort button (Cover Flow is always A to Z, its scrubber's letters).
- Drawn inline in the Albums pager page (`CoverFlowAlbumsPage`), under the Library header, the springy tab pill and the
  tools row. The page ends 12 pt above the tab bar and the mini player, whose room is the page's safe area
  (`BottomBarsClearance`), as Android's bottomBar + MiniPlayer + 12.
- Albums only: no Albums / Playlists / Artists chips, no Library header button (`library.coverFlow` is gone).
  `CoverFlowKind` stays in the model.
- Full screen (`AppCover.coverFlow`, `CoverFlowView`) only by turning the phone to landscape on the Albums tab (any of its
  three views); turning back closes it. Top row: Back, "Cover Flow", play / pause. `-screen coverFlow` still opens it in
  portrait for the old shots.
- The album in the middle is remembered for the process (`CoverFlowMemory.centreKey`): the full-screen view starts
  there, and the inline page snaps to where the full-screen view left off when the cover closes. First open: the
  playing album, else the first.
- The carousel clips to its bounds. A drag on it should move the covers, not the tabs: the carousel's exclusive
  `.gesture` (a `DragGesture` from touch down) wins over the paging scroll view's pan (not verified inline on CI, see
  Checks). A first try that also switched the pager's `scrollDisabled` on at touch down cancelled
  the carousel's own drag; it is gone. A `GestureState` notices a touch the system cancelled (which `onEnded` never
  hears about) and settles what it moved. Swipes on the title, scrubber row or tab pill still change tabs.

## Layout (pt)

Inline: carousel (flexible, clipped); S = min(0.50 W, 0.60 H), the cover's middle at 46 % of the area. Title 22/28 bold,
-0.2 tracking, one line, fit expanded → compressed; subtitle 14/20 onSurfaceVariant; note 13/18 medium primary (18 min).
4. One row in the 16 pt gutter: scrubber (flexible), 12, Shuffle. Then 12.
Full screen (landscape): status bar + 8; 48 pt top row; S = min(0.30 W, 0.66 H); the same title block and row; home
indicator + 8.
Shuffle (both): 48 pt tall, 24 pt corners, 18 pt sides, glass tinted primary (prominent); 22 pt icon, 8, "Shuffle" 16/22
semibold onPrimary; springy press.

## The 3D (all in `CoverFlowMath`, d = index - position, d > 0 right of centre)

- `turn(a)` = smoothstep on min(|d|, 1): a cover turns only within the last slot, easing in and out of both ends.
- `rotationY` = -66° × turn × sign(d) in Android's sign (positive pushes the right edge away). Core Animation's positive
  turn about +y also sends the right edge away (`CATransform3DRotate` with m34 < 0), so the app passes the angle
  unchanged (`coverFlowCoreAnimationTurn = 1`). The 2026-12-03 port negated it.
- x: 0.80 S × |d| within one slot, then + 0.22 S per cover. Scale 1 - 0.16 × turn (0.84 for every stack cover).
- z: -|d| (continuous; inner covers on top, the swap at the halfway point). Fade 4.5 → 5.5. Window ± 5 (11 covers).
- Perspective 1 / (2.6 S) (`perspectiveDistance`), Android's `cameraDistance = 2.6 S px / 72`.
- `CoverFlowPose` + `View.coverFlowTransform` are the one transform, used by the carousel and the tests.

## Checks

- PixlCore `CoverFlowMathTests`: 17, Android's `CoverFlowMathTest` test for test (passes on Windows).
- `AppTests/CoverFlowFacingTests`: renders the transform with `ImageRenderer` and fails if a stack cover's inner edge
  is not the shorter (right and left stacks, deep covers, flat middle); CI measured 182 vs 230 px at d = ±1. Note:
  `ImageRenderer` drops a projected view that clips and holds text, and a window's `drawHierarchy` drew nothing, so the
  render covers are drawn flat to images first and the images are turned (the app itself is fine: see the UI shots). Renders at offsets 0 / 0.25 / 0.5 / 0.75 / 1 (cover 7 → 8, white bar on each cover's left
  edge), portrait 411 × 320 and landscape 891 × 300, attached as `coverflow-*`; CI's app job exports them as the
  `renders-<sha>` artifact (new step after the unit tests).
- `UITests/LibraryScreenshotTests`: `libraryAlbumsCoverFlow` light / dark, turning to landscape on Albums (full screen
  opens), a drag on the full-screen carousel (the title must change). The inline drag (covers move, the pager stays)
  is not checked by a UI test, because of the launch issue below; check it on the phone.
- Seen on CI, not from this branch: a `-screen library<Tab>` launch selects the tab but leaves the pager on its first
  page (every Library tab shot shows a blank page under a pill on Songs). The Cover Flow UI tests tap Albums in the
  pill first; the launch itself is not fixed here.

## Not done / notes

- No sort on Cover Flow (as Android). The sort sheet's Grid / List toggle does not offer Cover Flow.
- The Library header's Shuffle on Albums still shuffles a random album straight away; the carousel's own Shuffle spins.
- Not checked on a phone; the renders and shots are the evidence.
