import Foundation
import Observation
import PixlModel
import PixlNet

/// Offline downloads of streamed songs (Android `AudioCacheManager.requestDownload` / `SongDownloadWorker` +
/// `OfflineDownloadCard`'s states). A song whose stream is already fully cached is copied at once; otherwise a
/// background `URLSession` download task fetches the resolved audio with the client's User-Agent (it keeps running
/// while the app is suspended). If googlevideo refuses the single transfer, the download falls back to the
/// streaming loader's ranged fetch in the foreground. Files land in `Application Support/Downloads/<videoId>.m4a`,
/// which the resolver plays first.
///
/// Fetch speed (2026-12-09, Android PR #82): a download started while the app is in front fetches the file itself,
/// 1 MiB pieces four at a time into the streaming cache (`StreamFetcher.fillCache`, ~30 s of background grace), which
/// also resumes a stopped download from the bytes already cached; the background transfer is what it falls back to,
/// and what a download started from the background uses. Time and speed go to the performance report.
@MainActor
@Observable
final class DownloadManager {
    nonisolated enum State: Equatable, Sendable {
        case downloading(percent: Int?)
        case downloaded
        case failed(String)
    }

    static let sessionIdentifier = "io.github.redsn0w1877.pixlaudio.downloads"

    /// By video id.
    private(set) var states: [String: State] = [:]
    /// The title of each download started this launch, for the Home jobs sheet (not observed: it is set just before
    /// the state that makes the sheet read it).
    @ObservationIgnored private(set) var titles: [String: String] = [:]
    /// The song each download of this launch was asked for, so a failed one can be tried again from Active jobs.
    @ObservationIgnored private var retrySongs: [String: Song] = [:]

    @ObservationIgnored private let service: InnerTubeService?
    @ObservationIgnored private let fetcher: StreamFetcher?
    @ObservationIgnored private var session: URLSession?
    @ObservationIgnored private let delegate = DownloadDelegate()
    @ObservationIgnored private var fallbackTasks: [String: Task<Void, Never>] = [:]
    /// The step before the transfer (finding a playable stream): cancellable too, or "Cancel" would only hide it.
    @ObservationIgnored private var resolving: [String: Task<Void, Never>] = [:]
    /// A download that stops moving (offline, a source that never answers) is failed after a couple of minutes: a
    /// background session waits for connectivity for days, and the job would sit at "downloading" for ever.
    @ObservationIgnored let stalls = StallMonitor<String>()
    @ObservationIgnored private var started = false
    /// When each background transfer of this launch started (the report's `song_download` timings).
    @ObservationIgnored private var transferStarts: [String: ContinuousClock.Instant] = [:]
    /// The song-row badges (kind only, no percentage): rows re-render when a download starts, ends or fails,
    /// never on progress ticks.
    @ObservationIgnored let badges = DownloadBadges()

    /// `service`/`fetcher` nil = UI tests (no network; states set by the demo).
    init(service: InnerTubeService?, fetcher: StreamFetcher?) {
        self.service = service
        self.fetcher = fetcher
        stalls.onStall = { [weak self] videoId in self?.stalled(videoId) }
    }

    /// Launch: downloaded files and transfers still running from a previous launch.
    func start() {
        guard !started, service != nil else { return }
        started = true
        for id in DownloadFiles.downloadedIds() { setState(id, .downloaded) }
        delegate.owner = self
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        self.session = session
        Task {
            for task in await session.allTasks where task.state == .running || task.state == .suspended {
                if let id = task.taskDescription, states[id] != .downloaded {
                    setState(id, .downloading(percent: nil))
                    stalls.arm(id)
                }
            }
        }
    }

    func state(for song: Song) -> State? {
        YouTubeSongIdentity.videoId(for: song).flatMap { states[$0] }
    }

    /// Sets a state directly (UI-test demo data).
    func setDemoState(_ state: State?, videoId: String) { setState(videoId, state) }

    /// Every state change goes through here, so the row badges follow.
    private func setState(_ videoId: String, _ state: State?) {
        states[videoId] = state
        badges.update(videoId, state)
    }

    // MARK: Actions

