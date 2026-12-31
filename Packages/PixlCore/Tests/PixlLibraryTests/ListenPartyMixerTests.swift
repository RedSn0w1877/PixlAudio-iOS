import Foundation
import Testing
@testable import PixlLibrary

/// The guest's own player, sample by sample: what it hands to the speaker is what belongs there at that moment, and a
/// correction never leaves a hole.
@Suite("Listen Party: the guest's mixer")
struct ListenPartyMixerTests {
    private static let rate = 48_000.0

    /// A slow sine, so a wrong place shows as a wrong value and a hole as a step.
    private static func value(_ frame: Double) -> Float { Float(0.5 * sin(frame * 2 * .pi * 100 / rate)) }

    /// A song decoded up to `to`; `ends`: that is all of it.
    private func reel(from: Int64 = 0, to: Int64, ends: Bool = false, value: (Double) -> Float = Self.value) -> PartyReel {
        let reel = PartyReel(capacityBits: 19)
        reel.restart(at: from)
        fill(reel, to: to, value: value)
        if ends { reel.finish() }
        return reel
    }

    private func fill(_ reel: PartyReel, to: Int64, keepFrom: Int64 = .max, value: (Double) -> Float = Self.value) {
        var at = reel.window.to
        while at < to {
            let frames = Int(min(4_096, to - at))
            var chunk = [Float](repeating: 0, count: 2 * frames)
            for i in 0..<frames {
                chunk[2 * i] = value(Double(at) + Double(i))
                chunk[2 * i + 1] = -chunk[2 * i]
            }
            let took = reel.append(chunk, frames: frames, keepFrom: keepFrom)
            if took == 0 { return }
            at += Int64(took)
        }
    }

    /// Renders `buffers` of 512 frames and keeps what was heard.
    private struct Speaker {
        var nowUs: Int64 = 1_000_000
        var heard: [Float] = []
        var atUs: [Int64] = []

        mutating func play(_ mixer: PartyMixer, buffers: Int) {
            var left = [Float](repeating: 9, count: 512), right = left
            for _ in 0..<buffers {
                mixer.render(left: &left, right: &right, frames: 512, heardAtUs: nowUs)
                for i in 0..<512 {
                    heard.append(left[i])
                    #expect(right[i] == -left[i])
                    atUs.append(nowUs + Int64(Double(i) * 1_000_000 / 48_000))
                }
                nowUs = 1_000_000 + Int64(Double(heard.count) * 1_000_000 / 48_000)
            }
        }

        func biggestStep(from: Int = 0) -> Float {
            zip(heard[from...], heard[(from + 1)...]).map { abs($0 - $1) }.max() ?? 0
        }
    }

    /// The most a 100 Hz sine at half volume moves from one sample to the next, with room for a fade on top.
    private static let smooth: Float = 0.5 * 2 * .pi * 100 / 48_000 * 1.5 + 0.004

    @Test func everySampleIsHeardWhenItsMomentComes() {
        let mixer = PartyMixer()
        mixer.load(reel(to: 480_000), id: 1, posUs: 0)
        #expect(!mixer.report.isSounding)
        mixer.start(PartyLocalLine(posUs: 2_000_000, atUs: 1_000_000, ratePpm: 1_000_000))
        var speaker = Speaker()
        speaker.play(mixer, buffers: 100)
        var worst: Float = 0
        for i in 1_000..<speaker.heard.count {
            let frame = 96_000 + Double(i)
            worst = max(worst, abs(speaker.heard[i] - Self.value(frame)))
        }
        #expect(worst < 0.001, "off by \(worst)")
        #expect(speaker.biggestStep() < Self.smooth)
        let report = mixer.report
        #expect(report.isSounding && report.id == 1 && report.dryRuns == 0)
        #expect(abs(report.position(at: speaker.nowUs) - (2_000_000 + speaker.nowUs - 1_000_000)) < 50)
    }

    @Test func aJumpIsACrossFadeAndNotAHole() {
        let mixer = PartyMixer()
        mixer.load(reel(to: 480_000), id: 1, posUs: 0)
        mixer.start(PartyLocalLine(posUs: 0, atUs: 1_000_000, ratePpm: 1_000_000))
        var speaker = Speaker()
        speaker.play(mixer, buffers: 50)
        for jump in [300_000, -400_000, 70_000] as [Int64] {
            let before = speaker.heard.count
            mixer.start(PartyLocalLine(posUs: mixer.report.position(at: speaker.nowUs) + jump, atUs: speaker.nowUs, ratePpm: 1_000_000))
            speaker.play(mixer, buffers: 40)
            #expect(speaker.biggestStep(from: before - 1) < Self.smooth, "a jump of \(jump) µs clicks")
            // Never near silent for longer than the sine itself is.
            var quiet = 0, longest = 0
            for sample in speaker.heard[before...] {
                quiet = abs(sample) < 0.05 ? quiet + 1 : 0
                longest = max(longest, quiet)
            }
            #expect(longest < 48 * 6, "\(longest) quiet samples")
        }
        #expect(mixer.report.jumps == 4)
        #expect(mixer.report.dryRuns == 0)
    }

