// Spatial audio's vocabulary (cloud audio spec of 2026-11-10, sections 1, 2, 6.1, 6.3 and 6.5): the six headphone
// profiles, the "off or a profile" selection, the route rule and the level rule. The spec is
// docs/handoff/2026-11-10-plans/cloud-audio-spec.md; when this file and the spec disagree, fix one of them in the
// same change. The Android app carries the same ids and rules.

import Foundation

/// A Spatial audio profile. The raw values are the spec's profile ids: library keys, job requests, manifests and the
/// on-device table file all use them. The cases are in the spec's order.
///
/// Owner, 2026-12-09: "surround sound spatial audio sounds amazing, get rid of the rest of the spatial audio presets".
/// Only `surround` can be picked now (`selectable`); the other five stay as wire ids only (the worker's table and golden
/// file, cloud job records and renders already on the phone name them), and a stored pick of one of them plays as
/// Surround (`SpatialSelection(storageValue:)`). Android's `SpatialProfile.SELECTABLE` / `fromStoredId` do the same.
public enum SpatialProfile: String, Sendable, Hashable, Codable, CaseIterable, Identifiable {
    case studio
    case wide
    case intimate
    case hall
    case surround
    case night

    public var id: String { rawValue }

    /// The one profile left to pick (owner 2026-12-09): Spatial audio is Surround, on or off.
    public static let selectable: SpatialProfile = .surround

    /// The profile to start on when Spatial audio is switched on: Surround (it was Studio until 2026-12-09).
    public static let `default`: SpatialProfile = selectable

    /// The profile with this id, or nil for anything else (ids are lower case and exact).
    public init?(id: String) { self.init(rawValue: id) }

    /// The profile's own name (the English source text): cloud job records and developer lines still name retired
    /// profiles. The picker shows "Surround" for every profile (`SpatialAudioUI.name`).
    public var displayName: String {
        switch self {
        case .studio: "Studio"
        case .wide: "Wide"
        case .intimate: "Intimate"
        case .hall: "Concert Hall"
        case .surround: "Surround"
        case .night: "Night"
        }
    }

    /// The one line under the name (spec 6.5; the English source text). Surround's is the 2026-12-09 line; the retired
    /// profiles' lines are no longer shown anywhere.
    public var summary: String {
        switch self {
        case .studio: "Clean and close, like good speakers in a quiet room."
        case .wide: "Instruments pushed out to the sides."
        case .intimate: "The voice right in front of you."
        case .hall: "A big room, a few rows back."
        case .surround: "Full, wide sound all around you."
        case .night: "Softer and gentler for late listening."
        }
    }
}

/// The setting `spatial.profile`: off, or a profile. Picking a profile is what turns Spatial audio on.
public enum SpatialSelection: Sendable, Hashable {
    case off
    case profile(SpatialProfile)

    /// What `off` is stored as.
    public static let offValue = "off"

    /// From the stored text. Any profile, the retired ones included, reads as Surround (the person had Spatial audio on,
    /// so it stays on, as Surround: owner 2026-12-09); a missing value, `off` and anything unknown are off.
    public init(storageValue: String?) {
        if let storageValue, SpatialProfile(rawValue: storageValue) != nil {
            self = .profile(.selectable)
        } else {
            self = .off
        }
    }

    /// `off`, or Surround's id for any profile (the only one left to pick, owner 2026-12-09).
    public var storageValue: String {
        switch self {
        case .off: Self.offValue
        case .profile: SpatialProfile.selectable.rawValue
        }
    }

    /// The same selection with a retired profile read as Surround: what a pick plays as.
    public var normalized: SpatialSelection {
        switch self {
        case .off: .off
        case .profile: .profile(.selectable)
        }
    }

    public var profile: SpatialProfile? {
        if case .profile(let profile) = self { return profile }
        return nil
    }

    public var isOn: Bool { profile != nil }

    /// Off, then Surround: the rows of the picker (owner 2026-12-09, Android's `SpatialAudioUi.choiceOrder`).
    public static let allChoices: [SpatialSelection] = [.off, .profile(.selectable)]
}

/// The setting `spatial.route`: where Spatial audio may play.
public enum SpatialRouteMode: String, Sendable, Hashable, CaseIterable {
    /// Wired, Bluetooth and USB headphones only (a Bluetooth speaker counts, the phone cannot tell them apart).
    case headphones
    /// Any output of this phone. Offered in Developer mode only.
    case always

