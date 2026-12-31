# 2026-12-30: lyrics, four small numbers

The owner asked to keep the lyrics as they are and to improve them only where they then mirror the original exactly, after research. A study compared both apps with the original; four differences were proven, everything else stays.

| What | Before | Now | Proof |
|---|---|---|---|
| Soft edge of the word fill | half a line height (20.5) | 0.7 (28.7) | measured in pictures of iOS 18, 27, 27.3: 29 to 30 |
| Space between lines | 71 from line to line | 66 | measured in pictures of iOS 27 and 27.3: 65.5 to 66.5 |
| Blur of the next lines | 1.6, 2.4, 3.2, 4, 4.8, 5 | 2, 3, 4 | measured: 1.9 to 2.1 and 2.9 to 3.0; the maximum of 4 is only claimed |
| Held letters | began to rise 400 ms early | rise when sung | the project this came from removed the lead on 2026-11-05 |

The same numbers are in the Android app. Not touched: the wave between lines, springs, glow, sizes, brightness, dots, background.

`lyrics-engine-golden.txt` and `lyrics-math-golden.txt` were made again with `EngineGen`. Android's `LyricsClock` got gentle corrections on 2026-11-11 that the iPhone does not have, so the generator ran with the clock from before that change; with the old numbers it reproduced all three files bit for bit, and with the new ones only blur and hop values changed.

Open: the lyrics are drawn heavy (800) on the iPhone because of the app-wide heavier text from 1 October; the original is bold (700). Owner's choice.
