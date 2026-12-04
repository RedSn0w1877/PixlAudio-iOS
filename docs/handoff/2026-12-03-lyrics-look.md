# Lyrics "looks wrong" sweep (iOS), 2026-12-03, branch `lyrics-look`

Owner item 4: since the duet fix the lyrics sometimes look wrong (fonts, alignment, spacing, cut-off lines,
translation rows). The dynamic lyrics style is unchanged; only placement / fill bugs were fixed. Android got the same
fixes on its `lyrics-look` branch (handoff/2026-12-03-lyrics-look.md there) and a new JVM render test
(`LyricsRenderShotsTest`, Robolectric + Roborazzi) that draws the same songs at the same frozen times, so both apps
can be put side by side (Android CI artifact `lyrics-render-shots`, iOS `shots-<sha>`).

## Screenshots added (`LyricsScreenshotTests`, run with `[shots:LyricsScreenshotTests]`)

- Two new demo songs in `LyricsDemoContent` (line for line the same as Android's test copy):
  - `stress`: a 19-word line (six rows), over-wide words, Spanish / French accents, Vietnamese incl. upper case,
    translation rows.
  - `scripts`: Japanese, Korean, Arabic, Chinese, Vietnamese, Cyrillic with romanisation and translation rows.
- `-lyricsWidth <pt>` (UI tests only): the lyric lines laid out that wide, centred (360 pt = Android's small phone;
  the CI simulator is 402 pt wide, so the "large phone" case is Android-only).
- New shots: `lyricsStress*` (long line, long word, place name, Vietnamese, caps, emphasis), `lyricsScripts*`
  (Japanese, Korean, Arabic, Chinese, emphasis, light app), `*.small` variants (words, duet, duet emphasis, long line,
  long word, Chinese), `lyricsDuetInterlude`, and `lyricsFromPlayer` (opened from the full player's Lyrics pill).

## Bugs found and fixed

1. **Right-to-left lines sat on the wrong side.** In solo songs the row frame was `.leading` (left in an
   English-language app) while the pivot was on the right, so an Arabic / Hebrew line sat left and grew from its right
   edge when it became active; Android puts it on the right. New `LyricsRenderMetrics.lineAlign(_:side:)` (Android
   `LyricLineAlignment.textAlign`): the side is physical and decided by the main line ("start" = right for an RTL
   line, "end" = left), the romanisation / translation rows follow it whatever their own direction, and the pivot
   comes from the same value (RTL + "end" now pivots left, as on Android). Every row is laid out left-to-right
   (it was only duet rows), so a right-to-left device language mirrors nothing. Before / after: `lyricsScriptsArabic`.
2. **Interlude dots in duets followed the "end" preference** (`InterludeDotsGeometry`: `alignEnd || alignment == .end`),
   so every dot group sat right, also before singer one. And the row's scale pivot was left unless `alignEnd`, so
   centred / right dots slid sideways while scaling. Both now use `LyricsRenderMetrics.interludePivotX(alignEnd:)`.
3. **A syllable that wraps over two rows filled both rows at once** (two sweep edges moving together; seen on
   `lyricsStressLongWord.small`). `KaraokeTextRenderer` now gives each visual row a share of the syllable's time by
   width, one row after the other (Android `LyricLineNode.buildSegments`); emphasised letters keep the whole word's
   time, as before.

4. **A row-tall gap under some long lines.** A start-aligned line whose rows nearly fill the width (the 19-word line
   at 360 pt, the 58-letter place name at full width) left about one empty row under itself. The renderer gave
   start-aligned lines horizontal `displayPadding` (room for the glow), but SwiftUI lays the *drawn* text out as wide
   as the box plus that padding while the row's height is measured at the box's width: the drawing fitted the words
   in one row fewer than the measured height. Same cause as the ~20 pt end shift fixed for duet lines on 2026-10-01.
   `displayPadding` is now vertical only (top 0.45 em, bottom 0.3 em), for every alignment. Before / after:
   `lyricsStressLongLine.small` (gap under "the summer night"), `lyricsStressLongWord` (gap under the place name).
   Android draws the same text layout it measures, so it never had this.

Tests: `LyricsRenderMathTests.rightToLeftLinesSitOnTheirOwnStartSideAndThePivotAgrees`,
`interludeDotsInDuetsIgnoreThePreference`.

## Checked, no bug

- Font: one SF Pro weight for every main / background line (`KaraokeRowStyle.font`), semibold for the rows; no font
  or weight change between lines or on the active line. CJK / Arabic / Cyrillic fall back per glyph (system).
- Clipping: emphasis scale / glow at the right edge (duet, 360 pt), upper-case Vietnamese marks, long words: nothing
  cut. Lines are hidden under the header and the controls, also when opened from the player.
- Spacing: same paddings as Android (15 / 4 / half for background vocals).

## Left / differences to Android

- Line breaking: SwiftUI breaks greedily, Android balances (`LineBreak.Heading`), so iOS can leave one word on the last
  row ("bay", "night"). SwiftUI has no balanced wrapping; not changed.
