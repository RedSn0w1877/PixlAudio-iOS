import PixlFoundation
import PixlModel
import SwiftUI

/// The full player's progress section (Android `PlayerProgressBarSection` + `EfficientSlider` +
/// `EfficientTimeLabels`; the same seek-hold rules as `PlayerSeekBar`): the track, then position · audio-format
/// chip · duration. Position is never observable state: a `TimelineView` samples `PlaybackStore.clock` at most four
/// times a second while playing (paused: no ticks) and only the `Canvas` and the labels redraw.
///
/// The track is Android's glass-mode scrubber shape (`MediaScrubber`) in the wavy slider's geometry: a 5 pt rounded
/// line, the played part in `onPrimaryContainer`, the rest at 20 %, a 16 pt thumb with a 6 pt gap and a 3 pt stop dot
/// at the end. Drag to scrub (haptic every 5 %), release to seek; tap seeks. The engine reports the seek target as the
/// position the moment a seek is issued, so the thumb needs no "hold" of its own (a hold left the old position on the
/// bar after a restart, and a paused bar never redrew when it expired).
struct PlayerSeekBar: View {
    let song: Song
    let isPlaying: Bool
    /// Whether the section is on screen (the sheet's full player is visible): no ticks otherwise.
    var isActive = true
    let clock: PlaybackClock
    let onSeek: (Int64) -> Void
    var onScrubbingChange: (Bool) -> Void = { _ in }
    /// The track's and labels' colour: the album's light tone on the full-bleed scrim (portrait player); nil =
    /// `onPrimaryContainer`.
    var onBase: Color?

    @Environment(\.playerTheme) private var theme
    @Environment(SettingsStore.self) private var settings
    @Environment(PlaybackStore.self) private var playback
    @Environment(AppEnvironment.self) private var env

    @State private var scrubFraction: Double?
    /// True while a finger is down on the track; unlike `scrubFraction` it resets itself if the system cancels the drag
    /// (a sheet gesture takes over, the view goes away), so a cancelled scrub can't leave the thumb or the sheet's
    /// "scrubbing" flag stuck.
    @GestureState private var isTouching = false
    @State private var hapticStep = -1
    /// What the engine actually plays for this song (FLAC and its rate, or the YouTube stream's bitrate), for the
    /// quality label; nil until the first bytes say.
    @State private var playingFormat: PlayingStreamFormat?

    var body: some View {
        let textColor = onBase ?? theme.onPrimaryContainer
        // Paused, the timeline below doesn't tick. A seek or restart ("start over", previous inside a song) bumps this
        // counter, which re-runs this body once so the bar and the labels show the new position without pressing play.
        let _ = playback.seekRevision
        // Spatial audio's part of the file-info chip ("Spatial Studio on phone"), read here, once per change, and only
        // while the chip shows.
        let spatialInfo = showsFileInfo ? SpatialAudioUI.fileInfo(env.spatial.snapshot.audible) : nil
        TimelineView(.animation(minimumInterval: 0.25, paused: !(isPlaying && isActive) || scrubFraction != nil)) { context in
            let _ = context.date
            let duration = PlayerFormat.displayDuration(reportedMs: clock.durationMs, hintMs: song.duration)
            let progress = displayedFraction(durationMs: duration)
            VStack(spacing: 0) {
                track(progress: progress, color: textColor)
                    .padding(.vertical, 8)
                labels(positionMs: Int64((progress * Double(max(duration, 1))).rounded()), durationMs: duration,
                       color: textColor, spatialInfo: spatialInfo)
            }
            .frame(minHeight: 70, alignment: .top)
        }
        .onChange(of: song.id) { _, _ in
            scrubFraction = nil
        }
        .task(id: song.id) { await followPlayingFormat() }
        .onChange(of: isTouching) { _, touching in
            guard !touching, scrubFraction != nil else { return }
            scrubFraction = nil
            onScrubbingChange(false)
        }
        .pixlHaptic(.selection, trigger: hapticStep)
        .longRunning("player.seekBar (4 Hz timeline)", active: isPlaying && isActive)
    }

    private func displayedFraction(durationMs: Int64) -> Double {
        if let scrubFraction { return scrubFraction }
        return PlaybackProgress.fraction(positionMs: clock.positionMs, durationMs: durationMs)
    }

    // MARK: Track

