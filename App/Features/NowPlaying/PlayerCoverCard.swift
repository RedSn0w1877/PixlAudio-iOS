import AVFoundation
import PixlFoundation
import PixlModel
import PixlNet
import SwiftUI
import UIKit

/// The landscape full player's cover (Android `PlayerCoverCard` + `FullPlayerHeroGestureArea`, branch `live-canvas`,
/// 2026-12-03; since 2026-12-04 portrait fills the whole player with the cover instead, `PlayerFullBleedCover`):
/// a large rounded card (`PlayerCoverLayout`, 32 pt corners) showing the still cover and, on top of it, the song's
/// animated cover when there is one and it may play. Android's `surfaceContainerHigh` card behind the art is a glass
/// panel here (seen only while the art loads or when a song has none).
///
/// Gestures moved onto the card with the cover: swipe sideways to skip (the card follows the finger at a third,
/// rubber-banded to a quarter of its width, and fades; 64 pt commits, left = next), tap for the album, double-tap to
/// like (heart burst), long press for the song's quick actions, and the same VoiceOver actions. Vertical drags are
/// left to the sheet. The drag lives in this view only, so a frame of it re-renders the card and nothing else.
struct PlayerCoverCard: View {
    let song: Song
    let size: CGFloat
    /// The player is expanded and not covered (lyrics, the sync editor): only then does the video play.
    let videoActive: Bool
    var onAlbumTap: (Song) -> Void
    var onSkip: (_ next: Bool) -> Void
    /// Like / unlike the song; returns whether it is liked now (the heart the burst draws).
    var onToggleLike: (() -> Bool)?

    @Environment(SettingsStore.self) private var settings
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.playerTheme) private var theme
    @State private var dragX: CGFloat = 0
    @State private var releaseX: CGFloat = 0
    @State private var skipCount = 0
    @State private var burstCount = 0
    @State private var burstIsLike = true

    private static let shape = RoundedRectangle(cornerRadius: PlayerCoverLayout.cornerRadius, style: .continuous)
    /// Android `MotionScheme.expressive().defaultSpatialSpec` for the card settling back.
    private static let settle = Animation.spring(response: 0.45, dampingFraction: 0.8)

    var body: some View {
        let offset = CGFloat(PlayerCoverLayout.dragOffset(Double(dragX), width: Double(size)))
        let alpha = PlayerCoverLayout.dragAlpha(offset: Double(offset), width: Double(size))
        ZStack {
            ArtworkView(song: song, size: max(size, 1), cornerRadius: 0)
                .frame(width: size, height: size)
            AnimatedCoverLayer(songId: song.id, active: videoActive)
                .frame(width: size, height: size)
            HeartBurst(trigger: burstCount, isLike: burstIsLike)
        }
        .frame(width: size, height: size)
        .clipShape(Self.shape)
        .glassEffect(Glass.clear.tint(theme.surfaceContainerHigh.opacity(GlassTint.surface)), in: Self.shape)
        .offset(x: offset)
        .opacity(alpha)
        .contentShape(Self.shape)
        .modifier(CardDoubleTap(action: settings.behavior.gesturePlayerArtworkDoubleTapLike && !voiceOver
                                    ? { like() } : nil))
        .onTapGesture { if song.albumId != -1 { onAlbumTap(song) } }
        .modifier(CardSwipe(isEnabled: settings.behavior.gesturePlayerArtworkSwipe && !voiceOver,
                            dragX: $dragX, onRelease: release))
        .songQuickActions(song: song, isEnabled: settings.behavior.gesturePlayerArtworkLongPress)
        .pixlHaptic(.impact(weight: .medium), trigger: skipCount)
        .pixlHaptic(.success, trigger: burstCount)
        .accessibilityElement()
        .accessibilityLabel(song.album)
        .accessibilityHint("Opens the album")
        .accessibilityAddTraits(.isButton)
        .accessibilityActions {
            Button("Next song") { onSkip(true) }
            Button("Previous song") { onSkip(false) }
            if onToggleLike != nil, settings.behavior.gesturePlayerArtworkDoubleTapLike {
                Button("Like or unlike") { like() }
            }
        }
    }

    private func like() {
        guard let onToggleLike else { return }
        burstIsLike = onToggleLike()
        burstCount += 1
    }

    /// Android `horizontalIntentSwipe` with a 64 dp threshold: commit, or settle back.
    private func release(_ dx: CGFloat) {
        withAnimation(Self.settle) { dragX = 0 }
        let direction = PlayerCoverLayout.commitDirection(Double(dx))
        guard direction != 0 else { return }
        skipCount += 1
        onSkip(direction < 0)
    }
}

