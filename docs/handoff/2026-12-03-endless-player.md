# 2026-12-03: Endless Listening plays in the normal player (branch `endless-player`)

Owner: "the screen that's not the player itself but a weird basic one that has ask the host, delete that one and use the normal
player we have". Android does the same on its own `endless-player` branch (`EndlessStationScreen.kt`, route `endless_station`).

## What changed

- **Removed** `App/Features/Brain/EndlessStationView.swift` (redesign batch 3's station screen), its cover `AppCover.endlessStation`,
  its `CoverDestination` case, the demo screen `-screen endlessStation` and the two screenshot tests
  (`HomeStatsScreenshotTests.testEndlessStation{Light,Dark}`).
- **Opening Endless** now starts the station, or picks it up (resumes it when paused), and expands the normal player sheet:
  `EndlessLaunch.play(env:router:)` (bottom of `EndlessIntroView.swift`) calls `BrainActions.startEndless(onPlaying:)`, which runs
  the callback once the station is the queue (started, resumed or already playing) and then `router.present(AppCover.nowPlaying)`
  expands the sheet. With nothing to play yet the usual notice shows and nothing opens. With `onPlaying` given, "already playing" is
  not shown (the player opening says enough).
  - Home's Endless pill and the Endless mix card: intro the first time, then `EndlessLaunch.play`.
  - The intro's Start listening and Skip: mark seen, close the intro, `EndlessLaunch.play`. Close just closes (the
    `introReturnsToStation` flag is gone with the station's "How it works").
  - Settings › Endless Listening › How it works and the card's long press / menu still replay the intro.
  - iOS has no Endless deep link or notification, and Ask Taizo's `start_station` never opened the screen: nothing else to reroute.
- **In the player, only while Endless is the queue** (`env.brain.autoplay.isEndless`):
  - the host's note card with Ask the host (already there, `PlayerSetNoteLine`);
  - the ⋯ menu (`PlayerMoreMenu`) gets **Ask the host** (infinity icon, id `player.more.askHost`) after Ask Taizo; it presents
    `AppSheet.askHost`, the existing host sheet with its mic and chips (the chips are the station's old quick asks);
  - "Less like this" is the menu's existing **Not for me** (same `brainActions.notForMe`), so no second entry was added.
- **Dead code removed:** the station-only strings in `HomeRedesignStrings` (Minimise, Station options, Track N of ∞, Like / Unlike,
  Less like this, transport labels, Up next, host notes header / count / eyebrow / dismiss / empty, Open the player, notes on / off,
  seek, Speak to the host; `onAir` stays for the host sheet's strip), `EndlessState.setPendingHostRequest` / `takePendingChip` /
  `takePendingVoice`, and the host sheet's `startVoice` hand-off (`TaisChatSheet`, `TaizoInputPills`).
- Docs: `docs/parity.md` (Home, intro, station, Ask the host rows), `docs/design.md` (batch 3 file list).

## Left / notes for the next agent

- The host sheet's close pill still reads "Back to station" (accessibility label); it now returns to the player. Rename only if
  Android renames its string.
- PixlCore's `EndlessStationTest` port (`BrainEndlessTests`) is the station model, not the screen; untouched.