    private func track(progress: Double, color: Color) -> some View {
        Canvas { context, size in
            let stroke: CGFloat = 5
            let thumbRadius: CGFloat = scrubFraction == nil ? 8 : 9
            let gap: CGFloat = 6
            let midY = size.height / 2
            let usable = max(size.width - thumbRadius * 2, 1)
            let thumbX = thumbRadius + usable * progress
            let start = thumbRadius - stroke / 2
            let end = size.width - thumbRadius + stroke / 2
            if thumbX - thumbRadius - gap > start {
                var played = Path()
                played.move(to: CGPoint(x: start, y: midY))
                played.addLine(to: CGPoint(x: thumbX - thumbRadius - gap, y: midY))
                context.stroke(played, with: .color(color), style: StrokeStyle(lineWidth: stroke, lineCap: .round))
            }
            if thumbX + thumbRadius + gap < end {
                var rest = Path()
                rest.move(to: CGPoint(x: thumbX + thumbRadius + gap, y: midY))
                rest.addLine(to: CGPoint(x: end, y: midY))
                context.stroke(rest, with: .color(color.opacity(0.2)),
                               style: StrokeStyle(lineWidth: stroke, lineCap: .round))
            }
            // Stop indicator (3 pt dot at the end of the track).
            let stop = CGRect(x: end - stroke / 2 - 1.5, y: midY - 1.5, width: 3, height: 3)
            context.fill(Path(ellipseIn: stop), with: .color(color))
            let thumb = CGRect(x: thumbX - thumbRadius, y: midY - thumbRadius, width: thumbRadius * 2,
                               height: thumbRadius * 2)
            context.fill(Path(ellipseIn: thumb), with: .color(color))
        }
        .frame(height: 24)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { trackWidth = $0 }
        .contentShape(.rect)
        .gesture(scrubGesture)
        .accessibilityElement()
        .accessibilityLabel("Playback position")
        .accessibilityValue(PlayerFormat.duration(Int64(progress * Double(max(song.duration, 1)))))
        .accessibilityAdjustableAction { direction in
            let step: Int64 = 10_000
            let position = clock.positionMs
            onSeek(direction == .increment ? position + step : max(position - step, 0))
        }
    }

