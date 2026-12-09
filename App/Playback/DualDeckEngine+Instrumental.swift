import AVFoundation
import CoreMedia
import Foundation
import PixlAudioCore
import PixlModel

/// Stage 14: switching the current song between its own audio and a rendered instrumental, in sync, through the idle
/// deck — the dual-deck counterpart of Android's `InstrumentalCrossfadeController` shadow player. The other audio is
/// loaded on the idle deck at a point just ahead of the playhead, prerolled, and started on the host clock at the
/// exact moment the playing deck reaches that point; both taps then run a linear crossfade from their own media
/// times (700 ms, or whatever the caller's placement asks for) and the decks swap. The queue entry stays the same, so
/// the queue, Now Playing and lyrics never notice.
///
/// A caller can place the swap (`SwitchPlacement`): Sing starts it at the next quiet moment between sung words, with a
/// fade that fits the gap. A seek while the other audio loads, a song-to-song transition about to begin, or an
/// instrumental that is not the same length as the song ends the attempt instead of playing it out of place.
extension DualDeckEngine {
    /// How a `switchCurrentAudio` ended.
    nonisolated enum SwitchOutcome: Equatable, Sendable {
        /// The other audio plays now (or, paused, will when playback resumes).
        case switched
        /// Nothing was loaded, the other audio could not be opened, playback paused or moved on, or a transition of the
        /// song's own was too close.
        case failed
        /// The playhead was moved (a seek) while the switch was being prepared, so its place no longer holds.
        case abortedBySeek
        /// `requireAligned`: the other audio is not the same length as the song, so it would not line up.
        case misaligned
    }

    /// Where the swap starts, asked once the other audio is loaded and the earliest start is known: gets that earliest
    /// media second of the current audio and answers the second to start at (never before it) and the fade length in
    /// seconds (clamped to 0.3…0.7).
    typealias SwitchPlacement = @MainActor (_ earliestSeconds: Double) -> (startSeconds: Double, fadeSeconds: Double)

    /// Android `DEFAULT_CROSSFADE_MS`; also the longest fade a placement may ask for.
    static let instrumentalCrossfadeMs = 700
    /// The shortest fade a placement may ask for (a word gap can be that short).
    static let instrumentalMinCrossfadeMs = 300
    /// How far apart the song's and the other audio's lengths may be for `requireAligned` (seconds).
    static let instrumentalAlignmentToleranceSeconds = 0.05
    /// How far ahead of the playhead the switch lands (covers loading + preroll).
    private static let switchLeadSeconds = 0.5
    /// The earliest start offered to a placement, ahead of the playhead. Never under 0.4 s: the outgoing tap renders
    /// ahead of the playhead, and a start closer than that would begin its fade where the tap already is, not at the
    /// start the incoming fade uses.
    private static let placedLeadSeconds = 0.45
    /// A switch that would end this close (seconds) before the song's own planned transition is not made.
    private static let switchClearanceSeconds = 1.0
    /// A playhead that went back further than this since the switch began was moved.
    private static let backwardSeekSeconds = 0.25
    /// How long a switch waits for one still in flight before it gives up.
    private static let switchQueueWaitMs = 6000
    /// The furthest the outgoing tap is believed to render ahead of the playhead (AirPlay buffers about 2 s).
    static let maxTapLeadSeconds = 3.0
    /// Room left between what the outgoing tap has rendered and the start: the tap may render one more buffer (about
    /// 0.1 s) between the check and the curve being published.
    private static let tapBufferMarginSeconds = 0.12

    /// The fade a switch may run and the rule it adds. Sing's switches keep their 300–700 ms; Spatial audio's
    /// renditions fade for about 250 ms and may ask for time left (spec 6.3).
    struct SwitchStyle {
        /// The shortest fade a placement may ask for.
        var minFadeSeconds: Double
        /// The longest, and the fade without a placement.
        var maxFadeSeconds: Double
        /// The switch is not made when less of the song than this is left where it would start (0: no rule).
        var minimumSecondsLeft: Double = 0

        static let sing = SwitchStyle(minFadeSeconds: Double(DualDeckEngine.instrumentalMinCrossfadeMs) / 1000,
                                      maxFadeSeconds: Double(DualDeckEngine.instrumentalCrossfadeMs) / 1000)

        /// Spatial audio: a short linear crossfade (`SpatialRenditionRules.switchFadeSeconds`).
        static func rendition(minimumSecondsLeft: Double) -> SwitchStyle {
            SwitchStyle(minFadeSeconds: SpatialRenditionRules.switchFadeSeconds,
                        maxFadeSeconds: SpatialRenditionRules.switchFadeSeconds, minimumSecondsLeft: minimumSecondsLeft)
        }
    }

