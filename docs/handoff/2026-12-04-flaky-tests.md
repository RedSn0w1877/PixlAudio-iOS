# 2026-12-04 — deterministic timing tests, sharded screenshots

Branch `fix-flaky-crossfade`. Two problems: five unit tests failed now and then on CI (the crossfade one on most runs),
and main's screenshot step hit its 160-minute limit.

## The five unit tests

All five assumed the hosted runner answers within a fixed wall-clock budget. The unit tests run while the simulator's
first boot is still rendering widgets and wallpapers (load average ~600 on 3 CPUs, see `ci/sim.sh`), so main-actor hops,
`Task.sleep` wake-ups and utility-priority work arrive 100+ ms late. Each test now waits for the state it checks.

| Test | Cause | Fix |
|---|---|---|
| `DualDeckEngineTests.testCrossfadeOverlapsBothDecksWithTheirGainCurves` (0.835–0.897 s vs 1 ± 0.1) | The countdown wakes on the main actor; woken 100–165 ms after the transition point, Android's `fireDecision` fades for the time left. Engine behaviour is right. | The engine records the fire it made (`DualDeckEngine.lastCrossfadeFire`: position, transition point, chosen fade; diagnostics only, nothing reads it). The test checks the fade is exactly `min(planned, time left at that position)`, never before the point, and that the recorded ramp has that length; "both decks overlap" is read in `onItemTransition` at the swap, not by a later poll. The fire lateness is printed as `measured [crossfade.fireLateMs]`. |
| `SpatialPlaybackTests.testTheRenditionSwitchFades…` (`abortedBySeek`) | `.switched` returns once the render is scheduled on the host clock (up to 0.5 s ahead); switching back at once read the render's position before that start took hold, then saw it go back past the 0.25 s "seek" threshold. | Wait until the fade has ended and the render plays before switching back. |
| `StoreTests.testPlaybackStoreWithDemoEngine` | 50 ms sleeps for the store's event hop. | `waitUntil` on `isPlaying` / `current`. |
| `TasteAdjustmentStoreTests.testChangesSurviveARelaunch` (`[]`) | 2 s poll for a utility-priority detached write. | `TasteAdjustmentStore.flush()` awaits the write chain; the test awaits it. |
| `ArtworkPipelineCancellationTests.testCancelledRequestsDoNotAllDecode` | An 80 ms loader sleep raced the cancellation hops: a freed slot went to a job whose cancellation had not landed yet. | The loader waits on a latch; the test waits until the pipeline has cancelled all 60 jobs (`ArtworkPipeline.jobsCancelled`, new counter) before opening it. At most `maxConcurrentDecodes` run, every time (the assertion is now that, not `+ 3`). |

Not changed, worth knowing: the outgoing crossfade ramp starts where the tap's processing is
(`max(position, processedMediaTime)`) but keeps the full fade length, so with a tap rendering ahead of the playhead its
curve can end after the track does (the last frames cut at a small gain rather than reaching 0). Not a test flake;
left for whoever next works on the engine.

## Main's screenshot timeout (run 47240287432)

Not a hang and not a simulator boot loop: `build/shots.log` of that run shows 295 test runs in 161 min (32 s on
average, 27 of them retries of 9 tests that fail on main every time, see below) with ~140 tests still to go. The
serial run of ~430 UI tests now needs ~225 min.

A full run (main, `[shots]`, or a manual run with `shots` on and `shots_only` empty) is now split into 4 shards:

- `ci/ui-test-args.sh` with `SHOTS_SHARD=i/N` lists the classes from `UITests/*.swift` (extensions add to their
  class), weighs each by test count × seconds per test (`ci/shots-timings.txt`, measured on that run; 30 s when
  missing) and deals them heaviest first to the lightest shard. Every class is in exactly one shard, the plan is
  printed in the step log, and `ci/check-ui-tests-ran.sh` still fails a shard whose classes did not run.
- The `app` job runs shard 1 after its unit tests (as before, on a settled simulator). The new `shots` matrix job
  runs shards 2–4: build, boot, `ci/sim.sh settle` (waits until the load average is under 5 per CPU, ≤ 8 min),
  screenshots. `SHOTS_SHARDS` (workflow env) and the matrix `shard: [2, 3, 4]` must agree.
- `shots-merge` (ubuntu) joins `shots-<sha>-shard*` into the usual `shots-<sha>` artifact.
- Filtered branch runs (`[shots:A,B]`, `shots_only`) are unchanged: one job, unsharded.

Cost: a full run holds 4 macOS runners (plus `ipa`) for ~60–80 min instead of one for 3+ hours.

UI tests that fail on every retry (not touched here; main has them too, the split only makes them visible instead of a
timeout). Seen in run 47299689878 (the full sharded run of this branch, which matches main's UI code):

- `AIScreenshotTests.testTaisChat{Conversation,QueueCard}{Light,Dark}` — "Daft Punk" did not appear
- `ActiveJobsScreenshotTests.testTappingTheButtonOpensTheSheet` — label "" instead of "5 active jobs"
- `FeaturesScreenshotTests.testSwipeARowToQueueIt` — a drag down from a row did not scroll the list back
- `GlassAccessibilityTests.testQueueControlsKeepButtonTraits` — Save as playlist did not open from the menu
- `LibraryScreenshotTests.testArtistDetailMenuLight` — the artist image action is missing from the menu
- `LibraryScreenshotTests.testCoverFlow{Light,Dark,FlippedLight}` — `coverFlow.carousel` did not appear (new with cover flow)
- `ScreenshotTests.testTabBarSearchFlipLight` — the Home circle is missing on Search
- `SettingsScreenshotTests.testSingCategoryPrepareAhead{Light,Dark}` — the Monthly budget did not appear
- `SpatialScreenshotTests.testPlayerButtonHeldBackDark`, `testPlayerButtonOnLight`, `testTheButtonOpensTheSheetAndAPickApplies`
  — the menu has no Spatial audio row (main's runs never reached this class before timing out)

## CI

- Run 47292342635 (push): unit tests 703/703 green. Its screenshot step failed only because the commit message quoted
  the `[shots]` / `[shots:A,B]` switches literally (it ran a filter for a class named `A`). Don't quote them in commit
  messages.
- Run 47295083800 (manual, unit tests only): app 703/703 green; `core` failed once on the known flaky
  `BrainLearnerEngineTests` (load timeout), green on rerun.
- Run 47299689878 (manual, full screenshots, 4 shards): unit tests 703/703 green. Shards: 1 in 55 min (88 tests),
  2/3/4 in ~60–70 min of tests after a 15-min settle (114/97/123 tests); first job start to merge 96 min against 160+
  before. Every class ran; `shots-merge` produced `shots-<sha>`. Red only on the UI tests listed above. The settle
  never got under 2 per CPU (still 10–20 after 15 min), so it now waits for 5 per CPU and at most 8 min.

So the five tests passed 3 of 3 app runs. Still known flaky (untouched): `SpotifyMatchCoordinatorTests.
testConcurrentMatchesOfOneSongRunTheSearchOnce` and PixlCore's `BrainLearnerEngineTests` (load timeout, `core` job).