    private var scrubGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                if scrubFraction == nil { onScrubbingChange(true) }
                let scrubbed = fraction(atX: value.location.x)
                scrubFraction = scrubbed
                let step = Int(scrubbed * 20)
                if step != hapticStep { hapticStep = step }
            }
            .onEnded { value in
                let target = fraction(atX: value.location.x)
                let duration = PlayerFormat.displayDuration(reportedMs: clock.durationMs, hintMs: song.duration)
                scrubFraction = nil
                onScrubbingChange(false)
                onSeek(Int64((target * Double(max(duration, 1))).rounded()))
            }
    }

    @State private var trackWidth: CGFloat = 1

    /// The thumb's centre travels between the two thumb radii.
    private func fraction(atX x: CGFloat) -> Double {
        let usable = max(trackWidth - 16, 1)
        return Double(min(max((x - 8) / usable, 0), 1))
    }

    // MARK: Labels

    /// Reads what plays for this song once its first bytes are in: a look a second for 15 s (the source can still
    /// change early, SpotiFLAC turned down for YouTube), then nothing. No ticking otherwise.
    private func followPlayingFormat() async {
        playingFormat = nil
        let cache = env.youtube.cache, opus = env.youtube.opus
        for _ in 0..<15 {
            guard !Task.isCancelled else { return }
            if let videoId = PlayingStreamFormat.currentVideoId(engine: env.playbackServices?.engine),
               let format = await PlayingStreamFormat.of(videoId: videoId, cache: cache, opus: opus),
               format != playingFormat {
                playingFormat = format
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// "Show player file info" (Settings › Appearance › Advanced) counts only in developer mode.
    private var showsFileInfo: Bool {
        settings.appearance.fullPlayerShowFileInfo && settings.experimental.developerMode
    }

    private func labels(positionMs: Int64, durationMs: Int64, color: Color, spatialInfo: String?) -> some View {
        ZStack {
            HStack {
                Text(PlayerFormat.duration(positionMs / 1000 * 1000))
                Spacer()
                Text(PlayerFormat.duration(durationMs))
            }
            .pixlFont(.custom(size: 12, weight: .semibold, lineHeight: 16, tracking: 0.4))
            .monospacedDigit()
            .foregroundStyle(color)
            // "Show player file info" (Settings › Appearance › Advanced) counts only in developer mode: the format
            // text (codec, bitrate, sample rate) is not for everyone. While Spatial audio is audible it ends with what
            // plays ("• Spatial Studio on phone", "• Spatial Studio cloud render"), as on Android.
            // The quality tier ("Pro", "Studio Pro", "High") is for everyone; the format details (rate, codec, Spatial)
            // stay behind "Show player file info" in developer mode (Hoa, 2026-11-11).
            if let label = showsFileInfo
                ? PlayerFormat.audioMetaLabel(song: song, playing: playingFormat)
                : PlayerFormat.qualityTierLabel(song: song, playing: playingFormat) {
                Text(spatialInfo.map { label + " \u{2022} " + $0 } ?? label)
                    .pixlFont(.custom(size: 11, weight: .medium, lineHeight: 16, tracking: 0.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(color.opacity(0.96))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    // Android's Material `Surface` (FullPlayerContent.kt:2090-2096) as clear glass over the player's
                    // background (decision 10), not interactive. Re-applied with the same values on each ≤ 4 Hz tick,
                    // which changes nothing; hoist it out of the TimelineView if a hitch ever shows.
                    .glassEffect(Glass.clear.tint(color.opacity(0.14)), in: Capsule())
                    .padding(.horizontal, 48)
            }
        }
    }
}

/// Number and label formatting shared by the player screens (Android `formatDuration`, `AudioMetaUtils`).
nonisolated enum PlayerFormat {
    /// Android `formatDuration`: "mm:ss", or "hh:mm:ss" from an hour.
    static func duration(_ milliseconds: Int64) -> String {
        guard milliseconds > 0 else { return "00:00" }
        let total = Int(milliseconds / 1000)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%02ld:%02ld:%02ld", hours, minutes, seconds)
        }
        return String(format: "%02ld:%02ld", minutes, seconds)
    }

    /// The duration the progress section shows: the player's when it agrees with the library's (±1.5 s), else the
    /// shorter of the two (Android `displayDurationValue`).
    static func displayDuration(reportedMs: Int64, hintMs: Int64) -> Int64 {
        PlaybackProgress.displayDuration(reportedMs: reportedMs, hintMs: hintMs)
    }

    /// Android `streamQualityTierLabel`: the tier the playing stream falls into. FLAC is Pro up to 48 kHz and Studio Pro
    /// above; anything else goes by its bitrate. Nil when neither tells.
    static func qualityTier(mimeType: String?, bitrateKbps: Int?, sampleRate: Int?) -> String? {
        if format(mimeType: mimeType) == "flac" {
            return (sampleRate ?? 0) > 48_000 ? "Studio Pro" : "Pro"
        }
        guard let bitrateKbps else { return nil }
        switch bitrateKbps {
        case ...96: return "Low"
        case ...160: return "Medium"
        default: return "High"
        }
    }

    /// Android `AudioMetaUtils.mimeTypeToFormat` ("-" when unknown).
    static func format(mimeType: String?) -> String {
        guard let raw = mimeType?.trimmingCharacters(in: .whitespaces).lowercased(), !raw.isEmpty else { return "-" }
        let mime = raw.split(separator: ";").first.map(String.init) ?? raw
        switch mime {
        case "audio/mpeg", "audio/mp3", "audio/x-mp3", "audio/mpeg3": return "mp3"
        case "audio/flac", "audio/x-flac": return "flac"
        case "audio/wav", "audio/x-wav", "audio/wave", "audio/vnd.wave": return "wav"
        case "audio/ogg", "application/ogg", "audio/vorbis", "audio/x-vorbis": return "ogg"
        case "audio/opus", "audio/x-opus": return "opus"
        case "audio/mp4", "audio/m4a", "audio/x-m4a", "audio/mp4a-latm": return "m4a"
        case "audio/aac", "audio/aacp": return "aac"
        case "audio/amr", "audio/amr-wb", "audio/3gpp": return "amr"
        case "audio/alac", "audio/x-alac": return "alac"
        case "audio/aiff", "audio/x-aiff", "audio/aif", "audio/x-aifc": return "aiff"
        case "audio/x-ms-wma", "audio/wma": return "wma"
        default:
            return mime.hasPrefix("audio/") ? String(mime.dropFirst("audio/".count)) : "-"
        }
    }

    /// Android `formatAudioMetaLabel`: "48.0 kHz • Medium • OPUS" (`fallbackTier`, the configured quality's YouTube tier,
    /// when neither the format nor the bitrate tells).
    /// `playing`: what the engine actually plays (a streamed song's library entry says nothing about its format);
    /// the song's own fields otherwise (a local or downloaded file).
    static func audioMetaLabel(song: Song, playing: PlayingStreamFormat? = nil,
                               fallbackTier: String = StreamingAudioQuality.current().youTubeLabel) -> String? {
        let mimeType = playing?.mimeType ?? song.mimeType
        let sampleRate = playing?.sampleRate ?? song.sampleRate
        var parts: [String] = []
        if let rate = sampleRate, rate > 0 {
            parts.append(String(format: "%.1f kHz", locale: Locale(identifier: "en_US"), Double(rate) / 1000))
        }
        let tier = qualityTier(mimeType: mimeType,
                               bitrateKbps: playing?.bitrateKbps ?? song.bitrate.flatMap { $0 > 0 ? $0 / 1000 : nil },
                               sampleRate: sampleRate) ?? fallbackTier
        let format = format(mimeType: mimeType)
        parts.append(format == "-" ? tier : "\(tier) \u{2022} \(format.uppercased())")
        return parts.joined(separator: " \u{2022} ")
    }

    /// The tier alone ("Pro", "Studio Pro", "High", …), shown to everyone: what plays, never a guess from the setting
    /// (nil until a streamed song's first bytes say).
    static func qualityTierLabel(song: Song, playing: PlayingStreamFormat?) -> String? {
        if let playing {
            return qualityTier(mimeType: playing.mimeType, bitrateKbps: playing.bitrateKbps, sampleRate: playing.sampleRate)
        }
        return qualityTier(mimeType: song.mimeType, bitrateKbps: song.bitrate.flatMap { $0 > 0 ? $0 / 1000 : nil },
                           sampleRate: song.sampleRate)
    }
}
