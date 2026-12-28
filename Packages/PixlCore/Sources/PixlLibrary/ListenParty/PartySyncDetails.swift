/// How a guest keeps time, as text: for the "Sync details" a listener can open and copy when phones drift apart. The Android
/// app writes the same lines (`SyncDetails`), so that two reports can be laid side by side. No name, no address and no song
/// title.
public struct PartySyncDetails: Sendable {
    public var nowUs: Int64
    /// "iOS 1.2" and the like.
    public var app: String
    public var status: PartyStatus
    public var driftUs: Int64?
    public var startCompensationUs: Int64
    public var starts: Int
    public var gaps: Int
    public var clockBoundUs: Int64?
    public var bestRttUs: Int64?
    public var lastRttUs: Int64?
    /// What plays the song: its type and player.
    public var player: String
    /// How much of the song is on this phone, -1 when that is not known.
    public var fetchedPercent: Int
    /// Music ready after the moment that is heard now.
    public var aheadMs: Int64
    /// What the phone says its own output needs, nil when it is part of the player's position already.
    public var latencyUs: Int64?
    public var nudgeMs: Int
    public var notes: [PartySyncNote]

    public init(nowUs: Int64, app: String, status: PartyStatus, driftUs: Int64?, startCompensationUs: Int64, starts: Int, gaps: Int,
                clockBoundUs: Int64?, bestRttUs: Int64?, lastRttUs: Int64?, player: String, fetchedPercent: Int, aheadMs: Int64,
                latencyUs: Int64?, nudgeMs: Int, notes: [PartySyncNote]) {
        self.nowUs = nowUs
        self.app = app
        self.status = status
        self.driftUs = driftUs
        self.startCompensationUs = startCompensationUs
        self.starts = starts
        self.gaps = gaps
        self.clockBoundUs = clockBoundUs
        self.bestRttUs = bestRttUs
        self.lastRttUs = lastRttUs
        self.player = player
        self.fetchedPercent = fetchedPercent
        self.aheadMs = aheadMs
        self.latencyUs = latencyUs
        self.nudgeMs = nudgeMs
        self.notes = notes
    }

    public var lines: [String] {
        let place = driftUs.map { "off by \(Self.ms($0)) ms" } ?? "finding its place"
        let clock = clockBoundUs.map {
            "Host clock: within \(Self.ms($0)) ms, ping \(Self.ms(bestRttUs ?? 0)) ms at best, \(Self.ms(lastRttUs ?? 0)) ms last"
        } ?? "Host clock: not known yet"
        let here = fetchedPercent < 0 ? "" : "\(fetchedPercent) % here, "
        let output = latencyUs.map { ", output \(Self.ms($0)) ms" } ?? ""
        let slider = nudgeMs == 0 ? "" : ", slider \(nudgeMs) ms"
        return ["Now: \(status.rawValue), \(place)", clock, "Song: \(player), \(here)\(aheadMs / 1_000) s ahead",
                "Starts: \(starts), gaps: \(gaps), start delay \(Self.ms(startCompensationUs)) ms\(output)\(slider)"]
    }

    /// Everything, the last things it did included, newest first.
    public var report: String {
        var out = "Listen Party sync, \(app)\n"
        for line in lines { out += line + "\n" }
        for note in notes.reversed() {
            let ago = (nowUs - note.atUs) / 100_000
            out += "\(ago / 10).\(ago % 10) s ago: \(note.what)"
            if note.driftUs != 0 { out += ", \(Self.ms(note.driftUs)) ms" }
            out += "\n"
        }
        return out
    }

    /// Whole milliseconds, a half away from zero.
    private static func ms(_ us: Int64) -> Int64 { (us < 0 ? us - 500 : us + 500) / 1_000 }
}