/// The cover's sideways drag (the shared horizontal pan: it only begins for a clearly sideways finger). Shared with the
/// full-bleed gesture band.
struct CardSwipe: ViewModifier {
    let isEnabled: Bool
    @Binding var dragX: CGFloat
    let onRelease: (CGFloat) -> Void

    func body(content: Content) -> some View {
        content.gesture(HorizontalPanRecognizer(isEnabled: isEnabled, onChange: { dx in
            if dx != 0 { dragX = dx }
        }, onEnd: { _ in }, onRelease: onRelease))
    }
}

/// Double-tap on the card (like / unlike) when the gesture is on; no gesture at all otherwise, so the single tap that
/// opens the album does not wait for a second tap that can never come. Shared with the full-bleed gesture band.
struct CardDoubleTap: ViewModifier {
    let action: (() -> Void)?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let action {
            content.onTapGesture(count: 2, perform: action)
        } else {
            content
        }
    }
}

// MARK: - The animated cover

/// The muted, looping cover video for `songId`, drawn over the still (Android `AnimatedCoverVideo`). It plays only while
/// `active` (player expanded and visible), the app is active (not backgrounded, screen on), the setting isn't Off, and
/// neither Low Power Mode nor Reduce Motion is on. It is invisible until its first frame is ready, then fades in over
/// 0.45 s; on any error it disappears and the still stays. When it stops playing it is released after 15 s; leaving the
/// player releases it at once. Each reason it doesn't play is reported to the controller, so Developer mode can name it
/// (Low Power Mode / Reduce Motion, no first frame after 8 s, the player's error). In the card the video fills it,
/// aspect fill and centred; in the portrait player (`extended`, 2026-12-09) it plays full width at its natural aspect at
/// the top (a tall 3:4 video is W × 4W/3, no crop) with its own blurred continuation (`PlayerFullBleed.video` ramps),
/// and the whole layer, video and continuation, fades in over the still one.
struct AnimatedCoverLayer: View {
    let songId: String
    let active: Bool
    /// The portrait player's extended layout; nil = the card (the video fills the frame).
    var extended: Extended?

    /// The portrait player's layout (Android `CoverVideoSurface` in `PlayerExtendedCover`).
    struct Extended {
        /// The whole player.
        var size: CGSize
        /// The cover's copies: the continuation until a frame of the video is grabbed and baked.
        var coverBlur: PlayerCoverBlur?
        /// The layer turned fully opaque (true) or went (false): the still layer under it can be skipped. Called with
        /// the `songId` the layer was built for.
        var onOpaqueChange: (Bool) -> Void
    }

    @Environment(AppEnvironment.self) private var env
    @Environment(SettingsStore.self) private var settings
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var keepPlayer = false
    /// Extended layout: the layer's opacity (0 until the first frame, then a 0.45 s fade), for the song that showed it
    /// (a new song hides the layer in the same frame, before the video view reports it).
    @State private var layerAlpha = 0.0
    @State private var layerSongId: String?
    /// Extended layout: the copies baked from a frame of the video (for the song in its key).
    @State private var grabbedBlur: PlayerCoverBlur?

