import SwiftUI

/// Settings › Listen Party: the way in that works with nothing playing (a guest needs no music of their own), the name the other
/// phones show (the one Song Tap uses), and this phone's timing correction.
struct ListenPartySettingsSection: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(Router.self) private var router

    var body: some View {
        let party = env.listenParty
        SettingsCategoryScaffold(category: .listenParty) {
            SettingsSubsection(title: ListenPartyStrings.title) {
                SettingsItemRow(title: ListenPartyStrings.settingsOpen, subtitle: ListenPartyStrings.settingsOpenSubtitle,
                                systemImage: "hifispeaker.2", showsChevron: true, identifier: "settings.listenParty.open") {
                    router.present(AppCover.listenParty)
                }
                SettingsItemRow(title: ListenPartyStrings.settingsName, subtitle: ListenPartyStrings.settingsNameSubtitle(party.name),
                                systemImage: "person.crop.circle", showsChevron: true, identifier: "settings.listenParty.name") {
                    router.push(.settingsCategory(.songTap))
                }
                SettingsItemRow(title: ListenPartyStrings.settingsTiming, subtitle: ListenPartyStrings.settingsTimingSubtitle(party.nudgeMs),
                                systemImage: "metronome", identifier: "settings.listenParty.timing") {
                    party.nudgeMs = 0
                }
            }
        }
    }
}
