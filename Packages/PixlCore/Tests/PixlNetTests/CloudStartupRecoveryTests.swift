import Foundation
import Testing
@testable import PixlNet

@Suite struct CloudStartupRecoveryTests {
    private func record(_ n: Int, _ state: CloudJobState, batch: String = "b1") -> CloudJobRecord {
        var r = CloudJobRecord(jobKey: "job\(n)", songId: "s\(n)", title: "Song \(n)", artist: "Artist", batchId: batch,
                               tasks: [.instrumental], quality: .standard, createdAtMs: Int64(n) * 1_000)
        r.state = state
        return r
    }

    @Test func aJobLeftPreparingByADeadProcessGoesBackToTheQueue() {
        var jobs = [record(1, .preparing), record(2, .queued), record(3, .uploading), record(4, .failed)]
        jobs[0].runpodJobId = "stale"
        let changed = CloudStartupRecovery.recover(&jobs, nowMs: 9_000)
        #expect(changed == 1)
        #expect(jobs[0].state == .queued)
        #expect(jobs[0].runpodJobId == nil)
        #expect(jobs[0].updatedAtMs == 9_000)
        #expect(jobs[1...].map(\.state) == [.queued, .uploading, .failed], "everything else survives a launch")
    }

    /// The job list as an app from before 2026-10-23 wrote it (every field those records had), lyrics and all.
    private static func oldRecord(_ n: Int, _ state: String, tasks: String) -> String {
        """
        {"jobKey":"job\(n)","songId":"s\(n)","title":"Song \(n)","artist":"Artist","batchId":"b1","isStreamed":false,
         "lowQualitySource":false,"tasks":\(tasks),"lyricsMode":"align","language":"ko","quality":"standard",
         "outputCodec":"aac","replaceUserSynced":false,"state":"\(state)","attempts":0,"resubmits":0,"flacRedone":false,
         "warnings":[],"lyricsKey":"out/job\(n)/lyrics.json","lyricsFile":{"key":"out/job\(n)/lyrics.json","bytes":2210,
         "mode":"aligned","language":"ko","lines":4,"wordTimedLines":3,"words":12,"offsetMs":0},
         "timings":{"separateMs":12100,"lyricsMs":2600,"totalMs":19400},
         "lyricsTranscribed":false,"importedInstrumental":false,"importedLyrics":false,"createdAtMs":1000}
        """
    }

    @Test func jobsStoredWithLyricsStillReadAndKeepTheirOtherTasks() throws {
        let file = "[" + [Self.oldRecord(1, "uploaded", tasks: #"["instrumental","lyrics"]"#),
                          Self.oldRecord(2, "queued", tasks: #"["lyrics"]"#),
                          Self.oldRecord(3, "submitted", tasks: #"["lyrics"]"#),
                          Self.oldRecord(4, "imported", tasks: #"["lyrics"]"#),
                          Self.oldRecord(5, "queued", tasks: #"["instrumental","something-new"]"#)].joined(separator: ",") + "]"
        let jobs = try JSONDecoder().decode([CloudJobRecord].self, from: Data(file.utf8))
        #expect(jobs.map(\.tasks) == [[.instrumental], [], [], [], [.instrumental]])
        #expect(jobs.map(\.state) == [.uploaded, .queued, .submitted, .imported, .queued])
        #expect(jobs[0].timings?.totalMs == 19_400)
        // The lyrics-only ones still on their way are stopped; a finished one stays as it is.
        #expect(CloudStartupRecovery.withoutTasks(jobs) == ["job2", "job3"])
        #expect(jobs[3].isFullyImported)
        // Written again and read again: the same list, without the name this version doesn't have.
        let written = try JSONEncoder().encode(jobs)
        #expect(!String(decoding: written, as: UTF8.self).contains("lyrics"))
        #expect(try JSONDecoder().decode([CloudJobRecord].self, from: written) == jobs)
    }

    @Test func noOrdinaryJobIsWithoutTasks() {
        #expect(CloudStartupRecovery.withoutTasks([record(1, .queued), record(2, .running), record(3, .failed)]).isEmpty)
    }

    @Test func recoveringTwiceChangesNothingMore() {
        var jobs = [record(1, .preparing)]
        #expect(CloudStartupRecovery.recover(&jobs, nowMs: 1) == 1)
        #expect(CloudStartupRecovery.recover(&jobs, nowMs: 2) == 0)
    }

    @Test func clearFinishedTakesEveryFinishedJobAndNeverAPendingOne() {
        let jobs = [record(1, .imported), record(2, .failed), record(3, .cancelled), record(4, .expired),
                    record(5, .running), record(6, .queued), record(7, .uploading)]
        #expect(CloudJobClearing.clearable(jobs).map(\.jobKey) == ["job1", "job2", "job3", "job4"])
        #expect(CloudJobClearing.cancellable(jobs).map(\.jobKey) == ["job5", "job6", "job7"])
    }

    @Test func aBatchRowRetriesWhatNeedsTheUserNotWhatTheyCancelled() {
        let jobs = [record(1, .imported), record(2, .failed), record(3, .cancelled), record(4, .expired)]
        #expect(CloudJobClearing.retryable(jobs).map(\.jobKey) == ["job2", "job4"])
    }

    @Test func failureStopsRetryingAfterTheAutomaticAttempts() {
        var r = record(1, .preparing)
        var waits = 0
        // A retryable failure waits on the ladder; the last allowed attempt ends as Failed (Retry is then the person's).
        while r.state != .failed && waits < 20 {
            r.recordFailure("no connection", code: nil, retryable: true, nowMs: 1_000)
            if r.state != .failed { waits += 1 }
        }
        #expect(r.state == .failed)
        #expect(waits == CloudTiming.maxAutomaticAttempts - 1)
        #expect(r.nextAttemptAtMs == nil)
        #expect(r.lastError == "no connection")
    }
}