    var body: some View {
        let controller = env.animatedCovers
        let environmentOk = settings.appearance.animatedCoversMode != .off && !lowPower && !reduceMotion
        let current = controller.playable.flatMap { $0.songId == songId && $0.mayStream ? $0 : nil }
        let shouldPlay = environmentOk && active && scenePhase == .active && current != nil
        // Developer mode: a found cover that this device won't play says why (only on a change).
        let deviceBlock = Self.deviceBlock(found: current != nil, lowPower: lowPower, reduceMotion: reduceMotion)
        ZStack(alignment: .top) {
            if keepPlayer {
                if let extended {
                    extendedLayer(extended, current: current, shouldPlay: shouldPlay)
                } else {
                    video(current: current, shouldPlay: shouldPlay, fadesItself: true)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: DeviceKey(songId: songId, block: deviceBlock), initial: true) { _, key in
            controller.onDeviceBlock(songId: key.songId, block: key.block)
        }
        .task(id: PlayKey(shouldPlay: shouldPlay, environmentOk: environmentOk)) {
            if shouldPlay {
                keepPlayer = true
                // Not on disk yet: fetch it now that the player wants it (Android streams it through its cache).
                if current?.playURL == nil { controller.prepareVideo(songId: songId) }
            } else if !environmentOk {
                keepPlayer = false
                setVisible(false)
            } else {
                try? await Task.sleep(for: .seconds(PlayerCoverLayout.releaseAfter))
                guard !Task.isCancelled else { return }
                keepPlayer = false
                setVisible(false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    private func video(current: AnimatedCoverController.Playable?, shouldPlay: Bool, fadesItself: Bool,
                       onVisibleChange: ((Bool) -> Void)? = nil) -> some View {
        let controller = env.animatedCovers
        return CoverVideoView(url: current?.playURL, songId: songId, playing: shouldPlay, fadesItself: fadesItself,
                              onFirstFrame: { controller.onFirstFrame(songId: $0) },
                              onNoFirstFrame: { controller.onNoFirstFrame(songId: $0, state: $1) },
                              onError: { controller.onPlaybackError(songId: $0, detail: $1) },
                              onVisibleChange: onVisibleChange)
    }

    /// The video full width at its natural aspect at the top, its continuation over the whole player, the whole layer
    /// at `layerAlpha`. The continuation's copies: the frame's once baked, the cover's (stretched over the video's area)
    /// until then; the change cross-fades.
    private func extendedLayer(_ extended: Extended, current: AnimatedCoverController.Playable?,
                               shouldPlay: Bool) -> some View {
        let aspect = current?.shape.aspect ?? 1
        let areaHeight = CGFloat(PlayerExtendedCover<EmptyView>.areaHeight(width: Double(extended.size.width),
                                                                            aspect: aspect))
        let frameKey = Self.frameBlurKey(songId)
        let frameBlur = grabbedBlur.flatMap { $0.key == frameKey ? $0 : nil } ?? PlayerCoverBlurBaker.shared.peek(frameKey)
        return ZStack(alignment: .top) {
            video(current: current, shouldPlay: shouldPlay, fadesItself: false) { visible in
                setVisible(visible)
                if visible { grabFrame(url: current?.playURL) }
            }
            .frame(width: extended.size.width, height: areaHeight)
            PlayerCoverContinuation(blur: frameBlur ?? extended.coverBlur, ramps: PlayerFullBleed.video,
                                    areaHeight: areaHeight, size: extended.size)
        }
        .frame(width: extended.size.width, height: extended.size.height, alignment: .top)
        .opacity(layerSongId == songId ? layerAlpha : 0)
    }

    /// Extended layout: fades the layer in over `PlayerCoverLayout.videoFadeIn` (and reports it opaque once it is), or
    /// hides it at once.
    private func setVisible(_ visible: Bool) {
        guard let extended else { return }
        if visible {
            let id = songId
            guard layerAlpha < 1 || layerSongId != id else { return }
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) {
                layerSongId = id
                layerAlpha = 0
            }
            withAnimation(.easeInOut(duration: PlayerCoverLayout.videoFadeIn)) {
                layerAlpha = 1
            } completion: {
                if layerAlpha >= 1, layerSongId == id { extended.onOpaqueChange(true) }
            }
        } else {
            extended.onOpaqueChange(false)
            var instant = Transaction()
            instant.disablesAnimations = true
            withTransaction(instant) { layerAlpha = 0 }
        }
    }

    /// Once per song: one small frame (`CoverFrameGrabber.at` into the video, past any fade from black), blurred off the
    /// main thread (Android `grabFrameBlur`). A frame only counts for the song it was taken from: it is cached under that
    /// song's key, and the layer only shows the copies whose key is the current song's.
    private func grabFrame(url: URL?) {
        guard let url else { return }
        let key = Self.frameBlurKey(songId)
        guard PlayerCoverBlurBaker.shared.peek(key) == nil else { return }
        Task {
            guard let frame = await CoverFrameGrabber.frame(of: url) else { return }
            if let baked = await PlayerCoverBlurBaker.shared.bake(key: key, frame: frame) { grabbedBlur = baked }
        }
    }

    private static func frameBlurKey(_ songId: String) -> String { "canvas-frame:" + songId }

    private nonisolated struct PlayKey: Hashable {
        var shouldPlay: Bool
        var environmentOk: Bool
    }

    private static func deviceBlock(found: Bool, lowPower: Bool,
                                    reduceMotion: Bool) -> AnimatedCoverController.DeviceBlock? {
        guard found else { return nil }
        if lowPower { return .lowPower }
        return reduceMotion ? .reduceMotion : nil
    }

    private nonisolated struct DeviceKey: Equatable {
        var songId: String
        var block: AnimatedCoverController.DeviceBlock?
    }
}

/// An `AVPlayerLayer` view with a muted `AVQueuePlayer` looped by `AVPlayerLooper` (Android: a dedicated `ExoPlayer`
/// at volume 0, `REPEAT_MODE_ONE`, on a `TextureView`). Never the music engine: no audio, no session changes, no Now
/// Playing. The video fills its frame, aspect fill and centred (in the square card a tall 3:4 video loses its top and
/// bottom eighths; in the portrait player its frame has its own aspect, so nothing is lost).
private struct CoverVideoView: UIViewRepresentable {
    let url: URL?
    let songId: String
    let playing: Bool
    /// The view fades itself in (the card); false = it shows at once and the caller fades its layer (the player).
    let fadesItself: Bool
    let onFirstFrame: (String) -> Void
    /// Asked to play, and no picture after `PlayerCoverLayout.firstFrameWatchdog` (song id, what the player is doing).
    let onNoFirstFrame: (String, String) -> Void
    /// The player failed (song id, its error).
    let onError: (String, String) -> Void
    /// The picture showed (true) or went (new song, new file, an error).
    var onVisibleChange: ((Bool) -> Void)?

    func makeUIView(context: Context) -> CoverVideoUIView {
        CoverVideoUIView()
    }

    func updateUIView(_ view: CoverVideoUIView, context: Context) {
        view.onFirstFrame = onFirstFrame
        view.onNoFirstFrame = onNoFirstFrame
        view.onError = onError
        view.onVisibleChange = onVisibleChange
        view.fadesItself = fadesItself
        view.load(url, songId: songId)
        view.setPlaying(playing)
    }

    static func dismantleUIView(_ view: CoverVideoUIView, coordinator: ()) {
        view.tearDown()
    }
}

final class CoverVideoUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    var onFirstFrame: ((String) -> Void)?
    var onNoFirstFrame: ((String, String) -> Void)?
    var onError: ((String, String) -> Void)?
    var onVisibleChange: ((Bool) -> Void)?
    var fadesItself = true

    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?
    private var loadedURL: URL?
    private var songId = ""
    private var readyObservation: NSKeyValueObservation?
    private var statusObservation: NSKeyValueObservation?
    private var itemFailure: NSObjectProtocol?
    private var wantsPlay = false
    /// The current file drew its first frame (the watchdog only fires without one).
    private var showedFirstFrame = false
    private var watchdog: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        alpha = 0
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        player.audiovisualBackgroundPlaybackPolicy = .pauses
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.player = player
        let box = WeakBox(self)
        readyObservation = Self.observeReady(playerLayer) {
            Task { @MainActor in box.view?.becameReady() }
        }
    }

    /// KVO callbacks may arrive off the main thread: the closures are built outside the main actor and hop to it.
    private nonisolated static func observeReady(_ layer: AVPlayerLayer,
                                                 _ onReady: @escaping @Sendable () -> Void) -> NSKeyValueObservation {
        layer.observe(\.isReadyForDisplay, options: [.new]) { layer, _ in
            if layer.isReadyForDisplay { onReady() }
        }
    }

    private nonisolated static func observeFailure(_ looper: AVPlayerLooper,
                                                   _ onFailure: @escaping @Sendable (String) -> Void) -> NSKeyValueObservation {
        looper.observe(\.status, options: [.new]) { looper, _ in
            if looper.status == .failed { onFailure(describe(looper.error)) }
        }
    }

    /// The player's error for Developer mode: its domain and code, and the underlying one (e.g. the HTTP layer's).
    nonisolated static func describe(_ error: (any Error)?) -> String {
        guard let error else { return "player failed" }
        let ns = error as NSError
        var text = "\(ns.domain) \(ns.code)"
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            text += " (\(underlying.domain) \(underlying.code))"
        }
        return text
    }

    private func becameReady() {
        guard alpha == 0, loadedURL != nil, playerLayer.isReadyForDisplay else { return }
        showedFirstFrame = true
        watchdog?.cancel()
        watchdog = nil
        onFirstFrame?(songId)
        if fadesItself {
            UIView.animate(withDuration: PlayerCoverLayout.videoFadeIn) { self.alpha = 1 }
        } else {
            alpha = 1
        }
        onVisibleChange?(true)
    }

    /// Back to the still: invisible at once (a new song, a new file, an error).
    private func hide() {
        layer.removeAllAnimations()
        let wasVisible = alpha > 0
        alpha = 0
        // Reached from `updateUIView`: the caller's state changes on the next turn, not during the view update.
        if wasVisible, let onVisibleChange { DispatchQueue.main.async { onVisibleChange(false) } }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// A new song snaps back to the still; a new URL for the same song (the file arrived) loads it.
    func load(_ url: URL?, songId: String) {
        if songId != self.songId {
            self.songId = songId
            hide()
        }
        guard url != loadedURL else { return }
        loadedURL = url
        hide()
        showedFirstFrame = false
        stopLooping()
        guard let url else {
            watchdog?.cancel()
            watchdog = nil
            return
        }
        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 10
        let looper = AVPlayerLooper(player: player, templateItem: item)
        self.looper = looper
        let box = WeakBox(self)
        statusObservation = Self.observeFailure(looper) { detail in
            Task { @MainActor in box.view?.fail(detail) }
        }
        itemFailure = NotificationCenter.default.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification,
                                                             object: nil, queue: .main) { note in
            let failedId = (note.object as? AVPlayerItem).map(ObjectIdentifier.init)
            let detail = Self.describe(note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? NSError)
            Task { @MainActor in
                guard let view = box.view, let failedId,
                      view.player.items().contains(where: { ObjectIdentifier($0) == failedId }) else { return }
                view.fail(detail)
            }
        }
        if wantsPlay { player.play() }
        armWatchdog()
    }

    func setPlaying(_ playing: Bool) {
        let changed = playing != wantsPlay
        wantsPlay = playing
        if playing, looper != nil {
            if player.timeControlStatus == .paused { player.play() }
        } else if player.rate != 0 {
            player.pause()
        }
        if changed { armWatchdog() }
    }

    /// Developer mode: asked to play, loaded, and still no picture after a while (Android's first-frame watchdog).
    private func armWatchdog() {
        watchdog?.cancel()
        watchdog = nil
        guard wantsPlay, loadedURL != nil, !showedFirstFrame else { return }
        let id = songId
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(PlayerCoverLayout.firstFrameWatchdog))
            guard !Task.isCancelled, let self, self.wantsPlay, !self.showedFirstFrame, self.songId == id else { return }
            self.onNoFirstFrame?(id, self.playerState)
        }
    }

