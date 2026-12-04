import PixlNet
import SwiftUI

/// Animated covers' words (Android `strings_animated_covers.xml`). Never name where the videos come from.
enum AnimatedCoverStrings {
    static var settingTitle: String { String(localized: "Animated covers") }
    static var settingSubtitle: String {
        String(localized: "Some albums have a short looping video for a cover. It plays in the full player.")
    }
    static var always: String { String(localized: "Always") }
    static var wifiOnly: String { String(localized: "Wi-Fi only") }
    static var off: String { String(localized: "Off") }

    // Developer mode row
    static var devTitle: String { String(localized: "Animated cover") }
    static var devIdle: String { String(localized: "Nothing playing") }
    static var devOff: String { String(localized: "Turned off in settings") }
    static var devNoIsrc: String { String(localized: "No ISRC for this song") }
    static var devLooking: String { String(localized: "Looking it up…") }
    static var devWaiting: String { String(localized: "Waiting for Wi-Fi") }
    static var devFound: String { String(localized: "Found") }
    static var devPlaying: String { String(localized: "Found, playing") }
    static var devNone: String { String(localized: "None") }
    static var devError: String { String(localized: "Error") }
    static var devCacheHit: String { String(localized: "cache hit") }
    static var devCacheMiss: String { String(localized: "looked up now") }
    static var devVideoCached: String { String(localized: "video on disk") }
    /// "stopped at <step>", the pipeline step a song's cover stopped at.
    static func devStoppedAt(_ step: String) -> String { String(localized: "stopped at \(step)") }
    static var devStepIsrc: String { String(localized: "1 ISRC") }
    static var devStepToken: String { String(localized: "2 token") }
    static var devStepLookup: String { String(localized: "3 lookup") }
    static var devStepNetwork: String { String(localized: "4 network rule") }
    static var devStepRendition: String { String(localized: "5 rendition") }
    static var devStepDevice: String { String(localized: "6 device setting") }
    static var devStepPlayer: String { String(localized: "7 video player") }
    static var devIsrcLibrary: String { String(localized: "ISRC from library") }
    static var devIsrcSearch: String { String(localized: "ISRC from search") }

    /// The setting's three choices, in Android's order.
    static var options: [SettingsOption] {
        [SettingsOption(key: AnimatedCoversMode.always.storageKey, label: always),
         SettingsOption(key: AnimatedCoversMode.wifiOnly.storageKey, label: wifiOnly),
         SettingsOption(key: AnimatedCoversMode.off.storageKey, label: off)]
    }

    /// The Developer row's subtitle (Android `describeAnimatedCover`): the status, the step it stopped at when it
    /// stopped (1 ISRC, 2 token, 3 lookup, 4 network rule, 5 rendition, 6 device setting, 7 video player) with the exact
    /// reason, where the ISRC came from, then the source id, the shape and rendition, whether the answer came from the
    /// cache and whether the video is on disk.
    static func describe(_ d: AnimatedCoverController.Diagnostics) -> String {
        let status: String
        switch d.status {
        case .idle: return devIdle
        case .off: return devOff
        case .noIsrc: status = devNoIsrc
        case .looking: status = devLooking
        case .waitingForWifi: status = devWaiting
        case .found: status = devFound
        case .playing: status = devPlaying
        case .none: status = devNone
        case .error: status = devError
        }
        var parts: [String] = [status]
        parts.reserveCapacity(9)
        if let step = d.step { parts.append(devStoppedAt(stepLabel(step))) }
        if let detail = d.detail { parts.append(detail) }
        if let origin = d.isrcOrigin { parts.append(origin == .search ? devIsrcSearch : devIsrcLibrary) }
        if d.status == .noIsrc || d.status == .looking { return parts.joined(separator: " · ") }
        if let sourceId = d.sourceId { parts.append(sourceId) }
        if let shape = d.shape { parts.append(shape.storageKey) }
        if let variant = d.variant { parts.append(variant) }
        parts.append(d.cacheHit ? devCacheHit : devCacheMiss)
        if d.videoCached { parts.append(devVideoCached) }
        return parts.joined(separator: " · ")
    }

    private static func stepLabel(_ step: AnimatedCoverController.Step) -> String {
        switch step {
        case .isrc: devStepIsrc
        case .token: devStepToken
        case .lookup: devStepLookup
        case .network: devStepNetwork
        case .rendition: devStepRendition
        case .device: devStepDevice
        case .player: devStepPlayer
        }
    }
}

/// Developer mode › Maintenance: the animated cover of the song that is playing (Android `AnimatedCoverDiagnosticsRow`,
/// under the stage 5 measure row). Reads only the controller's diagnostics, which change a few times per song.
struct AnimatedCoverDiagnosticsRow: View {
    let controller: AnimatedCoverController
    @Environment(\.appTheme) private var theme

    var body: some View {
        SettingsItemRow(title: AnimatedCoverStrings.devTitle,
                        subtitle: AnimatedCoverStrings.describe(controller.diagnostics),
                        systemImage: "play.rectangle", iconColor: theme.secondary,
                        identifier: "settings.developer.animatedCover") {}
    }
}
