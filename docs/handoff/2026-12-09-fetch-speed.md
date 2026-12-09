# 2026-12-09 iOS: songs fetch, start and download faster

Branch `fetch-speed`, from `main` @ 8943da7. Port of Android PR #82 (merge 3c67b63,
`handoff/2026-12-09-fetch-speed.md` in the Android repo): "improve handling times for songs, like how fast the song is
able to get fetched and downloaded". iOS has no local proxy (AVPlayer's resource loader + the sparse `StreamCache`), so
each Android fix lands where the iOS start path does the same job.

## What changed

| Fix (Android) | iOS |
|---|---|
| A 401/403 on a FLAC audio URL moves the song to YouTube on the first refusal and skips the FLAC source for 30 min (`markAudioRefused`) | `SpotiFLACClient.markAudioRefused` / `isAudioRefused` / `isAudioRefusal(status:)` (PixlNet). Tripped by `StreamFetcher.fetch` (a SpotiFLAC GET answering 401/403) and by `InnerTubeService.headFacts` (the downloads' / playback test's head read). `resolveFresh` skips every lookup while it holds (attempt line "SpotiFLAC: skipped …"). iOS already left the FLAC URL on its first refusal; what it lacked was the 30-min skip, so every Pro start paid lookup + refused GET. |
| Pro/Studio Pro: YouTube starts 800 ms into the FLAC lookup; the FLAC file still wins; a YouTube URL already there is kept 2 min as the spare | `PreferredSourceRace` (PixlNet, generic, unit-tested) run by `InnerTubeService.resolveFresh` (`resolveViaSpotiFLAC` / `resolveViaYouTube` now return a `Lookup`). Spare: `spareYouTube`, taken once by the re-resolve after the FLAC file was refused or turned down (`aboveQualitySetting`). A synthetic id (no video) still asks SpotiFLAC alone. |
| visitorData fetched in the background 1 s after start; a failed fetch isn't retried by every request for 30 s | `VisitorDataProvider` (30 s backoff, `warmUp()`), `YouTubeAccount.warmUpVisitorData`, `YouTubeServices.start` (1 s, was 3 s and skipped in Low Power Mode). |
| Idle sockets 5 min (was 60 s), 12 requests per host | URLSession has no public idle-timeout knob (the system manages each session's pool); iOS already keeps one long-lived session per role. The streaming session (`StreamFetcher`, googlevideo + FLAC files) now allows 12 connections per host (`YouTubeNetwork.makeSession(maxConnectionsPerHost:)`), so a download's four pieces, the player and the warm-up don't queue. |
| Whole-song downloads: 1 MB pieces, four at a time | `DownloadPiecePolicy` (PixlNet) + `StreamFetcher.fillCache` (TaskGroup, 4 in flight). `DownloadManager`: a download started in front fetches this way first (inside `BackgroundGrace`), then copies the complete cache file; the background `URLSession` transfer is the fallback and what a download started from the background uses. |
| Safe resume: only the same file (length, type, range) | The sparse `StreamCache` is the `.part`: `fillCache` asks only for the missing ranges; `store` keeps the bytes only when `DownloadPiecePolicy.continuesCachedFile` (same length, container, itag), else the file starts over (`formatChanged`). |
| Next-song warm-up re-resolves when under 2 min left | `InnerTubeService.resolve(refreshWithinMs:)` + `UpNextRefreshPolicy`; `YouTubePrefetcher.prepare` and the hand-over top-up pass 2 min. |
| Report: `stream_flac_lookup`, `song_download`, `song_download_kb_per_s` | `FetchMetrics` (PixlNet; aggregates, no ids), fed by `InnerTubeService.resolveViaSpotiFLAC` and `DownloadManager`; Settings › Device capabilities › report, new `[Streaming]` section. |

Invariants kept: VISIONOS first, the cookie only to clients that accept it, a fresh visitorData on every call (the
warm-up only fills the same per-process cache earlier). No SwiftData change, no UI change.

## Before and after

`PIXL_LIVE_FETCH=1 swift test --package-path Packages/PixlCore --filter StreamFetchLiveCheck`
(`StreamFetchLiveCheckTests`): PixlNet's real clients (`VisitorDataProvider`, `InnerTubeClient`, the VISIONOS-first
`ChainedYouTubeStreamResolver`, `SpotiFLACClient`) against the live services, ten famous songs, anonymous (no cookie,
no account; only public song titles leave the machine). The app's orchestration (`InnerTubeService` / `StreamFetcher` /
`DownloadManager` only compile on a Mac) is re-stated step for step for "before" (main) and "after" (this branch),
alternating which runs first. Windows PC, home connection, Foundation over libcurl: not CFNetwork, not a phone radio.
ms, median / p90.

| Step | Before (main) | After (this branch) |
|---|---|---|
| **Pro tap on a matched song, to the first 128 KiB** | **1697 / 2184** | **351 / 596** (first song 1643: it trips the FLAC breaker) |
| FLAC lookup, found (9) / miss (1) | 1366 / 2063; miss 1834 | skipped for 30 min after the first refusal |
| FLAC audio request | 401 SESSION_REQUIRED ×9 | same (source side), asked once |
| visitorData, first tap of a process | 189–236 on the tap | fetched 1 s after launch, off the tap |
| YouTube resolve (VISIONOS) | 95–97 / 103–111 (first, cold: 91–115) | unchanged |
| googlevideo first 128 KiB | 122–174 / 135–207 | unchanged |
| **Whole-song download, 5 songs** | one `bytes=0-` GET (background task): 5.2–6.2 MB/s; 2 MiB pieces one after another (old foreground fill): 805–814 ms median, 5.1–5.2 MB/s | **1 MiB × 4: 697–717 ms median, 5.8–6.1 MB/s**, resumable |

Two runs. In run 1 the "before" taps of the last four songs were fast (125–318 ms) only because Monochrome had started
answering 429 and its host sat in the one-minute cooldown; in run 2 Monochrome was rate-limiting this PC from the start
(every lookup in cooldown), so run 2's taps (213 vs 220 ms) are both YouTube-only and say nothing about the FLAC path.
The download figures held across both runs: the pieces beat the old foreground fill by ~15 %, and match the single
background GET (googlevideo doesn't throttle that one from here); what the pieces add over it is resume and the timing
in the report.

## Tests

`Packages/PixlCore/Tests/PixlNetTests/FetchSpeedTests.swift` (fakes, no network): the breaker, the race (5 cases),
download pieces, resume decision, up-next refresh, visitorData backoff, report lines. `docs/test-parity.md` has the
rows.

## Not verified / leads

- On a phone: the race and the 4-piece downloads were measured from a Windows PC (libcurl under Foundation), not
  CFNetwork on cellular. Read `[Streaming]` in the performance report after a few downloads.
- The FLAC source needs a session now (Monochrome `401 SESSION_REQUIRED`). Until that is a product decision, Pro and
  Studio Pro play YouTube's best (~256 kbps).
- A download started in front that the person leaves for over ~30 s fails over to the background transfer, which
  fetches the whole file again (the cached pieces stay for the next play).