    /// Plays `url` (an instrumental) for the current entry, or its own audio again when `url` is nil. Returns false
    /// when nothing is loaded or the other audio can't be opened.
    @discardableResult
    func switchCurrentAudio(to url: URL?) async -> Bool {
        await switchCurrentAudio(to: url, placement: nil, requireAligned: false) == .switched
    }

    /// `switchCurrentAudio(to:)`, with the swap placed by `placement` (nil: as soon as the other audio is ready) and
    /// the outcome told. With `requireAligned` the other audio must be as long as the song (within 50 ms) or nothing is
    /// switched. Whatever the outcome other than `.switched`, the song plays on and its own plan for what comes next
    /// is made again.
    func switchCurrentAudio(to url: URL?, placement: SwitchPlacement?, requireAligned: Bool = false) async -> SwitchOutcome {
        await switchAudio(to: .file(url), placement: placement, requireAligned: requireAligned, style: .sing)
    }

    /// Sing's preview piece: plays `url` — a stretch of the instrumental that starts `offsetSeconds` into the song — in
    /// place of the current audio, at the same position (the clip's own time is the song's minus the offset). The clip
    /// goes on the idle deck inside a composition as long as the song (`DeckItemFactory.makeClipItem`), so the placed
    /// crossfade, seeks, the lyrics clock and the way back work as for a whole instrumental. Outside the clip that item
    /// is silent: the caller goes back before the clip runs out, or as soon as a seek leaves it.
    func switchCurrentAudio(toClip url: URL, offsetSeconds: Double, placement: SwitchPlacement?) async -> SwitchOutcome {
        await switchAudio(to: .clip(url, offsetSeconds: offsetSeconds), placement: placement, requireAligned: false,
                          style: .sing)
    }

    /// Spatial audio's switch (spec 6.3): plays another rendition of the current entry — its local spatial render, or
    /// its own audio again — through the same in-sync swap as Sing's: the other audio is prerolled muted on the idle
    /// deck, lined up by media time (a render may have another sample rate than the stream), and crossfaded linearly
    /// for about 250 ms where `placement` says (a quiet moment, or as soon as it is ready). With `minimumSecondsLeft`
    /// nothing is switched when less of the song than that would be left at the start. Sing's own switches are not
    /// affected.
    func switchCurrentRendition(to rendition: DeckItemFactory.Rendition, placement: SwitchPlacement?,
                                minimumSecondsLeft: Double, requireAligned: Bool) async -> SwitchOutcome {
        await switchAudio(to: .rendition(rendition), placement: placement, requireAligned: requireAligned,
                          style: .rendition(minimumSecondsLeft: minimumSecondsLeft))
    }

    /// What a switch plays.
    private enum SwitchSource {
        /// A whole file for the entry (an instrumental), or its own audio when nil.
        case file(URL?)
        /// A preview piece starting this far into the song.
        case clip(URL, offsetSeconds: Double)
        /// Spatial audio's renditions of the song.
        case rendition(DeckItemFactory.Rendition)
    }

    private func switchAudio(to source: SwitchSource, placement: SwitchPlacement?, requireAligned: Bool,
                             style: SwitchStyle) async -> SwitchOutcome {
        // One switch at a time. Two in flight (Sing's and Spatial audio's, or two taps) loaded the idle deck over each
        // other, and the first to finish could start the OTHER one's audio there while its own was dropped.
        var queuedMs = 0
        while audioSwitchInFlight {
            guard queuedMs < Self.switchQueueWaitMs else { return .failed }
            try? await Task.sleep(for: .milliseconds(20))
            queuedMs += 20
        }
        audioSwitchInFlight = true
        defer { audioSwitchInFlight = false }
        return await performSwitch(to: source, placement: placement, requireAligned: requireAligned, style: style)
    }

    /// The outgoing audio is already rendered up to this media time: its tap runs ahead of the playhead (further on
    /// Bluetooth and AirPlay), and what it has rendered plays at the gain it had then. A processed time behind the
    /// playhead or implausibly far ahead of it (left over from before a seek) counts as the playhead.
    func renderedUpTo(_ item: DeckItem) -> Double {
        let position = item.positionSeconds
        let processed = item.tap.processedMediaTime.load()
        guard processed > position, processed - position <= Self.maxTapLeadSeconds * Double(max(rate, 0.1)) else {
            return position
        }
        return processed
    }