    /// From the stored text; anything else is `headphones`.
    public init(storageValue: String?) {
        self = storageValue.flatMap(SpatialRouteMode.init(rawValue:)) ?? .headphones
    }
}

/// Where the phone's audio goes, as far as the route rule cares. Each app maps its platform's routes onto these
/// (iOS: the audio session's output port; Android: the selected audio device).
public enum SpatialOutputKind: String, Sendable, Hashable, CaseIterable {
    /// The phone's own speaker or earpiece.
    case phoneSpeaker
    /// Wired headphones (jack or adapter).
    case wiredHeadphones
    /// A USB headset or USB audio adapter.
    case usbHeadset
    /// Bluetooth audio for music (A2DP, LE Audio). A Bluetooth speaker counts.
    case bluetooth
    /// AirPlay or another cast of this phone's audio.
    case airPlay
    /// A car (CarPlay, Android Auto, a car's own audio port).
    case car
    /// Another device plays the music itself (Spotify Connect): nothing is rendered on this phone.
    case remote
    /// Anything else (HDMI, a line out, a dock, a call route).
    case other

    /// The outputs the `headphones` route mode accepts.
    public var countsAsHeadphones: Bool {
        switch self {
        case .wiredHeadphones, .usbHeadset, .bluetooth: true
        case .phoneSpeaker, .airPlay, .car, .remote, .other: false
        }
    }
}

/// When Spatial audio is "active" (spec 6.3): a profile is selected AND the route rule passes AND Sing's instrumental
/// mode is not on. While it is active the song plays through the on-device stage or as a spatial cloud render; while
/// it is not, the song plays in plain stereo.
public enum SpatialActivation {
    /// The route rule alone. A device that plays the music itself never passes: nothing is rendered here for it.
    public static func routePasses(mode: SpatialRouteMode, output: SpatialOutputKind) -> Bool {
        if output == .remote { return false }
        switch mode {
        case .always: return true
        case .headphones: return output.countsAsHeadphones
        }
    }

    public static func isActive(selection: SpatialSelection, mode: SpatialRouteMode, output: SpatialOutputKind,
                                singInstrumentalOn: Bool) -> Bool {
        selection.isOn && routePasses(mode: mode, output: output) && !singInstrumentalOn
    }
}

/// The level rule (spec 3.1 and 6.3 "Level"). Both spatial paths play `headroomDb` under the source, so while a
/// spatial rendition is audible the app multiplies the gain it already applies to the item (ReplayGain / volume
/// normalisation; 1 when there is none) by that headroom, capped at unity. Spatial is then exactly as loud as stereo
/// whenever normalisation already pulls the song down by the headroom or more, and never clips otherwise.
public enum SpatialLevel {
    /// Today's headroom. Use the manifest's `loudness.headroomDb` for a render and the table file's `headroomDb` for
    /// the on-device stage; this is the fallback when one of them is missing.
    public static let defaultHeadroomDb: Double = 4.0

    /// A decibel value as a linear factor.
    public static func linear(db: Double) -> Double { pow(10.0, db / 20.0) }

    /// `min(1, gain × 10^(headroomDb / 20))`: the playback gain of an item while a spatial rendition is audible.
    /// `gain` is the item's playback gain without Spatial (1 = unchanged). A negative or non-finite headroom counts
    /// as none.
    /// The headroom the level rule gives back while the on-device stage plays `profile`: none for Surround, whose
    /// fuller layer (`SurroundFullness`) makes its own level back (owner 2026-12-09; lifting it too would make it
    /// louder than stereo), the table file's `tableHeadroomDb` for the retired profiles. Android's
    /// `SpatialLevelRule.liftFor` for `ON_DEVICE`.
    public static func onDeviceHeadroomDb(profile: SpatialProfile?, tableHeadroomDb: Double) -> Double {
        profile == .surround ? 0 : tableHeadroomDb
    }

    public static func playbackGain(_ gain: Float, headroomDb: Double) -> Float {
        let headroom = headroomDb.isFinite ? max(headroomDb, 0) : 0
        return min(1, gain * Float(linear(db: headroom)))
    }
}