    /// What the player is doing, in Android's words (buffering / ready / idle).
    private var playerState: String {
        switch player.timeControlStatus {
        case .waitingToPlayAtSpecifiedRate: "buffering"
        case .playing: "ready"
        case .paused: player.currentItem == nil ? "idle" : "paused"
        @unknown default: "unknown"
        }
    }

    func tearDown() {
        watchdog?.cancel()
        watchdog = nil
        stopLooping()
        readyObservation?.invalidate()
        readyObservation = nil
        playerLayer.player = nil
    }

    private func fail(_ detail: String) {
        guard loadedURL != nil else { return }
        hide()
        watchdog?.cancel()
        watchdog = nil
        stopLooping()
        onError?(songId, detail)
    }

    private func stopLooping() {
        player.pause()
        statusObservation?.invalidate()
        statusObservation = nil
        if let itemFailure { NotificationCenter.default.removeObserver(itemFailure) }
        itemFailure = nil
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
    }
}

/// One small frame of a cover video for its blurred continuation (Android grabs the `TextureView` 600 ms after the first
/// frame; the video loops from its start, so the frame at 0.6 s is the same picture). Off the main thread, at most
/// 256 px; nil for a stream it can't read (the cover's copies then stay).
nonisolated enum CoverFrameGrabber {
    static let at = 0.6

    static func frame(of url: URL) async -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 256, height: 256)
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        return try? await generator.image(at: CMTime(seconds: at, preferredTimescale: 600)).image
    }
}

/// A weak reference the KVO and notification closures can carry across threads.
private nonisolated final class WeakBox: @unchecked Sendable {
    weak var view: CoverVideoUIView?

    init(_ view: CoverVideoUIView) { self.view = view }
}