    private func performSwitch(to source: SwitchSource, placement: SwitchPlacement?, requireAligned: Bool,
                               style: SwitchStyle) async -> SwitchOutcome {
        guard let outgoing = activeItem else { return .failed }
        let seekGeneration = outgoing.seekGeneration
        let startedAt = outgoing.positionSeconds
        // The song's own transition (a crossfade, or the gapless hand-over at the end) is cancelled below; where it
        // was planned tells whether a swap fits before it.
        let plannedPointMs = plannedTransition?.transitionPointMs
        let defaultFadeSeconds = style.maxFadeSeconds
        func transitionTooClose(start: Double, fade: Double) -> Bool {
            guard let plannedPointMs else { return false }
            return Double(plannedPointMs) / 1000 < start + fade + Self.switchClearanceSeconds
        }
        /// The style's time-left rule at a start (media time).
        func tooLittleLeft(start: Double) -> Bool {
            style.minimumSecondsLeft > 0
                && !SpatialRenditionRules.leavesEnough(durationSeconds: outgoing.durationSeconds, startSeconds: start,
                                                       minimum: style.minimumSecondsLeft)
        }
        if transitionTooClose(start: startedAt + Self.switchLeadSeconds * Double(rate), fade: defaultFadeSeconds)
            || tooLittleLeft(start: startedAt + Self.switchLeadSeconds * Double(rate)) {
            return .failed
        }
        finishFadeNow()
        cancelCrossfadePlan()

        /// Every way out but the swap: the other audio is dropped and the plan that was cancelled is made again.
        func leave(_ outcome: SwitchOutcome, _ incoming: DeckItem? = nil, on deck: Deck? = nil) -> SwitchOutcome {
            if let incoming {
                deck?.remove(incoming)
                factory.discard(incoming)
            }
            if activeItem === outgoing { scheduleNext() }
            return outcome
        }
        /// A seek since the switch began, or the playhead going back: the place it was planned for is gone.
        func playheadMoved() -> Bool {
            outgoing.seekGeneration != seekGeneration || outgoing.positionSeconds < startedAt - Self.backwardSeekSeconds
        }
        func clampedFade(_ seconds: Double) -> Double {
            Swift.min(Swift.max(seconds, style.minFadeSeconds), defaultFadeSeconds)
        }

        let incoming: DeckItem
        do {
            switch source {
            case .file(let url):
                incoming = try await factory.makeItem(for: outgoing.entry, overrideURL: url)
            case .clip(let url, let offsetSeconds):
                incoming = try await factory.makeClipItem(for: outgoing.entry, clipURL: url, offsetSeconds: offsetSeconds,
                                                          songSeconds: outgoing.durationSeconds)
            case .rendition(let rendition):
                incoming = try await factory.makeItem(for: outgoing.entry, rendition: rendition)
            }
        } catch {
            return leave(.failed)
        }
        guard activeItem === outgoing, fade == nil else {
            factory.discard(incoming)
            return .failed
        }
        if playheadMoved() { return leave(.abortedBySeek, incoming) }
        if requireAligned,
           abs(incoming.assetDurationSeconds - outgoing.assetDurationSeconds) > Self.instrumentalAlignmentToleranceSeconds {
            return leave(.misaligned, incoming)
        }
        prepareReplayGain(incoming)
        let deck = idle
        /// The other audio is silent on the idle deck until the swap starts, from before anything of it is rendered: a
        /// preroll renders its first buffers ahead of the start, and without its curve in place those played at full
        /// gain over the song from the very first moment of the swap.
        func holdSilent(until start: Double, fade: Double) {
            incoming.tap.ramp.publish(CrossfadeRamp(role: .incoming, curve: .linear, startTime: start, duration: fade,
                                                    scale: 1))
        }
        /// The swap's start, `lead` (media seconds at speed 1) past what the outgoing tap has already rendered, not
        /// past the playhead: those rendered buffers keep the gain they had, so a start before their end played both
        /// audios at full gain until the outgoing curve could begin.
        func ahead(by lead: Double) -> Double { renderedUpTo(outgoing) + lead * Double(rate) }
        var target = ahead(by: Self.switchLeadSeconds)
        holdSilent(until: target, fade: defaultFadeSeconds)
        deck.load(incoming, at: target)
        guard await waitUntilReady(incoming, on: deck, while: outgoing) else { return leave(.failed, incoming, on: deck) }
        if playheadMoved() { return leave(.abortedBySeek, incoming, on: deck) }

        if !playWhenReady {
            // Paused: a silent swap at the current position, the other audio at full gain.
            incoming.tap.ramp.publish(nil)
            deck.seek(to: outgoing.positionSeconds)
            let previous = active
            active = deck
            activeItem = incoming
            discard(previous.removeAll())
            onTimingChanged?()
            scheduleNext()
            return .switched
        }

        // Where the swap starts: ahead of what is rendered by what loading and preroll need, and where the placement
        // says.
        var fadeSeconds = defaultFadeSeconds
        var replans = 0
        if let placement {
            let earliest = ahead(by: Self.placedLeadSeconds)
            let placed = placement(earliest)
            if playheadMoved() { return leave(.abortedBySeek, incoming, on: deck) }
            let planned = Swift.max(placed.startSeconds, earliest)
            fadeSeconds = clampedFade(placed.fadeSeconds)
            holdSilent(until: planned, fade: fadeSeconds)
            if abs(planned - target) > 0.02 {
                target = planned
                deck.seek(to: target)
                guard await waitUntilReady(incoming, on: deck, while: outgoing) else {
                    return leave(.failed, incoming, on: deck)
                }
                if playheadMoved() { return leave(.abortedBySeek, incoming, on: deck) }
            }
        }
        if transitionTooClose(start: target, fade: fadeSeconds) { return leave(.failed, incoming, on: deck) }

        // Preroll, then start exactly when the playing deck reaches `target`.
        var remaining = 0.0
        var startable = false
        for _ in 0..<3 {
            _ = await deck.preroll(rate: rate)
            guard activeItem === outgoing, playWhenReady else { return leave(.failed, incoming, on: deck) }
            if playheadMoved() { return leave(.abortedBySeek, incoming, on: deck) }
            remaining = (target - outgoing.positionSeconds) / Double(max(rate, 0.1))
            startable = remaining > 0.03 && target > renderedUpTo(outgoing) + Self.tapBufferMarginSeconds * Double(rate)
            if startable { break }
            // The playhead (or the outgoing tap's rendering) passed the start while the other audio was loading:
            // choose again (a placement a couple of times, so a word gap is still looked for), then simply as soon
            // as possible.
            let soonest = ahead(by: Self.switchLeadSeconds)
            if let placement, replans < 2 {
                replans += 1
                let placed = placement(ahead(by: Self.placedLeadSeconds))
                if playheadMoved() { return leave(.abortedBySeek, incoming, on: deck) }
                target = Swift.max(placed.startSeconds, soonest)
                fadeSeconds = clampedFade(placed.fadeSeconds)
            } else {
                target = soonest
            }
            holdSilent(until: target, fade: fadeSeconds)
            deck.seek(to: target)
            _ = await waitUntilReady(incoming, on: deck, while: outgoing)
            if transitionTooClose(start: target, fade: fadeSeconds) { return leave(.failed, incoming, on: deck) }
        }
        guard startable, !tooLittleLeft(start: target) else { return leave(.failed, incoming, on: deck) }
        // The idle deck must still hold this switch's audio: whatever else is there is never started in its place.
        guard deck.currentItem === incoming, deck !== active else { return leave(.failed, incoming, on: deck) }
        // Both curves start at `target`: the outgoing tap has rendered nothing past it yet (checked above), so the
        // two gains add up to one all through the fade and the song is silent after it.
        let outgoingStart = max(target, renderedUpTo(outgoing))
        holdSilent(until: target, fade: fadeSeconds)
        outgoing.tap.ramp.publish(CrossfadeRamp(role: .outgoing, curve: .linear, startTime: outgoingStart,
                                                duration: fadeSeconds, scale: 1))
        let hostNow = CMClockGetTime(CMClockGetHostTimeClock())
        deck.start(rate: rate, at: target, atHostTime: CMTimeAdd(hostNow, CMTime(seconds: remaining,
                                                                                preferredTimescale: 1_000_000_000)))
        fade = FadeRun(deck: active, item: outgoing, endMediaTime: outgoingStart + fadeSeconds,
                       swapStartMediaTime: target)
        active = deck
        activeItem = incoming
        startFadeMonitor()
        onTimingChanged?()
        scheduleNext()
        return .switched
    }