    @Test func aChangeOfSpeedIsSmoothAndGoesTheRightWay() {
        let mixer = PartyMixer()
        mixer.load(reel(to: 480_000), id: 1, posUs: 0)
        mixer.start(PartyLocalLine(posUs: 0, atUs: 1_000_000, ratePpm: 1_000_000))
        var speaker = Speaker()
        speaker.play(mixer, buffers: 20)
        mixer.setRate(ppm: 1_010_000)
        speaker.play(mixer, buffers: 188)
        mixer.setRate(ppm: 1_000_000)
        speaker.play(mixer, buffers: 20)
        #expect(speaker.biggestStep() < Self.smooth)
        // About two seconds at one percent.
        let ahead = mixer.report.position(at: speaker.nowUs) - (speaker.nowUs - 1_000_000)
        #expect((19_000...21_000).contains(ahead), "\(ahead)")
    }

    @Test func runningDryFindsItsOwnWayBack() {
        let mixer = PartyMixer()
        let song = reel(to: 60_000)
        mixer.load(song, id: 1, posUs: 0)
        mixer.start(PartyLocalLine(posUs: 0, atUs: 1_000_000, ratePpm: 1_000_000))
        var speaker = Speaker()
        speaker.play(mixer, buffers: 200)
        #expect(!mixer.report.isSounding)
        #expect(mixer.report.dryRuns == 1)
        #expect(speaker.biggestStep() < 0.02, "it goes quiet without a click")
        #expect(mixer.wantedFrame(1, nowUs: speaker.nowUs).map { abs(Double($0) - Double(speaker.heard.count)) < 100 } == true)
        // A little is not enough to go on; half a second is.
        fill(song, to: Int64(speaker.heard.count) + 9_000, keepFrom: 0)
        speaker.play(mixer, buffers: 4)
        #expect(!mixer.report.isSounding)
        fill(song, to: Int64(speaker.heard.count) + 96_000, keepFrom: 0)
        let back = speaker.heard.count
        speaker.play(mixer, buffers: 20)
        #expect(mixer.report.isSounding)
        let i = back + 5_000
        #expect(abs(speaker.heard[i] - Self.value(Double(i))) < 0.01, "right where the party is by now")
    }

    @Test func theNextSongFollowsWithoutAGap() {
        let mixer = PartyMixer()
        // The second song goes on with the same sine: any gap or missing sample would show.
        mixer.load(reel(to: 48_000, ends: true), id: 1, posUs: 0)
        mixer.follow(reel(to: 96_000) { Self.value($0 + 48_000) }, id: 2)
        mixer.start(PartyLocalLine(posUs: 0, atUs: 1_000_000, ratePpm: 1_000_000))
        var speaker = Speaker()
        speaker.play(mixer, buffers: 150)
        #expect(speaker.biggestStep() < Self.smooth)
        let report = mixer.report
        #expect(report.id == 2 && report.isSounding)
        #expect(abs(report.position(at: speaker.nowUs) - (speaker.nowUs - 2_000_000)) < 100)
        // And a song with nothing after it just ends.
        mixer.load(reel(to: 24_000, ends: true), id: 3, posUs: 0)
        mixer.start(PartyLocalLine(posUs: 0, atUs: speaker.nowUs, ratePpm: 1_000_000))
        speaker.play(mixer, buffers: 100)
        #expect(!mixer.report.isSounding)
        #expect(mixer.report.position(at: 0) == 500_000)
        #expect(mixer.report.dryRuns == 0)
    }

    @Test func pauseSkipAndMute() {
        let mixer = PartyMixer()
        mixer.load(reel(to: 200_000), id: 1, posUs: 0)
        mixer.start(PartyLocalLine(posUs: 0, atUs: 1_000_000, ratePpm: 1_000_000))
        var speaker = Speaker()
        speaker.play(mixer, buffers: 20)
        mixer.setAudible(false)
        speaker.play(mixer, buffers: 20)
        #expect(speaker.heard.suffix(5_000).allSatisfy { $0 == 0 })
        #expect(mixer.report.isSounding, "muted is not stopped")
        mixer.setAudible(true)
        speaker.play(mixer, buffers: 20)
        mixer.pause(at: 1_500_000)
        #expect(!mixer.report.isSounding)
        speaker.play(mixer, buffers: 20)
        #expect(speaker.heard.suffix(5_000).allSatisfy { $0 == 0 })
        #expect(speaker.biggestStep() < Self.smooth)
        #expect(mixer.report.position(at: speaker.nowUs) == 1_500_000)
        #expect(!mixer.skip())
        mixer.follow(reel(to: 100_000), id: 2)
        #expect(mixer.wantedFrame(2, nowUs: 0) == 0)
        #expect(mixer.skip())
        #expect(mixer.report.id == 2)
        #expect(mixer.wantedFrame(1, nowUs: 0) == nil)
    }

    @Test func theReelKeepsWhatIsStillWanted() {
        let reel = PartyReel(capacityBits: 10)
        let chunk = [Float](repeating: 1, count: 2 * 700)
        #expect(reel.append(chunk, frames: 700, keepFrom: 0) == 700)
        #expect(reel.append(chunk, frames: 700, keepFrom: 0) == 324, "full: nothing wanted is overwritten")
        #expect(reel.append(chunk, frames: 700, keepFrom: 0) == 0)
        #expect(reel.append(chunk, frames: 700, keepFrom: 500) == 500)
        #expect(reel.window == PartyReel.Window(from: 500, to: 1_524, end: nil))
        reel.finish()
        #expect(reel.window.end == 1_524)
        reel.restart(at: 9_000)
        #expect(reel.window == PartyReel.Window(from: 9_000, to: 9_000, end: nil))
    }
}