    /// Android `requestDownload`.
    func download(_ song: Song) {
        guard let videoId = YouTubeSongIdentity.videoId(for: song) else { return }
        switch states[videoId] {
        case .downloaded, .downloading: return
        default: break
        }
        titles[videoId] = song.title
        retrySongs[videoId] = song
        setState(videoId, .downloading(percent: nil))
        stalls.arm(videoId)
        guard let service, let fetcher else { return }
        resolving[videoId] = Task {
            defer { resolving[videoId] = nil }
            SpotiFLACTrackRegistry.shared.register(song: song, forVideoId: videoId)
            let cachedMime = await fetcher.cache.meta(videoId)?.contentType
            let destination = DownloadFiles.fileURL(videoId: videoId, contentType: cachedMime)
            if await fetcher.cache.copyComplete(videoId, to: destination) {
                guard !Task.isCancelled else { return }
                succeed(videoId)
                return
            }
            // In front: the fast way first (pieces in parallel, resumable); the background transfer only if it fails.
            if HeavyWorkGate.shared.isForeground, await downloadInPieces(videoId, fetcher: fetcher) { return }
            guard !Task.isCancelled else { return }
            guard let stream = await service.resolve(videoId: videoId, validate: true), let url = URL(string: stream.url),
                  CloudStreamSecurity.isSafeRemoteStreamURL(stream.url, allowedHostSuffixes: await service.allowedHosts()),
                  let session else {
                if !Task.isCancelled { fail(videoId, "No YouTube client could provide this song's audio.") }
                return
            }
            // Cancelled while the stream was being found: nothing is started.
            guard !Task.isCancelled else { return }
            delegate.setExpectedMimeType(stream.mimeType, for: videoId)
            var request = URLRequest(url: url)
            request.setValue(stream.userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue("bytes=0-", forHTTPHeaderField: "Range")
            let task = session.downloadTask(with: request)
            task.taskDescription = videoId
            transferStarts[videoId] = .now
            task.resume()
        }
    }

    /// The whole file through the streaming cache, 1 MiB pieces four at a time, then copied to Downloads. True when the
    /// download is settled (saved, or cancelled); false when the background transfer should try instead.
    private func downloadInPieces(_ videoId: String, fetcher: StreamFetcher) async -> Bool {
        let started = ContinuousClock.now
        let cachedBefore = await fetcher.cache.meta(videoId)?.ranges.coveredBytes ?? 0
        do {
            try await BackgroundGrace.run("Song download") {
                try await fetcher.fillCache(videoId: videoId) { [weak self] written, total in
                    await self?.progress(videoId, written: written, expected: total)
                }
            }
            if Task.isCancelled { return true }
            let meta = await fetcher.cache.meta(videoId)
            let destination = DownloadFiles.fileURL(videoId: videoId, contentType: meta?.contentType)
            guard await fetcher.cache.copyComplete(videoId, to: destination) else { return false }
            FetchMetrics.shared.recordDownload(bytes: max((meta?.contentLength ?? 0) - cachedBefore, 0),
                                               ms: Int64(PlaybackStartTimings.ms(from: started, to: .now)))
            succeed(videoId)
            return true
        } catch is CancellationError {
            return true
        } catch {
            return Task.isCancelled
        }
    }

    /// Downloads every streamed song in `songs`; returns how many were queued.
    @discardableResult
    func downloadAll(_ songs: [Song]) -> Int {
        var count = 0
        for song in songs {
            guard let id = YouTubeSongIdentity.videoId(for: song), states[id] != .downloaded else { continue }
            download(song)
            count += 1
        }
        return count
    }

    /// Android `removeDownload`.
    func remove(_ song: Song) {
        guard let videoId = YouTubeSongIdentity.videoId(for: song) else { return }
        stopTransfer(videoId)
        try? FileManager.default.removeItem(at: DownloadFiles.flacFileURL(videoId: videoId))
        try? FileManager.default.removeItem(at: DownloadFiles.fileURL(videoId: videoId))
        setState(videoId, nil)
    }

    /// Stops everything a download of this video is doing: the stream lookup, the transfer, the foreground fallback and
    /// the watchdog.
    private func stopTransfer(_ videoId: String) {
        stalls.disarm(videoId)
        resolving.removeValue(forKey: videoId)?.cancel()
        fallbackTasks.removeValue(forKey: videoId)?.cancel()
        session?.getAllTasks { tasks in
            for task in tasks where task.taskDescription == videoId { task.cancel() }
        }
    }

    /// Cancels a running download for real (the song's file, if an earlier download left one, is kept).
    func cancel(videoId: String) {
        guard case .downloading? = states[videoId] else { return }
        stopTransfer(videoId)
        setState(videoId, nil)
    }

    /// "Cancel all": every download that is going.
    func cancelAll() {
        for videoId in downloadingIds { cancel(videoId: videoId) }
    }

    /// Videos being downloaded now.
    var downloadingIds: [String] {
        states.compactMap { videoId, state -> String? in
            if case .downloading = state { return videoId }
            return nil
        }
    }

    /// Every download that failed, with the reason (Active jobs lists them).
    var failures: [(videoId: String, message: String)] {
        states.compactMap { videoId, state -> (videoId: String, message: String)? in
            if case .failed(let message) = state { return (videoId, message) }
            return nil
        }
    }

    /// A failed download of this launch can be started again (the song is known).
    func canRetry(videoId: String) -> Bool { retrySongs[videoId] != nil }

    /// "Retry" on a failed download.
    func retry(videoId: String) {
        guard let song = retrySongs[videoId] else { return }
        download(song)
    }

    /// "Dismiss" on a failed download: forgets the failure (the song row's badge goes with it).
    func dismissFailure(videoId: String) {
        guard case .failed? = states[videoId] else { return }
        setState(videoId, nil)
    }

    /// "Clear finished": forgets every failure.
    func clearFailures() {
        for failure in failures { dismissFailure(videoId: failure.videoId) }
    }

    /// A download ended well.
    private func succeed(_ videoId: String) {
        stalls.disarm(videoId)
        setState(videoId, .downloaded)
    }

    /// A download ended badly: a terminal state with a short reason, nothing left running.
    private func fail(_ videoId: String, _ message: String) {
        stalls.disarm(videoId)
        resolving.removeValue(forKey: videoId)?.cancel()
        setState(videoId, .failed(JobFailureText.short(message)))
    }

    /// The watchdog's verdict: nothing arrived for too long. Everything this download does is stopped and it fails with
    /// a reason.
    private func stalled(_ videoId: String) {
        guard case .downloading? = states[videoId] else { return }
        stopTransfer(videoId)
        fail(videoId, "The download stopped: no data is arriving. Check your connection and try again.")
    }

    // MARK: Delegate events

    fileprivate func progress(_ videoId: String, written: Int64, expected: Int64) {
        stalls.note(videoId, mark: written)
        guard expected > 0 else { return }
        let percent = Int(min(100, max(0, written * 100 / expected)))
        if states[videoId] != .downloading(percent: percent) { setState(videoId, .downloading(percent: percent)) }
    }

    fileprivate func finished(_ videoId: String, failure: String?, retryInForeground: Bool) {
        let transferStarted = transferStarts.removeValue(forKey: videoId)
        if failure == nil {
            if let transferStarted, let file = DownloadFiles.existingFile(videoId: videoId),
               let size = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? NSNumber {
                FetchMetrics.shared.recordDownload(bytes: size.int64Value,
                                                   ms: Int64(PlaybackStartTimings.ms(from: transferStarted, to: .now)))
            }
            succeed(videoId)
            return
        }
        guard retryInForeground, let fetcher else {
            fail(videoId, failure ?? "Download failed")
            return
        }
        // googlevideo or SpotiFLAC refused the single transfer: ranged fetch through the streaming cache, then copy.
        fallbackTasks[videoId] = Task { [weak self] in
            guard let manager = self else { return }
            do {
                try await fetcher.fillCache(videoId: videoId) { written, total in
                    await manager.progress(videoId, written: written, expected: total)
                }
                let cachedMime = await fetcher.cache.meta(videoId)?.contentType
                let destination = DownloadFiles.fileURL(videoId: videoId, contentType: cachedMime)
                let copied = await fetcher.cache.copyComplete(videoId, to: destination)
                if copied { manager.succeed(videoId) } else { manager.fail(videoId, "Couldn't save the song.") }
            } catch is CancellationError {
            } catch {
                let words = (error as? URLError).flatMap { JobFailureText.urlError(code: $0.code.rawValue) }
                manager.fail(videoId, words ?? error.localizedDescription)
            }
            manager.fallbackTasks[videoId] = nil
        }
    }

    /// Background-session callbacks (any thread). The file must be moved before `didFinishDownloadingTo` returns.
    nonisolated final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
        weak var owner: DownloadManager?
        private let lock = NSLock()
        private var failures: [Int: (reason: String, retry: Bool)] = [:]
        private var expectedMimeTypes: [String: String] = [:]

        func setExpectedMimeType(_ mimeType: String?, for videoId: String) {
            lock.lock()
            expectedMimeTypes[videoId] = mimeType
            lock.unlock()
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
            guard let videoId = downloadTask.taskDescription else { return }
            let http = downloadTask.response as? HTTPURLResponse
            let status = http?.statusCode ?? 0
            let type = http?.value(forHTTPHeaderField: "Content-Type")
            if status != 200 && status != 206 {
                record(downloadTask.taskIdentifier, JobFailureText.httpStatus(status), retry: true)
                return
            }
            if !CloudStreamSecurity.isSupportedAudioContentType(type) {
                record(downloadTask.taskIdentifier, "The server sent \(type ?? "?"), not audio.", retry: true)
                return
            }
            lock.lock()
            let expectedMime = expectedMimeTypes.removeValue(forKey: videoId)
            lock.unlock()
            let headerBytes = (try? FileHandle(forReadingFrom: location))
                .flatMap { handle -> Data? in
                    defer { try? handle.close() }
                    return try? handle.read(upToCount: 4)
                } ?? Data()
            // The file's own bytes decide (SpotiFLAC can hand out an AAC-in-MP4 file); the MIME types only when the
            // file couldn't be read.
            let isFLAC = headerBytes.count >= 4
                ? SpotiFLACParsing.isFLACMagicHeader(headerBytes)
                : (expectedMime?.lowercased().contains("flac") == true) || (type?.lowercased().contains("flac") == true)
            let destination = DownloadFiles.fileURL(videoId: videoId, contentType: isFLAC ? "audio/flac" : type)
            let fm = FileManager.default
            try? fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.removeItem(at: DownloadFiles.flacFileURL(videoId: videoId))
            try? fm.removeItem(at: DownloadFiles.fileURL(videoId: videoId))
            do {
                try fm.moveItem(at: location, to: destination)
            } catch {
                record(downloadTask.taskIdentifier, "Couldn't save the song.", retry: false)
            }
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
            guard let videoId = downloadTask.taskDescription else { return }
            Task { @MainActor [weak owner] in
                owner?.progress(videoId, written: totalBytesWritten, expected: totalBytesExpectedToWrite)
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
            guard let videoId = task.taskDescription else { return }
            lock.lock()
            let recorded = failures.removeValue(forKey: task.taskIdentifier)
            lock.unlock()
            let cancelled = (error as? URLError)?.code == .cancelled
            if cancelled { return }
            let failure: String? = recorded?.reason
                ?? (error as? URLError).flatMap { JobFailureText.urlError(code: $0.code.rawValue) }
                ?? error?.localizedDescription
            let retry = recorded?.retry ?? (error != nil)
            Task { @MainActor [weak owner] in
                owner?.finished(videoId, failure: failure, retryInForeground: retry)
            }
        }

        private func record(_ id: Int, _ reason: String, retry: Bool) {
            lock.lock()
            failures[id] = (reason, retry)
            lock.unlock()
        }
    }
}

/// The song-row offline badge (Android `EnhancedSongListItem.SongAvailabilityBadge` fed by `SongCacheStateCache`):
/// downloading, downloaded or failed, per video id. Kept apart from `DownloadManager.states` so the percentage
/// ticks of a running download never invalidate the song lists.
@MainActor
@Observable
final class DownloadBadges {
    nonisolated enum Kind: Sendable, Equatable {
        case downloading, downloaded, failed
    }