    /// A switch whose swap is still waiting for its host-clock start (the outgoing item has not reached it yet).
    var swapAwaitingStart: Bool {
        guard let running = fade, let start = running.swapStartMediaTime else { return false }
        return running.item.positionSeconds < start
    }

    /// Pause or a speed change while a placed swap waits for its host-clock start: the scheduled start is gone (pause)
    /// or would fire now (a new rate on a deck whose rate is already set), and a resume would start the other audio
    /// at once, ahead of the song and on top of it at full gain. Instead the swap is made here, at the song's
    /// position, with the other audio at full gain and the song's deck emptied: one version only, in place.
    func settleSwapAwaitingStart() {
        guard swapAwaitingStart, let running = fade else { return }
        let position = running.item.positionSeconds
        active.pause()
        finishFadeNow()
        active.restoreStallWaiting()
        active.seek(to: position)
        if playWhenReady { active.play(rate: rate) }
        onTimingChanged?()
    }

    /// Waits (≤ 5 s) until `item` is ready on `deck` with its seek applied, while `outgoing` is still current.
    private func waitUntilReady(_ item: DeckItem, on deck: Deck, while outgoing: DeckItem) async -> Bool {
        var waited = 0
        while waited < 5000 {
            if activeItem !== outgoing || item.playerItem.status == .failed { return false }
            if deck.isReadyToPreroll(item), item.pendingSeekSeconds == nil, item.seekTargetSeconds == nil { return true }
            try? await Task.sleep(for: .milliseconds(20))
            waited += 20
        }
        return false
    }
}
