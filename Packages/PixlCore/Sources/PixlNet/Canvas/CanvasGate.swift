// Port of Android `data/canvas/CanvasGate.kt`: the "Animated covers" setting and when the network and playback are
// allowed.

import Foundation

/// The "Animated covers" setting (`animated_covers_mode`). Default `wifiOnly`.
public enum AnimatedCoversMode: String, Sendable, Hashable, CaseIterable {
    case always
    case wifiOnly = "wifi_only"
    case off

    public static let `default` = AnimatedCoversMode.wifiOnly

    public var storageKey: String { rawValue }

    public static func fromStorageKey(_ key: String?) -> AnimatedCoversMode {
        key.flatMap(AnimatedCoversMode.init(rawValue:)) ?? .default
    }
}

/// When animated covers may use the network and when they may play. Pure, so the rules are tested.
///
/// - Off: nothing at all (no lookups, no video).
/// - Wi-Fi only: lookups and video downloads only on an unmetered network; a cover whose video is already cached (or
///   whose answer is cached) still works anywhere.
/// - Always: any network, except that prefetching the *next* song's video still waits for an unmetered network unless
///   it is cached, and Low Data Mode (Android's Data Saver) counts as metered.
/// - Playback also stops for Low Power Mode (Android's battery saver) and Reduce Motion ("remove animations").
public enum CanvasGate {
    public struct Conditions: Sendable, Hashable {
        public var unmetered: Bool
        public var online: Bool
        public var dataSaver: Bool
        public var batterySaver: Bool
        public var reduceMotion: Bool

        public init(unmetered: Bool, online: Bool, dataSaver: Bool = false, batterySaver: Bool = false,
                    reduceMotion: Bool = false) {
            self.unmetered = unmetered
            self.online = online
            self.dataSaver = dataSaver
            self.batterySaver = batterySaver
            self.reduceMotion = reduceMotion
        }
    }

    /// May the app ask a source about the current song (a network lookup)?
    public static func mayLookUp(_ mode: AnimatedCoversMode, _ c: Conditions) -> Bool {
        switch mode {
        case .off: false
        case .wifiOnly: c.online && c.unmetered
        case .always: c.online
        }
    }

    /// May the full player play a found cover's video now? `videoCached`: its video is on disk.
    public static func mayPlay(_ mode: AnimatedCoversMode, _ c: Conditions, videoCached: Bool) -> Bool {
        if mode == .off || c.batterySaver || c.reduceMotion { return false }
        if videoCached { return true }
        switch mode {
        case .wifiOnly: return c.online && c.unmetered
        case .always: return c.online && !(c.dataSaver && !c.unmetered)
        case .off: return false
        }
    }

    /// May the app download the next song's video ahead of time? Only on an unmetered network.
    public static func mayPrefetchVideo(_ mode: AnimatedCoversMode, _ c: Conditions, videoCached: Bool) -> Bool {
        if mode == .off || videoCached || c.batterySaver { return false }
        return c.online && c.unmetered
    }

    /// May the app look the next song up ahead of time (a few KB)? Same as a lookup, never with Low Data Mode.
    public static func mayPrefetchLookup(_ mode: AnimatedCoversMode, _ c: Conditions) -> Bool {
        mayLookUp(mode, c) && !(c.dataSaver && !c.unmetered)
    }
}
