import Observation
import PixlLibrary
import SwiftUI

/// What the rest of the app shows of Listen Party (Home's card, the player's button, the pill and the join question over the
/// shell), without making the controller just to ask.
@MainActor
@Observable
final class ListenPartyPresence {
    static let shared = ListenPartyPresence()

    private(set) var mode = ListenPartyController.Mode.idle
    private(set) var phones = 0
    /// Whose party this phone is in (guest).
    private(set) var hostName = ""
    /// Parties somebody nearby has open, while Home or the screen looks for them.
    private(set) var nearby: [PartyNearby] = []
    /// Phones waiting to be let in (host).
    private(set) var requests: [PartyJoinRequest] = []

    func set(_ mode: ListenPartyController.Mode, phones: Int, hostName: String = "", nearby: [PartyNearby] = [],
             requests: [PartyJoinRequest] = []) {
        if self.mode != mode { self.mode = mode }
        if self.phones != phones { self.phones = phones }
        if self.hostName != hostName { self.hostName = hostName }
        if self.nearby != nearby { self.nearby = nearby }
        if self.requests != requests { self.requests = requests }
    }
}

/// Over the shell and the full player for as long as a party is on: the way back to its screen, and the question when a phone
/// asks to join, answered right there. The expanded player has its own party button, so the pill leaves its top bar alone.
private struct ListenPartyShellOverlay: ViewModifier {
    @Environment(AppEnvironment.self) private var env
    @Environment(Router.self) private var router
    @Environment(\.appTheme) private var theme

    func body(content: Content) -> some View {
        let presence = ListenPartyPresence.shared
        let showsPill = presence.mode != .idle && !env.playerSheet.isExpanded
        let request = presence.requests.first
        content
            .overlay(alignment: .top) {
                VStack(spacing: 8) {
                    if showsPill { pill(presence).transition(.move(edge: .top).combined(with: .opacity)) }
                    if let request {
                        question(request)
                            .id(request.id)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                // Under the "Private" pill when both are on, and under the player's top bar.
                .padding(.top, env.playerSheet.isExpanded ? NowPlayingView.topBarHeight + 4 : env.brainActions.isPrivate ? 46 : 4)
            }
            .animation(PixlMotion.bars, value: showsPill)
            .animation(PixlMotion.bars, value: request)
            // Only for a phone that asks, not for the answer.
            .sensoryFeedback(.success, trigger: request?.id) { _, new in new != nil && HapticsPreference.isEnabled }
    }

    private func pill(_ presence: ListenPartyPresence) -> some View {
        Button { router.present(AppCover.listenParty) } label: {
            HStack(spacing: 6) {
                Image(systemName: "hifispeaker.2.fill").font(.system(size: 13, weight: .semibold))
                Text(ListenPartyStrings.pill(hosting: presence.mode == .hosting, count: presence.phones)).pixlFont(.labelLarge)
            }
            .foregroundStyle(theme.onPrimaryContainer)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .pixlGlass(in: Capsule(), tint: theme.primaryContainer.opacity(GlassTint.prominent), interactive: true)
        .accessibilityIdentifier("listenParty.pill")
    }

    private func question(_ request: PartyJoinRequest) -> some View {
        HStack(spacing: 10) {
            Text(ListenPartyStrings.wantsToJoin(request.name))
                .pixlFont(.labelLarge)
                .foregroundStyle(theme.onPrimaryContainer)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { ListenPartyHub.controller?.notNow(request) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(theme.onPrimaryContainer)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(theme.onPrimaryContainer.opacity(0.12)))
                    .contentShape(Circle().inset(by: -2))
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityLabel(ListenPartyStrings.notNow)
            .accessibilityIdentifier("listenParty.ask.notNow")
            Button { ListenPartyHub.controller?.letIn(request) } label: {
                Text(ListenPartyStrings.letIn)
                    .pixlFont(.labelLarge)
                    .foregroundStyle(theme.onPrimary)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 40)
                    .background(Capsule().fill(theme.primary))
                    .contentShape(.capsule)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("listenParty.ask.letIn")
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .pixlGlass(in: RoundedRectangle(cornerRadius: 30, style: .continuous),
                   tint: theme.primaryContainer.opacity(GlassTint.prominent))
        .padding(.horizontal, Redesign.gutter)
        .accessibilityElement(children: .contain)
        // The expanded player is modal for VoiceOver: without this its focus could not reach the answer.
        .accessibilityAddTraits(.isModal)
    }
}

extension View {
    func listenPartyPill() -> some View { modifier(ListenPartyShellOverlay()) }
}

/// Home's card (iOS first, owner 2026-12-30: "easier to open"): one tap to the screen, or straight into a party somebody
/// nearby has open. The look of the Endless Listening pill above it, in `secondaryContainer`.
///
/// It looks for parties only while Home is in front, and only once Listen Party has been opened on this phone.
struct HomeListenPartyEntry: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(Router.self) private var router
    @Environment(\.appTheme) private var theme
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let presence = ListenPartyPresence.shared
        let found = presence.mode == .idle ? presence.nearby.first : nil
        let words = ListenPartyStrings.homeCard(mode: presence.mode, phones: presence.phones, hostName: presence.hostName,
                                                nearby: found?.name)
        let isLive = presence.mode != .idle || found != nil
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        Button {
            if let found { env.listenParty.join(found) }
            router.present(AppCover.listenParty)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: isLive ? "hifispeaker.2.fill" : "hifispeaker.2")
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(theme.secondaryContainer)
                    .frame(width: 52, height: 52)
                    .background(theme.onSecondaryContainer, in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: words.title)
                        .font(HomeFaces.standardHeavy(19, weight: .bold).font())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(verbatim: words.line)
                        .pixlFont(.redesignRowSubtitle)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if found != nil {
                    Text(ListenPartyStrings.join)
                        .pixlFont(.labelLarge)
                        .foregroundStyle(theme.onPrimary)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 40)
                        .background(Capsule().fill(theme.primary))
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 24, height: 24)
                }
            }
            .foregroundStyle(theme.onSecondaryContainer)
            .padding(.leading, 10)
            .padding(.trailing, 14)
            .padding(.vertical, 6)
            .frame(minHeight: 72)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .pixlGlass(in: shape, tint: theme.secondaryContainer.opacity(GlassTint.prominent), interactive: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.listenParty")
        .padding(.horizontal, Redesign.gutter)
        .animation(PixlMotion.state, value: words)
        .onChange(of: isLooking, initial: true) { _, looking in look(looking) }
        // Scrolled away and back: the lazy page may keep the row, and `onChange` has nothing new to say then.
        .onAppear { look(isLooking) }
        .onDisappear { look(false) }
    }

