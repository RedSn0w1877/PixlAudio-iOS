# Test parity (Android unit tests → Swift)

Every Android unit test that is ported gets a row. Android tests live in the read-only Android repo under
`app/src/test/java/com/theveloper/pixelplay/` (fixtures in `app/src/test/resources/`); Swift tests live in
`Packages/PixlCore/Tests/<Module>Tests/` (Swift Testing) or `AppTests/` (XCTest). Copy fixtures into
`Tests/<Module>Tests/Fixtures/` — the folder is already bundled (`Bundle.module`, subdirectory `Fixtures`).

Status: **ported** (all cases) · **partial** (list what's missing) · **n/a** (reason) · **todo**.

| Android test (class) | Cases | Swift test | Module | Status | Notes |
|---|---|---|---|---|---|
| _stage 0 placeholders_ | | `<Module>ModuleTests` (module linked, fixtures bundled) | all | — | |
| `data/model/SortOptionTest` | 4 | `SortOptionTests` (+ `tablesMatchAndroid`, extra `fromStorageKey` cases) | PixlModel | ported | The commented-out `main/…/SortOptionTest.kt` (null entries in `allowed`) is n/a: Swift collections cannot hold nil there. |
| `presentation/library/LibraryTabIdTest` | 3 | `LibraryTabTests` (+ malformed-order and `LibraryTabId` cases) | PixlModel | ported | `decodeLibraryTabOrder` → `LibraryTab.decodeOrder`. |
| `:brain` `BrainHashTest` (branch `music-brain`) | 5 | `BrainHashTests` (+ a wrap-around case, `BrainKey` byte equality) | PixlLibrary | ported | Same published vectors (FNV-1a 64, SplitMix64). |
| `:brain` `BrainTextTest` | 10 | `BrainTextTests` (+ `blankAndTrimUseAFixedListOfSpaces`, decomposed Hangul passes through) | PixlLibrary | ported | Same inputs and outputs, written as Unicode escapes. The lone-surrogate input is n/a (a Swift string cannot hold one); U+FFFD covers the same table row. |
| `:brain` `IdsTest` | 10 | `BrainIdsTests` | PixlLibrary | ported | Rids compared as `Int64(bitPattern:)` of the unsigned hash. |
| `:brain` `ArmsTest` | 2 | `BrainArmsTests` (+ `anItemWithAnArmIsEngineOwned`) | PixlLibrary | ported | |
| `:brain` `TablesInSyncTest` | 2 | `BrainTablesInSyncTests` | PixlLibrary | ported | Reads the copies of Android's `brain/tables/*.tsv` in `Fixtures/brain/`; also folds every table row. Regenerate with `python tools/brain/gen_tables.py`. |
| `:brain` `PurityTest` | 1 | `BrainPurityTests` (+ a self-test of the scan) | PixlLibrary | ported | Scans `Sources/PixlLibrary/Brain/` for Swift's equivalents of the banned calls. |
| `data/service/player/AutoplayPolicyTest` | 20 | `AutoplayPolicyTests` (+ artist keys compared by bytes) | PixlLibrary | ported | The windowed-queue case keeps its arithmetic only: iOS has no windowed queue. |
| `data/youtube/InnerTubeMusicParsersTest` | 15 | `InnerTubeRadioTests` (+ request shape, failures, the source's retry and budget, the token bucket) | PixlNet | ported | Same nine responses and expected rows, copied to `Fixtures/innertube/`. The name-fallback junk case lives in `BrainLibraryIndexTests` (it needs `BrainText.fold`, which PixlNet cannot import). |
| `data/brain/BrainRepositoryTest` | 13 | `BrainRepositoryTests` (+ restart, two callers for one seed, engine tracks) | PixlLibrary | ported | Runs over the real record files in a temporary folder instead of fake DAOs. The "real radio" case reads `Fixtures/brain/radio_song.expected.json`. |
| `data/brain/LibraryIndexTest` | 6 | `BrainLibraryIndexTests` (index cases), `BrainTablesTests` (row codec), `InnerTubeRadioTests` (host budget) | PixlLibrary / PixlNet | ported | |
| `data/brain/PlayableStoreTest` | 8 | `BrainTablesTests` (playable rows, the engine track as a song), `BrainRepositoryTests` (engine tracks) | PixlLibrary | partial | The stream-proxy cases are n/a: an iOS engine track is a `yt:` song and needs no lookup to play. |
| `data/brain/PlaybackQueueSnapshotBrainFieldsTest` | 5 | `QueueSnapshotBrainFieldsTests`; `AppTests/AutoplayQueueTests` (the queue itself) | PixlLibrary / app | ported | Same JSON field names; a queue Android saved with engine items decodes. |
| `:brain` `BrainGoldenTest` + `brain-golden/` (stage 1b) | 5 | `BrainGoldenTests` (`brainMatchesAndroid`: 10 golden files replayed, the manifest, the version file) | PixlLibrary | ported | The ten `.jsonl` files, `README.md`, `MANIFEST.sha256` and `SPEC_VERSION` are copied unchanged into `Fixtures/brain/`. Every `out` is rebuilt with `BrainJson.Writer` and compared with the bytes of the line. Copy the folder again whenever Android regenerates it. Android's "regeneration equals the files" and "generation is deterministic" cases are n/a: iOS has no generator. |
| `:brain` `BrainMathTest`, `RewardAffinityTest`, `SessionPlannerTest` | 7 + 16 + 22 | covered by `BrainGoldenTests` (`math`, `reward`, `affinity`, `session`, `lists`, `retrieval`) | PixlLibrary | partial | Not ported case by case: the golden files pin the same functions bit for bit over more inputs. The comparisons with the platform's own `log` / `exp` are n/a. |
| `:brain` `PurityTest` (rewritten scan) | 2 | `BrainPurityTests` (+ `theScanTellsOurOwnMathsFromThePlatforms`) | PixlLibrary | ported | `BrainMath.exp(` and `func exp(` are ours; a bare `exp(` is not. The square root and rounding down are allowed in `BrainMath.swift` only. |
| `data/brain/BrainEventRecorderTest` | 10 | `BrainEventRecorderTests` (11: + the open-play codec, plays handed over in order) | PixlLibrary | ported | Over the real record files in a temporary folder. "Only outside tracks skip the legacy counters" is the app's (`AppTests/AutoplayQueueTests.testEveryPlayReachesTheBrainWithNoFiveSecondFloor`). |
| `data/brain/BrainMigrationTest` | 11 | `BrainMigrationTests` (9) | PixlLibrary | ported | Same rules; late events, the clock jump and merged recordings share cases. The imported plays are `ImportedPlay` values (iOS has no `imported_plays` table). |
| `data/brain/PlayReasonsTest` | 8 | `BrainPlayContextTests` (`theReasonTable`, `surfaceTags`) | PixlLibrary | ported | The Media3 reason codes become `PlayReasons.kind`; the windowed-queue case is n/a. |
| `presentation/viewmodel/ListeningStatsTrackerBrainTest` | 9 | `BrainPlayContextTests` (`OpenPlay`: audible time, never-sounded items, seeks, facts); `AppTests/AutoplayQueueTests` (the tracker itself) | PixlLibrary / app | ported | The arithmetic of the brain's play is `OpenPlay` in PixlCore; the tracker only forwards. |
| `data/service/player/AutoplayPolicyTest` (1b: 20 to 23) | 3 | `BrainAutoplayPlanningTests` (`rescoreStart`, `warmedAhead`, one anchor; plan inputs; a plan and a tail patch on the engine) | PixlLibrary | ported | Also covers what Android keeps inside `AutoplayController` (`planInputs`, `commit`), which is pure here (`AutoplayPlanning`). |
| `data/brain/StationAndPlayTagsTest` (stage 1c) | 9 | `BrainStationTests` (9: a station written down and read back, nonsense, the tagged seed, the switch's factors, batch sizes, the artist seed, a station plan on the engine, the artist station's radio and pool, what a taste change excludes); `AppTests/AutoplayQueueTests` (the seed entry in the queue, `StationStore`) | PixlLibrary / app | partial | The `BrainPlayTags` cases (announce, take, too late) are n/a: on iOS the seed entry's tag says whether the queue is still the station's. |
| `:brain` `BrainGoldenTest` + `brain-golden/` (stage 2a: `mixes`, `snapshot`, `repetition`, `eval`, `why`) | 5 | `BrainMixGoldenTests` (`mixesMatchAndroid`, `whyLinesMatchAndroid`, `snapshotsMatchAndroid`, `repetitionMatchesAndroid`, `evalMatchesAndroid`) and `BrainGoldenTests` (the manifest now lists 16 files) | PixlLibrary | ported | The five new `.jsonl` files and the regenerated `README.md`, `MANIFEST.sha256` and `SPEC_VERSION` (2) are copied unchanged from Android's commit `698abba`; the blob ids equal Android's. Every `out` is rebuilt with `BrainJson.Writer` and compared with the bytes of the line. |
| `:brain` `brain-golden/stage2a.jsonl` (stage 2a milestone 2: `subtract`, `repeat`, `chip`, `weakNegative`, `whyFacts`, `plan`) | 368 lines | `BrainMilestone2GoldenTests` (`stage2aMatchesAndroid`, `aPlanOfSimilarArtistsPicksUnderTheSimArm`) | PixlLibrary | ported | Byte-identical replay of every line; the manifest now lists 17 files. |
| `data/youtube/InnerTubeMusicParsers2aTest` | 12 | `InnerTubeRadio2aTests` (the same ones, plus the requests, paging, the release path, `get_queue` bisection, the channel search, the deepening from a token) | PixlNet | ported | The same seven fixtures and their `.expected.json`. |
| `data/brain/StationSourcesTest`, `BrainStations2aTest` | 9 | `BrainStationSourcesTests`, `BrainArtistStationTests` | PixlLibrary | ported | Seeds, re-seed, first-batch exclusion, an artist with nothing in the library, similar artists, chips. |
| `data/brain/NewReleasesTest`, `BrainRefreshReleasesLaneTest` | 11 | `BrainNewReleasesTests`, `BrainRefreshReleasesLaneTests` | PixlLibrary | ported | The rules, the file, the check, the row, the lane. |
| `data/brain/LearnExclusionTest`, `BrainFeedbackTest`, `ActivationFeaturesTest` | 12 | `BrainFeedbackActionsTests`, `BrainFeedbackDecisionTests` | PixlLibrary | ported | Don't count this and Undo, Private session, a swipe, the facts, activation, the bar, the Spotify facts. |
| `data/service/player/AutoplayControllerHarnessTest` | 7 | `AutoplayControllerDecisionTests` (4), `BrainControlsCopyTests` (3) | AppTests | partial | The controller over an idle engine: the station line and the source, a swipe and "Refresh picks" with nothing to act on; the trigger itself is `AutoplayPolicy` in PixlCore. The queue's media items need a loaded track. |
| `:brain` `MixPlannerTest`, `SeedsTest` | 14 + 5 | `BrainMixPlannerTests` (18: shape, the day's list and "Regenerate", exclusions and the 4-hour rule, the switch, the served penalty, no line under a plain library track, persisted edges, the 04:00 day, `timesServed`, `takenOnDay`, on repeat, the snapshot round trip, the seeds) | PixlLibrary | ported | Over `SyntheticListeners` (a transliteration of Android's). |
| `:brain` `EvalTest` + `SyntheticListeners` | 8 | `BrainEvalTests` (AUC, the hold-out, three synthetic listeners with Android's expected numbers, determinism, no look-ahead, an extra baseline, list health per listener, the switch) | PixlLibrary | ported | The same expected numbers: held-out AUC 0.787 / 0.697 / 0.657 (brain), 0.792 / 0.727 / 0.549 (artist rate), 0.631 / 0.559 / 0.655 (completions), calibration 0.19 / 0.14 / 0.19, distinct-track ratio 0.668 / 0.837 / 0.713, zero same-day overlap. List health is one test per listener so they run in parallel (a debug build spends about four minutes on the three). |
| `data/brain/BrainMixesTest`, `MixPoolTest`, `MixModelTest`, `viewmodel/DailyMixBrainPathTest` | 10 + 6 + 4 + 5 | `BrainMixesTests` (14: shape, no track in two mixes of a day, stable across a restart without loading the brain, "Regenerate", the switch, the served penalty over days, blocked and left-the-library rows, removal across a restart, the engine choice and the legacy fallback, the stale rule, the refresh seeds and work, `publish`), `BrainStage2aStoreTests` (the stored mix tolerates missing fields and an unknown version) | PixlLibrary | ported | Over the real record files in a temporary folder and a scripted radio source, as `BrainRepositoryTests` does. The Compose state holder (`DailyMixStateHolder`) is `HomeStore` here and is not driven by a test. |
| `data/brain/GraphEdgeStoreTest`, `MusicBrainMigrationsTest` | 5 + 4 | `BrainStage2aStoreTests` (weights equal the graph builder's to 16 bits, replace on re-fetch, restart and prune, the one-time conversion of stage 1 lists, a stage 1 install and a future record are read tolerantly, the served log and its retention, feedback) | PixlLibrary | partial | The Room migration cases are n/a (no Room); the "a stage 1 file migrates" case becomes "a stage 1 folder has no new file and reads as empty". |
| `data/brain/BrainRefreshRunnerTest` | 9 | `BrainRefreshTests` (the lanes, idempotence, the switches, playback, the budget, a missed seed, cancellation, the remote switch, the schedule) | PixlLibrary | ported | The WorkManager constraints case becomes `RefreshSchedule` (a day, an hour of delay at most); "unmetered" and "not low power" are checked when it runs, in the app. |
| `data/service/player/AutoplayPolicyTest` (2a: remote outputs) | 6 | `BrainRemoteOutputTests` (6: this phone and AirPlay, Spotify Connect, the switch, `keepPlayable`, a plan narrowed to what Spotify has, the Spotify id rule) and `SpotifyConnectIdTests` (PixlNet: the same id table against `SpotifyConnect.isTrackId`) | PixlLibrary / PixlNet | ported | Cast has no twin: iOS has no Cast. |
| `data/brain/BrainEngineChoiceTest`, `BrainEvalTest` (the real-export report), `presentation/components/BrainCopyTest` (2a) | 2 + 3 + 2 | `BrainStage2aStoreTests.theBrainOwnsTheMixesOnlyWhenItIsOnAndHasHeardTenDifferentTracks`, `BrainCopyTests` ("On repeat lately", the two-mixes promise, Save, the Developer mode rows) | PixlLibrary | partial | `BrainEvalTest` runs test 1 on a real export and needs a file the listener supplies; the iOS twin is not written (the export action was not ported). |
| `data/brain/HomeAnchorStoreTest` | 8 | `BrainHomeRowTests` (anchors: written with what a radio request needs, what is never an anchor, newest first, two by different artists) | PixlLibrary | ported | The anchors are written by `BrainEngine.record` into the real `brain_state.pbl`. |
| `data/brain/BrainHomeRowsTest` | 7 | `BrainHomeRowTests` (nothing before the brain is loaded; twelve cards, none from the library, two per artist, the tags, nothing rebuilt that did not change, the file, the seven days; two rows and a track once per page; a row that cannot be built is not retried at once; a mute rebuilds the row) | PixlLibrary | ported | Over the real repository and engine with a scripted radio source instead of mocks. "A card can only be played after its tracks are registered" is the app's (`BrainActions.play`). |
| `data/brain/BrainFeedbackTest` | 7 | `BrainFeedbackTests` (6: the mute and its undo, the reduce, the artist of a track, the bar, a reason line, the queue's reasons) | PixlLibrary | ported | "The flag is set before the skip" is the app's (`BrainActions.notForMe`), not unit-tested. |
| `presentation/components/BrainCopyTest` | 3 | `BrainCopyTests` (3) ; `BrainFeedbackTests.aReasonLineIsATrueStatementOrNothing`; `AppTests/AutoplayQueueTests.testTheWordsOfAReasonLine` | PixlLibrary / app | ported | Reads `App/Features/Brain/*.swift` and `AutoplayLine.swift` as text: every string literal against the forbidden words and "learn", and the sentences of section 8. |
| `data/brain/PlaybackQueueSnapshotBrainFieldsTest` (1c: 5 to 7) | 2 | `QueueSnapshotReasonFieldsTests` (2) | PixlLibrary | ported | The six new fields under Android's names; a Home card comes back as the listener's item. |
| (iOS only, 1c) | | `BrainIgnoredTests` (3) | PixlLibrary | new | The tally behind "ignored three times" (Android: one SQL query), kept by the engine and built once from an older log. |
| (iOS only) | | `KeyedLogStoreTests`, `BrainTablesTests`, `AutoplayPoolTests` | PixlLibrary | new | Record files (reopen, torn line, compaction), the tables over them, the pool builder. |
| `data/brain/DirectionTest` (review fixes) | 8 | `BrainDirectionTests` (8) | PixlLibrary | ported | Case for case; `Direction` is a value here, changed on the engine's actor. |
| `data/service/player/AutoplayPolicyTest` (review fixes: 23 to 29) | 6 | `AutoplayPolicyTests` (`turnApplies`, the skipped artist's first index, Next with nothing queued; iOS's own: the queue-edit rule, one plan at a time, pool expiry, the backstop fill, a silent failed pick, a track known from the queue) | PixlLibrary | partial | `heldBatchStillFits` and `playsWithoutNetwork` are n/a: iOS holds no batch, and which songs play offline is the app's (`AutoplayOffline`, three file checks). The offline pool itself is `AutoplayPoolTests`. |
| `data/brain/BrainEventRecorderTest`, `BrainRepositoryTest`, `BrainMigrationTest`, `PlayReasonsTest`, `ListeningStatsTrackerBrainTest` (review fixes) | 9 | `BrainEventRecorderTests` (the turn, one's own playlist, one anchor), `BrainRepositoryTests` (the empty answer, twice), `BrainMigrationTests` (the cutoff; the first live play once), `BrainPlayContextTests` (Previous twice) | PixlLibrary | ported | `continuesSamePlay`, `forCancelledHandOver` and the shuffle flag are n/a (Android-only faults). |
| `presentation/viewmodel/EngineTailTest`, `data/service/player/QueueAttachSignalTest` | 7 | none | | n/a | The iOS queue keeps the engine's entries where they are under shuffle, and a tapped song's queue is set in one call. |
| (iOS only, review fixes) | | `BrainOutsideTrackTests` (4), `AutoplayPoolTests` (+3), `BrainStationTests` (the boosts of "Less from X", a paused in-place start), `BrainAutoplayPlanningTests.aPickThatIsAlreadyInTheQueueIsNotQueuedTwice`, `BrainIgnoredTests` (the listener's skips only) | PixlLibrary | new | "Go to artist" for a track from outside the library, a pick read back from a restored queue, the first seconds after launch, the offline pool, the newest anchor, a stand-in pool. |
| `presentation/lyrics/LyricsScriptShapingTest` | 3 | `TextScriptsTests` (+ RTL edge cases, CJK variants, Kotlin whitespace/punctuation) | PixlFoundation | ported | `LyricsRenderStyle.needsShapedPieces` / `isRtlText` → `TextScripts`. |
| _Compose `animation-core` (not an app test)_ | 3,483 vectors | `ComposeReferenceTests` | PixlFoundation | new | Vectors from the real `FloatSpringSpec` (value, velocity, `getDurationNanos`), `CubicBezierEasing` and `FloatExponentialDecaySpec` (androidx 1.12.1) run on the JVM by `tools/android-reference/RefGen.java`; fixture `compose-reference.txt`. All spring and Bézier samples are bit-identical on Windows. |
| _Android `LyricsDocCodec` (not an app test)_ | 66 inputs | `LyricsDocGoldenTests` | PixlModel | new | Each input run through the Android app's compiled `LyricsDocCodec.decode`/`encode` (kotlinx.serialization 1.11) by `tools/android-reference/DocGen.java`; Swift must reject what Android rejects and re-encode byte for byte. Fixture `lyricsdoc-android-golden.txt`. |
| `utils/LyricsUtilsTest` | 23 | `ParsingLyricsUtilsTests` (+8 Swift-only: empty input, plain text, metadata/offset, Kugou, JSON/richsync/YRC dispatch, Korean romanisation, injected Japanese provider, `toLrcString`) | PixlLyrics | ported | |
| `utils/LyricsImportSecurityTest` | 12 | `ParsingImportSecurityTests` (+4 Swift-only: MIME/extension tables, empty/malformed payloads, local file sanitising, messages) | PixlLyrics | ported | `validateLocalLyricsFile_rejectsBinaryPayload` uses a temp file via `validateLocalLyricsFile(at:)`. |
| `data/network/lyrics/WordSyncTranspilersTest` | 12 | `ParsingWordSyncTests` (+2 Swift-only: YRC metadata/limits, richsync rounding and numeric strings) | PixlLyrics | ported | Completes the 2a partial row (2a ported the two pure `LyricsDoc` cases model-side; they are repeated here next to the transpilers). |
| `data/network/lyrics/LyricsfileParserTest` | 7 | `ParsingLyricsfileTests` (+4 Swift-only: YAML scalars stay strings, block scalars/folding, collections/anchors/limits, Lyricsfile edge rules) | PixlLyrics | ported | Includes the AMLL `matchesMetadata` case. |
| `data/network/lyrics/NeteaseLyricsSourceTest` | 3 | `ParsingCatalogTests` (+3 Swift-only: NetEase requests/response checks, AMLL lookups/parse, bounded bodies) | PixlLyrics | ported | The OkHttp fixture replies are fed as the same JSON through the pure functions PixlNet will call (`LyricsHTTP.decodeBody`, `NeteaseLyricsMatching.candidateTracks/trackId/lyrics`). The HTTP 403 sub-case has no parsing half (PixlNet never decodes a failed response). |
| `data/repository/LyricsRepositoryImplTest` | 9 | `ParsingRepositoryTests` | PixlLyrics | partial | Ported: `parseBestEmbeddedLyricsField_prefersSyncedLyricsWhenLyricsFieldIsPlain`, `fetchFromRemote_rejectsDurationOnlySearchMatch`, `fetchFromRemote_rejectsOriginalLyricsForRemix`, `fetchFromRemote_acceptsMatchingRemixVariant`, `fetchFromRemote_doesNotTreatArtistNameInFilePathAsVariant` (candidate-mode search then automatic exact match, as `fetchFromRemote` does). The four storage-order cases (`getLyrics_storageProbeFailure…`, `getLyrics_returnsSongLyricsBeforeNeedingStorageRead`, `getLyrics_apiFirst_usesStoredLyricsBeforeCallingLrcLib`, `fetchFromRemote_returnsStoredLyricsWithoutCallingApi`) test caching/DAO order and belong to the iOS `LyricsService` (stage 9); their parsing halves are `storedSongLyricsParseAsLocalLyrics`. |
| `data/repository/StreamingLyricsPersistenceTest` | 2 | — | PixlLyrics | n/a | JSON-cache file persistence is stage 9. The pure part (a torn `{"wordByWordLyrics":` cache is a miss) is in `rawContentCacheRecordAndUserSync`. |
| _BiniLyrics source (iOS-first; the Android port lands separately)_ | 18 + 8 + 1 | `ParsingBiniLyricsTests` (PixlLyrics), `BiniLyricsClientTests` (PixlNet), `LyricsFeatureTests.testBiniLyricsDocumentsAreStoredAndReadBackRichly` (app) | PixlLyrics, PixlNet | new | Matching (ISRC hit, remix/live decoys, ±3 s duration, ambiguity → nil, word → album → duration order, title/artist normalisation, request building, host allowlist and redirect targets, response decoding, the race's early decision, the fetch dialog entry) and `TtmlDocumentParser` (syllable merging, background vocals, duet agents, line-only and untimed documents, every time format, translations/transliterations, DOCTYPE refusal); the client over a scripted transport (307 → lrc.red, ISRC miss → search, no document without a confident match, off-allowlist and downgrade hops refused, redirect loops capped, oversized bodies, 429/5xx back-off with Retry-After, transport errors, cancellation, catalog-race priority). Fixtures are invented lyrics. |
| _Android lyrics parsers (not an app test)_ | 553 vectors | `ParsingGoldenTests` | PixlLyrics | new | Every case of `tools/android-reference/lyrics-cases.txt` run through the compiled Android `LyricsUtils.parseLyrics`/`toLrcString`, `TtmlLyricsParser`, `WordSyncTranspilers.yrc/richSync`, `LyricsfileParser` (SnakeYAML 2.4), `LyricsImportSecurity`, `MultiLangRomanizer` (pinyin4j 2.5.1 readings injected), the `LyricsRepositoryImpl` matching/ranking/raw-content helpers and the AMLL/NetEase matchers by `tools/android-reference/LyricsGen.java`; fixture `lyrics-android-golden.txt`. All 553 are identical on Windows. |
| `presentation/lyrics/model/PreparedLyricsBuilderTest` | 25 of 25 | `PreparedLyricsBuilderTests` (+ UTF-16 offsets with emoji/combining marks, voice-role parsing) | PixlLyrics | ported | Supersedes the 2a partial row (`graphemeAndWordCounts`). |
| `presentation/lyrics/LyricsEngineTest` | 16 of 16 | `LyricsEngineTests` (+ change flags, settled engine, σ output, equal-model skip + hit testing, empty lyrics) | PixlLyrics | ported | Android reads positions through `LongSource` providers; Swift passes the position to `step(frameNanos:positionMs:offsetMs:)` / `LyricsClock.tick`. |
| `presentation/lyrics/LyricsClockTest` | 3 of 3 | `LyricsClockTests` (+ speed-scaled prediction, markSeek/reset) | PixlLyrics | ported | `peekMs()` has no counterpart (the caller owns the position); its case checks that only `tick` publishes. |
| `presentation/lyrics/LyricsMotionMathTest` | 23 of 23 | `LyricsMotionMathTests` (+ σ quantisation, RTL sweep edge) | PixlLyrics | ported | Supersedes the 2a partial row (`graphemeBoundaries_keepCombiningMarksTogether`). |
| `presentation/lyrics/background/LyricsBackgroundGradeTest` | 6 of 6 | `LyricsBackgroundTests` (+ mean luma, shader steps, twist, sprite geometry, crossfade/motion clock) | PixlLyrics | ported | Random colours from a seeded SplitMix64 instead of Kotlin's `Random` (the cases are properties over many colours). |
| `presentation/lyrics/LyricsScriptShapingTest` | 3 of 3 | `LyricsScriptShapingTests` (through `LyricsRenderMetrics`) | PixlLyrics | ported | Also covered in PixlFoundation `TextScriptsTests` (2a). |
| `presentation/components/LyricsSheetLogicTest` | 10 of 12 | `LyricsSheetLogicTests` (+ timestamp-tag and voice-tag edge cases) | PixlLyrics | partial | The 2 `lyricsChromeColors` cases test Material 3 colour roles: n/a (no Material on iOS). |
| _Android `PreparedLyricsBuilder` (not an app test)_ | 32 inputs | `LyricsGoldenTests.preparedLyricsMatchAndroid` | PixlLyrics | new | Every line/syllable/row/summary field of the Android app's compiled builder on the JVM (`tools/android-reference/EngineGen.java`, inputs `lyrics-engine-cases.txt`), incl. CJK, emoji, RTL, voice tags, LRC timestamps in text, unmatched words, background/duet grouping, same-start lines, documents with whitespace-only and zero-duration syllables. Fixture `lyrics-prepared-golden.txt`. All match exactly. |
| _Android `LyricsEngine` + `LyricsClock` (not an app test)_ | 13 scenarios, 1,024 dumped frames (17,061 row dumps), ~213k checks | `LyricsGoldenTests.engineTracesMatchAndroid` | PixlLyrics | new | Scripted scenarios (cascade, first-show animate-in at 120 Hz, seeks and jitter, drag/fling/snap-back, seek ending user scroll at density 2.75, no-blur fallback, reduced motion, pause/rebase, variable heights, document groups + interlude, tap/resize/scrollBy, background vocals with an offset, rebuild + song change) run through the compiled Android engine; every frame dump compares all 9 published row outputs plus spring y, pending cascade time and σ target, the clock, scroll target/offset, user-scroll, at-rest, needs-frame and laid-out flags. Floats within 4 ulps (in practice bit-identical on Windows). Fixture `lyrics-engine-golden.txt`. |
| _Android lyrics maths (not an app test)_ | 5,220 vectors | `LyricsGoldenTests.lyricsMathsMatchAndroid` | PixlLyrics | new | `LyricsSprings` table + normal stiffness grid, `LyricsBlurMath`, `LyricsCascade`, `EmphasisMath` (amount/glow/durations/envelope/lift/hop/grapheme timing/sweep), `KaraokeAlpha`, `InterludeTimeline`, `LyricsBackgroundGrade` matrix + reference grade + luma, `SpriteBlur` radii + baked sprites (±1 per channel allowed), `ArtworkSpriteBaker` geometry, the line sanitisers, grapheme/word counts and script shaping. Fixture `lyrics-math-golden.txt`. |
| `data/lyrics/sync/LyricsTapSyncTest` | 36 of 36 | `LyricsTapSyncTests` | PixlLyrics | ported | Same inputs and expected values case for case (tokenize ×7, buildDraft ×5, tap ×4, release, undo ×3, rewind, jumpToLine ×2, fixLine, skipLine, fillRest, nudge/offset learning, deriveEnds ×4, toLyricsDoc ×5). Seeded cases use a port of Kotlin's `Random(seed)` (`KotlinRandom`, XorWow), so `Random(3)`, `Random(7)` and the 500 property-test seeds produce the same inputs as on Android. `toLyricsDoc_isAlwaysValidForRandomSessions` (~500 random tap sequences: tap/release/undo/rewind/jump/fix/skip/fill/nudge/clear, every step checked for consistency, validity, line preservation and codec round trip) → `toLyricsDocIsAlwaysValidForRandomSessions` (session generator shared in `RandomSessions.swift`; it also checks the initial draft). `assertSame` (identity) → value equality. |
| `data/lyrics/sync/LyricsExportTest` | 8 of 8 | `LyricsExportTests` | PixlLyrics | ported | LRC headers/word tags/closing tag, `lrcTime` rounding, empty headers + newline flattening, TTML well-formedness/escaping/agents/nested background, flush syllables + clock format, dropped control characters + no `dur` — all ported; the TTML is parsed with Foundation `XMLParser` (namespace-aware, FoundationXML off Apple platforms) into a tiny DOM instead of `DocumentBuilder`. The three round trips (`lrc_roundTripsThroughTheAppParser`, `lrc_roundTripsTappedDrafts`, `ttml_readsBackThroughTheAppParser`) read the exports back through the Swift `LyricsUtils.parseLyrics` (enabled at integration A). |
| `data/lyrics/sync/LyricsSyncDraftStoreTest` | 5 of 5 | `LyricsSyncDraftStoreTests` | PixlLyrics | ported | JUnit `@TempDir` → a fresh folder under the temp directory per test; `runBlocking` → `async` tests against the `LyricsSyncDraftStore` actor; `setLastModified` → `FileManager.setAttributes([.modificationDate:])`. Passes on Windows. |
| _Android tap-sync/export/draft codec (not an app test)_ | 9 + 461 + 500 + 61 + 8 + 10 vectors | `TapSyncGoldenTests` | PixlLyrics | new | `tools/android-reference/TapSyncGen.java` runs the app's compiled `LyricsTapSync`, `LyricsExport` and `LyricsSyncDraftStore` codec on the JVM (fixture `tapsync-android-golden.txt`): Kotlin `Random` outputs; `tokenize` over 461 inputs (the test's samples and 400-line fuzz plus edge cases: ZWJ before a non-emoji, marks after controls, small kana, half-width kana, Ext-B ideographs, RTL/Indic/Thai, NBSP/U+3000/U+0085); **all 500 property-test sessions hashed step by step** (stored draft JSON, `SyncStep` seek/cleared/flags, `isConsistent`, the built document JSON + rough lines, and the final LRC/TTML) — byte-identical; the stored draft JSON byte for byte; 60 decode cases (quoted numbers and booleans, `TRUE`, float spellings, non-finite and zero speeds, missing/null fields, duplicate keys, trailing garbage…); SHA-1 file names; LRC/TTML of 5 documents byte for byte. |
| `data/worker/ArtistParsingUtilsTest` | 4 | `ArtistParsingTests` (4 ports + KDoc examples, legacy-delimiter migration, metadata repair) | PixlLibrary | ported | |
| `data/worker/AlbumGroupingUtilsTest` | 8 | `AlbumGroupingTests` (8 ports + 2 edge cases) | PixlLibrary | ported | `SongEntity` → `ScannedSong`, `AlbumEntity` → `LibraryAlbum`. |
| `data/repository/FolderTreeBuilderTest` | 4 | `FolderTreeTests` | PixlLibrary | ported | Internal methods are public statics on `FolderTreeBuilder`. |
| `utils/DirectoryRuleResolverTest` | 4 | `FolderTreeTests` | PixlLibrary | ported | |
| `utils/QueueUtilsTest` | 3 | `QueueUtilsTests` (3 ports + clamping cases) | PixlLibrary | ported | The suspending shuffle is `async` and yields with `Task.yield()` every 512 steps. The "yields for large queues" case checks a sibling task progresses; Swift's cooperative pool is multi-threaded, so that check is weaker than the single-threaded `runBlocking` original (the yields themselves are kept). |
| `data/recommendation/MusicRecommendationEngineTest` | 12 | `MusicRecommendationEngineTests` (12 ports + alias resolution, normalisation) | PixlLibrary | ported | The two identity cases ("shared feedback object", "separate histories with equal counters") pass the stored record's key through `signalSources`/`historySources` (Swift values have no identity; see deviations). |
| `data/recommendation/HomeRecommendationPlannerTest` | 10 | `HomeRecommendationPlannerTests` (10 ports + demoted-reason check) | PixlLibrary | ported | `java.time.LocalDate` → `LocalDate` (PixlLibrary). |
| `data/premium/PremiumSmartToolsTest` | 3 | `PremiumSmartToolsTests` (3 ports + hour label) | PixlLibrary | ported | |
| `data/playlist/PlaylistOrderTest` | 2 | `LibrarySortingTests` | PixlLibrary | ported | `mergePlaylistOrder` → `LibrarySorting.mergePlaylistOrder`. |
| `data/stats/PlaybackStatsRepositoryTest` | 6 | `PlaybackStatsTests` (6 ports + MONTH buckets, day buckets/distribution, sanitize, record/prune, import/merge, codec, `LocalDate`, DST gap) | PixlLibrary | ported | Fixed zone (Europe/Berlin) instead of `ZoneId.systemDefault()`. |
| `presentation/viewmodel/QueueStateHolderTest` | 1 of 10 | `LibrarySortingTests.playAlbumOrdersSongsByDiscThenTrackThenTitle` | PixlLibrary | partial | Only the album order (`LibrarySorting.albumPlaybackOrder`). The other 9 cases test coroutine dispatch to playback callbacks with mocked repositories: app layer (stage 5/7). |
| `data/recommendation/MusicDiscoveryRepositoryTest` | 0 of 5 | — | — | n/a | Network discovery (InnerTube search + Spotify import) — PixlNet/app. Its recording-key de-duplication is covered by the engine tests. |
| `presentation/viewmodel/DailyMixPersistenceTest` | 0 of 3 | — | — | n/a | State-holder persistence/coroutine races — app stage 7b. `DailyMixTests` covers the pure selection and seeds. |
| `presentation/viewmodel/ListeningStatsTrackerTest` | 0 of 2 | — | — | n/a | Live session tracking in the player — playback stage 5 (it feeds `PlaybackStats.recordingPlayback`). |
| `data/backup/module/EngagementStatsModuleHandlerTest` | 3 of 3 | `EngagementStatsModuleHandlerTests` | PixlBackup | ported | Supersedes the stage-3a "n/a (stage 3e)" row. The DAO mock is replaced by the pure `EngagementStatsModule.restore/export`. |
| `presentation/viewmodel/FileExplorerDirectoryMergeTest` | 0 of 1 | — | — | n/a | MediaStore/file-system directory merge — Android-specific (iOS lists folder bookmarks). |
| `data/service/player/AudioFocusResumePolicyTest` | 4 of 4 | `AudioFocusResumePolicyTests` (+6 Swift-only: the `focusChangeListener` bookkeeping as `AudioFocusResumeState` — transient loss/gain, gain during a transition, paused stays paused, permanent loss, iOS `interruptionEnded(shouldResume:)`, delayed grant) | PixlAudioCore | ported | |
| `data/tais/dsp/FftWorkspaceTest` | 7 of 7 | `FftTests` (+3 Swift-only: impulse/DC, Bluestein round trips for odd sizes, empty input) | PixlAudioCore | ported | JUnit thread pools → `withThrowingTaskGroup`. `accidentally shared workspace serializes concurrent transforms` → `copiedWorkspaceUsedConcurrentlyStaysBitExact`: `Fft.Workspace` is a value type, so "sharing" one gives each task its own copy (no `@Synchronized` needed); the bit-exactness check is the same. `IllegalArgumentException` → `FftError`. |
| `data/tais/lyrics/CtcAlignmentCoreTest` | 8 of 8 | `CtcAlignmentCoreTests` (+4 Swift-only: empty input / too few frames, out-of-range tokens throw instead of trapping, flat-buffer entry point, short-clip window + constants) | PixlAudioCore | ported | `java.util.concurrent.CancellationException` → Swift `CancellationError` thrown from the `checkCancelled` closure. `IllegalArgumentException` → `CtcAlignmentError.tooLong`. |
| `data/tais/lyrics/TaisLyricsPersistenceTest` | 7 of 10 | `LyricAlignmentTests` (alignment state: partial / degenerate / spacer-line cases, explicit resync keeping repeated text, save check) (+14 Swift-only: vocabulary vs `wav2vec2_vocab.json`, CTC target building incl. decomposed accents, word timings and evidence from a path, the fixed 10 s Core ML windows, line assembly, the `LyricsDoc` result) | PixlAudioCore | ported (stage 14) | The 3 not ported exercise Room / the lyrics repository's enhanced-LRC write; iOS saves a `LyricsDoc` through `LyricsService` (app). |
| `data/tais/stems/StemAudioQualityTest` | 5 of 5 | `StemSeparationTests` (+8 Swift-only: WAV header, chunk overlap, numpy reflect padding, silent / full vocal model through the whole STFT loop, cancellation between chunks, file names) | PixlAudioCore | ported (stage 14) | |
| `data/tais/TaisInstrumentalRetentionTest` | 2 of 6 | `StemSeparationTests.completenessFollowsTheDeclaredWavSize`, `.fileNamesPreferTheCloudRenderAndRoundTrip` | PixlAudioCore | partial (stage 14) | The rest test Android's `RetainedAudioFiles` publish/copy on `java.io.File`; iOS writes through `.part` files + `moveItem` (`MdxStemSeparator.writeWav`) and `Data.write(options: .atomic)`. |
| _BsRoformerApiClient / DirectPostStemApiClient (no Android test)_ | — | `StemClientTests` (6: Gradio upload → submit → SSE with a reconnect → downloads, single output, error event, failed upload; direct POST multipart + audio check, non-audio answer) | PixlNet | new (stage 14) | Against a scripted `HTTPClient`. |
| _ustar archives (no Android counterpart)_ | — | `UstarTests` (5: a Python-written archive incl. a >100-char path through the ustar prefix, header parsing / checksum, path escapes, truncation, symlinks refused) | PixlFoundation | new (stage 14) | Fixture `tiny-mlpackage.tar` written by Python's `tarfile` (`USTAR_FORMAT`), like `ci/ml/common.py`. |
| _Android audio classes (not an app test)_ | 5,280 + 1,536 + 1,824 + 393 + 94 + 32 + 38 + 58 + 402 + 300 + 18 vectors | `AudioGoldenTests` | PixlAudioCore | new | `tools/android-reference/AudioGen.java` runs the app's compiled `utils/Envelope.kt` `envelope` (4 curves × 1,320 progress values incl. ±0, NaN, ±∞, out-of-range), the `performOverlapTransition` gain expression with the real `envelope` (8 durations × 16 curve pairs × 12 elapsed times, start volumes and ReplayGain targets incl. >1), `ReplayGainManager.gainDbToVolume` / `getVolumeMultiplier` and the private `parseGainString` (94 tag strings: dB spellings, Unicode whitespace, `NaN`/`Infinity`, suffixes, hex floats, overflow/underflow, denormals, control characters, junk), `shouldResumeAfterTransientAudioFocusLoss` (all 32 inputs), `Fft.transform` and `Fft.Workspace` (19 sizes 1…6144 × forward/inverse, random input), `CtcAlignmentCore.windows` (58 sample counts), `align` (400 random cases: ties, −∞, non-zero blank ids, malformed extended sequences, 0…40 frames) + the 64 Mi cell limit at its boundary, `acceptsWordEvidence` (300 score lists), and `MidSideVocalProcessor` through Media3's `AudioProcessor` (Float and 16-bit, 9 attenuations incl. NaN/negative/>1). Fixture `audio-android-golden.txt`. **FFT, CTC, mid/side, parsing and the non-S-curve gains are bit-identical on Windows and on macOS arm64 (CI)**; the S-curve (`cos`) and `pow` lines allow 2 ulps. |
| `data/youtube/TrackMatcherTest` | 7 of 7 | `TrackMatcherTests` (6 scoring cases) + `AudioFormatSelectionTests.qualityCapNeverPromotesMuxedVideoAboveRealAudio` | PixlNet | ported | `SpotifySongEntity` → `MatchableTrack`; the matcher's search dependency is the `YouTubeMusicSearching` protocol (mockk → a fake). |
| `data/ai/provider/AiProviderSupportTest` | 5 of 5 | `AiProviderTests` | PixlNet | ported | `createException` → `AiProviderSupport.makeError`, `AiProviderException` → `AiProviderError`. |
| `data/tais/dj/TaisIntentParserTest` | 5 of 5 | `TaisIntentParserTests` | PixlNet | ported | `TaisIntentParser` is a stateless enum. |
| `data/spotify/SpotifySnapshotRetentionTest` | 9 of 9 | `SpotifySnapshotRetentionTests` (all nine cases: pruning spares the browse playlist and Liked Songs, failed first / later playlist page, short page with a `next` cursor, failed Liked Songs, 403 on a playlist, partial Liked Songs, partial playlist after filtered + unfiltered failures, explicitly empty Liked Songs) + `SpotifyWebAPITests.snapshotPaginationGuard` | PixlNet | ported | The mocked `SpotifyDao` → `InMemorySpotifyLibraryStore` (same DAO semantics, a call log for the `coVerify(exactly = 0)` checks); Retrofit 503/403 → `FixtureHTTPClient`. The sync loop is PixlNet's `SpotifyLibrarySync`; the app's SwiftData store implements the same `SpotifyLibraryStore` (stage 12, `AppTests/SpotifyTests`). |
| `data/repository/LyricsRepositoryImplTest` (network halves) | — | `LyricsProviderTests` | PixlNet | new | The ranking/matching halves were ported in 2b (PixlLyrics); PixlNet adds the request builders, retries, rate limit, fast parallel strategies, AMLL/NetEase flows and the catalog race. |
| `data/network/lyrics/NeteaseLyricsSourceTest` | (3, parsing in 2b) | `LyricsProviderTests.neteaseMatchesTheRecordingAndReadsYRC` | PixlNet | new | The HTTP side of the same flow (search → matching track → `song/lyric/v1`), incl. the opaque `result` and non-200 `code` cases. |
| `presentation/viewmodel/MetadataEditLyricsPreservationTest` | 3 (file half) | `MetadataEditorTests.titleOnlySaveLeavesTheLyricsTagAlone`, `clearingTheLyricsFieldRemovesTheTag`, `editedLyricsAreWrittenTrimmed` | PixlTags | partial | The tag-file half of each case (nil lyrics keep the USLT frame, blank removes it, edited lyrics are trimmed and written). The Room/`lyrics/{id}.json` half (`resetLyrics`/`updateLyrics` calls) is the app's `MetadataEditStateHolder` (stage 7a). |
| _Android tag helpers (not an app test)_ | 1,103 vectors | `AndroidGoldenTests.everyVectorMatches` | PixlTags | new | `tools/android-reference/TagsGen.java` runs the app's compiled `ReplayGainManager.parseGainString`/`gainDbToVolume`/`getVolumeMultiplier`, `AudioMetadataReader.parseReplayGainDb`, `SongMetadataEditor.parseReplayGainUpdate`/`validateMetadataInput`/`detectContainerFormat`/`isProblematicFlacFile` (private methods via reflection, the editor allocated without its constructor), Kotlin `toFloatOrNull`/`toIntOrNull` and Java `URLConnection.guessContentTypeFromStream` (`guessImageMimeType`). Fixture `tags-android-golden.jsonl`. Floats compared bit for bit (`gainDbToVolume` included); all 1,103 identical on Windows. |
| _Real third-party files (not an app test)_ | 4 files | `RealWriterFixtureTests` | PixlTags | new | FFmpeg 8 (Lavf 62.12) output: ID3v2.4 MP3, ID3v2.3 MP3 + ID3v1, FLAC with PICTURE block and 8 KiB padding, M4A with `ilst`/`covr`. Read, mapped through `AudioMetadataMapper`, edited and re-read; the MP3 audio bytes are checked unchanged. |
| `data/backup/model/BackupSectionTest` | 9 of 9 | `BackupSectionTests` | PixlBackup | ported | |
| `data/backup/format/BackupFormatDetectorTest` | 7 of 7 | `BackupFormatDetectorTests` | PixlBackup | ported | |
| `data/backup/format/LegacyPayloadAdapterTest` | 5 of 5 | `LegacyPayloadAdapterTests` | PixlBackup | ported | The test's Gson is `setPrettyPrinting()` without `serializeNulls`; the Swift adapter always uses the backup Gson's output (pretty + nulls), which is what `BackupReader` passes on Android. |
| `data/backup/validation/ContentSanitizerTest` | 9 of 9 | `ContentSanitizerTests` | PixlBackup | ported | Lengths are UTF-16 units, as in Kotlin. |
| `data/backup/validation/ManifestValidatorTest` | 9 of 9 | `ManifestValidatorTests` | PixlBackup | ported | `System.currentTimeMillis()` → injected clock (`ManifestValidator(now:)`). |
| `data/backup/validation/ModuleSchemaValidatorTest` | 15 of 15 | `ModuleSchemaValidatorTests` (+ `tooManyEntriesIsFatal`) | PixlBackup | ported | |
| `data/backup/module/FavoritesModuleHandlerTest` | 2 of 2 | `FavoritesModuleHandlerTests` | PixlBackup | ported | `FavoritesModule.restore/export`. |
| `data/backup/restore/RestoreExecutorTest` | 3 of 3 | `RestoreExecutorTests` | PixlBackup | ported | MockK handlers → the `RecordingHandler` actor; the mocked `BackupReader`/`ValidationPipeline` are replaced by real archives built with `BackupWriter` (so validation runs for real). |
| `data/backup/BackupManagerTest` | 3 of 3 | `BackupManagerTests` | PixlBackup | ported | Real archives instead of mocks. The first case's warning is the validator's real message ("File extension is not .pxpl. The file may not be a valid backup."), the mock used a shortened one. |
| _Android backup code (not an app test)_ | 764 vectors | `BackupGoldenTests` (15 tests) | PixlBackup | new | See below. |
| _JDK `Deflater` (not an app test)_ | 44 streams | `InflateTests.inflatesJavaDeflaterOutput` | PixlBackup | new | Fixture `inflate-cases.jsonl`. |

### Swift-only tests added in the stage 2a review pass (iOS)
`BrainMixesTests` (a mix with no new music is built again once, not every ten minutes; a saved mix with three rows left is the day's mix; a like reaches the shortlist; a credit that names nobody is never a top-artist seed; an engine pick that ran through on Autoplay seeds nothing), `BrainStage2aM2Tests` (a private play is no Home anchor, seed or ignore; a play cut off while private is saved as left out; Don't count reaches imported plays and Undo brings them back; nothing stored, imported or in flight leaves nothing to exclude; a forced rebuild during a rebuild is not dropped; a page that does not load goes to the back of the order; a check never spends more than it was given), `AppTests/AutoplayQueueTests` (the tracker leaves a private or Don't-count play out of the legacy counters; Undo puts it back unless Private overlapped it). Android's twins: `LearnExclusionTest`, `ListeningStatsTrackerBrainTest`, `DailyMixBrainPathTest`, `BrainRefreshReleasesLaneTest` (its review additions); several of these have no Android test.

### Swift-only tests added in stage 2a
`SpringTests` (textbook closed forms for under/critically/over-damped and undamped springs, ms truncation,
convergence with the lyrics engine's rest thresholds, retarget continuity), `EasingTests` (bisection reference,
overshoot bounds, Compose's no-extrapolation rule, `fastCbrt`, Java `Math.min/max` semantics),
`ExponentialDecayTests` (fling friction 0.733 → λ 3.08/s, threshold/target consistency), `KotlinMathTests`
(half-even `round`, half-up `roundToInt`, saturating conversions), `JSONTests` (strict and kotlinx modes, escapes,
kotlinx numeric literals), `LibraryModelTests` (Song/Artist helpers, smart rules, Playlist/Transition/EQ/queue
Codable defaults).

## Stage 2b — PixlLyrics parsers

Tests in `Packages/PixlCore/Tests/PixlLyricsTests/Parsing*.swift`; fixtures in `Tests/PixlLyricsTests/Fixtures/parsing/`
(the four Android `app/src/test/resources/lyrics/*` files copied verbatim, plus the golden file).

### Swift-only tests added in stage 2b
`ParsingInfrastructureTests`: Java `Double.parseDouble` grammar (suffixes, hex floats, NaN/Infinity, rejects), Kotlin
`toLongOrNull` (Unicode digits, overflow), Java `Math.round`, `%02d`, Kotlin `lines()`, code-unit (not grapheme)
prefix/contains, Gson accessor conversions (`BigDecimal.longValue`), the XML reader (DOCTYPE/entity/namespace/
well-formedness rejections, DOM shape, end-of-line and attribute normalisation, deep documents without recursion),
TTML time expressions and text normalisation, and the romanisers. `ParsingRepositoryTests` also covers ranking
order/tolerances, title/artist scores, normalisation helpers (Java final-sigma lower-casing), all LRCLIB search
strategies, response decoding, catalog choice, raw content, the Gson cache record and the rate limiter.

### Behaviour notes found by the golden vectors
- `normalizeForMatch` NFD-decomposes Hangul syllables into conjoining jamo, which `isScriptThatNeedsRomanization`
  does not recognise, so Korean *base titles* never take the romanised path (search strategies still romanise the raw
  title). Kept.
- `romanizeHindi` has no inherent vowel (`नमस्ते` → `nmste`). Kept.
- SnakeYAML rejects a tab wherever a token starts (after `key:`, after `-`, after a quoted scalar, a tab-only line, in
  flow collections) but accepts tabs inside and after plain scalars. Mirrored.

## Stage 2c — PixlLyrics engine

Tests in `Packages/PixlCore/Tests/PixlLyricsTests/Engine/` (sources `Sources/PixlLyrics/{Model,Engine}`).

### Swift-only tests added in stage 2c
`LyricsRenderMathTests` — the renderer maths extracted from `LyricsView.kt` / `LyricLineNode.kt` / `InterludeDots.kt`
(no Android unit test covered them): paddings/alignment/pivots (duet, RTL, centre, end), row layout and press-highlight
box, line alphas (lead, background, high contrast, bright art, translation clamp, when words animate), word pieces with
a fake layout (emphasis graphemes, syllable pieces, untimed text, multi-line time sharing by width, shaped RTL scripts
drawn clipped, per-frame fill/edge/lift/scale, gradient alpha), interlude-dot geometry, edge-fade mask and anchor rule,
appearance-preference mapping.

### Deviations from Android (intentional)
- `LyricsEngine.setLyrics` ignores a model **equal** to the installed one (Android compares identity; its view only calls
  `setLyrics` from `remember(engine, prepared)`, i.e. on equality changes, so behaviour in the app is the same).
- Outputs are flat arrays + change masks (`rowChanges`, `changedRows`, `changes`, cleared by `clearChanges()`) instead of
  Compose snapshot state. Values and write epsilons are Android's.
- Extra iOS output `rowBlurSigma` (σ in points × strength, quantised to `LyricsEngineConfig.blurSigmaQuantum`, default
  0.3 pt) next to Android's Skia radius `rowBlurRadiusPx` (kept for parity).
- `LyricsBackgroundMotion` clears the outgoing set in `step` once the fade is done (Android does it in `publish`, which
  runs right after); there is no separate 30 Hz publish step.
- The tier-A noise tile and ColorMatrix canvas path are not ported (iOS uses the Metal shader path; the CPU reference
  functions describe that shader).

## Stage 2d — tap-sync, export, draft store

Tests in `Packages/PixlCore/Tests/PixlLyricsTests/Sync/` (sources `Sources/PixlLyrics/Sync`).

### Swift-only tests added in stage 2d
`kotlinLinesSplitsLikeKotlin`, `tokenizeSplitsOnScalarSpacesEvenBeforeCombiningMarks` (a space before a combining
mark is one Swift `Character` but two Kotlin chars), `isConsistentRejectsBrokenDrafts`,
`buildDraftFromSongUsesItsMetadata` (the `Song` overload, `displayArtist`), `lrcAndTtmlHandleBackgroundOnlyAndLineOnlyParagraphs`,
`saveCreatesTheDirectoryAndPrunesStrayTempFiles`, `oversizedFilesAreDiscarded` (8 MiB cap), `nonFiniteSpeedsAreNotSaved`,
`javaFloatStrings` (Java `Float.toString` layout incl. the two-digit minimum, `parseFloat` subset).

### Notes
- The full PixlLyrics run takes ~80 s in a Windows debug build, almost all in the two 500-seed tests (they run in
  parallel). They are the Android property test plus its golden replay; keep both.
- To regenerate the fixture: see the header of `tools/android-reference/TapSyncGen.java` (classpath = the stage-2a
  `DocGen` classpath + `kotlinx-collections-immutable-jvm` 0.5.0, timber's `classes.jar` and the SDK's `android.jar`
  for `Parcelable`). `java TapSyncGen debug <seed>` prints every step of one seed; on a hash mismatch
  `TapSyncGoldenTests` writes Swift's replay of the first three failing seeds to the temp directory for diffing.

## Stage 3a — PixlLibrary

Tests in `Packages/PixlCore/Tests/PixlLibraryTests/` (123 tests).

### Golden vectors from the compiled Android code (new)
`tools/android-reference/LibGen.java` runs the app's compiled classes (`compileDebugKotlin/classes`, kotlin-stdlib
2.4.0, Gson 2.14.0, kotlinx-collections-immutable 0.5.0, kotlinx-coroutines 1.11.0, Timber 5.0.1, android.jar 37 for
class loading) and xerial sqlite-jdbc 3.41.2.2 on JDK 26, and writes `Tests/PixlLibraryTests/Fixtures/*-golden.jsonl`
plus `Sources/PixlLibrary/Unicode61Tables.swift`. Classpath and command are in the file's header comment (see also
`tools/android-reference/README.md`).

| Fixture | Vectors | Swift test | What must match |
|---|---|---|---|
| `artist-parsing-golden.jsonl` | 10,870 | `ArtistParsingTests.matchesAndroidGoldenVectors` | `splitArtistsByDelimiters` (java.util.regex with Kotlin's implicit UNICODE_CASE, escapes, empty and pathological delimiters, `$` before final line terminators), `extractArtistsFromTitle`, `collectArtistNames`, `choosePreferredArtistName`, `normalizeMetadataText` (Windows-1252 repair, NFC) — exact strings. |
| `queue-golden.jsonl` | 672 | `GoldenVectorTests.randomAndQueueMatchAndroid` | Kotlin `Random(Int/Long)` (XorWow), `java.util.Random`, `String.hashCode`, `fisherYatesCopy`, anchored shuffles incl. the suspending/start-at-zero variant — exact. |
| `folder-golden.jsonl` | 440 | `GoldenVectorTests.folderTreeAndRulesMatchAndroid` | Folder trees (names, paths, song order, counts — incl. Java `HashSet` iteration order for name ties), inferred storage roots, directory rules. |
| `recommendation-golden.jsonl` | 90 scenarios + 300 `record` + 21 dates | `GoldenVectorTests.recommendationMatchesAndroid` | Rank scores **bit for bit**, reasons, select (6 limits × 6 fractions), Muselle 2, Home plan (Basic + Plus: ids, titles, songs, reasons), 6 smart presets, insights, artist/recording keys. |
| `stats-golden.jsonl` | 160 × 4 ranges | `GoldenVectorTests.statsMatchAndroid` | Full `PlaybackStatsSummary` in UTC, New York, Kolkata, Lord Howe (30-min DST), São Paulo (midnight DST) and Chatham. MONTH needs an Android `Context` for its labels and is tested by hand. |
| `history-codec-golden.jsonl` | 99 | `GoldenVectorTests.historyCodecMatchesAndroid` | Gson read (coercions, all-or-nothing failure) and write (field order, HTML-safe escaping) of `playback_history.json`. |
| `search-golden.jsonl` | 100 queries | `GoldenVectorTests.searchMatchesAndroidSQLite` | The DAO's MATCH string, FTS4/unicode61 hits and order, LIKE hits and order, merged list, album/artist LIKE, playlist `contains(ignoreCase)`. |

### Swift-only tests added in stage 3a
`LibraryAssemblerTests` (SyncWorker multi-artist assembly), `LibrarySortingTests` (every SortOption: SQL NOCASE song/liked
order, albums/artists/folders/playlists/playlist songs, storage filter), `SmartPlaylistRuleTests` (the four creation
rules + fallback), `M3UTests` (path/file-name/URI matching, `readLine` splitting, BOM, export), `SearchIndexTests`,
`PaletteExtractorTests` (solid/two-colour/grey art, transparency, premultiplied alpha, downsampling with row padding,
determinism, luminance), `DailyMixTests` (seeds, alias favourites, engagement history).

### Deviations (documented in the sources)
- **Feedback identity.** Kotlin's `rank` de-duplicates stored feedback by object identity. Swift takes the stored key
  per song id (`signalSources`/`historySources`); `RecommendationInputs.resolve` builds them exactly as
  `DailyMixManager.personalizedPicks` / `HomeDiscoveryStateHolder` alias `spotify_<id>`.
- **`playback_history.json`** is read as standard JSON; Gson's lenient-only syntax (comments, single quotes, unquoted
  names) is rejected. Android never writes it.
- **Stats day slicing** stops instead of looping forever if a zone ever puts the next midnight behind the cursor
  (Android would hang).
- **Folder stub songs** keep the artwork URI as is (Android rewrites MediaStore artwork URIs).
- **Song ids** are strings on iOS: SQL `id ASC` compares numerically when both ids are integers, else by UTF-8 bytes.
  "Online" songs are ids with `yt:`/`sp:` prefixes (Android `source_type != 0`).
- **Simple case mapping** (`Character.toUpperCase/LowerCase`) is derived from the Swift Unicode tables (single-scalar
  full mappings, title case for iota-subscript letters, `İ`→`i`); identical for every vector tested.
- `buildFolderTree`'s Android storage-volume discovery is replaced by explicit root paths (iOS folder bookmarks).

## Stage 3b — PixlAudioCore

Sources `Packages/PixlCore/Sources/PixlAudioCore/`, tests `Packages/PixlCore/Tests/PixlAudioCoreTests/` (105 tests in 11
suites; all pass on Windows, Swift 6.4).

Android has no unit tests for `Envelope.kt`, `TransitionController`, `TransitionRepositoryImpl`, `ReplayGainManager`,
`ReplayGainProcessor`, `EqualizerManager`, `SleepTimerStateHolder` or `MidSideVocalProcessor`; their Swift tests are
listed below (the pure maths of the first four and of the mid/side processor is also covered by the golden vectors).

### Swift-only tests added in stage 3b
- `TransitionTests` (13): envelope endpoints/monotonicity/shapes; rule priority (pair → playlist default → global,
  no playlist id → global, half-specified rules match neither query); skip reasons (global toggle only affects the global
  default); plan clamping (650 ms boundary, guard window, 500 ms floor); fire decision; adaptive countdown sleep incl. the
  0.1 speed floor; next target per repeat mode (no wrap with repeat-all, as on Android); suspensions; Android constants;
  `CrossfadeRun` gains/finish/final volume; `CrossfadeRamp` per-deck media-time gains agree with the Android loop;
  per-buffer interpolation; `GainRamp` no-ops.
- `ReplayGainTests` (13): tag strings, tag maps (case-insensitive keys, key priority, empty list falls through, unparsable
  first value decides), R128 Q7.8 conversion (deviation, below), gain → volume, fallbacks, the `ReplayGainProcessor`
  bookkeeping (user volume vs echo, stale tokens, streams, crossfade pending volume + incoming target, transition
  finished, metadata changes), the tap stage (parity cap at 1, boost + limiter, ramps) and `SoftLimiter` (transparent
  below the knee, monotonic, odd, bounded).
- `BiquadTests` (9): RBJ identities (0 dB = identity), peaking gain at the centre for 4 gains × 3 bands, shelf
  asymptotes and corner (half gain), Butterworth LP/HP −3.01 dB, sanitised frequency/Q, the cascade against a Double
  direct-form-I reference, steady-state sine amplitude = |H| with an independent silent channel, identity bypass and
  reset, vDSP order and stability.
- `EqualizerTests` (9): `setBandLevel` clamping/"custom"/out-of-range, effect toggles/strength clamps/unsupported
  effects, `restoreState` (custom, built-in, unknown → flat, loudness clamp), Android's 10 → N device-band averaging
  (Kotlin truncating division), millibel mapping incl. a ±1200 mB device, chain design (bass boost `15·s/1000` integer dB,
  loudness make-up gain, width), the UI response curve and log frequencies, `StereoWidth`, the processor bypass and
  bounded output.
- `SleepTimerTests` (12): duration timer schedule/fire/clear, 0 = cancel, cancel toasts, end of track (no song, replaces a
  duration timer, pauses at the end of the target song on an automatic transition, cancelled on a manual change, cleared
  at the end of the queue), counted play (repeat-one, loops, pause past the target, cancelled by another song or a
  repeat-mode change, restart, slider value), counted play independent of the timers.
- `MidSideVocalTests` (4): attenuation 0 untouched, full attenuation removes the centre, half attenuation, clamping and
  Int16 saturation.

### Deviations from Android (intentional)
- **R128 gains**: Android parses `R128_TRACK_GAIN`/`R128_ALBUM_GAIN` (Opus Q7.8 integers, −23 LUFS reference) as
  decibels, which turns a typical "-1536" into silence. `ReplayGain.extractGainValue` converts them (`v / 256 + 5`).
  `REPLAYGAIN_*` tags still win, as their keys come first.
- **Sleep timer after it fires**: Android pauses but leaves the timer row showing (the job that cleared it was removed);
  `SleepTimer.tick` clears the timer once it has paused.
- **End-of-track replaces a duration timer**: Android clears the timer state but leaves its exact alarm armed, so the
  old alarm could still pause later; `setEndOfTrack` emits `.cancelWakeUp`.
- **`onPlaybackEnded`** clears an end-of-track timer (Android's service clears its own copy; the UI holder kept waiting).
- `Fft.Workspace` is a value type (no `@Synchronized`); errors are thrown (`FftError`, `CtcAlignmentError`) instead of
  `IllegalArgumentException`, and an out-of-range CTC token throws instead of crashing.
- The equalizer runs as biquads in the tap instead of `android.media.audiofx`: bands = peaking filters at the Android
  band frequencies with Android's level → millibel mapping (1 level = 1 dB); bass boost = a 90 Hz low shelf at AOSP's
  `(15 × strength) / 1000` dB; virtualizer = mid/side stereo width (1 → 1.8); loudness enhancer = make-up gain + soft
  limiter. `ReplayGainStage` keeps Android's volume cap of 1 unless `allowBoost` is set.
- Every mode other than NONE runs the same overlap crossfade — that **is** Android's behaviour (FADE_IN_OUT and SMOOTH
  differ only by their curves); kept and documented.

## Stage 3c — PixlNet

Tests in `Packages/PixlCore/Tests/PixlNetTests/` (145 tests in 18 suites, all on Windows; no live network — every
request goes to a scripted `FixtureHTTPClient`). Fixtures in `Tests/PixlNetTests/Fixtures/`: `innertube-player.json`,
`innertube-search.json`, `piped-streams.json`, `spotify-playlist-items.json` (hand-written in the shapes the services
return) and the golden file `net-android-golden.jsonl`.

### Golden vectors from the compiled Android code (new)
`tools/android-reference/NetGen.java` runs the app's compiled classes on JDK 26 (classpath and command in its header:
compileDebugKotlin/classes, kotlin-stdlib 2.4.0, kotlinx-serialization 1.11.0, gson 2.14.0, okhttp 4.12.0 + okio 3.18.1
for the AI clients' constructors, kotlinx-coroutines-core-jvm for `SignatureCipherSolver`'s fields, android.jar 37) and
writes `net-android-golden.jsonl` (612 lines). `NetGoldenTests` compares:

| Function | Vectors | What must match |
|---|---|---|
| `TrackMatcher.normalize` | 69 | Exact strings (NFKD, Java lower case with final sigma, bracket/trailing noise, `\p{L}\p{N}`), CJK/Cyrillic/Arabic/Hangul kept. |
| `TrackMatcher.similarity` | 69 | Float **bit patterns** (UTF-16 Levenshtein). |
| `TrackMatcher.score` | 144 (8 songs × 18 candidates) | Float **bit patterns**: title/artist/duration/album weights, video "Artist - Title" split, " topic"/"vevo" suffixes, variant penalties. |
| `pickBestAudio` | 48 | Chosen itag for 8 format sets × 6 caps (muxed last, cap ignored when it empties the list, Opus tie-break, first maximum kept). |
| `TaisIntentParser.parse` + `isMediaRequest` | 58 prompts | Action, genres, moods, query, media flag. |
| `AiSystemPromptEngine.buildPrompt` | 81 + default persona | **Byte for byte** for every type × 3 personas (incl. the multi-line default) × 3 contexts — Kotlin `trimIndent()` runs after template interpolation, so multi-line personas/contexts keep the template's indentation; reproduced by the generated `AiPromptTemplates.swift` (`tools/android-reference/gen-ai-prompts.js`). |
| `AiResponseCleaner` | 19 inputs × 4 functions | Fences, bracket matching with strings/escapes, first array/object. |
| `AiProviderSupport` | 12 chains, 10 recovery, 14 `createException`, 9 `wrapThrowable`, 3 model filters | Messages, parsed code/type, status inference (`\b[1-5]\d{2}\b`), the four classification flags. |
| Gemini / OpenAI request bodies | 18 + 18 + 1 | kotlinx `encodeToString` of the private `@Serializable` request classes (reached by reflection): defaults omitted, Float settings as `Double.toString`. |
| `SpotifyRepository.unifiedId` | 27 | FNV-1a ids in the song/album/artist bands. |
| `SignatureCipherSolver` | 6 players + 5 iframes | `buildSignatureFunction`/`buildNFunction` output (or null) over synthetic base.js (all name patterns, array indirection, function declarations, braces inside strings/template literals, missing bodies) and the player-id regex. |

### Swift-only tests added in stage 3c
- `InnerTubeTests`: client table (VISIONOS first, cookie flags), endpoints/headers/origins, org.json-exact player body
  (`\/` escaping), search request, authenticated headers, SAPISIDHASH against a known SHA-1 vector, player parsing
  (formats, muxed fallback, ciphers, SABR-only "OK but unusable"), playability statuses, org.json coercions in
  formats, search parsing order/limit/dedup/"not a results page", duration parsing, tree walking, visitorData from
  `responseContext` and from `ytcfg` HTML.
- `InnerTubeClientTests`: the cookie never reaches native clients; visitorData always sent (PoToken → anonymous →
  stored); WEB_REMIX PoToken body; failure reasons; search body/interleave; one failed shelf; `VisitorDataProvider`
  fetches once.
- `AudioFormatSelectionTests`: the iOS AAC-only pick (141 → 140 → 139, caps, itag 18 last, Opus/AC-3 rejected),
  PoToken eligibility.
- `CipherAndStreamTests`: call quoting, cipher parts, `n` rebuild (first value per name, Android re-encoding),
  `pot`, brace matching, `SignatureCipherSolver` (downloads once, deciphers, diagnose report), the strategy chain
  (order by sign-in, VISIONOS wins, fall-through details, probe failures, exclusions, ciphered/PoToken details),
  probe classification, timeout helper.
- `PipedTests`, `GoogleDeviceAuthTests` (form bodies, RFC 8628 poll steps, slow_down, expiry, refresh/invalid_grant),
  `SpotifyAuthTests` (RFC 7636 PKCE vector, authorize URL, callback validation, rotation persisted **before** the token
  is used, concurrent refresh sharing, failed persistence kept in memory, full sign-in), `SpotifyWebAPITests`
  (endpoints incl. the `/items` field filter, call policy, 401/429/403/transport retries, catalog paging + market
  fallback, pagination guard, row mapping, YouTube Music rows, ISO instants, lenient models, id bands),
  `LyricsProviderTests`, `AiProviderTests`/`AiOrchestratorTests`/`AiPlaylistTests` (codecs, clients, provider chain
  with cooldowns, cache, model recovery, on-device client, candidate pool JSON, full prompt indentation, digest, Java
  `%.2f`), `SupportTests` (Android/OkHttp encodings, org.json reader/writer, Java `Double.toString`, Kotlin text and
  `trimIndent`), `CloudStreamSecurityTests`, `SpotiFLACTests` (ISRC normalization, exact ISRC vs metadata candidate
  scoring and variant guards, Monochrome search parsing on recorded live responses, Tidal HiFi base64 manifest
  decoding and preview rejection, `SpotiFLACClient`: one `isrc:` search for a known ISRC, text search picking the
  right cut, a configured HiFi instance as fallback, untrusted stream hosts refused, only clean misses remembered,
  a cancelled lookup leaving no miss or cooldown; FLAC magic header detection; matches Android's `SpotiFLACTest`).
  The scorers differ in weights (iOS `SpotiFLACMatcher` is title 100 / artist 50 / duration ≤ 25, Android's is
  title 45 / artist 35 / duration ≤ 30 with a 10 s window); both take an exact ISRC first.

### Notes
- Regex classes follow java.util.regex on the JVM (ASCII `\w`/`\s`/`\b`), like the earlier stages; Android's ICU regex
  differs only next to non-ASCII letters (e.g. `"ßhd"` in `TrackMatcher.normalize`), which the vectors include and
  JVM semantics decide.
- Regenerate: `javac -cp "$CP" NetGen.java && java -Duser.language=en -Duser.country=US -XX:+UnlockDiagnosticVMOptions
  -XX:-BytecodeVerificationRemote -cp "$CP;." NetGen <ios repo root>`; prompts: `node tools/android-reference/
  gen-ai-prompts.js <android repo> <ios repo>`. (Both are listed in `tools/android-reference/README.md`.)

## Stage 3d — PixlTags

Tests in `Packages/PixlCore/Tests/PixlTagsTests/` (73 tests, 9 suites; the interop dump test is skipped unless
`PIXLTAGS_DUMP_DIR` is set). All pass on Windows (Swift 6.4).

Android has **no unit tests** for its tag code (`data/media/*`: `SongMetadataEditor`, `ReplayGainManager`,
`AudioMetadataReader`, `AudioMetadataUtils`); the tag I/O itself is TagLib (native, `com.kyant:taglib` 1.0.6, a
TagLib 2.x build), JAudioTagger 3.0.1 and vorbis-java. So parity comes from three sources: golden vectors from the
compiled Android helpers, the file-tag half of the one related app test, and Swift tests that pin TagLib 2's
behaviour (read from TagLib's source and checked against the strings in the app's `libtaglib.so`).

### Golden generator
`tools/android-reference/TagsGen.java` (classpath and command in its header): the app's
`compileDebugKotlin/classes`, `android.jar` (platforms/android-37.0), kotlin-stdlib 2.4.0, Timber 5.0.1 and the
`com.kyant:taglib` 1.0.6 `classes.jar` (only for class loading; `libtaglib.so` is arm64-only and cannot run on the
JVM), JDK 26. Output: `Packages/PixlCore/Tests/PixlTagsTests/Fixtures/tags-android-golden.jsonl`, one
`{"fn","in","out"}` object per line.

The FFmpeg fixtures were generated with (bash, FFmpeg 8.0, a 2×2 red PNG as `_cover.png`):
```sh
COMMON=(-metadata "title=Ünïcode Title 日本" -metadata "artist=Artist A" -metadata "album_artist=Album Artist" \
  -metadata "album=The Album" -metadata "track=3/12" -metadata "disc=1/2" -metadata "date=2021" -metadata "genre=Rock" \
  -metadata "composer=Composer C" -metadata "REPLAYGAIN_TRACK_GAIN=-6.54 dB" -metadata "REPLAYGAIN_ALBUM_GAIN=-8,20 dB" \
  -metadata "lyrics=line one")
IN=(-f lavfi -t 0.15 -i anullsrc=r=22050:cl=mono -i _cover.png -map 0:a -map 1)
ffmpeg "${IN[@]}" -c:a libmp3lame -b:a 32k -id3v2_version 4 "${COMMON[@]}" -c:v copy -disposition:v attached_pic ffmpeg-id3v24.mp3
ffmpeg "${IN[@]}" -c:a libmp3lame -b:a 32k -id3v2_version 3 -write_id3v1 1 "${COMMON[@]}" -c:v copy -disposition:v attached_pic ffmpeg-id3v23.mp3
ffmpeg "${IN[@]}" -c:a flac "${COMMON[@]}" -c:v copy -disposition:v attached_pic ffmpeg.flac
ffmpeg "${IN[@]}" -c:a aac -b:a 24k "${COMMON[@]}" -c:v copy -disposition:v attached_pic ffmpeg.m4a
```

### Interop check (manual, local)
`PIXLTAGS_DUMP_DIR=<dir> swift test --filter InteropDumpTests` writes PixlTags-written ID3v2.3/2.4 MP3s (UTF-16 /
UTF-8 text, APIC, USLT, SYLT, COMM, TXXX ReplayGain, TDRC→TYER/TDAT) and a rewritten FLAC. Checked on 2026-09-30 with
ffprobe 8.0 and JAudioTagger 3.0.1: every field, the picture, the USLT/SYLT frames and the FLAC comment read back as
written.

### Swift-only tests added in stage 3d
- `ID3v2ReadTests` (22): v2.4 core frames → TagLib keys (`TIT2`…`TCOM`, ISO `T` → space in `DATE`), the four text
  encodings with terminators and BOM inheritance, empty-field dropping, TXXX keys (REPLAYGAIN, MusicBrainz/AcoustID
  translation), COMM/USLT/WXXX/W***/UFID keys, APIC (incl. truncated), SYLT, v2.3 TYER+TDAT+TIME folding and its
  rules, TORY/IPLS conversion and dropped v2.3 frames, v2.2 frame conversion incl. `PIC`, `TCON` genre references,
  v2.3 tag-level and v2.4 frame-level unsynchronisation + data-length indicator + grouping byte, extended headers
  (v2.3 with/without CRC, v2.4), the v2.4 footer, iTunes' plain frame sizes, frame flags and compressed (opaque)
  frames, padding/garbage termination, header validation, TagLib's `String::toInt`.
- `ID3v2WriteTests` (16): v2.4 layout and 1 KiB padding, TagLib's padding-reuse rule (1 %/1 KiB/1 MiB), in-place
  rewrite, v2.3 rendering (UTF-16, plain sizes, TDRC → TYER/TDAT/TIME, TDOR → TORY, TIPL/TMCL → IPLS, 2.4-only frames
  dropped), `checkTextEncoding`, discarded/unwritable frames, a round trip of every frame kind, `setProperties`
  semantics (kept frames, new frames for every key type, TIPL/TMCL, UFID, WXXX, multi-value LYRICS → TXXX),
  duplicate frames of a key, picture/SYLT setters, SYLT ↔ `SyncedLine`/LRC, whole-file MP3 writing (ID3v1 update,
  version keep, tag removal, tag creation, unsupported-version tag replacement).
- `FLACTests` (14): block parsing, STREAMINFO, Vorbis comment rules (key check, `METADATA_BLOCK_PICTURE`/`COVERART`,
  malformed counts), sorted rendering, `setProperties`, padding reuse/4 KiB/threshold, comment placement before the
  first picture, picture replace/remove, leading ID3v2 + trailing ID3v1 kept, empty comment → ID3 fallback, duplicate
  comments/invalid pictures dropped, structural errors, Android's hi-res analysis and `buildVorbisPictureBlock`.
- `MP4Tests` (5): every listed atom (`©nam ©ART aART ©alb trkn disk ©day ©gen covr ©lyr`, free-form
  `----:com.apple.iTunes:REPLAYGAIN_*`), item types (`gnre`, bool, int, uint, byte, long), duplicates, QuickTime-style
  `meta`, 64-bit sizes, missing/broken atoms, the key table.
- `MetadataEditorTests` (11, incl. the 3 ported cases): `AudioMetadataReader` field mapping and artwork rules,
  ReplayGain reading/volume, Java `%.2f`, editor property updates (album artist/composer/disc/ReplayGain/cover rules),
  failures (validation, ReplayGain, MP4/Opus unsupported, broken FLAC), FLAC routing, ID3v1-only MP3s.

### Deviations (documented in the sources)
- **TagLib, not JAudioTagger/vorbis-java.** Android writes WAV, Ogg, high-res FLAC (> 96 kHz or > 24 bit) and TagLib
  failures with JAudioTagger, and Opus with vorbis-java. PixlTags writes MP3 and every FLAC with TagLib's rules;
  MP4/M4A is left to the app (AVFoundation passthrough export), Ogg/Opus and WAV return `UNSUPPORTED_FORMAT`.
  `FLACStreamInfo.analyze` still ports `isProblematicFlacFile` exactly.
- **No ID3v1 is added.** TagLib 2's `MPEG::File::save()` duplicates the ID3v2 fields into a new ID3v1 tag; PixlTags only
  updates an existing ID3v1 tag (with TagLib's `setProperties`).
- **FLAC behind an ID3v2 tag** is routed as FLAC; Android's magic check (`AudioContainer.detect`, ported as is) calls it
  MP3 and TagLib's MPEG writer would then edit only the ID3v2 tag.
- **ID3v2.3 extended header** is skipped per spec (4 + size bytes); TagLib skips only `size` bytes.
- **Grouping byte** (v2.3/2.4 frame flag) is stripped before parsing; TagLib ignores the flag.
- **Compressed or encrypted frames** are kept opaque and written back only in the same version (TagLib inflates zlib
  frames; PixlCore has no zlib).
- **ID3v2.2 frames without a 2.4 equivalent** are dropped when read (TagLib keeps them as unknown frames that it can
  never write); v2.3 `TDAT`/`TIME` are folded into `TDRC` and not kept.
- **Version written**: 2.4 by default like TagLib; `TagChanges.id3v2Version = nil` keeps a 2.3 tag 2.3.
- **Artwork validity**: Android decodes the bounds with BitmapFactory; `ImageSniffing.isLikelyDecodableImage` checks
  the JPEG/PNG/GIF/WebP/BMP/HEIF signatures (the app can confirm with ImageIO). `guessContentType` omits Java's
  FlashPix branch.
- **Audio properties** (duration, bitrate, sample rate from TagLib) are not part of the port; iOS reads them with
  AVFoundation. FLAC `STREAMINFO` is exposed for convenience.
- **SYLT** is new on iOS (Android never reads it): `ID3v2SyncedLyrics.syncedLines()`/`lrcText()` treat entries starting
  with a line break as line starts.
- **Ports from memory of TagLib 2 tables** (frame/TXXX/MP4 key tables, ID3v1 genre spellings, TIPL roles) were checked
  against the strings in the app's `libtaglib.so`; TagLib behaviour cannot be executed on the JVM, so those parts
  have no golden vectors.

## Stage 3e — PixlBackup

Tests in `Packages/PixlCore/Tests/PixlBackupTests/` (143 tests in 23 suites, all passing on Windows). Android tests
live under `app/src/test/java/com/theveloper/pixelplay/data/backup/`.

### Golden vectors from the compiled Android code (new)

`tools/android-reference/BackupGen.java` (classpath and command in its header; it also needs `javax.inject-1.jar`)
runs the app's compiled `data/backup` classes with Gson 2.14.0 on JDK 26 and writes
`Tests/PixlBackupTests/Fixtures/`:

| Vectors (`fn`) | Count | Swift test | What must match |
|---|---|---|---|
| `detect` | 26 | `formatDetectionMatchesAndroid` | `BackupFormatDetector.detect` for every header shape. |
| `sanitizeString`, `sanitizeUrl`, `isValidModuleKey` | 87 + 28 + 21 | `sanitizerMatchesAndroid` | Kotlin `trim()` (NBSP, U+2003, U+3000, U+0085, ZWSP), UTF-16 truncation, control stripping, URL scheme rule, key regex. |
| `schema` | 147 | `moduleSchemaValidationMatchesAndroid` | Every error code, message, module and severity of `ModuleSchemaValidator` for all 12 modules — and the **Java exception class** where the Android validator throws (`"content": null` → `UnsupportedOperationException`, `"settings": []` → `ClassCastException`, `"durationMs": "abc"` → `NumberFormatException`, `[1, 2]` as a number → `IllegalStateException`). Includes Gson's `BigDecimal` truncation (`12.5` → 12), long wrap-around, `toLongOrNull` vs `asLong`. |
| `manifestValidate` | 252 | `manifestValidationMatchesAndroid` | Schema versions × timestamps × module sets. |
| `verifyChecksum` | 9 | `checksumVerificationMatchesAndroid` | `sha256:` prefix rules, case-sensitive hex. |
| `manifestDecode` | 26 | `manifestDecodingMatchesGson` | Gson binding of manifest.json (Kotlin defaults via the no-arg constructor, quoted numbers, `3.0` → 3, `3.5` fails, duplicate map keys fail, nulls kept) re-encoded byte for byte with the backup Gson. |
| `legacyAdapt` | 20 | `legacyAdapterMatchesAndroid` | v1/v2 adaptation: module selection, re-serialised payloads byte for byte (number literals kept, HTML escaping), checksums, entry counts, and the exception class on bad input. |
| `entities` | 92 | `gsonEntityBindingMatchesAndroid` | `gson.fromJson(payload, List<Entity>)` for every module record (alternate names with last-wins, JVM zero defaults, `nextLong`/`nextInt` coercions incl. `"5.0"` → 5 and `1.5` failing, `Boolean.parseBoolean`, unknown enum names → null, `LinkedHashSet` dedup, maps from arrays of pairs) re-encoded byte for byte. |
| `gsonPretty`, `aiUsageExport`, `engagementExport` | 11 + 1 + 1 | `gsonWriterMatchesAndroid` | Gson's pretty printer and compact writer, HTML-safe escaping, `Float.toString`/`Double.toString`. |
| `engagementRestore` | 15 | `engagementRestoreMatchesAndroid` | The private `parseEntries` merge (lenient names, truncating `toInt`, clamping, max-merge) and the empty-result failure. |
| `resolveSongId`, `resolverLibrary` | 22 + 1 | `playlistSongResolutionMatchesAndroid` | The cross-device song resolver (direct id + metadata check, title/artist, album, ±2 s duration; Kotlin `lowercase()` incl. `İ`, no case folding for `ß`). |
| `readV3`, `readLegacy` | 2 + 3 | `androidArchivesReadLikeAndroid` | The binary fixtures read like `BackupReader` (ZipInputStream / GZIPInputStream + the legacy adapter). |

Binary fixtures (same generator): `android-v3.pxpl` (every module, written like `BackupWriter`: ZipOutputStream,
DEFLATED, data descriptors), `android-v3-stored.pxpl`, `android-v2-legacy.pxpl` (written like
`AppDataBackupManager.encodePayload`), `android-v1-legacy.json.gz`, `android-v1-legacy.json`.

### Swift-only tests added in stage 3e
- `ChecksumTests` — CRC-32 check values, SHA-256 NIST vectors (incl. one million `a`), incremental hashing across block
  boundaries, injected hasher.
- `InflateTests` — JDK streams, stored-block round trips, hand-built fixed-Huffman blocks, every corrupt-stream error,
  the output limit (incl. a zip bomb stopped early), consumed-byte reporting, 8 MB of back-references in linear time.
- `GzipTests` — the Android legacy fixtures, concatenated members, trailing garbage ignored like `GZIPInputStream`,
  FEXTRA/FNAME/FCOMMENT/FHCRC headers, corrupt header/trailer/truncation.
- `ZipTests` — the Android archive with data descriptors, the local-header walk for an archive without a central
  directory, writer round trip (UTF-8 names, empty entries), first-entry-wins duplicates, CRC/encryption/method/size
  guards, ZIP64 refusal, CP437 names.
- `BackupImportTests` — end-to-end import of every Android fixture into PixlModel/PixlLibrary values (song ids resolved
  by metadata, skipped settings reported, unresolved songs counted), selected-module import, PixlAudio's own backups
  (pass Android's validators, round trip, resolve after a reinstall by metadata), `BackupManager.export` through
  handlers, restore progress, partial failure when a rollback fails, snapshot failure, checksum mismatch.
- `JavaNumberTextTests`, `GsonSemanticsTests`, `PreferenceTests` (coercions of `importPreferencesFromBackup`, the key
  catalogue, clear scopes, export filters, preset fallbacks), `PlaylistsModuleTests` (legacy array, pending
  resolution, export filters/metadata, Base64), `DataModuleTests` (Gson tree-reader numbers for lyrics rows, safe file
  names, numeric ids for PixlAudio songs, Kotlin non-null failures), `ContainerValidationTests` (file checks, path
  traversal, unexpected entries, oversized manifest, compression ratio bomb, reader messages, history list rules,
  progress).

### Deviations (documented in the sources)
- **Gson's lenient-only syntax** (comments, single-quoted strings, unquoted names, `;`/`=` separators) is rejected;
  unquoted values and case-insensitive `true/false/null` are accepted as Gson does. Android never writes the former.
- **Kotlin null-safety failures** become `BackupError`s with English messages: where Gson leaves a null in a non-null
  Kotlin field and Android later crashes (Room NOT NULL, `Intrinsics` checks, DataStore), the Swift restore fails the
  module with a message instead (same outcome: the module fails and is rolled back). A null `modules` map or an empty
  manifest document is an error at read/validation time instead of a later `NullPointerException`.
- **Nullable fields kept optional** in the Android record types (`AndroidBackup.*`), so re-encoding is byte-identical;
  conversion to PixlModel values fills Kotlin's defaults (`source` "LOCAL", ids/names "", null song ids dropped,
  unknown transition enums → OVERLAP/S_CURVE when converting, but the transitions restore rejects them like Room).
  `SongMetadataEntry` null strings compare as "" (Android would throw).
- **Playlist covers**: Android writes `playlist_cover_<id>.jpg` and stores its path; PixlBackup returns the decoded
  bytes and clears `coverImageUri` (a path from another device is meaningless) — the app writes the file and sets the URI.
- **Song ids**: Android resolves only playlist songs by metadata; PixlBackup applies the same resolver to favourites,
  lyrics, engagement, history and transition rules using the playlists' `songMetadata` (the only metadata in an Android
  backup), dropping and counting what it cannot match. Legacy (v1/v2) playlists keep their ids, as on Android.
- **Backups PixlAudio writes** stay readable by Android: stored ZIP entries, the same module JSON, plus a `pixlSongId`
  member on favourites/lyrics rows (Android's Gson ignores it) with a stable positive numeric `songId`
  (2⁵²…2⁵³−1 from FNV-1a 64), and `songMetadata` for every song any module references.
- **Settings**: preference entries are classified by `AndroidPreferenceCatalog`; only portable keys are applied, the
  rest are reported (Android-only, per-device state, id-keyed, unknown). Android applies every entry.
- **Containers**: the reader opens the archive once and uses the central directory (walking local headers only when
  there is none); `ZipInputStream` always walks local headers. They differ only for malformed archives. Archive-level
  error messages are PixlBackup's, not Java's.
- **`ContentSanitizer`**: a surrogate pair cut by the length limit loses its dangling high surrogate (Java keeps a lone
  surrogate, which Swift strings cannot hold).
- **`Float/Double.toString`** for subnormal values: Java's "two digits when the shortest has one" rule is not applied
  (`Double.MIN_VALUE` prints `5.0E-324`, Java `4.9E-324`); backups never contain subnormals.
- **Maps** in the array-of-pairs form with a null key are rejected (Gson would store a null key).
- **Restore plans** list modules as arrays in manifest order (Android: insertion-ordered sets); restore/inspect still
  process them in key order like Android.

## Integration B notes
- `ReplayGainValues` (defined in both PixlAudioCore and PixlTags) and `AiUsageRecord` (PixlNet and PixlBackup) now
  live once in PixlModel (`SharedRecords.swift`), so the app, which imports every module, never meets two same-named
  types. Each pair was the same Android entity; the merged types keep the superset (Codable, `id` defaulting to 0).
- No stage left a test disabled pending another stage. `InteropDumpTests` (PixlTags) stays opt-in by design
  (`PIXLTAGS_DUMP_DIR`).
- Full local PixlCore run after the merge: 953 tests (Foundation 29, Model 47, Lyrics 289, Library 122, AudioCore 105,
  Tags 73, Net 145, Backup 143), all passing on Windows.

## Stage 4 — album-art theme (PixlLibrary/ArtworkTheme)
Android has no unit tests for `ColorRoles.kt` / `ColorSchemeProcessor`; the port is checked against golden vectors
from the real Android classes instead (`tools/android-reference/ThemeGen.java` →
`Tests/PixlLibraryTests/Fixtures/theme-golden.jsonl`, 9446 lines). `ThemeGoldenTests` (11 tests, all bit-exact on
Windows and macOS):

| Swift test | Android code it is checked against |
|---|---|
| `hctMatchesAndroid` | `Hct.fromInt` hue/chroma/tone for 139 colours (±1e-9) |
| `solverMatchesAndroid` | `Hct.from(h, c, t)` (HctSolver) over a 24×16×21 grid, exact ARGB |
| `tonalPalettesMatchAndroid` | `TonalPalette.fromHueAndChroma` key colour + 27 tones for 10 palettes |
| `schemesMatchAndroid` | all 48 roles of `SchemeTonalSpot/Vibrant/Expressive/FruitSalad` × light/dark for 40 seeds |
| `monochromeSchemesMatchAndroid` | `SchemeMonochrome` (Android `generateMonochromeColorSchemeFromSeed`) |
| `neutralSchemeDecisionMatchesAndroid` | private `ColorRolesKt.shouldUseNeutralArtworkScheme` (+ the grey pair) |
| `grayscaleMatchesAndroidX` | `toGrayscaleColorScheme`'s convert (AndroidX `ColorUtils.colorToHSL` / `HSLToColor`) |
| `blendMatchesAndroid` | private `ColorRolesKt.blendArgb` (Float maths) |
| `quantizersMatchAndroid` | `QuantizerWu` and `QuantizerCelebi` (Wu + WSMeans) on 48 procedural images, colours and populations in order |
| `seedColorsMatchAndroid` | `ColorRolesKt.selectSeedColorArgbFromPixels` on 48 images × accuracy 0 / 4 / 10 |
| `publicAPIBasics` | Swift-only: storage keys, accuracy clamp, cache key format, RGBA → ARGB conversion, empty input fallback |

### Notes
- Ported from the colour utilities in `com.google.android.material:material` 1.14.0 (= upstream commit
  `03336bf6de`: on-container tones 30 in light, opacity on `DynamicColor`, `TonalPalette.KeyColor`), Apache-2.0
  (THIRD_PARTY_NOTICES.md). Upstream's k-means keeps its sorted distance rows and overwrites them by position on
  later iterations; the port keeps that quirk (results depend on it).
- Where WSMeans would index past its cluster array (more starting clusters than distinct pixels), Java throws and
  Android's `runCatching` returns `DarkColorScheme.primary` (`0xFFAB47BC`); the port returns the same seed.

## Stage 6 — library import (app)
Android's scan (`SyncWorker`, `MediaStoreSongRepository`) has no unit tests of its own; its pure parts are already
ported and tested in PixlLibrary (`ArtistParsingUtilsTest`, album grouping). Stage 6 adds app-level XCTest cases that
run the real importer over generated files (see the App tests table). Behaviour ported, with the Android source:
- `buildLocalAudioSelection`: minimum duration (`min_song_duration_ms`, default 10 s), non-empty title. MIDI's
  duration bypass is not ported (AVPlayer can't play MIDI, so MIDI isn't an imported type).
- `fetchMusicFromMediaStore`: blocked directories through `DirectoryRuleResolver` on the parent folder; MediaStore's
  defaults for untagged files (title = file name, album = folder name, artist "Unknown Artist").
- `processSongData`: tags read from the file (PixlTags = the TagLib path), `normalizeGenre`, `resolveAlbumArtist`,
  `dateAdded` from the modification time, kept for existing songs.
- Deletion phase: managed songs whose file disappeared are deleted with their artist links; albums and artists no
  song refers to are dropped (Android's `incrementalSyncMusicData` clean-up).
- `preProcessAndDeduplicateWithMultiArtist` (PixlLibrary `LibraryAssembler`): existing artist ids and album rows are
  passed in so ids stay stable across scans.
- MediaStore's `.nomedia` rule and hidden-folder skipping.
- Not ported here: Android's "preserve user-edited fields" merge in the processing phase (iOS keeps edits as
  `TagOverrideRecord`s that are re-applied on every scan) and the LRC auto-scan phase (it writes the lyrics table,
  stage 9's `LyricsService`).
## Stage 7a — Library and detail screens
| Android test (class) | Cases | Swift test | Module | Status | Notes |
|---|---|---|---|---|---|
| `ui/theme/GenreThemeUtilsTest` | 3 | `LibraryScreensTests.testGenreDetailScheme…` / `testUnknownGenreUsesTheMonochromeScheme` (+ Java `hashCode` index case) | App (`GenreTheme`) | ported | Compares all 48 roles through `ColorRoles` equality instead of a role list. |
| `presentation/viewmodel/PlayerViewModelTest` | — | — | — | n/a | Covers PlayerViewModel playback plumbing, not the Library screens; stage 5/8 territory. |

## Stage 11 — YouTube playback

Android has no unit tests for these classes; the Swift tests are their specification. PixlNet (Windows + macOS, no
network): `YouTubeStreamingTests.swift`; app (XCTest): `AppTests/YouTubeServicesTests.swift`.

| Android source | Swift test | Module | Status | Notes |
|---|---|---|---|---|
| `potoken/JavaScriptUtil.kt` + `PoTokenWebView` requests | `PoTokenJSTests` (8) | PixlNet | new | Scrambled / plain challenges, missing fields → null, URL-safe base64 both ways, integrity token, BotGuard headers, 10-minute expiry margin. |
| _iOS sparse stream cache (Android: ExoPlayer SimpleCache)_ | `ByteRangeSetTests` (6) | PixlNet | new | Merging, containment, gaps, completeness, Codable normalisation, Content-Range. |
| _iOS remote client table_ | `RemoteClientConfigTests` (5) | PixlNet | new | Built-in chain equals the resolver default; overrides and order; cookie / host invariants; malformed files; the repo's `remote/config.json` parses. |
| `YouTubeStreamResolver` (strategy source) | `ResolverStrategyProviderTests` | PixlNet | new | The resolver follows an injected (remote) chain and versions. |
| `PlaybackDiagnostics.kt` | `PlaybackDiagnosticsTests` (10) | PixlNet | new | Every step's pass/fail text; YouTube songs skip matching; Kotlin `%.2f` formatting. |
| _live services_ | `YouTubeLiveSmokeTests` (2) | PixlNet | new | Off unless `PIXL_LIVE_YOUTUBE=1`; CI runs them in a non-blocking step (search → VISIONOS → probe; BotGuard `Create`). Passed locally on Windows 2026-10-01 (VISIONOS, audio/mp4). |
| `YouTubeAuthManager` / login cookie handling, `SpotifyStreamProxy` ids | `YouTubeServicesTests` (11) | app | new | Bearer only for TVHTML5 `player` without cookie (key dropped), base.js disk cache, cookie normalisation / SAPISID / web-view cookie header, song identity, `yt:` song rows, URL expiry, sparse cache on disk (itag change resets), resolver order download → cache → stream. |

## Priority list (from architecture §4, must pass on Windows before UI work)
- ~~`LyricsEngineTest`, `LyricsClockTest`, `LyricsMotionMathTest`, `PreparedLyricsBuilderTest`,
  `LyricsBackgroundGradeTest` → PixlLyrics / PixlFoundation (stages 2b/2c).~~ Done (integration A).
- ~~`ArtistParsingUtilsTest`, album grouping, folder tree, queue utils → PixlLibrary (stage 3a).~~ Done (integration A).
- ~~Transition controller / curves, ReplayGain, sleep timer, audio-focus policy → PixlAudioCore (stage 3b).~~ Done (integration B).
- ~~TrackMatcher, InnerTube parsing, Spotify token rotation → PixlNet (stage 3c).~~ Done (integration B).
- ~~Backup validators/sanitizer → PixlBackup (stage 3e).~~ Done (integration B).

## App tests (XCTest, not ported from Android)
| Test | Covers |
|---|---|
| `LaunchConfigurationTests` | launch-argument parsing; every `DemoScreen` routes to exactly one destination with its ready id; settings sub-screens stack on Settings; router push/pop/select/bar visibility/sheets |
| `StoreTests` | demo library consistency; `LibraryStore` lookups; `PlaybackStore` + `DemoPlaybackEngine` (play, repeat-all wrap, pause, position ≤ duration); `SettingsStore` Android keys + defaults + persistence; `ArtworkSource` parsing; generated art → pixels → seed → coloured scheme; theme/type tokens; SwiftData round trip of the library and artwork themes |
| `TestToneWriterTests` | WAV header/size, tone not silent and not clipping |
| `KeychainStoreTests` | set/read/delete round trip (skips if the simulator build lacks keychain entitlement) |
| `ProcessingTapTests` (stage 5) | the processing tap offline (generated files through `AVAssetReaderAudioMixOutput` + the tap's audio mix): bypass is transparent; per-channel `vDSP_biquadm` (in place, stride 2) equals PixlAudioCore's `BiquadCascade` sample for sample; EQ boost/cut at 125 Hz / 1 kHz / 8 kHz within 0.5 dB of `EqualizerResponse` for the designed sections; coefficients redesigned when the published design rate differs from the tap's; bass-boost shelf; ReplayGain −6 dB and the unity cap (Android parity); **crossfade gain curves measured through the tap's meter log** (S-curve / exp / log / linear, incoming and outgoing, per-buffer RMS ratio vs `CrossfadeRamp`); mid/side removes the centre and keeps side content; virtualizer widens the side signal by `StereoWidth.maxWidth` |
| `PlaybackQueueTests` (stage 5) | Media3 next/previous/auto-advance per repeat mode, crossfade target never wraps; anchored shuffle equals `QueueUtils` with the same `KotlinRandom` seed, un-shuffle restores the order and keeps the current song; play next / add / move / remove / clear upcoming keep the current entry; edits made while shuffled survive un-shuffle; restore keeps the saved order |
| `SleepTimerControllerTests` (stage 5) | duration timer (clock checks and the sleeping wake-up task), end of track (engine flag, stop after the target song, cancel on a manual song change, no song), counted play (repeat-one forced, pause after the last play, user leaving repeat-one), queue end, cancel; Android's toast strings |
| `AudioSessionControllerTests` (stage 5) | interruptions through `AudioFocusResumeState` (resume only with `.shouldResume` and only if playing, both decks during a crossfade), route loss / reconnect (with and without resume-on-reconnect), media-services reset, parsing of real notification payloads, a posted interruption reaching the controller |
| `DualDeckEngineTests` (stage 5) | the real engine on the simulator with generated files: **gapless join** (hand-over planned, next item prepared on the idle deck, automatic advance, outgoing deck emptied, first item's tap reaches its last frame, the second's starts at frame 0, **no gap on the player clock** — A's end and B's start extrapolated from timebase samples, within 60 ms); **crossfade** (planned instead of a pre-insert, both decks overlap, outgoing deck emptied, both curves checked per buffer through the taps' meter logs); playlist NONE rule over a global crossfade and transition suspension; repeat-one loop; Media3 skips (next / previous within 3 s / restart past 3 s / queue item / no-op at the end); queue events reaching `PlaybackStore`; interruption pause/resume; ReplayGain from a WAV's ID3 `TXXX` tags (track and album gain) reaching the tap; queue snapshot save → `UserDefaults` → restore (paused, position kept) incl. songs unknown to the library. Skips (with a message) if the simulator renders no audio |
| `PlaybackClockTests` (stage 5) | `PlaybackStore.clock` reads position/duration from the engine on demand (no observation); fraction 0 without a duration, clamped to 1 |
| `GaplessDiagnosticsTests` (stage 5) | raw players on the simulator: AVQueuePlayer joins with/without the tap and the spectral pitch algorithm (printed; 0 s without a tap, ~0.45–0.5 s with one) and the scheduled two-player hand-over (asserted ≤ 30 ms on the player clock) |
| `LibraryFileTests` (stage 6, what survives the Spotify-only build) | the tag-region reader stopping at a forged 64-bit MP4 box, the kinds of file the app accepts when one is opened from Files (audio is no longer one), the song-id helpers and the tag-override JSON round trip. The device scan it was written for (`LibraryImportTests` / `LibraryScanLogicTests`) is gone with the local library. |
| `SearchTests` | stage 7c: genre list from songs (split/trim/dedupe/sort/Unknown, Android `getGenres`/`buildGenre`), genre palette by Java `hashCode` (`GenreThemeUtils`), Oklab lerp ends, genre icon alias table (`GenreIconProvider`), title fit/break, `LibrarySearchProvider` on `SearchIndex` (filters, titles-only Songs, min tracks per album), section grouping/order/keys, `SearchModel` debounced library + remote searches (2-char minimum, blank clears, filter re-run, remote row removal), empty state (search history moved to `SearchHistoryTests` and PixlCore's `SearchHistoryRulesTests`, below) |
| `SearchHistoryRulesTests` (PixlCore, `PixlLibrary`) | **search history, the shared contract with Android** (the same constants and cases run in Android's `SearchHistoryRulesTest`/DAO tests): min length 2, max 100 UTF-16 units (never inside a surrogate pair), cap **50**, suggestions limit **5** ordered by count then newest, strip limit **10**; the key is `BrainText.fold` of the trimmed query (not `FoldedText`), so `Beyonce`/`BEYONCÉ` and the Vietnamese `Sơn Tùng`/`son tung`/`SƠN TÙNG`/decomposed forms share one key; upsert on key keeps the newest text, bumps the timestamp, count + 1, a plain submit keeps the kind and target an earlier result tap set; cap trims the oldest and a reused old row survives; typed-prefix match on the folded UTF-8; **private session: record is a no-op (no insert, no count bump)**; merge by key for the backfill of rows saved before keys (counts added) and for restore (counts max, idempotent, never clears, capped, a key in the payload is never trusted); **review parity cases:** `collapseByTarget` (one row per opened thing, the newest; plain searches never collapse; same id of another kind is another thing), a `query` kind or a blank target id opens nothing and a plain submit keeps the earlier target, target title trimmed and cut to **200** units, spellings of one key inside one payload add up (oldest first), counts held to 1...1,000,000 |
| `SearchHistoryModuleTests` (PixlCore, `PixlBackup`) | SEARCH_HISTORY module: an old Android payload (id, query, timestamp) restores with defaults and recomputed keys and round-trips without gaining fields; the new fields (`key`, `kind`, `targetId`, `targetTitle`, `imageUrl`, `count`) round-trip; unknown kind dropped, count below 1 becomes 1, unknown fields ignored, a row without a query still fails the module; **as Android's `toEntityOrNull` + `mergeRestore`:** rows under two characters or with no storable text dropped, a target kept only with a known kind and a target id, title cut to 200 units, count held to 1,000,000, two spellings inside one payload add up (so the old payload's `Beyonce`/`BEYONCÉ` restore as one row with count 2) |
| `SearchHistoryTests` (app, XCTest) | SwiftData layer on the rules: one row per folded key newest first, kind and target stored, cap 50, private record writes nothing, too-short queries not stored, remove / clear / restore, restore merges and never clears, backup round trip and an old Android payload, **a version-1 store opened through the migration plan keeps its rows and gets keys**, the model's in-memory suggestions, the private gate, Undo of a remove and of Clear all, **a second removal adds to the Undo instead of replacing it, rows restored behind the model's back show after a refresh and survive Clear all then Undo**, one tile / row per opened thing, a plain submit keeps the opened result, the strip's 10; the model's writes are awaited with `settled()` (no sleeps) |
| `UITests/SearchScreenshotTests` (extension of `ScreenshotTests`) | Search empty (browse grid), typing, results for All / Songs / Albums / Artists / Playlists, no results × light/dark |
| `UITests/ScreenshotTests` | shell: home, library, miniPlayer (album-tinted), miniPlayerAlone (bar hidden) × light/dark; search, settings, nowPlaying, diagnostics |
| `LibraryScreensTests` (stage 7a) | genre colours/schemes; `OrderedSelection` order and select-all; `LibraryPreferences` per-playlist song order (`playlist_song_order_modes`, `"manual"`), sort keys, storage-filter cycle; playlist cover form (saved fields per tab, edit-mode tab choice); `LibraryModel.compute` sorting/filtering on the demo library; artist album sections; genre list grouping; M3U file names |
| `UITests/LibraryScreenshotTests` (stage 7a) | Library tabs (playlists, albums grid/list, artists, liked), selection, sort, reorder tabs, song multi-selection, creation chooser, add to playlist; song options (options + info pages); album, artist, genre (+ sort sheet); playlist detail (+ reorder/remove modes, options, add songs), playlist editor (create, edit with the Icon tab) |
| `HomeLogicTests` (stage 7b) | Android has no unit tests for these presentation helpers; the port is checked against the Kotlin source by hand: `HomeGreetingStateHolder` day phases, headline / subtitle / insight branches; `Formats.kt` long / compact / clock durations; `RecentlyPlayedSongUi.kt` id collection, dedup, newest-first ties, range bounds (Monday week start, 1st of month); `RecentlyPlayedScreen` timestamp groups (Today / Yesterday / `EEE, MMM d`, hour buckets); `RecentlyPlayedSection` pill widths and column-major rows; Stats hour / month labels and timeline chart sizing; `HomeStore.compute` over the demo library and history (mixes ≤ 3, shelves, daily / your mix, newest songs, recently played ≥ 4, week overview, evening greeting); today's saved daily mix is kept; empty library; history recording |
| `UITests/HomeStatsScreenshotTests` (stage 7b) | Home top / shelves / bottom / expanded insight, Daily Mix, Your Mix, Recently Played, Stats (top, scrolled, month), Beta / Changelog / Jobs sheets — compare with `pp_home`, `pp_shelf`, `pp_shelf2` |
| `SettingsFeatureTests` (stage 7d) | main settings order; equalizer: band edits, save/update/rename/delete, pinned built-in and saved curves, restoring enabled effects, preparing curves while bypassed, and malformed or colliding legacy presets (Android `EqualizerViewModel`); transitions: global duration from `crossfade_duration` clamped 1–12 s, global save round trip, playlist follow/override (Android `TransitionViewModel`), curve labels; update version comparison; delimiter defaults |
| `ProcessingTapTests.testLiveBandChangesReachEachPreparedSampleRate` | Measures a 4 kHz tone at +9, −6 and 0 dB after live edits on simultaneous 44.1 and 48 kHz taps. |
| `UITests/SettingsScreenshotTests` (stage 7d) | settings (dark) and every category × light/dark; experimental, artists, delimiters, word delimiters, transitions × 2, licences, easter egg (menu + playing), equalizer graph mode |
| `AITests` (stage 13) | Android has no unit tests for these (its AI tests — `AiProviderSupportTest`, `TaisIntentParserTest` — are ported in PixlNet, stage 3c); checked against the Kotlin source by hand: `TaisMediaRouter` genre `LIKE` arms, offline routes (genre / free text / both), exact library match before the catalogue, catalogue fallback through the Search seam; `TaisDjEngine` media vs conversation turns with the AI intro; `TaisChatModel` thinking-row replacement; `AiStateHolder` request context (candidate pool, digest), scripted generation end to end through `AiOrchestrator`, the error table, `generateShortAiTitle` / `resolveAiPlaylistName`; `buildAiPlaylistPrompt` + range validation; `translateLyrics` prompt, sentinel, validation, already-translated / not-found / not-configured outcomes; on-device prompt-shape detection; model display names |
| `UITests/AIScreenshotTests` (stage 13) | AI playlist sheet (empty × light/dark, prompt, error), TAIS DJ chat (empty × light/dark, scripted conversation × light/dark), AI Playlist Lab (top, scrolled) — scripted provider, no network |
| `LyricsSyncTests` (stage 10) | Android has no unit tests for `LyricsSyncEditorStateHolder`; checked against the Kotlin by hand: plain text of every lyrics shape (plain / synced / `LyricsDoc`), export file-name sanitising, preview line ↔ draft line mapping, the rough-line mark, the tap model's sung / next words, the music break before a gap line, and a session on the demo engine (open → tap → undo → close); 2026-10-07 entry fix: a `.viewGone` close never calls `onClosed` (and nothing is left to close after it), a user close navigates exactly once, Android's casting guard as the Spotify Connect guard (open refused with the message and nothing sent to the device; a mid-session takeover shows the error, ignores song changes behind it and never pauses the device — Android `LyricsSyncEditorStateHolder.kt:259-262`, `300-307`), and `ScreenAwake` keeping the screen on while any owner holds it |
| `UITests/LyricsSyncScreenshotTests` (stage 10) | sync editor: intro, words, resume, manage, tap (playing / paused / music break / notice / ended early / fix a line), preview (+ fix a line), light appearance staying dark, speed menu, a live tapping run on the demo engine |
| `UITests/LyricsSyncEntryTests` (2026-10-07) | iOS only (Android shows the editor as an overlay and has no UI test for it): the editor opened from the real entry points — the sync chip (twice), Lyrics options → "Sync the words yourself" on line- and word-synced lyrics — is still open 3 s later and closes back to the lyrics screen; Leave through the alert returns to lyrics; with the demo Spotify Connect session the editor shows the Connect message and Close dismisses it |
| `TaisModelTests` (stage 14) | the released `models-v1` archives downloaded in the simulator and installed (size + SHA-256 pin, ustar extract, `compileModel`): wav2vec2 gives one normalised row per 20 ms frame, alignment refuses lyrics over a pure tone, MDX-Net renders a complete peak-safe WAV, a wrong archive is refused before extraction, streamed SHA-256 equals CryptoKit's one-shot digest. Skips when the release can't be reached (~220 MB per app CI run) |
| `UITests/TaisScreenshotTests` (stage 14) | Experimental's "Make an instrumental" card and on-device models panel (× light/dark), the song sheet's card (× light/dark), the lyrics screen's instrumental card (ready / rendering) and floating toggle (playing) |

### Stage 5 notes
Android has no unit tests for `DualPlayerEngine`, `TransitionController`, `MusicService`, `ListeningStatsTracker` or
`PlaybackStatsRepository.recordPlayback`; the app tests above are new. The pure decisions they rely on were ported with
golden vectors in stage 3b (PixlAudioCore) and 3a (PixlLibrary `QueueUtils`, `PlaybackHistoryCodec`).

## Stage 12 — Spotify

PixlNet gained the sync loop and the matcher pass that Android ran in `SpotifyRepository` and `SpotifyMatchWorker`,
behind `SpotifyLibraryStore` (Android `SpotifyDao`), so they run on Windows:

- `SpotifySnapshotRetentionTests` — Android `SpotifySnapshotRetentionTest`, 9 of 9 (row above).
- `SpotifyLibrarySyncTests` (Swift-only): re-import carries known matches and backfills genres in one batched
  `/v1/artists` call, drops podcast episodes and local files, parses `added_at`; `syncAll` flushes after Liked Songs
  and at the end, resumes past playlists fetched in the same pass and stops on `shouldContinue`; browse imports count
  only new tracks, `removeFromExploredCatalog` refuses tracks that are also in a real playlist; YouTube Music rows are
  stored MATCHED with 22-character synthetic ids; artist albums are distinct by name + track count and newest first
  (stable); the 30-minute resume window.
- `SpotifyMatchRunnerTests` (Swift-only, `SpotifyMatchWorker` has no Android test): matched / unmatched / errored
  (stays PENDING) per track, every row of a track updated, MANUAL never overridden, "Find audio" re-queues UNMATCHED,
  a fully failed batch stops the pass for a retry, the 8-minute budget, concurrency 2 while playing.
- App (`AppTests/SpotifyTests`, XCTest): unified-library rows (`sp:` songs, Spotify id bands for albums/artists,
  favourite and date kept, mirrored `SPOTIFY` playlists), the conservative artist delimiters, the SwiftData DAO and
  diffed unified write (in-memory container), resolver id parsing, the RFC 7636 vector through CryptoKit and the
  Keychain token round trip, demo states.


## Final review fixes (2026-10-03)

- `AutomaticStudioPolicyTests` (PixlLibrary) — Android `AutomaticStudioPolicyTest`, 10 of 10: features blocked
  independently, priority order, battery / charging, thermal and free space, duration limits, offline lyrics, the
  40-id candidate order, local audio for instrumentals, the persistent cooldown ledger and its bound.
- `DeezerArtistImagesTests` (PixlNet, Swift-only; `ArtistImageRepository` has no Android test of its lookup): the
  Retrofit-encoded search request, `picture_xl → big → medium → picture`, no match vs. error answers, the 1000×1000
  upgrade of Deezer artist URLs only.
- `MP4Tests.hugeSixtyFourBitSizesDoNotTrap` (PixlTags, Swift-only): a forged 64-bit box size after `ftyp`, inside
  `moov` and inside `ilst` fails or stops cleanly instead of overflowing.
- `ZipTests.fallbackWalkBoundsDataDescriptorEntries` (PixlBackup, Swift-only): without a central directory a
  data-descriptor entry inflates under a bound (64 MB by default) and reports `entryTooLarge` past it.
- `SpotifyTests.fullSignInFlow` now checks the English sign-in messages, including Cancel on Spotify's consent page
  ("Sign-in was cancelled").
- `LibraryFileTests` (app, Swift-only): `testForgedSixtyFourBitBoxSizeStopsTheMP4Walk` (`TagRegionReader` stops at a
  forged 64-bit box size instead of trapping), `testOpenedFilesAreSortedByKind` (files opened from Files: backup,
  playlist, lyrics; audio is unsupported now).
- `LyricsFeatureTests.testProbeLoadsLeaveTheMemoryCacheAlone` (app, Swift-only): the automatic runner's offline
  probe (`remember: false`) adds nothing to the lyrics memory cache; a normal load is still remembered.
- `TaisStudioTests.testUnattendedJobsAreTrackedAndCancelCleanly` (app, Swift-only; Android's WorkManager tags have
  no unit test): unattended jobs are tracked while running or queued, cancel cleanly from either state, and a second
  request keeps the existing job.

## Spotify Connect output (branch `spotify-connect`, Swift-only)
Android builds the same feature from the same spec in parallel; there is no Kotlin to port yet, so these are
Swift-only and define the behaviour both apps share.
- `PixlNetTests/SpotifyConnectTests` — scopes and old-login detection (scope kept across refreshes without one);
  every Player request byte for byte (method, URL, JSON body, empty body for bodiless commands); device and playback
  state decoding, display order and type → SF Symbol; error mapping (403 Premium by reason or message → "Spotify
  Connect needs Spotify Premium", 404 `NO_ACTIVE_DEVICE`, insufficient scope, restricted device, volume, 429
  Retry-After clamped, 5xx, other); real vs synthetic (YouTube Music) track ids; URI windows (skips, stop at an
  unresolved entry, the 100 cap, "has more", skipped count, duplicate URIs) and the skipped-songs toast text; the
  strict match (remaster/feat suffixes, live/remix mismatch, ±3 s, artists, accents, local files, ISRC hits) and
  queries; the resolver (direct ids skip search, ISRC before text, misses cached until the retry age, failed searches
  not cached, a tag change invalidates, persistence round trip, clear); the reducer (interpolation and no-write when
  nothing changed, scrubs/pauses/volume, track changes → queue indices, takeovers by another device / other content /
  204, grace after commands, end of queue incl. autoplay, next window once, next/previous decisions, optimistic
  commands); the client (401 → one refresh with the rotated token saved, 429 gate fails fast, transfer for inactive
  devices + one wake-up retry on `NO_ACTIVE_DEVICE`, Premium surfaced, 204 state, transport errors, search results).
- `PixlNetTests/SpotifyTests.authorizationURLUsesAndroidEncodingAndForcesTheDialog` now expects the two Connect
  scopes at the end of `scope` (Android must append them in the same order).
- `AppTests/SpotifyConnectStoreTests` — `PlaybackStore` with a fake `RemotePlaybackOutput`: transport forwarded,
  engine paused but `isPlaying`/position/duration from the remote, the model follows `remoteMoved`, queue edits and a
  new queue reported, `resumeLocally` hands back at the given entry and position.
- `UITests/SpotifyConnectScreenshotTests` — the section (light/dark), connect → stop on a demo device, playing state
  (light/dark), the hero with the device volume, reconnect row, empty hint, "Playing on" chip in the full (light/dark)
  and mini player.
- **Volume buttons (2026-10-07, branch `s17-connect-volume`).** Android gets volume keys from Media3 and has no unit
  test for `adjustVolume`; these are Swift-only and pin the iOS technique's logic.
  - `PixlNetTests/SpotifyConnectVolumeTests` — `SpotifyConnectVolumeKeys`: one hardware step (exact 1/16 and the
    rounded 0.05 / 0.10 reports) is ±1 press, 2/16 is two; the reset's echo (within 0.035 of the centre, or a reset
    landing in two changes) is not a press; a press before the echo still counts; route-change jumps and small drags
    re-anchor; the centre snaps to the 1/16 grid inside 0.125…0.875; Smartphone/Tablet and non-`supports_volume`
    devices are excluded; 5 % per press clamped to 0…100 (50 when the device never reported a volume); the relative
    mode's end detection. `SpotifyConnectVolumeLane`: the first change goes at once, then at most one request every
    300 ms with the latest value, one in flight, a 429 keeps the value until Retry-After (a newer value replaces it),
    another caller's gate holds sends, a failure drops only that value.
  - `PixlNetTests/SpotifyConnectTests.volumeHoldKeepsTheLocalValueAgainstStalePolls` — the reducer keeps the local
    volume for 3 s after a change (a stale poll writes nothing), extends it 1.5 s after the `PUT` (never shortens it),
    applies the device's value after the hold, clamps; states built without a hold apply polls at once.
    `aRefusedVolumeStaysOffWhateverPollsSay` — once the device refuses a volume command (`VOLUME_CONTROL_DISALLOW`)
    volume control stays off for the session although polls and the device list keep reporting `supports_volume`
    (before, the buttons, the slider and the toast came back with every poll).
  - `AppTests/AudioSessionControllerTests` — the volume buttons' hold: `releasePreparedActivation()` is ignored while
    held; releasing the hold gives back a session nothing played on; a session `activate()` used is kept; handing over
    to local playback (`keepingSession`) keeps the prepared session, and a later release works as before.
  - `UITests/SpotifyConnectScreenshotTests` — the volume pop-up over the full player (light/dark; label "Volume for
    Kitchen Echo Show, 50%") and over the lyrics screen; the devices hero's slider reads the 50 % the demo press set
    and the pop-up hides over the devices sheet. `UITests/SettingsScreenshotTests.testEqualizerSpotifyConnect*` — the
    Equalizer's volume card shows the Echo's volume. The button handling itself can't run in the Simulator.

## Streaming speed (2026-10-07, branch `wt/stream`; iOS first, Android later)
Android has no unit tests for `CloudStreamProxy`'s retry loop or chunking; `StreamUrlPrefetcherTest` (3) covers its
one-lookup prefetcher, whose rules (one task, a queue change cancels the obsolete one, pause cancels the latest,
a failure stays optional) the iOS prefetcher keeps in its own way (one task re-planned on change, cancelled on
pause; `try?` everywhere). PixlNet tests run on Linux, Windows and macOS; the app tests on CI.

| Android source | Swift test | Module | Status | Notes |
|---|---|---|---|---|
| `CloudStreamProxy.UPSTREAM_CHUNK_SIZE` (512 KB) | `StreamChunkPolicyTests` (3) | PixlNet | new (R2) | 128 KiB → 512 KiB → 2 MiB ramp and cap; the first request is `bytes=0-131071`; read-ahead never past the end or into cached bytes; fetch ends at size / end / cached start. |
| `MusicService.updateNextStreamPrefetch` (playing-only gate) | `StreamPrefetchPolicyTests` (4) | PixlNet | new (R3) | Wi-Fi/Ethernet 2, cellular / metered / unknown 1, offline / Low Data Mode / paused 0; skip-order indices with repeat-all wrap, never the current song; sizes and delays. |
| `CloudStreamProxy.fetch` (`MAX_UPSTREAM_ATTEMPTS = 4`, refresh first, `delay(250L * (attempt + 1))`) | `StreamRetryPolicyTests` (4) | PixlNet | ported (R5a) | Same client first, then switch (never with cached bytes); back-off 250/500/750 ms for 429/5xx; four attempts; other statuses fail at once. |
| _iOS only (R8)_ | `StreamHedgingTests` (5) | PixlNet | new | The `innertube.hedge` flag is off unless `"enabled": true` (the repo file ships it off), defaults and clamping; a slow client loses to the next after `afterSeconds`; a failure starts the next at once; all failing ends without waiting; off = strictly sequential. |
| `data/youtube/TrackMatcher.findMatch` | `TrackMatcherFanOutTests` (4) | PixlNet | new (R11) | `findMatchFanOut` gives exactly `findMatch`'s answer: the recorded `innertube-search.json` accepted on the first query with one search, a later answer never beating an earlier accept, the video shelf deciding, failures counted only where `findMatch` would have searched. |
| _iOS only (R12, R4)_ | `StreamingSpeedTests` (4) | app | new | Start timings record every step and only their own key's events; a prefetched resolution, local files, paused / failed / left starts, capacity; the resolve summary (winner detail, `n`); the client table's six-hour gate seeded from the saved file across relaunches, refreshed in the background when stale. |
| _iOS only (R7)_ | `DualDeckEngineTests.testASkipTakesOverTheCrossfadesPreparedItem`, `testASkipTakesOverTheGaplessHandOversPreparedItem` | app | new | A skip takes over the crossfade's (gain ramp cleared) or the hand-over's prepared item with no new resolution, manual transition, timed as a prepared skip; an unprepared target still loads. |
| _iOS only (R12 UI)_ | `YouTubeScreenshotTests.testPlaybackDiagnosticsTimingsLight/Dark` | UI | new | The Stream start timings card with demo starts. |


## On-device AI by default (2026-10-07, local AI phase 1, Swift-only)

Nothing here is ported: Android has no on-device paths for these features (its on-device provider is a MediaPipe
model behind the same orchestrator). The system language model can't run on CI's simulators, so every test stands
in for the model calls; the behaviour itself waits for Hoa's iPhone.

- `PixlNetTests/AiTests.customProviderChainKeepsOnDeviceRequestsLocal` — with the app's chain (`[ON_DEVICE]` when
  on-device is selected) a failure lists only ON_DEVICE and no HTTP request is made.
- `AppTests/OnDeviceAITests` (17 tests; also run on Linux against the pure files during development):
  on-device failure messages never contain a network/key word, never become "No Internet Connection" through
  `AiPlaylistPrompt.detailedErrorMessage` (the old "On-Device (Offline)" name did) and read back with `matching`;
  reply clean-up and token estimates (Latin, CJK, Vietnamese); the curator's prompt (1-based aliases, no ids, the
  taste line), the request-aware pool, the budget ladder with an injected counter, mapping back (dedupe, out of range,
  top-up), the curator end to end with a stand-in model (every other song, a too-long retry with half the pool, the
  guardrail retry as text, unavailability), long playlists (plan → fill → the first 40 ordered), plan parsing and
  fill; lyric translation (timestamps kept, each line translated once, already in the target language, plain lyrics,
  lines from the screen), its parser and chunks; Taizo's library lookup, prompts and the intro that arrives after the
  card (`TaizoOnDevice` stand-in); Home's greeting prompts (Android `HomeGreetingStateHolder`'s strings).
- `AppTests/AITests` (5 more): on-device failures resolve to their own message ahead of Android's error rows (and
  through the orchestrator's chain summary); the provider chain; the key-less Gemini rule; `AISettings` defaults
  (ON_DEVICE, the remembered cloud provider, the switch, a restore); the translator's on-device path only when
  selected.
- `UITests/SettingsScreenshotTests.testAICategoryCloudLight/Dark` (`settingsCategory.ai.cloud`),
  `testAICategoryAdvancedOnDeviceLight`; `UITests/LibraryScreenshotTests.testLibraryCreatePlaylistOnDeviceOffDark`
  (`libraryCreatePlaylist.onDeviceOff`).

## Downloadable local AI model (2026-10-07, local AI phase 2, Swift-only)

Nothing here is ported: Android's on-device provider imports a MediaPipe file. The tokenizer is checked against the
real one instead (fixtures from Hugging Face `tokenizers` on Qwen2.5's `tokenizer.json` at the pinned revision, made by
`ci/ml/convert_llm.py tokenizer` and re-compared with the parity runner's own `tokenizers` on every conversion).

- `PixlNetTests/LocalLLMTests` (15): the tokenizer file loads (151,936 rows, 22 added tokens, the special, digit,
  comma and space ids); encode and decode equal the reference on 55 cases (contractions, `ſ`, numbers digit by
  digit, CRLF, tabs, trailing and leading spaces, Vietnamese, CJK, Hangul, Cyrillic, Arabic, decomposed accents,
  emoji ZWJ and flags, control tokens, URLs, curly quotes, zero-width space); the ChatML render and its ids equal
  transformers' `apply_chat_template`; control-token text inside content stays text; Qwen2's split; the sampler
  (greedy ties, bans, allowed lists, NaN/inf, repetition penalty both signs, seeded top-k and top-p); the number-list
  constraint (distinct, in range, minimum and maximum, prefixes past a used number, a pool smaller than the minimum).
- `PixlNetTests/LocalLLMGeneratorTests` (16): the generation loop against a scripted model that fails on any read of
  an unwritten cache row — stop tokens, chunked prefill, prefix reuse (shared prefix, the same prompt, a continued
  conversation), prompts too long, the end of the context, stop conditions, cancellation between steps keeping the
  cache usable, NaN logits forgetting the cache, banned tokens, the constrained number list against a model that wants
  something else; prompt fitting (oldest turns dropped first), plan parsing (only the library's values, clamped
  energy, defaults), the causal mask.
- `AppTests/LocalModelTests` (12): the simulator smoke test — a tiny random Qwen2-shaped model from the same
  conversion (stateful KV cache, int4) reproduces the greedy tokens Core ML gave on the CI Mac from a fresh cache, a
  reused prefix and after a reset; mask and logits shapes at the end of the context; `ModelManager.install` keeps the
  tokenizer beside the compiled model (and the model isn't "installed" without it); `LocalModelRuntime` answers on its
  queue and stops an endless request when its task is cancelled, and a request cancelled while it waits for the queue
  throws at once and never runs; a missing model is reported without loading; the library note, chat turn, plan
  prompt and pick budget; the missing-model message never reads as a network problem; the switch stays out of
  backups (never exported, never cleared by a restore); the catalog pins.
- `UITests/SettingsScreenshotTests.testAICategoryLocalModelDownloading{Light,Dark}`,
  `testAICategoryLocalModelReady{Light,Dark}` (`settingsCategory.ai.localModel`, `.localModelReady`);
  `UITests/AIScreenshotTests.testAiPlaylistLocalModelMissingLight` (`#demo-local-model`).

## Accent colour (owner request 2026-10-07, iOS-only, Swift-only)
Android has no accent setting, so there is nothing to port; these define the iOS behaviour.
- `PixlLibraryTests/AccentPairTests` (7) — `ArtworkTheme.accentPair(seed:)`: WCAG AA (4.5:1) for `onPrimary` on
  `primary`, `primary` on the background and surface, and `onPrimaryContainer` on `primaryContainer`, light and dark,
  for every preset and a sweep of 606 custom picks (24 hues × 5 chromas × 5 tones plus black, white, mid grey and
  the RGB primaries); the light primaries (and four dark ones) equal Google's reference colour utilities
  (material-color-utilities, run once in the planning scratchpad: Red #BD0E12, Blue #005DB8, …); the primary's chroma
  is never below TonalSpot's and clearly above it for the saturated presets; Graphite is pure grey at the exact role
  tones with red errors; surfaces, secondary and tertiary equal TonalSpot's; the default `brandPair` is unchanged.
- `PixlBackupTests/ModuleTests` — `catalogueKinds` (accent_color_v1 is portable, every catalogue key listed once incl.
  `iosOnly`), `iosOnlyAccentColorRoundTripsAndOldBackupsClearIt` (export → restore keeps it; a backup without it
  restores with nothing skipped and clears it).
- `AppTests/AccentColorTests` (11) — hex parsing (with or without `#`, any case, spaces; empty / short / long / non-hex
  / signed → nil) and formatting; a picked `Color` → hex (opacity dropped, extended range clamped); the preset list and
  lookup by colour; `ThemeStore` keeps the violet by default, follows a picked accent live in light and dark, gives the
  player the accent when nothing plays, and registers observation even on a cached accent; persistence under
  `accent_color_v1` and `reload(from:)`; the window tint's light and dark colours.
- `AppTests/BackupServiceTests` — `testAccentColorIsExportedAndRestored` (exported as a string, restored into another
  store and reloaded live), `testOldBackupWithoutTheAccentRestoresTheDefault`.
- `AppTests/LaunchConfigurationTests.testAccentArgumentIsForUITestsOnly` — `-accent RRGGBB`.
- `UITests/SettingsScreenshotTests` — Appearance with Red (light, dark), Graphite (dark) and a custom colour (light),
  and a tap on Green that must select it (`isSelected`) and re-theme the page; `UITests/ScreenshotTests` — Home in
  Green (dark), Library in Blue (light), the settings list in Pink (light).

## Player fixes (2026-10-07, branch `wt/player`, Swift-only)
Nothing to port: Android has no tests for the full player's toggle row, the transport's press timing or the top bar.

- `AppTests/FavoriteObservationTests` — a favourite edit through `LibraryEditor` invalidates a reader of
  `LibraryStore.observedSong(id:)` and shows the new flag; a reader of the plain `song(id:)` is not invalidated (the
  root cause of the stale heart).
- `UITests/PlayerScreenshotTests` — `testFavoriteTogglesImmediately` (full player), `testSongInfoFavoriteTogglesImmediately`
  (song sheet) and `testLyricsOptionsFavoriteTogglesImmediately` (lyrics More sheet) tap the liked heart of demo song 0
  and expect the unliked state within 3 s without touching anything else. Main health (2026-10-07): the first two find
  their heart by identifier (`player.favorite`, `songInfo.favorite`; a label query found the collapsed player's hidden
  heart first) and tap its centre, where a finger lands; `testTabBarLeavesAccessibilityUnderThePlayer` checks that the
  tab bar's tabs are out of the accessibility tree under the expanded player, that an element tap then reaches the
  liked heart, and that the tabs are back (and tappable) once the player collapses; `AppTests/FavoriteObservationTests.testEveryToggleInvalidatesTheNextRead` toggles three times in a row; `testExpandedBluetoothLight`
  (`-screen nowPlaying.bluetooth`) expects "Playing on AirPods Pro" in the top bar and no "Now Playing" title.

## Lyrics page (owner items 1 + 11, 2026-10-07, branch `s16-lyrics-page`, Swift-only)
Android has no tests for the lyrics toolbar or the keep-screen-on switch; these define the iOS behaviour.

- `PixlBackupTests/ModuleTests` — `catalogueKinds` (`keep_screen_on_lyrics` is android-only now, still listed once),
  `retiredKeepScreenOnIsSkippedAndReported` (a backup carrying it restores the other keys and reports it under
  skipped settings; nothing unknown or ignored).
- `AppTests/BackupServiceTests.testOldBackupWithKeepScreenOnRestoresAndListsItSkipped` — restored end to end: the key
  is skipped, never written to `UserDefaults`, never exported, and a value stored before the switch went is removed
  by `LyricsViewPreferences`.
- `UITests/LyricsScreenshotTests` — `testSingActive` (Sing's value "Vocals off" with the demo instrumental playing),
  `testSingRendering` (value "Removing vocals …" while the demo job runs), `testTranslateMenu` (a tap on Translate
  hides the demo's translations and a second shows them again — the value goes "Translations hidden" → "Showing
  translations"; then a long press opens the menu with Translate via AI instead of running the tap),
  `testAdjustSyncIsLockedAndPlainTextIsGone` (2026-10-26, replaces `testShowAsPlainText`: the More sheet keeps "Adjust sync" greyed out and marked "Broken, fix soon" and no longer has "Show as plain text" or "Translate on device"; it was: a tap on the "Show as plain text" row turned karaoke into plain text, so "Adjust
  sync" leaves the sheet; the row is first scrolled clear of the screen's edge and left to settle, and it is tapped a
  second time only while the switch still reads off, so a late first tap can't be undone); `testMoreSheet` now shows
  the half-height glass sheet and `testMoreSheetBottomInLightApp` swipes on the sheet until its own heart is on
  screen.
- `UITests/GlassAccessibilityTests.testLyricsToolbarKeepsButtonTraits` — Back, Translate, Sing, Lyrics options and
  play/pause stay buttons with their labels inside the cluster's glass container; Sing and Translate report a value.
- `UITests/PlayerScreenshotTests.testLyricsOptionsFavoriteTogglesImmediately` — now finds the More sheet's heart by
  the full player's labels ("Remove from favorites" → "Add to favorites"), as the row is `PlayerToggleRow`, looked up
  inside the sheet: the full player built under it carries the same labels off screen (an unscoped query found that
  one and could not scroll to it).
- `UITests/LyricsSyncEntryTests` — the sync chip is found by identifier or label ("Make the words light up · Sync it
  yourself"): inside the lyrics screen it keeps only its label (the screen's own identifier reaches its children).
  Under `-uiTest` the editor clears its drafts folder (in the temporary directory) once per launch: once
  `testLeaveReturnsToLyrics` could reach the editor it left a 3-tap draft behind, and every later editor test opened on
  "You synced 3 of 128 words last time" instead of the intro (`LyricsSyncScreenshotTests.testLiveTapping` too).

## Cloud Studio worker (2026-10-07, branch `s19-cloud-worker`, Python, server side)
Nothing to port: Android's old RunPod worker (`tools/runpod-serverless`) has no tests. The worker's own suite is
pytest, CPU only (no torch, no weights), run by `cloud-worker-build` inside the image's `test` stage and locally
with `python -m pytest -q tests` in `cloud/runpod-worker/` (282 tests after `s22-cloud-idle`; one needs the runpod SDK
and is skipped without it).

- `test_schema.py` — every golden example validates against its JSON Schema; the stdlib validator and jsonschema
  agree on good and broken inputs; caps, URL rules (host allowlist, https, signature, the job's own object keys).
- `test_storage.py` — streamed download with size and sha256 checks, status mapping (404 → `INPUT_MISSING`, 403 →
  `BAD_URL`), retries, the guard objects (an oversized one is unreadable, not a crash), the volume driver and sweep, the real HTTPS transport against a local TLS
  server (pinned IP, an unreachable first address falls through to the next, no redirects, wrong certificate
  refused).
- `test_audio.py` — ffprobe parsing (cover art ignored, video/hls/concat refused, caps) and real ffmpeg round trips.
- `test_pipeline.py` — `op: process` end to end with in-memory storage and fake models: uploads in order with the
  manifest last, the input deleted only after a usable result, duplicate and poisoned deliveries, partial results,
  `DEADLINE`, error manifests, the rejection manifest for jobs that fail validation; a lyrics-only job whose
  lyrics fail is an error that keeps its input (not `partial`); a 192 kHz input with AAC output fails before the
  separation, and with FLAC output keeps its rate; every document against its schema; sample counts equal to the
  decoded input (AAC and FLAC); a resend of a job whose input a finished `ok`/`partial` run already deleted hands
  that result back instead of overwriting it with `INPUT_MISSING`, while a missing input with no such result is
  still `INPUT_MISSING`.
- `test_lyrics_run.py`, `test_lyrics_windows.py`, `test_lyrics_postprocess.py` — VAD, the global offset check,
  synced and plain windows, token → UTF-16 offsets, line-timing fallback, the Whisper hook (a second backend takes
  the languages the first lacks), transcription; a job's deadline always comes off the shared aligner and
  transcriber afterwards (failures included).
- `test_handler.py` — dispatch, error strings, cold start reported once, the selftest answer (with caps) against its
  schema, no URL in any returned error; a bench on a worker whose aligner still holds an expired deadline runs;
  `refresh_worker` after every selftest/bench (refused ones too) and after a job marked `policy.last_in_batch`
  (failed and refused ones too), never before the last or for a non-boolean flag, and the output RunPod keeps is
  the unchanged manifest (with the SDK's pop rules, and through the real runpod `run_job` when it is installed).
- `test_ci_tools.py` — the Dockerfile and weights.lock agree (and each kind of disagreement fails), the small-file
  fetcher's size/sha checks and retries, the pip-check allowlist, fixture drift, the lock's base-package filter.
- `test_deploy.py` — REST v2 client retries and safe errors, desired state and the smallest valid PATCH (complete
  env, pools with exclusions), the deploy flow (auto vs by hand, private package, rollout, selftest gitSha retry),
  the concurrency check, jobs still queued when the deploy stops waiting are cancelled, the keepalive (restore
  only when healthy and the last deploy that ran passed: failed, cancelled and timed-out deploys block it,
  skipped deploy runs don't count; the spend alarm without printing money); the idle-worker reaper (two reads a
  minute apart, released by max 0 and back, a job arriving or a worker that never leaves, max never raised, min
  and idle timeout restored as found, the off switch and a warm (min > 0) endpoint left alone, a slow RunPod left
  alone, the restore after every failure and after a cancel (KeyboardInterrupt), quiet before setup, the id masked
  first) and the deploy's release after its selftest/bench; the reaper workflow's schedule, environment,
  permissions, pinned actions, `exec` and timeout, and the deploy step's `exec`.
- `src/pixl_worker/smoke.py` (Docker `smoke` stage on CI, not pytest) — loads the real BS-RoFormer, aligner and
  htdemucs_ft weights on CPU and runs each once; the htdemucs_ft run goes through the progress hook (one total
  for the bag of models, never going backwards).

## Cloud Studio (2026-10-07, branch `s20-cloud-studio`, Swift-only)
Android has no tests for a RunPod/R2 pipeline; everything here is new.

- `PixlNetTests/CloudSchemaTests` — every golden example of the worker (`cloud/runpod-worker/schema/v1/examples`, copied
  byte for byte into `Fixtures/cloud/`, drift checks `ci/check-cloud-fixtures.sh` and the worker's `ci/check_fixtures.py`;
  the phone's own fixtures are in `Fixtures/cloud-phone/`) decodes and re-encodes to the
  same JSON; the `/run` body the app builds has exactly the shape of the worker's `run.request.json`; unknown codes
  read as `INTERNAL`; language hints follow the worker's pattern; the examples' `input.policy.last_in_batch`
  round-trips, and a body built as a burst's last has `run.request.json`'s shape (an earlier one has no `policy`).
- `PixlNetTests/CloudLyricsTests` — the worker's aligned and transcribed examples become `LyricsDoc`s whose syllables
  join to the original text (Korean, a stripped comma, a leading bracket); hand-written edge cases (emoji, broken
  offsets, backwards times); request lines sorted and capped per line.
- `PixlNetTests/CloudQueuePolicyTests`, `CloudJobRecordTests`, `CloudBudgetTests` — the state machine (incl. the FLAC
  redo's requeue), selection and caps, the batch gate, cost estimates, the committed monthly spend (jobs still at
  RunPod count at their estimate), the confirm sheet's batch figures, import checks, retention; `CloudSubmitBurst`
  marks only the last job that actually goes out (skips, a failed signature, the cap stopping the pass).
- `PixlNetTests/S3SignerTests`, `RunPodJobsClientTests`, `CloudBuilderTests`, `CloudObjectClientTests` — SigV4 against
  AWS's vectors, RunPod error mapping and the Retry-After gate, the settings fields, Test connection, the selftest;
  `last_in_batch` only on a burst's last body, on the wire as `input.policy.last_in_batch`.
- `AppTests/CloudStudioTests` — the orchestrator with fakes: Send → prepare → upload → `/run` → `/status` →
  lyrics import → background download → size/SHA-256/sample checks → `Stems/` → bucket cleanup; results found in
  R2 after `/status` expired; consent off; the monthly cap at send and at submission; the batch gate; INPUT_MISSING
  (re-upload), POISONED (stop, empty the bucket, Retry), a job lost twice (resent once, then expired); a damaged
  download; the FLAC redo; a changed YouTube match; cancel; the job file across launches; cloud keys never in a backup;
  a retried worker error clears the old manifest before it goes out again; transfer events after a background
  relaunch find their stored jobs; streamed songs are prepared with `forceDecode`; `last_in_batch` on a single song,
  on only the third of a three-song burst, on each song the batch gate sends alone, and on the second when the cap
  stops a burst at the third.
- `AppTests/CloudAudioPreparerTests` — AAC-LC M4A as is, everything else as 44.1 kHz stereo FLAC with its SHA-256 and
  frame count; the FLAC ends on a whole encoder packet and decodes back to exactly the recorded frames; a streamed
  song's AAC download is decoded to FLAC.
- `UITests/CloudStudioScreenshotTests` — Cloud processing (top and Test connection), the queue (top and its Done
  part), the confirm sheet, and Experimental's Cloud processing row, light and dark.
- `PixlModelTests/ActiveJobBoardTests` — the jobs list: Android's kind labels, clamped percentages, running rows before
  queued ones, the badge count, when the symbol animates, the last day's finished rows, VoiceOver wording.
- `PixlNetTests/CloudActiveJobsTests` — Cloud rows: one per batch with an averaged bar, a lone job's real transfer
  or worker percentage, done / needs-you / cancelled batches, retry waits.
- `PixlNetTests/CloudBackgroundPlannerTests` — which BGAppRefresh / BGProcessing requests exist and when, the wake
  windows (nothing new in the last seconds), when a long pass keeps waiting, one completion per background task.
- `PixlNetTests/CloudBatchNotificationTests` — which finished batches are announced (once, never old ones or ones the
  person cancelled) and the notification's words.
- `AppTests/CloudBackgroundTests` — Cloud Studio with fakes: one notification per finished batch and permission asked
  when sending; nothing while the switch is off; no download starts in a wake's last seconds; nothing starts after iOS
  takes the time back; the job list is saved.
- `AppTests/ActiveJobsTests` — the button's count and the sheet's two lists from the demo rows.
- `UITests/ActiveJobsScreenshotTests` — Home with the jobs button, the sheet running / mixed / empty (light and dark),
  and the tap from the button to the sheet.

- `JobThrottlingTests` (PixlModel) and `HeavyJobGovernorTests` (AppTests): iOS-only (the many-jobs fix, 2026-10-09); no Android counterpart.
- `JobFailuresTests`, `ActiveJobClearingTests` (PixlModel), `CloudStartupRecoveryTests` (PixlNet), `JobFailureHandlingTests`
  (AppTests) and the failure cases of `UITests/ActiveJobsScreenshotTests`: iOS-only (failed jobs end with a reason and can be
  cleared, cancelled and retried; 2026-10-09, `docs/handoff/2026-10-09-many-jobs-fix.md`). Android's jobs sheet has no actions.

- Sing and Prepare songs ahead (2026-10-22): `PixlLyricsTests/SingGapPlannerTests` (gap index and switch planner),
  `PixlLibraryTests/SingPrepareRankerTests` (the ranker's formula and hard excludes), `PixlNetTests/CloudPriorityLaneTests`,
  `CloudAutoBudgetTests` and the origin / pause cases in `CloudActiveJobsTests`, `CloudBackgroundPlannerTests`,
  `CloudBatchNotificationTests`, `RunPodJobsClientTests`; `AppTests/CloudSingAndAutoTests` (the lane, the ledger and auto manners
  through the orchestrator with fakes), `SingPrepareRunnerTests`, `SingPrepareSettingsTests`, `InstrumentalControllerTests`
  (the Sing wish, the cloud / phone fallback table and the button's words), `DualDeckEngineInstrumentalTests` (placement,
  clamping, seek and alignment guards on the real engine) and `UITests/LyricsSingStatesTests`. Android's ranker test is
  `CloudAutoPrepareTest`.

## Spatial audio screens (2026-11-11, branch `audio-ui`, Swift-only side of a shared spec)

| Android test (class) | Cases | Swift test | Module | Status | Notes |
|---|---|---|---|---|---|
| `SpatialAudioUiTest` (`presentation/spatial`, Android branch `audio-ui`) | every status line, the six names and one-liners, Off and the quiet line word for word; the sheet's order and single selection; the button for every block; the Settings rows for the two switches and the stats; GB formatting; storage stops, cap choices and picks, the daily range; the diagnostics rows; the file-info mapping; no forbidden word | `AppTests/SpatialAudioUITests` | app | ported | Android's "every name in the `spatial_ui_` namespace" is n/a (iOS strings are Swift statics with the same keys). Added: every demo screen through the real model shows the line its name says |
| `SpatialAudioStateHolderTest` (`storedSettings` null until the store is read) | 1 | — | — | n/a | iOS's model reads its settings synchronously when it is built, so the button never starts on Off |
| — (UI) | | `UITests/SpatialScreenshotTests` | UI | new | the sheet for every line, the button, the pick, the Settings rows and the confirm |
| `:brain` `AtlasTest` (stage 2b) | 10 | `BrainTagsAndDnaTests` (atlas cases), `BrainStage2bGoldenTests` (`theAtlasAssetIsTheFileAndroidShips`, `theAtlasLoadsWithItsCounts`, `aCorruptAtlasIsNoticed`) | PixlLibrary | ported | The pin is Android's SHA-256 (also checked for `App/Resources/`). The "it is a gzip with mtime 0" case is kept; the build-tool cases are n/a. + the source tables are read in file order. |
| `:brain` `TagsAndDnaTest` (stage 2b) | 13 | `BrainTagsAndDnaTests` | PixlLibrary | ported | Same hand-worked cases on the real atlas. |
| `:brain` `TagFeaturesTest` (stage 2b) | 3 | `BrainTagsAndDnaTests` (+ `aPlayThatIsNeverAudibleOrLeftOutTouchesNoTag`) | PixlLibrary | ported | |
| `:brain` `BrainGoldenTest` + `brain-golden/` (stage 2b) | 3 | `BrainStage2bGoldenTests` (`atlasMatchesAndroid`, `tagsMatchAndroid`, `dnaMatchesAndroid`, `tagFeaturesMatchAndroid`; the manifest now lists 21 files) | PixlLibrary | ported | `atlas.jsonl`, `tags.jsonl`, `dna.jsonl`, `tagfeatures.jsonl` copied unchanged, with the atlas asset byte for byte (`Fixtures/brain/genre-atlas-v1.json.gz`). Needs PixlBackup's inflate: `Package.swift` gives `PixlLibraryTests` that one extra test dependency. |
| `data/brain/KnowledgeSourcesTest` | 11 | `KnowledgeSourcesTests` (+ the User-Agent and the URL encoding) | PixlLibrary | ported | Same 13 fixtures, copied to `Fixtures/knowledge/`. The remote-switch case calls `BrainRemoteConfig.sourceAllowed`. |
| `data/brain/KnowledgeHttpTest` | 5 | `KnowledgeHttpTests` (+ Retry-After, the iTunes 403, a failing transport, the ledger over a restart) | PixlLibrary | ported | A clock the test moves replaces `runTest`'s virtual time; the transport counts. |
| `data/brain/DnaAssemblerTest` | 6 | `DnaAssemblerTests` (+ the tempo, loudness and tag clocks) | PixlLibrary | ported | |
| `data/brain/DnaEnricherTest` | 7 | `DnaEnricherTests` (+ no atlas, the year of the clock) | PixlLibrary | partial | Over a real `DnaRepository` in a temporary folder instead of fake DAOs. The artist-key sink assertions are n/a (not ported, deviation 112). |
| `data/brain/DnaLanesTest` | 8 | `DnaLanesTests` (+ a time-limited run still counts as the day's run) | PixlLibrary | ported | |
| (iOS only) track DNA files | | `DnaStoreTests`, `BrainDataTests` | PixlLibrary | n/a | Android has Room tests for `brain.db` 4 (`MusicBrainMigrationsTest`); iOS has record files with a version field and tolerates a stage 1 install that has none. |
| `:brain` `Stage2bM2Test` (stage 2b m2) | 22 | `BrainStage2bM2EvalTests` | PixlLibrary | ported | The same planted-cluster listeners (the same draws), the same expected numbers: purity at least 0.95 for 3 to 6 clusters, stable ids, KL under 0.15, the Home rules on 400 random pages. |
| `:brain` `BrainGoldenTest` + `brain-golden/` (stage 2b m2) | 8 | `BrainStage2bM2GoldenTests` (`fastRpMatchesAndroid`, `pprMatchesAndroid`, `islandsMatchAndroid`, `armsMatchAndroid`, `listMixesMatchAndroid`, `islandFeaturesMatchAndroid`, `islandMixesMatchAndroid`, `homePlanMatchesAndroid`; the manifest now lists 29 files) | PixlLibrary | ported | The eight new files copied unchanged; every case replayed byte for byte, green on the first run. |
| `data/brain/Stage2bMilestone2Test`, `MusicBrainMigrationsTest` (4 to 5), `BrainMixesTest` (islands) | 11 | `BrainStage2bM2Tests` (files, the fit, Daily Mix per island, Your Mix across islands, First Listen, On Repeat, Rediscover, Just Dropped, the plan, Jump back in, the cold start) | PixlLibrary | partial | Over real record files in a temporary folder. Android's Room migration cases are n/a (record files carry a version and a stage 1 or 2a install has none). |
| `data/brain/Stage2bReviewFixesTest` (Android review pass) | 12 | `BrainStage2bReviewFixesTests` (Spotify switch off, purge, fit without Spotify tags, artist-first write, banned names, plan content and shrinking, newest build per list) + six in `BrainStage2bM2Tests` (one-append fit and the kill cases, empty fit, embeddings intact and duplicates, graph cap, atlas failure memory, Daily Mix numbers) | PixlLibrary | partial | Same rules over record files. Android's transaction and `DiagnosticsHttpInterceptor` cases are n/a (no SQL, no logged URLs). |
| `:brain` `Stage3Golden` + `brain-golden/` (stage 3: `ekf`, `listseed`, `replay`, `learner`) | 4 | `BrainStage3GoldenTests` (`ekfMatchesAndroid`, `listSeedAndControlMatchAndroid`, `learnReplayMatchesAndroid`, `gateCodecAndLogLossMatchAndroid`, `stage3FilesAreInTheManifest`) | PixlLibrary | ported | The four new files and the new `MANIFEST.sha256` / `README.md` copied unchanged from Android's commit `670e957`; every case (the update and forgetting, the list seed, the control rule, the posterior sample, three whole replays, the gate, log-loss, the saved state and the refused ones) reproduced bit for bit. |
| `:brain` `LearnerTest` (stage 3) | 30 | `BrainLearnerTests` | PixlLibrary | ported | The update, the clip and the box, the reset on a non-finite value, refused inputs, the one-pass-against-batch-refit check, forgetting (calls and clock), a play applied once, Reset, the bias offset, the weight source snapshot, the list seed, control sessions, the gate, the saved state, the learned replay against the plain one, the live path against the replay, test 6 and the reset mark. Same synthetic listeners (`SyntheticListeners`). |
| `:brain` `YourSoundTest`, `GenrePageTest` (stage 3) | 10 | `BrainYourSoundTests` | PixlLibrary | ported | Islands of the last 28 days, firsts and novelty, dayparts and months, the 24-month cap, eras hidden below 60% coverage, unknown genres absent, the model voice for the three states, genre pages from the shipped atlas. |
| `data/brain/LearnerEngineTest` (stage 3) | 6 | `BrainLearnerEngineTests` | PixlLibrary | partial | Over real record files in a temporary folder. The first use trains and saves, a live play updates and is saved and a restart loads the same weights, Reset and the rebuild after it, a saved learner that cannot be read, who ranks, control sessions and `modelVersion`. Android's "a play that sends the model back to the prior asks for a replay" is not ported: a non-finite weight cannot be written to the saved file (the reader refuses it), and the pure path is covered in `BrainLearnerTests`. |
| `presentation/components/BrainCopyTest` (stage 3) | 3 | `BrainCopyTests` (+ `theWordLearnIsOnlyWhereTheSpecNamesIt`) | PixlLibrary | ported | "learn" is allowed only in `Learning from \(count) plays.`, `Reset what I've learned` and `Reset what I've learned?`; the test reads every literal of `App/Features/Brain` and requires exactly those three; every other forbidden word still fails. |
| (iOS only) Your sound reader | | `BrainYourSoundReaderTests` | PixlLibrary | n/a | Android's `YourSoundRepository` has no unit test. iOS tests the pure parts: what counts as a listen, the control and learned completion counts, the 300-play rule, and a genre page's names over the whole atlas. |
| `:brain` `Stage3bGolden` + `brain-golden/` (stage 3 completion: `bandit`, `novelty`, `context`, `shelfbandit`, `posteriors`) | 5 | `BrainStage3bGoldenTests` (`armBanditMatchesAndroid`, `noveltyAppetiteMatchesAndroid`, `contextLiftMatchesAndroid`, `shelfBanditMatchesAndroid`, `posteriorsReplayAndCodecMatchAndroid`, `stage3bFilesAreInTheManifest`) | PixlLibrary | ported | The five new files and the new `MANIFEST.sha256` / `README.md` copied unchanged from Android's `music-brain` (`c3a6f14`); every case reproduced bit for bit, green on the first run. |
| `:brain` `Stage3bTest` | 33 | `BrainStage3bTests` | PixlLibrary | ported | The arm priors, updates and audit, the discount, the draw and the picker in the list builder, the appetite and its boost, the posteriors from a replay and from a live pass, the codec, the dayparts, the lift, the leader, the shelf priors, the visit, the frozen order and the forced exposure, the rebuild from impressions, the page order, Lately, the genre tree, "You and this genre", a tag adjustment. |
| `data/brain/ControlSessionTest` + the stage 3 completion cases of `LearnerEngineTest` | 4 + 4 | `BrainStage3bEngineTests` (+ the control test of `BrainLearnerEngineTests`) | PixlLibrary | partial | Over real record files in a temporary folder: the choice made at build time and read by the recorder, the tag through the saved queue, the stored mix / home row / plan shelf with and without the new fields, the daypart id, the posteriors built, saved, restored and reset, a mix planned on the engine, the shelf store (visits, seen, started, settling with the reward from the log, reset, bounded size, unknown record versions), the context table, a genre change, the backup state, the Lately pass. Android's DAO and Room migration cases (`5 to 6`) are n/a (record files carry a version). |
| Android's review-pass cases (`Stage3bTest` appetite / live id / forced exposure, `YourSoundTest` minimums, `ControlSessionTest` per-gap key, `BrainMixesTest` reset) + the iOS-only cases for the gate's margin, the Home shelf tag, imported history, the favourites file and the shelf settling | 6 + 4 + 3 | `BrainStage3ReviewTests` (18), `BrainStage3bTests`, `BrainStage3bEngineTests`, `BrainYourSoundReaderTests` | PixlLibrary | ported | The three changed golden files green against Android's regenerated ones; the rest on synthetic data. |
| `data/backup/module/BrainBackupFormatTest`, `BackupSectionTest` (13 sections) | 4 + 1 | `BrainBackupTests`, `AndroidPortTests` | PixlBackup | ported | The payload round trip, the refusals (format, salt, rows, the cap), the payload Android writes, the validator. |
| `:brain` `RealExportTest6` | 1 | `BrainRealExportTest6` | PixlLibrary | ported | Skipped without `PIXLAUDIO_EVAL_EXPORT`; reads a `.jsonl` or a `play_event.pbl`; prints and writes a report, asserts no number. Run once on a synthetic file to check it works; never on a real export.
| `:brain` `Stage4Golden` + `AssistantGolden` + `brain-golden/` (stage 4: `servedvec`, `gate2`, `assistant`) | 3 | `BrainStage4GoldenTests` (`servedVectorMatchesAndroid`, `aServedVectorSurvivesTheEventLine`, `gateRuleMatchesAndroid`, `assistantRulesMatchAndroid`, `stage4FilesAreInTheManifest`) | PixlLibrary | ported | The three new files and the new `MANIFEST.sha256` / `README.md` copied unchanged from Android's `music-brain` (`0cbc65f`); every case reproduced bit for bit, green on the first run: 24 quantisations, 5 refused texts, 3 replays (the replay without the vectors differs), 60 gate rows, 96 assistant rows. The `passes` lines write the key `energy` twice (the request's word, then the candidate's number): the test reads the word from the line's text. |
| `:brain` `Stage4Test`, `AssistantTest` | 8 + 22 | covered by the golden cases above and `BrainStage4Tests` | PixlLibrary | partial | Android's own assertions (the 1% rule, refs, chips, filters, factors, marks, numbers, sentences) are in the golden files and replayed; the extra cases are `BrainStage4Tests` (a plan's picks carry the vector, it survives the tag / queue / open play, older mixes and shelves read) and one engine test in `BrainEventRecorderTests`. |
| `data/brain/ControlSessionTest` (stage 4: no control while the gate is off) | 1 | `BrainStage3ReviewTests.thereIsNoControlWhileTheGateHasThePriorOn` | PixlLibrary | ported | Already there since the stage 3 review pass. |
| `data/ai/claude/taizo/music/TaizoMusicToolsTest` | 22 | `MusicToolRunnerTests` (17: resolve, the 25 and 40 limits, the budget, `build_mix` cleaning and grounding, 25 listed of 40, filters not applied, `explain_*` unknowns, genre, similar artists and releases capped, station refs, steer) + `TaizoMusicToolsTests` (the order after the 16, closed and fully required, five strict and at most 20, no optional parameter, the enums against the shared vocabulary, a missing or stray parameter refused, only start and steer change anything, the confirmations, the prompt text, the forbidden words) | PixlLibrary, PixlNet | ported | Over a fake backend that holds only what a test puts in it. Android's `TaizoTools` object has no twin: the schemas are `TaizoTool`. The legacy tools' order differs between the platforms (iOS puts the taste profile before the library overview). |
| `data/ai/claude/taizo/music/TaizoGroundingTest` | 8 | `TaizoGroundingTests` (9: the eight plus a web result) | PixlLibrary | ported | A returned name may be named and an invented one is replaced; refs; any tool result; context lines; the listener's words; an older chat's history; names that are too long; credits. |
| `data/ai/claude/taizo/music/TaizoMusicPromptTest` | 2 | `TaizoMusicToolsTests` (the rules come after the guidance; the words never name the vendor or the model) | PixlNet | ported | iOS reads the strings from `TaizoMusicStrings` instead of `strings.xml`. |
| `TaizoTasteToolsTest` (the tool list assertions) | 2 | `TaizoTasteToolTests`, `ClaudeTests` (26 tools, the strict split) | PixlNet | ported | The first 16 keep their place; at most 20 strict. |
| `:brain` `Stage4M2Golden` + `brain-golden/` (stage 4 m2: `assistantcards`, `setnotes`, `weeklynote`, `assistbatch`) | 4 | `BrainStage4M2GoldenTests` | PixlLibrary | ported | The four files copied unchanged from Android's `music-brain` (blob ids match); every case reproduced bit for bit. After the review commit `e31f835`: `assistantcards.jsonl` has 12 `lessTarget` cases (3 new) and `assistant.jsonl` a changed `topFactors` case and 3 `grounding2` cases, all replayed. |
| `app/.../TaizoGroundingTest`, `TaizoMusicToolsTest` and `SetNoteLinesTest` after `f4d4b5e` (stage 4 review pass) | 22 | `TaizoGroundingTests` (unmarked names, a reply with every sentence dropped, streaming hold-back, the phone model's answer, intro lines, refs and ids of this chat), `MusicToolRunnerTests` (ids ignored, refs of similar artists, `seeds_not_used`, a chip takes the old card's place, a failed search, the station note, "Tyler, The Creator"), `SetNoteLinesTests` (recorded plays, one row, the history read), `WeeklyNoteServiceTests` (unmarked artist, calendar week and share, a cancelled call), `AssistantHelpTests` (a failed tagging call waits a week), `BrainStage4M2Tests` (a pace chip with no tempo data), `TaizoMusicToolsTests` (a mix counted by songs, a steer names what it changes) | PixlLibrary, PixlNet | ported | Same expectations as Android's tests after the review commits; the app-only parts (the chat model, the toolbox, the queue rows) have no unit test here and are checked by CI compiling `App/`. |
| `:brain` `Stage4M2Test` (18) | 18 | `BrainStage4M2Tests` (chips, labels, "Less X", set notes, the weekly check, the batch checks, forbidden words in every template, the review fixes) | PixlLibrary | ported | Plus `SetNoteLinesTests`, `WeeklyNoteServiceTests` and the station-sentence cases in the same file. |
| `:brain` `AssistantTest` (review additions: unmarked names, single quotes, negative affinities) | 3 | `BrainStage4M2Tests.aNameWithNoMarkAndNoQuoteIsFoundBySecondPass`, `singleQuotesAndGuillemetsAreQuotedNamesAndATextMatchesWholeWordsOnly`, `aNegativeAffinityIsSaidAsASkipAndIsNeverAReasonInItsFavour` | PixlLibrary | ported | |
| `TaizoMusicToolsTest` (+3: the card, a chip as a delta, the names a "Less X" may be about) | 3 | `MusicToolRunnerTests` (+4: one card taken once, a chip on the device, the eight newest mixes, the explain tools name only what they returned) | PixlLibrary | ported | |
| `data/brain/StationSentenceTest`, `SetNoteLinesTest` | 2 + 2 | `BrainStage4M2Tests` (`aStationRequestGivesTheNameAskedFor`, `anythingThatIsNotAStationRequestIsLeftToTheOldPath`), `Set notes on the queue` (2) | PixlLibrary | ported | |
| `data/brain/DnaAssemblerTest` (+1: source 10 is the weakest and is taken out again), the batch jobs | 1 | `AssistantHelpTests` (7: nothing asked while the switch is off or the door is closed, only shortlist ids kept and no second ask, an answer that is not JSON is cached as asked, the switch off takes the claims back, the cache gives nothing while off, the instructions name no vendor, the remote switch) | PixlLibrary | ported | The tag job's claims are checked in `tagInputs`; whether they tip the merged tags is `Tags.merge`'s rule and is unverified (as on Android). |
| `presentation/components/BrainCopyTest` (+1: Ask Taizo's words and the new settings row) | 1 | `BrainCopyTests.theWordsOfStageFourMilestoneTwoAreAndroidsAndSayNoLearn` | PixlLibrary | ported | Reads `BrainStringsTaizo.swift` as text. |
| `ClaudeService.complete` (the one short cloud call) | 0 | `ClaudeTests` (`shortCompletionIsOneSmallRequestAndChargesItsUsage`, `shortCompletionReturnsNilForARefusalACutOffAnswerAndNoText`) | PixlNet | added | iOS-only seam for the weekly note and the batch jobs. |

## Endless Listening, milestone E1 (2026-11-21, branch `endless-listening`)

| Android test (class) | Cases | Swift test | Module | Status | Notes |
|---|---|---|---|---|---|
| `:brain` `EndlessTest` + golden `endless.jsonl` | 9 + 147 lines | `BrainEndlessTests` (`goldenMatchesAndroid`: 60 `seeds`, 70 `notes`, 9 `fact`, 8 `speakable`; `theEndlessFileIsInTheManifest`; the nine unit cases) | PixlLibrary | ported | The golden file, README and MANIFEST are Android's, copied byte for byte. |
| `data/brain/EndlessStationTest` | 3 | `BrainEndlessTests` (a source-6 station through a restart, its own id, strings saved before still decode and 7 is refused) + `theRadiosOfEveryIslandSeedAreAsked` | PixlLibrary | ported | The last one stands in for `AutoplayControllerHarnessTest`'s endless case (the controller is `App/`): `StationReseed.seedIds`. |
| `presentation/components/SetNoteLinesHostTest` | 5 | `Host notes on the queue` (5) | PixlLibrary | ported | |
| `data/brain/BrainMixesTest` (+2: seeds from the top artists, none for an empty library) | 2 | `Endless Listening seeds` (2) | PixlLibrary | ported | Over the real record files, as `BrainMixesTests`. |
| `AskTaizoViewModel.HostChip` | 0 | `Ask the host chips` (1) | PixlLibrary | added | Order of the six chips and what each asks of the phone. |
| `TaizoContext.HOST_ADDENDUM` | 0 | `Host addendum` (1, PixlNet) | PixlNet | added | The addendum follows the cached blocks and names no word the app never says. |
| (the intro's bars) | 0 | `Endless Listening introduction` (1) | PixlLibrary | added | The five bar heights stay in range and never move together. |
| `presentation/components/BrainCopyTest` (+1: `strings_endless.xml`) | 1 | `BrainCopyTests.theWordsOfEndlessListeningAreAndroidsAndNameNothingElse` | PixlLibrary | ported | Reads `EndlessStrings.swift` and `EndlessIntroView.swift` as text. |

## Endless Listening, milestone E2 (2026-11-21, branch `endless-listening`)

| Android test | Tests | iOS test | Target | Status | Notes |
| --- | --- | --- | --- | --- | --- |
| `:brain` `HostVoiceTest` + golden `hostvoice.jsonl` | 16 + 638 lines | `BrainHostVoiceTests` (`goldenMatchesAndroid`: 430 `decide`, 120 `cancel`, 70 `ramp`, 17 `line`, 1 `estimate`; `theHostVoiceFileIsInTheManifest`; the unit cases; `theNumbersAreTheOnesOnAndroid`) | PixlLibrary | ported | The golden file, README and MANIFEST are Android's, copied byte for byte (the manifest has 47 files). |
| `data/service/player/HostVoiceLogTest` | 3 | `HostVoiceSupportTests` (the log: the last twenty, newest first; add never changes its argument; the line an entry reads as) | PixlLibrary | ported | `HostVoiceLog` is in `BrainStore/`. |
| (Android picks the voice inside `HostSpeaker`) | 0 | `HostVoiceSupportTests` (the choice of the voice: own English, US English, any English; quality; never novelty or personal) | PixlLibrary | added | `HostVoiceChoice` is pure; the app only lists the installed voices. |
| `data/service/player/HostDuckTest` | 10 | `HostDuckTests` (ramp down and up, the quick way back, an abort gives the level back at once and says why, never held twice) + `ProcessingTapTests.testTheHostDuckScalesTheSignalAndKeepsReplayGain` | AppTests | ported | Android tests the volume writes; here the duck is a gain in the tap, measured offline through the real tap. CI only. |
| `data/preferences/EndlessSettingsPreferenceTest` | 2 | none | - | not ported | The switch is one `UserDefaults` key read in `EndlessState` (default false); no store to test. |
| `presentation/components/BrainCopyTest` (reads all of `strings_endless.xml`) | 1 | `BrainCopyTests.theWordsOfEndlessListeningAreAndroidsAndNameNothingElse` (the new strings added; `HostVoiceController`, `HostSpeaker` and `HostDuck` read as text too) | PixlLibrary | ported | |

## Endless Listening, review fixes (2026-11-21, branch `endless-listening`; Android head `382241a`)

| Android test | Tests | iOS test | Target | Status | Notes |
| --- | --- | --- | --- | --- | --- |
| `:brain` `EndlessTest` (+5: sideways text, cadence across windows, `tracksSinceNote`, walking the queue, names are not copy) + golden `endless.jsonl` (regenerated: +30 `notes_since`, +20 `since_note`, +7 `note_names`) | 5 + 57 lines | `BrainEndlessTests` (`goldenMatchesAndroid` counts the three new functions; the five unit cases) | PixlLibrary | ported | The golden file, README and MANIFEST re-copied byte for byte. |
| `:brain` `HostVoiceTest` (+1: `line(noteChecked)`) | 1 | `BrainHostVoiceTests` (a checked note is not re-scanned for names) | PixlLibrary | ported | |
| `presentation/components/SetNoteLinesHostTest` (+4: heard rules, one note in five while moving on, sideways, notes off) | 4 | `Host notes on the queue` (+5: the same four, and card = rows = voice with one memory; the memory itself) | PixlLibrary | ported | `HostNoteMemory` is in PixlLibrary here. |
| `data/brain/BrainMixesTest` (+2: no seed before a play, only played songs) | 2 | `Endless Listening seeds` (+2) | PixlLibrary | ported | |
| `data/brain/StationAndPlayTagsTest` (host novelty and put-back) | 2 | `Ask the host: chips apply to this listening only` (4: put-back once, back to familiar never Discover, the listener's own switch, the real count) | PixlLibrary | ported | `HostNoveltyHold` and `HostSteerReply` are pure here; `StationStore` is `App/`. |
| `presentation/components/BrainCopyTest` (+plural replies) | 1 | `BrainCopyTests.theWordsOfEndlessListeningAreAndroidsAndNameNothingElse` (the new reply words and the "already playing" notice) | PixlLibrary | ported | |
| (Android keeps its plan at version 1) | 0 | `BrainStage2bReviewFixesTests.aPlanSavedBeforeTheEndlessCardIsStillReadAndIsDueAtOnce` | PixlLibrary | added | iOS only: plan version 2. |

| `:songtap` `PayloadTest`, `SessionTest`, `DetectorTest`, `MiscTest`, `PurityTest`, `SongTapGoldenTest` (Song Tap milestone 1) | 13 + 19 + 13 + 13 + 2 + 5 = 65 | `SongTapGoldenTests` (14: every golden file replayed bit for bit, the manifest hashes, the spec version), `SongTapCoreTests` (47), `SongTapPurityTests` (3) | PixlLibrary | ported | Android's 13 golden files are copied unchanged into `Fixtures/songtap` and every `out` is rebuilt with `BrainJson.Writer` and compared with the bytes of the line (payload encode, decode, make, sanitize; links; signing bytes, frames and sender keys; 189 session traces; detector and jerk traces; rate limit scripts; timeline, haptics, handshake). The hand-written tests state the same rules in Swift Testing (canonical form, round trip, the size cap, hostile text, fuzz, signing, the state machine's scenarios, limits, detector, timeline ranges). The purity test bans Foundation, floating point, clocks, randomness, locale calls and I/O in the folder; the types are prefixed `SongTap` (the module already has a `SessionState`). |
| `data/songtap/SongTapReceiverTest`, `SongTapSenderTest` | 9 + 5 | `SongTapFlowTests` (receiver 10, sender 5) | PixlLibrary | ported | Over fakes: a new song is imported with the beam's own text and undone, an existing video or Spotify row is not imported again, a Spotify-only song is searched and saved under the video found, nothing found saves nothing (a "found" text that is not a video id too), a failing library is a failed result, the receiver reaches the library port only; the sender names a song by its video and real Spotify id, never a made-up one, and a YouTube song with no Spotify id by its video. |
| `presentation/viewmodel/SongTapStateHolder` (no Android test) | | `SongTapFlowTests` (engine 12) | PixlLibrary | n/a | The controller's decisions over a fake port: nothing starts unless allowed, the first beam asks, Add saves, Undo for 6 s, later beams save at once, the same code twice in 10 s is one beam, an old or foreign code is a notice that goes by itself, a save that ends after a cancel is taken back, the code and its refresh, switching role, turning off. |
| `data/songtap/SongTapCryptoTest` | 4 | `SongTapTests` (`testASignatureVerifies…`, `testAnotherPhonesKeyDoesNotVerify`, `testMalformedKeys…`, `testASignedOfferRoundTrips…`) | PixlAudio (app) | ported | CryptoKit instead of java.security; the key and signature forms are the same, the golden files cover only the signed bytes. |
| `strings_songtap.xml` words | | `SongTapCopyTests` (2), `SongTapTests.testTheStringsAreFilled…` | PixlLibrary / app | n/a | Reads every literal under `App/Features/SongTap` and `App/Services/SongTap`: none may use lossless, hi-res, Dolby, Atmos, 360 Reality, Claude, Anthropic, BiniLyrics, Enhanced or "learn", or say Apple. |
| `:songtap` `WireTest` (Song Tap milestone 2) | 10 | `SongTapGoldenTests.bluetoothWireFormat` (the Bluetooth wire replayed bit for bit from `wire.jsonl`; the manifest now lists 12 files, spec version 2) | PixlLibrary | ported | The UUIDs, Info / Hello / Ack / Decline / Go / Tap bytes and their decoders, case-sensitive role of a service. The allocation-free frame (`frameInto`) is not ported: a Swift struct needs no buffer. |
| `data/songtap/ble/BleTransportTest` | 31 | `SongTapBleRouteTests` (33) | PixlLibrary | ported | Over a fake radio, sensor, clock and timers: follow, connect only when near, tap from a held jump (jerk or dwell), two receivers do nothing, signature and challenge checks (wrong challenge, replay, a minute old, altered, garbage), retries for a sender with no offer, ack round trip and Go, drop mid-beam, cancel, retry pause, peer leaving, resync, diagnostics only while open, the sender's server (hello, one challenge per read, key per session, info age, ack / decline, the receiver's tap counted only with the sender's own jump, a frame that does not fit loses its art), lifecycle (stop, no permission then permission, Bluetooth off and on, role change), plus iOS-only: a radio that reports its state late, events delivered after the call that raised them. |
| `data/songtap/ble/TwoPhonesTest` | 12 | `SongTapTwoPhonesTests` (13) | PixlLibrary | ported | Two whole phones (the real engine, session and route each) with linked radios: touching saves the song and plays both beams to the end, the first beam asks and a yes saves, not now, undo, link drop, the other phone vanishing, cancel, both sending, nothing playing, the same song twice, leaving the screen, one buzz, plus Reduce Motion on both. The app's controller is replaced by a small test port. |
| `presentation/viewmodel/SongTapStateHolder` (milestone 2 additions, no Android test of their own) | | `SongTapEngineBeamTests` (8) | PixlLibrary | n/a | The tap on the sending side asks the app for the payload and a receiver just reads, the sender's beam ends the session, a beam ends at once on a failure, a failure without a notice of its own gets one, the Bluetooth status, resync after a result, no second success buzz, events run to completion. |
| `:songtap` spec 5 and 6 tests (`NamesNearbyTest`, `PeerTapTest`, `RealTraceTest`, the detector and session additions of `DetectorTest` / `SessionTest` / `WireTest`, the new goldens) | | `SongTapGoldenTests` (18, every golden file incl. `names`, `nearby`, `peertap` and the real traces in `detector.jsonl`, the manifest hashes, `SPEC_VERSION` 6), `SongTapDropCoreTests`, `SongTapCoreTests` (rewritten for the profiles, the gates, prefetch and commit), `SongTapRealTraceTests` (the owner's iPhone trace with NORMAL and HIGH, the Pixel trace with offset -15 as a fixture) | PixlLibrary | ported | Names (clean, truncation, scalars not Characters), the nearby list and prompt, the profiles, the hold and its re-arm, `judge`, the wire's name, offer-ready, offer-withdrawn and tap messages; the lone-surrogate `isValid` case is decided by the raw JSON because a Swift String cannot hold one. |
| `data/songtap/ble/BleTransportTest` (Song Drop and spec 6 cases) | | `SongTapBleRouteTests` (61 `@Test`s) | PixlLibrary | ported | Prefetch at the connection, retry and the drop on a withdrawn offer, serve only the armed phone, the strict gate, the list gate, the short name, the one-sided tap in both directions and its verdicts, no echo, live sensitivity. The Pixel's offset and Calibrate cases are not ported (the iPhone is the reference). |
| `data/songtap/ble/TwoPhonesTest` (Song Drop and spec 6 cases) | | `SongTapTwoPhonesTests` (28 `@Test`s) | PixlLibrary | ported | Two whole phones with names: yes, prefetch, touch, both beams from the first haptic; the sender-first and receiver-first one-sided tap with the other phone's signal never moving; cancel puts the offer away; the first beam asks at the tap. |
| `data/songtap/ble/BleTransportTest` (follow-up 2, 2026-11-25) | 9 | `SongTapBleRouteTests` (9) | PixlLibrary | ported | Address change mid-arm keeps the number, serves the offer and takes the tap; the new address's own tap; no re-pin while the old address talks; a stale twin does not block serving; two names serve nobody; the prompt survives an address change and No covers every address; the ignored tap is logged once per 2 s and a yes clears the hint; a second start with the same role and name does not restart; a stalled connection is given up after 3 s and a late answer is closed (on iOS the timeout runs in the tick). |
| `data/songtap/ble/TwoPhonesTest` (follow-up 2) | 1 | `SongTapTwoPhonesTests` (1) | PixlLibrary | ported | Arming again as the same role does not restart the radio; a real disarm and arm does. |
| `:songtap` ring code core: `RingCoreTest` (`RingLayoutTest`, `RingReedSolomonTest`, `RingPayloadTest`, `RingTimelineTest`), the four `ring-*.jsonl` goldens (ring code R1) | 28 | `RingGoldenTests` (4: every golden line replayed bit for bit), `RingCoreTests` (28) | PixlLibrary | ported | Layout, byte map, GF(256), RS(25,11) with up to seven errors, fourteen erasures and mixes, the payload and its checksum, freshness, the timeline. The same seeded SplitMix64 (`RingRng`), so the same words; the long fuzz loops run fewer rounds (RS beyond capacity 3000 not 60000, random words 40000 not 200000, damaged codes 8000 not 150000, erasure-heavy 3000 not 40000) because Swift Testing runs in debug. |
| `:songtap` `PurityTest` (the image side may use floating point) | 2 | `SongTapPurityTests` (+1: `theImageSideIsTheOnlyPlaceFloatingPointMayLive`; the scan now walks `SongTap/**`) | PixlLibrary | ported | `ring/image` may import Foundation and use Double and the maths functions; every other Song Tap file stays integer only. |
| `ring/image` `RingScannerTest`, `RingScannerEdgeTest`, `RingScannerFuzzTest`, `RingScannerLimitsTest`, `RingCodeStyleTest` (ring code R1) | 8 + 18 + 4 + 6 + 8 = 44 | `RingScannerTests` (8), `RingScannerEdgeTests` (18), `RingScannerFuzzTests` (18: fuzz 4, limits 6, style 8) | PixlLibrary | ported | The same sweeps with the same seeds and the same impairments (rotation, tilt, blur, noise, smudge, glare, clutter, fuzz); the fuzz, damage and limits loops use fewer rounds than Android's (160 random images not 400, 80 damaged codes not 240, 6 trials a limit step not 10, 2000 palettes not 6000), and the scan-time test does not assert Android's 200 ms. |
| (none: Android has no shared-picture test yet) | 0 | `RingCrossPlatformTests` (4) over `Fixtures/songtap-ring` | PixlLibrary | added | 12 scenes drawn by Android's committed renderer (`kotlin/*.pgm`): Swift reads 12 of 12, and the Swift renderer draws the same pictures (byte for byte on Windows, within a tolerance elsewhere). |
| `:songtap` `RingFlowTest` (ring code R2) | 17 | `RingFlowTests` (20: the 17 cases of Android's file, plus `RingSendPlan` twice and the sender's rules) | PixlLibrary | ported | Three reads, two different codes never add up, the QR after six seconds and not before, a scan that keeps decoding is working, no camera / camera failure / slow scanner, expired, future and fresh tags, a failed checksum, replay, a failed lookup and the retry gap, results ignored while looking up, stop, the bounded guard, only a real video id rings. |
| `data/songtap/ring/RingCodeFlowTest` (receiver half) | 21 | `RingScanSessionTests` (11 of the flow over a fake lookup and the real `SongTapEngine` over its fake port: look-up and hand-over, consent and Undo, save at once, a sender ignores it, offline and the retry, a lookup that never answers, leaving while looking up, the QR after six seconds, no camera, expired, replay) | PixlLibrary | partial | The sender half of Android's file (the state holder's `showCode`, tag refresh each minute, the Bluetooth rig) runs over the app's `SongTapController`, which compiles only on CI; its decisions are `RingSendPlan` / `RingSendRules` (tested in `RingFlowTests`). |
| `data/songtap/ring/RingCodeSongsTest` | 6 | `RingScanSessionTests` (6: row to payload, long cover kept on an allowed host, other hosts and non-https to the thumbnail, text cleaned, no title / no artist, the length cap) | PixlLibrary | partial | The "real get_queue answer" case needs PixlNet's parser, which PixlLibrary's tests cannot import (Package.swift is not edited); the parser has its own tests in `InnerTubeRadio2aTests`. |
| `data/songtap/ring/RingFrameBuilderTest` | 7 | `RingCodeCameraTests` (9: padded rows with interleaved and separate chroma, a biplanar buffer through the app's entry point, the hue map, no chroma, the frame size follows the picture, short planes never read out of bounds, the pacer) | PixlLibrary | ported | A rendered code laid out like a phone's planes is read by the real scanner. |
| `data/songtap/ring/RingCodeDiagnostics` (no Android test) | 0 | `RingCodeDiagnosticsTests` (7) | PixlLibrary | added | Closed it records nothing, five snapshots a second, a portrait frame turned upright and the plate's place following, the 20-line log, the frame rate, the copy text, fixed-point numbers without a formatting API. |
| `presentation/components/redesign/HomeWordplayTest` (redesign batch 3) | 7 | `HomeWordplayTests` (9: the 7 cases, plus two hand-checked Kotlin values and `epochDay` in two time zones) | PixlLibrary | ported | Time buckets, the streak set, the same pick for one day and set, no repeat on consecutive days for sizes 2-9 and salts 0-60, every line comes round, sets of 0 / 1, negative days. |
| `brain/AudioFeaturesTest` (brain stage 5) | 5 | `BrainStage5GoldenTests` (accuracy on the fixtures, block split, `tanSmall`, choose, window start) | PixlLibrary | ported | Same fixtures (`AudioFixtures.swift`, Android's synth operation by operation); the block test also feeds 777-frame blocks. |
| `brain/FlowTest` (brain stage 5) | 3 | `BrainStage5GoldenTests` (tempo distance, the arc, smoother lists and an empty context) | PixlLibrary | ported | |
| `brain/Stage5Golden` (`audiofeatures.jsonl`, `flow.jsonl`) | 708 lines | `BrainStage5GoldenTests.audioFeaturesMatchAndroid`, `flowMatchesAndroid` | PixlLibrary | ported | Bit for bit; `pcmHash` and `samples` checked before each estimate. |
| `data/brain/AudioMeasurePolicyTest` (brain stage 5) | 2 | `BrainStage5StoreTests` (2 + the file round trip) | PixlLibrary | ported | |
| `data/brain/MusicBrainMigrationsTest` 7 to 8 | 1 | n/a | — | n/a | iOS tables are keyed record files: a new file needs no migration (handoff S5-i1). |
| `brain/BrainGoldenTest` (two lanes, Android `82237d9`: `lists`, `mixes`, `session`, `stage2a`, `eval` regenerated) | — | `BrainGoldenTests`, `BrainMixGoldenTests`, `BrainMilestone2GoldenTests` (the same tests, new files) | PixlLibrary | ported | The five files and `MANIFEST.sha256` copied unchanged from Android; no new test. |
| `presentation/components/redesign/PillMotionTest` (library-motion) | 12 | `PillMotionTests` (12 + the slot-width rule) | PixlFoundation | ported | Same inputs and tolerances; positions in Double. |
| `presentation/components/motion/MotionBlurMathTest` (library-motion) | 7 | `MotionBlurMathTests` (7 + the per-frame sampler + the mini cover lean) | PixlFoundation | ported | `FrameCheck` takes seconds instead of nanoseconds. |
| `data/canvas/CanvasGateTest` (live-canvas) | 6 | `CanvasGateTests` | PixlNet | ported | Data Saver = Low Data Mode, battery saver = Low Power Mode. |
| `data/canvas/CanvasResolverTest` (live-canvas, player-fullbleed) | 9 | `CanvasResolverTests` (9 + shared concurrent lookup + row round trip) | PixlNet | ported | Same fixtures-free scripted sources and TTLs; the rest keeps the failure's reason (2026-12-04). |
| `data/canvas/CatalogCanvasSourceTest` (live-canvas) | 12 | `CatalogCanvasSourceTests` (12 + ISRC shape) | PixlNet | ported | Fixtures copied unchanged to `Fixtures/canvas/`. |
| `data/canvas/CatalogTokenProviderTest` (live-canvas, player-fullbleed) | 6 | `CatalogTokenProviderTests` (4 + one scrape for two callers) + `CatalogTokenProviderFailureTests` (2 + a lookup naming the token step) | PixlNet | ported | Each failing scrape step is named (`lastFailure`); a thrown transport error gives its kind (`IOException`). |
| `data/canvas/HlsVariantPickerTest` (live-canvas, player-fullbleed) | 5 | `HlsVariantPickerTests` (5) + `HlsMediaPlaylistTests` (3, iOS one-file plan on a recorded variant playlist) | PixlNet | ported | 2026-12-04: the cheapest of the largest (2 % size tolerance). |
| `data/canvas/CatalogIsrcSearchTest` (player-fullbleed) | 9 | `CatalogIsrcSearchTests` (9 + Java-style term encoding) | PixlNet | ported | Recorded reply `search_songs_blinding_lights.json` copied unchanged. |
| `data/canvas/CanvasIsrcFinderTest` (player-fullbleed) | 4 | `CanvasIsrcFinderTests` (4 + the 512-answer memory) | PixlNet | ported | The finder is an actor in PixlNet; the app stores hits on the Spotify rows (`SongISRC.remember`). |
| `data/canvas/CanvasLiveCheck` (player-fullbleed, off by default) | — | n/a | — | not ported | Live-network check; Android's run is recorded in its handoff. |
| `presentation/components/player/PlayerCoverLayoutTest` (live-canvas) | 5 | `PlayerCoverLayoutTests` (5 + drag, swipe commit) | PixlFoundation | ported | Android deleted it with the card (2026-12-04); iOS keeps the card for landscape, so the tests stay. |
| `presentation/components/player/PlayerFullBleedTest` (player-fullbleed) | 11 | `PlayerFullBleedTests` (11) | PixlFoundation | ported | Same numbers (1080 x 2400, 3:4 → 1800 x 2400). |
| `data/database/AnimatedCoverSchemaTest`, `AnimatedCoverMigrationTest` (live-canvas) | 2 | n/a | — | n/a | iOS keeps the answers in a cache file, not the database (no migration). |
| `presentation/screens/coverflow/CoverFlowMathTest` (coverflow-albums, PR #78) | 17 | `CoverFlowMathTests` (17) | PixlFoundation | ported | Same inputs and tolerances; positions in Double; `decayTau` returns nil where Kotlin returns NaN; the camera test also checks iOS's `perspectiveDistance` (2.6 S). |
| `presentation/screens/coverflow/CoverFlowRenderShotsTest` (`CoverFlowFacingTest` + the renders) | 2 + 10 shots | `AppTests/CoverFlowFacingTests` (4 + the renders) | App | ported | The app's `coverFlowTransform` rendered by `ImageRenderer` (window `drawHierarchy` if it shows no perspective): a stack cover's inner edge must be the shorter, both stacks, deep covers too, the middle flat. Renders at offsets 0 / 0.25 / 0.5 / 0.75 / 1, portrait 411 × 320 and landscape 891 × 300, in the `renders-<sha>` artifact. |
| `presentation/screens/coverflow/CoverFlowPickTest` (cover-flow) | 8 | `CoverFlowPickTests` (8 + the per-item stats sum) | PixlLibrary | ported | Kotlin `Random(seed)` becomes a seeded SplitMix64 (`RandomNumberGenerator`): the tests check lanes, exclusions and proportions, never one exact draw. |
| `data/spatial/playback/SurroundFullnessTest` (polish-1209, PR #83) | 7 | `SurroundFullnessTests` (7 + the reference mode skips the layer) | PixlAudioCore | ported | Same programmes and bounds; 2 s signals instead of 4 s (debug builds), seeded Box–Muller pink noise instead of `java.util.Random`. |
| `data/image/MixCoverPickTest` (polish-1209) | 7 | `MixCoverPickTests` (7 + cell pixels) | PixlModel | ported | Same rows. |
| `data/image/ArtworkSizingTest` (polish-1209) | 5 | `ArtworkSizingTests` (4) + `MixCoverPickTests.eachCellAsksForItsOwnPixels` | PixlModel | ported | The collage cell rule lives in `MixCoverPick.cellPixels`. |
| `data/image/RemoteThumbnailUpgradeTest` (polish-1209) | 6 | `ArtworkURLUpgradeTests` (6) | PixlModel | ported | Same URLs; parsed by hand (no regex). |
| `data/network/spotify/SpotifyImagesTest` (polish-1209) | 5 | `SpotifyImagesTests` (5) | PixlNet | ported | `[SpotifyImage].largestImageURL`. |
| `data/spotiflac/SpotiFLACAudioRefusedTest` (fetch-speed, PR #82) | 2 | `FetchSpeedTests.audioRefusedSkipsLookups` | PixlNet | ported | Same 30-minute window, on the injected clock; the cached answer is skipped too. |
| `data/stream/PreferredSourceRaceTest` (fetch-speed) | 6 | `FetchSpeedTests` (`preferredAnswersFirst`, `preferredMissStartsFallbackAtOnce`, `fallbackRunsBesideSlowPreferred`, `latePreferredWinsWithSpare`, `preferredWinCancelsFallback`, `bothMiss`) | PixlNet | ported | Swift's lookups return nil instead of throwing, so "a failing preferred lookup counts as no answer" is the nil case; the fakes answer on cue instead of on virtual time. |
| `data/stream/UpstreamPiecePolicyTest` (fetch-speed) | 3 | `FetchSpeedTests.downloadPieces` | PixlNet | ported | iOS has no proxy: the download plan is the cache's missing ranges cut into 1 MiB pieces (`DownloadPiecePolicy`), four at a time. |
| `data/cache/AudioDownloadResumeTest` (fetch-speed) | 7 | `FetchSpeedTests.resumeOnlyTheSameFile` + `downloadPieces` | PixlNet | partial | iOS resumes through the sparse `StreamCache` (no `.part`/`.info` files): the decision half (same length, container, itag) is ported; the `Range`/`Content-Range` parsing cases are the existing `ContentRange` tests (`YouTubeStreamingTests`). |
| `data/stream/StreamUrlCacheTest` refresh case (fetch-speed) | 1 | `FetchSpeedTests.upNextRefresh` | PixlNet | ported | `InnerTubeService.resolve(refreshWithinMs:)` applies it. |
| `data/spotify/StreamFetchLiveCheck` (fetch-speed, off by default) | — | `StreamFetchLiveCheckTests` (`PIXL_LIVE_FETCH=1`) | PixlNet | ported | The same steps over PixlNet's real clients; numbers in `docs/handoff/2026-12-09-fetch-speed.md`. |
| `:listenparty` `PartyGoldenTest` (Listen Party) | 1 (6 scripts) | `ListenPartyGoldenTests` | PixlLibrary | ported | The same interpreter; `text`, `clock`, `anchor`, `sync`, `host`, `guest` copied byte for byte into `Fixtures/listenparty`. |
| `:listenparty` `PartyCoreTest` | 21 | `ListenPartyGoldenTests` (the same steps as scripts), `ListenPartyTests` (door, code, removal, reconnect, route) | PixlLibrary / app | covered | Not ported one by one: the scripts and the loopback party hold the same rules. |
| `:listenparty` `SyncControllerTest` | 11 | `ListenPartySyncTests` (6, a simulated party with latency, drift and a late player; adds numbers that would overflow) | PixlLibrary | ported | |
| `:listenparty` `net/LoopbackPartyTest` | 8 | `ListenPartyTests` (a host and guests over Network.framework on 127.0.0.1) | PixlAudio (app) | ported | Adds the guest's real player: M4A from the host, held to its line, on to the next song, pause; WebM repackaged. |
| `strings_listenparty.xml` words | | `SongTapCopyTests` (both folders), `ListenPartyTests.testEveryWayAPartyEndsHasWords` | PixlLibrary / app | n/a | |
| iOS only: opening Listen Party (2026-12-30) | — | `ListenPartyTests.testHomesCardSaysWhatATapDoes`, `testACodeThatOpenedTheAppWaitsForAYes`; `ListenPartyScreenshotTests.testHomeCardOpensTheScreen`, `testPlayerButtonOpensTheScreen` | app / UI | new | |
| iOS only: the Library is never empty by accident (2026-12-30) | — | `StaggerClockTests` (3), `HiddenTabsTests.testLibraryOpenedFromHomeShowsItsSongs` | app / UI | new | The UI test looks at the picture, not at the accessibility tree: invisible rows are still in the tree. |
