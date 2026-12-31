import Observation
import SwiftUI

/// Whether this phone is in a party, for the parts of the app that must not make the controller just to ask: the pill over the
/// shell and the player's menu.
@MainActor
@Observable
final class ListenPartyPresence {
    static let shared = ListenPartyPresence()

    private(set) var mode = ListenPartyController.Mode.idle
    private(set) var phones = 0

    func set(_ mode: ListenPartyController.Mode, phones: Int) {
        if self.mode != mode { self.mode = mode }
        if self.phones != phones { self.phones = phones }
    }
}

/// Over the shell for as long as a party is on: the way back to its screen once it has been closed.
private struct ListenPartyPillOverlay: ViewModifier {
    @Environment(AppEnvironment.self) private var env
    @Environment(Router.self) private var router
    @Environment(\.appTheme) private var theme

    func body(content: Content) -> some View {
        let presence = ListenPartyPresence.shared
        content.overlay(alignment: .top) {
            if presence.mode != .idle {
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
                // Under the "Private" pill when both are on.
                .padding(.top, env.brainActions.isPrivate ? 46 : 4)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(PixlMotion.bars, value: presence.mode)
    }
}

extension View {
    func listenPartyPill() -> some View { modifier(ListenPartyPillOverlay()) }
}