    /// Home is what the listener looks at, and this phone already knows Listen Party.
    private var isLooking: Bool {
        scenePhase == .active && router.selection == .home && router.homePath.isEmpty && router.cover == nil
            && !env.playerSheet.isExpanded && !env.launch.isUITest
            && UserDefaults.standard.bool(forKey: ListenPartyController.usedKey)
    }

    private func look(_ on: Bool) {
        // Stopping never makes the controller.
        if on { env.listenParty.look(true, for: .home) } else { ListenPartyHub.controller?.look(false, for: .home) }
    }
}

/// The full player's party button, in its top bar between the output and the ⋯ menu: opens Listen Party; while a party is
/// on it is filled and a host sees how many phones hear the song.
struct PlayerPartyButton: View {
    @Environment(Router.self) private var router
    @Environment(\.playerTheme) private var theme

    var body: some View {
        let presence = ListenPartyPresence.shared
        let isOn = presence.mode != .idle
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Button { router.present(AppCover.listenParty) } label: {
            HStack(spacing: 5) {
                Image(systemName: isOn ? "hifispeaker.2.fill" : "hifispeaker.2")
                    .font(.system(size: 17, weight: .semibold))
                if presence.mode == .hosting {
                    Text(verbatim: "\(presence.phones)")
                        .pixlFont(.labelMedium, weight: .bold)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
            }
            .foregroundStyle(isOn ? theme.onPrimary : theme.primary)
            .padding(.horizontal, 12)
            .frame(minWidth: 50, minHeight: 42, maxHeight: 42)
            // A fill, not the glass's tint: the top bar's glass shapes share one container (`AnimatedPlaybackControls`).
            .background { shape.fill(theme.primary.opacity(isOn ? GlassTint.prominent : 0)) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .playerGlass(in: shape, tint: theme.onPrimary.opacity(GlassTint.playerChrome))
        .animation(PixlMotion.state, value: isOn)
        .animation(PixlMotion.state, value: presence.phones)
        .accessibilityLabel(ListenPartyStrings.title)
        .accessibilityValue(isOn ? ListenPartyStrings.pill(hosting: presence.mode == .hosting, count: presence.phones)
            : ListenPartyStrings.menuState(on: false))
        .accessibilityIdentifier("player.listenParty")
    }
}
