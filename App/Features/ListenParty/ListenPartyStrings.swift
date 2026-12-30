import Foundation
import PixlLibrary

/// Every word Listen Party puts on screen, in one file (Android `strings_listenparty.xml` says the same). English only for now,
/// as keys.
nonisolated enum ListenPartyStrings {
    static var title: String { String(localized: "Listen Party") }
    static var settingsSubtitle: String { String(localized: "Play the same song on up to 4 phones") }
    static var settingsOpen: String { String(localized: "Open Listen Party") }
    static var settingsOpenSubtitle: String { String(localized: "Start one, or join one in the room") }
    static var settingsName: String { String(localized: "Your name") }
    static func settingsNameSubtitle(_ name: String) -> String { String(localized: "\(name). Change it in Song Tap.") }
    static var settingsTiming: String { String(localized: "Reset this phone's timing") }
    static func settingsTimingSubtitle(_ ms: Int) -> String { String(localized: "Now \(timing(ms))") }

    // MARK: Home's card

    nonisolated struct HomeCard: Equatable, Sendable {
        let title: String
        let line: String
    }

    @MainActor
    static func homeCard(mode: ListenPartyController.Mode, phones count: Int, hostName: String, nearby: String?) -> HomeCard {
        switch mode {
        case .hosting: HomeCard(title: hosting, line: phones(count))
        case .guest: HomeCard(title: hostName.isEmpty ? title : host(hostName), line: String(localized: "You're listening along"))
        case .idle:
            if let nearby {
                HomeCard(title: host(nearby), line: String(localized: "Open right now, near you"))
            } else {
                HomeCard(title: title, line: headline)
            }
        }
    }

    // MARK: Nothing open

    static var headline: String { String(localized: "Every phone in the room, one song") }
    static var body: String {
        String(localized: "One phone picks the music. Up to three more play it at the same moment, iPhone or Android.")
    }
    static var sameWiFi: String { String(localized: "Everyone on the same Wi-Fi") }
    static var invitedTitle: String { String(localized: "Join this party?") }
    static var invitedBody: String { String(localized: "This phone's own music pauses, and you hear what the host plays.") }
    static var openNow: String { String(localized: "Open right now, near you") }
    static var start: String { String(localized: "Start a party") }
    static var looking: String { String(localized: "Looking for parties near you. They show up here by themselves.") }
    static var join: String { String(localized: "Join") }
    static var scan: String { String(localized: "Scan a code") }
    static var stopScan: String { String(localized: "Stop scanning") }
    static var scanHint: String { String(localized: "Point the camera at the code on the host's screen.") }
    static var notAPartyCode: String { String(localized: "That is not a Listen Party code.") }
    static var cameraNeeded: String { String(localized: "The camera reads the code. Nothing is recorded.") }
    static var allowCamera: String { String(localized: "Allow camera") }
    static var cameraBlocked: String { String(localized: "The camera is turned off for PixlAudio in Settings.") }
    static var openSettings: String { String(localized: "Open Settings") }
    static var networkBlocked: String {
        String(localized: "PixlAudio can't see phones nearby. Turn on Local Network for it in Settings.")
    }

    // MARK: Hosting

    static var hosting: String { String(localized: "You're hosting") }
    static var nothingPlaying: String { String(localized: "Play something and everyone hears it") }
    static var pickMusic: String { String(localized: "Pick some music") }
    static var bringPeople: String { String(localized: "Bring people in") }
    static var freeSeat: String { String(localized: "Free") }
    static var you: String { String(localized: "You") }
    static var hostRole: String { String(localized: "Host") }
    static func phones(_ count: Int) -> String { String(localized: "\(count) of \(PartyRules.maxDevices) phones") }
    static func wantsToJoin(_ name: String) -> String { String(localized: "\(name) wants to join") }
    static var letIn: String { String(localized: "Let in") }
    static var notNow: String { String(localized: "Not now") }
    static func remove(_ name: String) -> String { String(localized: "Remove \(name)") }
    static var codeHint: String {
        String(localized: "On the other phone, open Listen Party: this party is already in its list, or scan the code there. An iPhone's Camera can scan it too.")
    }
    static var codeDescription: String { String(localized: "Party code to scan") }
    static var noAddress: String { String(localized: "Connect this phone to Wi-Fi and others can join.") }
    static var end: String { String(localized: "End party") }
    static var endQuestion: String { String(localized: "End the party for everyone?") }
    static var keepGoing: String { String(localized: "Keep going") }
    static var fadeNote: String { String(localized: "Crossfade is off while the party is on.") }

    // MARK: Guest

    static func host(_ name: String) -> String { String(localized: "\(name)'s party") }
    static func connecting(_ name: String) -> String {
        name.isEmpty ? String(localized: "Connecting") : String(localized: "Connecting to \(name)")
    }
    static func waiting(_ name: String) -> String { String(localized: "Waiting for \(name) to let you in") }
    static func reconnecting(_ name: String) -> String { String(localized: "Lost \(name), trying again") }
    static var hostChoosing: String { String(localized: "The host hasn't started any music yet") }
    static var echo: String { String(localized: "Hear an echo?") }
    static var echoLine: String { String(localized: "Line this phone up with the others") }
    static var timingTitle: String { String(localized: "This phone's timing") }
    static var timingHint: String {
        String(localized: "Slide until the phones sound like one. Bluetooth speakers usually need earlier.")
    }
    static var timingReset: String { String(localized: "Reset") }
    static var earlier: String { String(localized: "Earlier") }
    static var later: String { String(localized: "Later") }
    static func timing(_ ms: Int) -> String {
        if ms == 0 { return String(localized: "no change") }
        return ms > 0 ? String(localized: "\(ms) ms earlier") : String(localized: "\(-ms) ms later")
    }
    static var pauseHere: String { String(localized: "Pause on this phone") }
    static var resumeHere: String { String(localized: "Play on this phone") }
    static var held: String { String(localized: "Paused on this phone") }
    static var leave: String { String(localized: "Leave party") }

    // How this phone keeps time, for a report when phones drift apart.
    static var details: String { String(localized: "Sync details") }
    static var detailsHint: String { String(localized: "Phones out of step? Copy this while it happens and send it along.") }
    static var detailsCopy: String { String(localized: "Copy details") }
    static var detailsCopied: String { String(localized: "Copied") }

    static func status(_ status: PartyStatus) -> String {
        switch status {
        case .loading: String(localized: "Loading")
        case .catchingUp: String(localized: "Catching up")
        case .inSync: String(localized: "In sync")
        case .paused: String(localized: "Paused")
        case .cannotPlay: String(localized: "Can't play this song")
        }
    }

    // MARK: The way back

    static func pill(hosting: Bool, count: Int) -> String {
        hosting ? String(localized: "Hosting, \(phones(count))") : String(localized: "In a Listen Party")
    }
    static func menuState(on: Bool) -> String { on ? String(localized: "On") : String(localized: "Off") }

    // MARK: Endings

    static var stopConnectFirst: String {
        String(localized: "Your music is playing on another device. Bring it back to this phone first.")
    }
    static var couldNotStart: String { String(localized: "The party couldn't start. Check that Wi-Fi is on and try again.") }
    static var closedEmpty: String { String(localized: "The party closed because nobody was in it.") }
    static var leftForOwnMusic: String { String(localized: "You left the party to play your own music.") }

    /// Why a party ended for a guest, nil when the listener left by choice.
    static func ended(_ reason: PartyEnd, host: String) -> String? {
        let name = host.isEmpty ? String(localized: "The host") : host
        return switch reason {
        case .left: nil
        case .over: String(localized: "\(name) ended the party.")
        case .removed: String(localized: "\(name) took this phone out of the party.")
        case .full: String(localized: "The party is full. It takes \(PartyRules.maxDevices) phones.")
        case .denied: String(localized: "\(name) said not now.")
        case .timeout: String(localized: "\(name) didn't answer.")
        case .busy: String(localized: "Too many phones are asking at once. Try again in a moment.")
        case .version: String(localized: "The two phones have different versions of PixlAudio. Update both.")
        case .unreachable: String(localized: "The party can't be reached. Check that both phones are on the same Wi-Fi.")
        case .lost: String(localized: "The connection to \(name) was lost.")
        case .bad: String(localized: "Something went wrong while joining. Try again.")
        }
    }
}
