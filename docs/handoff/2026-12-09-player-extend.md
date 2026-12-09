# Player cover, extended: sharp square on top, the picture continues blurred below (iOS), 2026-12-09

Branch `player-extend` (from `main`, after the full-bleed player #41 and the polish #46). Port of Android PR #84
(`handoff/2026-12-09-player-extend.md`, merge `b78020c`), the same numbers. Owner, with two reference screenshots: "when
I say remove the gradient at the bottom I meant like the overly colorful blur, not completely remove the blur ... it
should look like this where it continues at the bottom and it looks like it's extending the image sorta but blurred,
and make the album smaller."

Replaces the 2026-12-04 full-bleed layout (`2026-12-04-player-fullbleed.md`, "Player (portrait)"), where the cover was
aspect-filled to the player's height. Everything else in that handoff (ISRC, diagnostics, Developer row) stands.

## What changed

### PixlFoundation `PlayerFullBleed` (pure, `PlayerFullBleedTests`)

- `aspectFill` / `Fill` are gone (as on Android). New: `topAreaHeight(width:contentAspect:)` (W for the square, 4W/3 for
  a tall video; a bad aspect = square), `videoShortSidePx` = the screen width now, `Continuation` with `still`
  (soft 0.62 → 0.94, deep 0.92 → 1.14) and `video` (0.84 → 0.98, 0.96 → 1.14), `softSigmaFraction` 0.018,
  `deepSigmaFraction` 0.070, `blurTexels` 128, `reflectFraction` 0.30 / `reflectRows` (38 of 128), `reflected` (the
  copy plus its last rows mirrored below), `rampAlpha` (smoothstep).
- Scrims: dark 0.30 / 0.40 / 0.58, light 0.26 / 0.36 / 0.52 (were 0.40 / 0.56 / 0.80 and 0.32 / 0.50 / 0.74).

### PixlNet `HlsVariantPicker`

"Sharp enough" allows the 2 % same-size tolerance too, and the cheapest of the smallest sharp-enough sizes wins: at a
1080 px target the 1078×1438 @ 4 Mbps rendition beats the 1080×1440 @ 14 Mbps one (test added in `CanvasTests`). The
controller's target is the drawn short side, now the screen width in pixels.

### App

- `PlayerCoverContinuation.swift` (new):
  - `PlayerCoverBlurBaker` (process-wide, `Mutex`, LRU of 8, joins a bake already running for a key): the cover is
    decoded at 128 px by `ArtworkPipeline` (the size the colour extraction already asks for), centre-cropped to 128²
    over black, blurred twice with PixlLyrics' `SpriteBlur.bakeSprite` (opaque, mirrored edges, the Android box-blur
    approximation), reflected (128 × 166), and masked per ramp set: the ramps are baked into the copies' alpha row by
    row, so the draw needs no mask and no offscreen pass. Four masked copies (still / video × soft / deep) plus `tail`,
    the deep copy's last row. All on a detached utility task.
  - `PlayerCoverContinuation`: the copies scaled so their 128 rows line up with the top picture (W × areaHeight·166/128),
    the tail from 1 pt above their bottom to the bottom edge (no seam can open). A new picture's copies fade in over
    the old ones in 320 ms (timing curve 0.4, 0, 0.2, 1 = FastOutSlowIn); the old ones stay opaque under them.
  - `PlayerExtendedCover`: a picture full width at the top at `areaAspect` + the continuation over the whole size.
- `PlayerFullBleedCover`: the still layer is `PlayerExtendedCover` with `ArtworkView` at the screen width (the 1320 px
  bucket: the cover is decoded at the side it is drawn at, not the screen's height as on 12-04); it is hidden (opacity 0)
  once the video layer is fully opaque. The next and previous songs' covers (at the drawn size) and copies are prepared
  whenever the song or the queue changes.
- `AnimatedCoverLayer(extended:)` (the card in landscape passes nothing and is unchanged): the video full width at its
  natural aspect at the top (`AVPlayerLayer` in a frame of the shape's aspect), its own continuation with the video ramps
  over the whole player, the whole layer fading in over 0.45 s after the first frame (the `CoverVideoUIView` no longer
  fades itself there: `fadesItself = false`, `onVisibleChange` tells the layer). Copies from one frame per song
  (`CoverFrameGrabber`: `AVAssetImageGenerator`, 0.6 s into the loop, ≤ 256 px, squashed to 128²), cached under
  `canvas-frame:<songId>`; the cover's copies (stretched over the video's area) until then, cross-faded.
- `ArtworkSizing` / `ArtworkPipeline.displayPixelSize` comments: the player's cover is the screen's shortest side now.
- Gestures, reduce motion (no video: the still layer shows), landscape: unchanged.

## Tests

- PixlFoundation `PlayerFullBleedTests` (11), PixlNet `CanvasTests` (the 1080 target case).
- `AppTests/PlayerExtendRenderTests`: Android's five renders (sea, suit, graphic dark; sea light; tall sea video frame)
  with the real views and the real bake on a 411 × 914 stage at 3x, attached as `player-extend-<name>` (the CI
  `renders-<sha>` artifact). Checks: the continuation reaches every row of three columns over a pure green stage, and no
  seam below the picture.

## Not done / to check on the phone

- Not seen on a phone yet: the tail under the top bar glass at very tall aspect ratios, the frame grab on a cover that
  only streams as HLS (no local file: `AVAssetImageGenerator` can't read it, the cover's copies stay — Android grabs
  the screen instead).
- The masks are exact smoothstep per texel row (bilinear between rows); Android's gradient uses 5 stops of it. Same
  curve, within a texel.