    /// Not observed as a whole: each row observes only its own video id's box, so a download starting, finishing or
    /// failing re-renders that song's rows, not every song row of every tab.
    @ObservationIgnored private(set) var kinds: [String: Kind] = [:]
    @ObservationIgnored private var boxes: [String: Box] = [:]

    /// One video id's badge, observed by the rows showing that song.
    @MainActor
    @Observable
    final class Box {
        var kind: Kind?

        init(kind: Kind?) { self.kind = kind }
    }

    func update(_ videoId: String, _ state: DownloadManager.State?) {
        let kind: Kind? = switch state {
        case .downloading: .downloading
        case .downloaded: .downloaded
        case .failed: .failed
        case nil: nil
        }
        guard kinds[videoId] != kind else { return }
        kinds[videoId] = kind
        if let box = boxes[videoId], box.kind != kind { box.kind = kind }
    }

    /// Local files have no badge (they already play offline) and observe nothing.
    func kind(for song: Song) -> Kind? {
        guard let videoId = YouTubeSongIdentity.videoId(for: song) else { return nil }
        return box(for: videoId).kind
    }

    private func box(for videoId: String) -> Box {
        if let box = boxes[videoId] { return box }
        let box = Box(kind: kinds[videoId])
        boxes[videoId] = box
        return box
    }
}
