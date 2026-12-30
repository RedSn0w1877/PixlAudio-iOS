import PixlLibrary
import SwiftUI
import UIKit

/// Listen Party's full-screen surface (Android `ListenPartyScreen`; `AppCover.listenParty`). Closing it leaves the party on
/// (the pill over the shell, Home's card and the player's button bring it back).
///
/// Reworked 2026-12-30 (owner: "make it 10x better and easier to open"), one question per state:
/// - nothing open: a party that is open nearby comes first with a big Join; then Start, with Scan under it;
/// - hosting: who is asking, the song with its own play controls, the four seats of the party (`PartySeats`), and the code;
/// - guest: the host's song, whether this phone is in time, the seats; the timing slider and the sync details wait behind
///   "Hear an echo?", because nobody needs them while it sounds right.
struct ListenPartyView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    @State private var isScanning = false
    @State private var wrongCode = false
    @State private var camera: SongTapCamera?
    @State private var showsTiming = false
    @State private var showsDetails = false
    @State private var asksToEnd = false
    @State private var hasCopied = false
    @State private var cameraStatus = SongTapCameraAccess.current()

    var body: some View {
        let party = env.listenParty
        ZStack {
            theme.surface.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    Spacer().frame(height: 4)
                    switch party.mode {
                    case .idle: idle(party)
                    case .hosting: hosting(party)
                    case .guest: guest(party)
                    }
                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
                .animation(PixlMotion.state, value: party.mode)
                .animation(PixlMotion.state, value: party.members)
                .animation(PixlMotion.state, value: party.requests)
                .animation(PixlMotion.state, value: party.nearby)
                .animation(PixlMotion.state, value: isScanning)
                .animation(PixlMotion.state, value: showsTiming)
                .animation(PixlMotion.state, value: showsDetails)
                .animation(PixlMotion.state, value: party.invitation)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
        }
        .onAppear { sync(party) }
        .onDisappear {
            // Closed without an answer is a no: the question must not wait here for a party that is long over.
            party.answerInvitation(false)
            party.look(false)
            camera?.stop()
        }
        .onChange(of: scenePhase) { _, _ in sync(party) }
        .onChange(of: isScanning) { _, _ in sync(party) }
        .onChange(of: party.mode) { _, mode in
            if mode != .idle { isScanning = false }
            sync(party)
        }
        // Somebody came in (not: this phone started, left or ended a party).
        .sensoryFeedback(.success, trigger: party.mode == .guest ? party.guest.members.count : party.members.count) { old, new in
            old > 0 && new > old && HapticsPreference.isEnabled
        }
        .confirmationDialog(ListenPartyStrings.endQuestion, isPresented: $asksToEnd, titleVisibility: .visible) {
            Button(ListenPartyStrings.end, role: .destructive) { party.end() }
            Button(ListenPartyStrings.keepGoing, role: .cancel) {}
        }
        .accessibilityIdentifier("screen.listenParty")
    }

    /// Looks for parties, and reads codes, only while this screen is in front.
    private func sync(_ party: ListenPartyController) {
        let isUp = scenePhase == .active && party.mode == .idle
        party.look(isUp)
        cameraStatus = SongTapCameraAccess.current()
        guard isUp, isScanning, cameraStatus == .allowed else {
            camera?.stop()
            return
        }
        let active = camera ?? SongTapCamera { text in
            Task { @MainActor in scanned(text, party) }
        }
        camera = active
        active.start()
    }

    private func scanned(_ text: String, _ party: ListenPartyController) {
        guard isScanning, party.mode == .idle else { return }
        wrongCode = !party.join(scanned: text)
    }

    // MARK: Bars

    private var topBar: some View {
        ZStack {
            Text(ListenPartyStrings.title)
                .pixlFont(.custom(size: 28, weight: .heavy))
                .foregroundStyle(theme.onSurface)
                .accessibilityAddTraits(.isHeader)
            HStack {
                GlassCircleButton(systemImage: "xmark", accessibilityLabel: "Close", size: 40, iconSize: 17,
                                  tint: theme.surfaceContainerLow.opacity(GlassTint.surface)) { dismiss() }
                    .padding(.leading, 10)
                Spacer()
            }
        }
        .frame(height: 64)
        .frame(maxWidth: .infinity)
        .background(theme.surface.ignoresSafeArea(edges: .top))
    }

    // MARK: Nothing open

    @ViewBuilder
    private func idle(_ party: ListenPartyController) -> some View {
        if let note = party.note {
            GlassCard(cornerRadius: 24, tint: theme.tertiaryContainer) {
                HStack(spacing: 8) {
                    Text(note)
                        .pixlFont(.bodyMedium)
                        .foregroundStyle(theme.onTertiaryContainer)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { party.clearNote() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.onTertiaryContainer)
                            .frame(width: 32, height: 32)
                            .contentShape(Circle().inset(by: -6))
                    }
                    .buttonStyle(PressScaleButtonStyle())
                    .accessibilityLabel("Dismiss")
                }
                .padding(.leading, 16)
                .padding(.trailing, 8)
                .padding(.vertical, 10)
            }
            .accessibilityIdentifier("listenParty.note")
        }
        if party.invitation != nil { invitation(party) }

        // What the listener most likely came for.
        ForEach(party.nearby) { open in nearbyCard(open, party) }

        GlassCard(cornerRadius: 32, tint: theme.surfaceContainerHigh) {
            VStack(spacing: 14) {
                PartyEmblem().padding(.top, 4)
                Text(ListenPartyStrings.headline)
                    .pixlFont(.custom(size: 26, weight: .heavy, lineHeight: 30, tracking: -0.5))
                    .foregroundStyle(theme.onSurface)
                    .multilineTextAlignment(.center)
                Text(ListenPartyStrings.body)
                    .pixlFont(.bodyMedium)
                    .foregroundStyle(theme.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                filledButton(ListenPartyStrings.start, systemImage: "play.fill", fill: theme.primary, text: theme.onPrimary,
                             id: "listenParty.start") { party.startHosting() }
                    .padding(.top, 4)
                filledButton(isScanning ? ListenPartyStrings.stopScan : ListenPartyStrings.scan, systemImage: "qrcode.viewfinder",
                             fill: theme.secondaryContainer, text: theme.onSecondaryContainer, id: "listenParty.scan") {
                    wrongCode = false
                    isScanning.toggle()
                }
                Label(ListenPartyStrings.sameWiFi, systemImage: "wifi")
                    .pixlFont(.labelMedium)
                    .foregroundStyle(theme.onSurfaceVariant)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        scanner

        if party.isNetworkBlocked {
            messageCard(ListenPartyStrings.networkBlocked, action: ListenPartyStrings.openSettings, id: "listenParty.networkSettings") {
                openSettings()
            }
        } else if party.nearby.isEmpty {
            HStack(spacing: 12) {
                ProgressView()
                Text(ListenPartyStrings.looking)
                    .pixlFont(.bodyMedium)
                    .foregroundStyle(theme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .accessibilityElement(children: .combine)
        }
    }

    /// A party that is open on this Wi-Fi: the whole card's point is its Join button.
    private func nearbyCard(_ open: PartyNearby, _ party: ListenPartyController) -> some View {
        GlassCard(cornerRadius: 32, tint: theme.primaryContainer) {
            HStack(spacing: 14) {
                ShapedIcon(systemImage: "hifispeaker.fill", shape: .cookie9, size: 56, fill: theme.primary, icon: theme.onPrimary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ListenPartyStrings.host(open.name))
                        .pixlFont(.titleMedium, weight: .bold)
                        .foregroundStyle(theme.onPrimaryContainer)
                        .lineLimit(2)
                    Text(ListenPartyStrings.openNow)
                        .pixlFont(.bodyMedium)
                        .foregroundStyle(theme.onPrimaryContainer.opacity(0.8))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                smallButton(ListenPartyStrings.join, fill: theme.primary, text: theme.onPrimary) { party.join(open) }
                    .accessibilityLabel(Text("Join \(open.name)"))
                    .accessibilityIdentifier("listenParty.join")
            }
            .padding(14)
        }
        .transition(.scale(scale: 0.94).combined(with: .opacity))
    }

    /// A code opened the app: joining stops this phone's music, so it asks first.
    private func invitation(_ party: ListenPartyController) -> some View {
        GlassCard(cornerRadius: 32, tint: theme.primaryContainer) {
            VStack(alignment: .leading, spacing: 10) {
                Text(ListenPartyStrings.invitedTitle)
                    .pixlFont(.headlineSmall)
                    .foregroundStyle(theme.onPrimaryContainer)
                Text(ListenPartyStrings.invitedBody)
                    .pixlFont(.bodyMedium)
                    .foregroundStyle(theme.onPrimaryContainer.opacity(0.85))
                HStack(spacing: 10) {
                    smallButton(ListenPartyStrings.join, fill: theme.primary, text: theme.onPrimary) { party.answerInvitation(true) }
                        .accessibilityIdentifier("listenParty.invited.join")
                    smallButton(ListenPartyStrings.notNow, fill: theme.onPrimaryContainer.opacity(0.12), text: theme.onPrimaryContainer) {
                        party.answerInvitation(false)
                    }
                    .accessibilityIdentifier("listenParty.invited.notNow")
                }
                .padding(.top, 4)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var scanner: some View {
        if isScanning {
            switch cameraStatus {
            case .allowed:
                VStack(alignment: .leading, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 28, style: .continuous).fill(theme.surfaceContainerHighest)
                        if let camera {
                            SongTapCameraPreview(camera: camera)
                                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .accessibilityHidden(true)
                    Text(wrongCode ? ListenPartyStrings.notAPartyCode : ListenPartyStrings.scanHint)
                        .pixlFont(.bodyMedium)
                        .foregroundStyle(wrongCode ? theme.error : theme.onSurfaceVariant)
                }
            case .notAsked:
                messageCard(ListenPartyStrings.cameraNeeded, action: ListenPartyStrings.allowCamera, id: "listenParty.allowCamera") {
                    Task {
                        _ = await SongTapCameraAccess.request()
                        sync(env.listenParty)
                    }
                }
            case .blocked:
                messageCard(ListenPartyStrings.cameraBlocked, action: ListenPartyStrings.openSettings, id: "listenParty.cameraSettings") {
                    openSettings()
                }
            }
        }
    }

    // MARK: Hosting

    @ViewBuilder
    private func hosting(_ party: ListenPartyController) -> some View {
        ForEach(party.requests) { request in
            GlassCard(cornerRadius: 24, tint: theme.primaryContainer) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(ListenPartyStrings.wantsToJoin(request.name))
                        .pixlFont(.titleMedium)
                        .foregroundStyle(theme.onPrimaryContainer)
                    HStack(spacing: 10) {
                        smallButton(ListenPartyStrings.letIn, fill: theme.primary, text: theme.onPrimary) { party.letIn(request) }
                            .accessibilityIdentifier("listenParty.letIn")
                        smallButton(ListenPartyStrings.notNow, fill: theme.onPrimaryContainer.opacity(0.12), text: theme.onPrimaryContainer) {
                            party.notNow(request)
                        }
                        .accessibilityIdentifier("listenParty.notNow")
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        hostSong()

        sectionTitle(ListenPartyStrings.phones(party.members.count))
        PartySeats(members: party.members, me: PartyHost.hostId, onRemove: { party.remove($0) })

        if party.members.count < PartyRules.maxDevices {
            sectionTitle(ListenPartyStrings.bringPeople)
            if let invite = party.invite {
                GlassCard(cornerRadius: 32, tint: theme.surfaceContainerHigh) {
                    VStack(spacing: 14) {
                        SongTapQrView(text: invite.encode(), accessibilityText: ListenPartyStrings.codeDescription)
                            .frame(maxWidth: 220)
                        Text(ListenPartyStrings.codeHint)
                            .pixlFont(.bodyMedium)
                            .foregroundStyle(theme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                }
            } else {
                Label(ListenPartyStrings.noAddress, systemImage: "wifi.exclamationmark")
                    .pixlFont(.bodyMedium)
                    .foregroundStyle(theme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
            }
        }
        glassButton(ListenPartyStrings.end, systemImage: "stop.fill", id: "listenParty.end") {
            // Alone, there is nobody to ask for.
            if party.members.count > 1 { asksToEnd = true } else { party.end() }
        }
        Text(ListenPartyStrings.fadeNote)
            .pixlFont(.bodySmall)
            .foregroundStyle(theme.onSurfaceVariant)
    }

    /// What everyone hears, with the controls right here: a host should not have to leave the party to pause it.
    @ViewBuilder
    private func hostSong() -> some View {
        let playback = env.playback
        if let song = playback.current {
            GlassCard(cornerRadius: 32, tint: theme.surfaceContainerHigh) {
                VStack(spacing: 14) {
                    songLine(art: ArtworkSource(song: song), title: song.title, artist: song.displayArtist,
                             caption: ListenPartyStrings.hosting)
                    HStack(spacing: 8) {
                        transport("backward.end.fill", label: "Previous", fill: theme.secondaryContainer,
                                  icon: theme.onSecondaryContainer) { playback.skipToPrevious() }
                        transport(playback.isPlaying ? "pause.fill" : "play.fill", label: playback.isPlaying ? "Pause" : "Play",
                                  fill: theme.primary, icon: theme.onPrimary) { playback.togglePlayPause() }
                            .accessibilityIdentifier("listenParty.playPause")
                        transport("forward.end.fill", label: "Next", fill: theme.secondaryContainer,
                                  icon: theme.onSecondaryContainer) { playback.skipToNext() }
                    }
                }
                .padding(16)
            }
        } else {
            GlassCard(cornerRadius: 32, tint: theme.surfaceContainerHigh) {
                VStack(spacing: 12) {
                    PartyEmblem()
                    Text(ListenPartyStrings.nothingPlaying)
                        .pixlFont(.titleMedium)
                        .foregroundStyle(theme.onSurface)
                        .multilineTextAlignment(.center)
                    filledButton(ListenPartyStrings.pickMusic, systemImage: "music.note", fill: theme.primary, text: theme.onPrimary,
                                 id: "listenParty.pickMusic") {
                        env.router.select(.library)
                        dismiss()
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func transport(_ systemImage: String, label: LocalizedStringKey, fill: Color, icon: Color,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(icon)
                .contentTransition(.symbolEffect(.replace))
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Capsule().fill(fill))
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle(pressedScale: 0.95))
        .accessibilityLabel(label)
    }

    // MARK: Guest

    @ViewBuilder
    private func guest(_ party: ListenPartyController) -> some View {
        let screen = party.guest
        switch screen.stage {
        case .connecting, .waiting, .ended:
            VStack(spacing: 20) {
                ProgressView().controlSize(.large)
                Text(screen.stage == .waiting ? ListenPartyStrings.waiting(screen.hostName) : ListenPartyStrings.connecting(screen.hostName))
                    .pixlFont(.titleMedium)
                    .foregroundStyle(theme.onSurface)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 72)
        case .inside, .reconnecting:
            GlassCard(cornerRadius: 32, tint: theme.surfaceContainerHigh) {
                VStack(spacing: 14) {
                    songLine(art: ArtworkSource(uriString: screen.track?.artURL),
                             title: screen.track?.title ?? ListenPartyStrings.hostChoosing, artist: screen.track?.artist,
                             caption: ListenPartyStrings.host(screen.hostName))
                    statusRow(party)
                }
                .padding(16)
            }
            sectionTitle(ListenPartyStrings.phones(screen.members.count))
            PartySeats(members: screen.members, me: nil, onRemove: nil)
            timing(party)
        }
        glassButton(ListenPartyStrings.leave, systemImage: "rectangle.portrait.and.arrow.right", id: "listenParty.leave") { party.leave() }
    }

    private func statusRow(_ party: ListenPartyController) -> some View {
        let screen = party.guest
        let text = if screen.stage == .reconnecting {
            ListenPartyStrings.reconnecting(screen.hostName)
        } else if party.isHeld {
            ListenPartyStrings.held
        } else {
            ListenPartyStrings.status(screen.status)
        }
        return HStack(spacing: 12) {
            Label {
                Text(text).pixlFont(.titleSmall)
            } icon: {
                statusIcon(party.isHeld || screen.stage == .reconnecting ? .catchingUp : screen.status)
            }
            .foregroundStyle(theme.onSurface)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("listenParty.status")
            Spacer(minLength: 8)
            // A fill: the row sits on the song's glass card.
            Button { party.setHeld(!party.isHeld) } label: {
                Label(party.isHeld ? ListenPartyStrings.resumeHere : ListenPartyStrings.pauseHere,
                      systemImage: party.isHeld ? "play.fill" : "pause.fill")
                    .pixlFont(.labelMedium)
                    .foregroundStyle(theme.onSecondaryContainer)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .background(Capsule().fill(theme.secondaryContainer))
                    .contentShape(.capsule)
            }
            .buttonStyle(PressScaleButtonStyle())
            .accessibilityIdentifier("listenParty.hold")
        }
    }

    /// Closed until something sounds wrong: the timing slider, and under it how this phone keeps time.
    private func timing(_ party: ListenPartyController) -> some View {
        GlassCard(cornerRadius: 28, tint: theme.surfaceContainerHigh) {
            VStack(alignment: .leading, spacing: 14) {
                Button { showsTiming.toggle() } label: {
                    HStack(spacing: 12) {
                        ShapedIcon(systemImage: "waveform", shape: .sunny, size: 44, fill: theme.secondaryContainer,
                                   icon: theme.onSecondaryContainer)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ListenPartyStrings.echo)
                                .pixlFont(.titleMedium)
                                .foregroundStyle(theme.onSurface)
                            Text(ListenPartyStrings.echoLine)
                                .pixlFont(.bodySmall)
                                .foregroundStyle(theme.onSurfaceVariant)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(theme.onSurfaceVariant)
                            .rotationEffect(.degrees(showsTiming ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("listenParty.echo")
                if showsTiming {
                    timingControls(party)
                    details(party)
                }
            }
            .padding(14)
        }
    }

    private func timingControls(_ party: ListenPartyController) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ListenPartyStrings.timing(party.nudgeMs))
                    .pixlFont(.labelLarge)
                    .foregroundStyle(theme.primary)
                    .monospacedDigit()
                Spacer()
                if party.nudgeMs != 0 {
                    Button(ListenPartyStrings.timingReset) { party.nudgeMs = 0 }
                        .pixlFont(.labelLarge)
                        .foregroundStyle(theme.primary)
                        .buttonStyle(PressScaleButtonStyle())
                        .accessibilityIdentifier("listenParty.timingReset")
                }
            }
            Slider(value: Binding(get: { Double(party.nudgeMs) }, set: { party.nudgeMs = Int($0) }),
                   in: -Double(PartyRules.maxNudgeMs)...Double(PartyRules.maxNudgeMs), step: 5) {
                Text(ListenPartyStrings.timingTitle)
            }
            .tint(theme.primary)
            .accessibilityValue(ListenPartyStrings.timing(party.nudgeMs))
            .accessibilityIdentifier("listenParty.timing")
            HStack {
                Text(ListenPartyStrings.later)
                Spacer()
                Text(ListenPartyStrings.earlier)
            }
            .pixlFont(.labelMedium)
            .foregroundStyle(theme.onSurfaceVariant)
            .accessibilityHidden(true)
            Text(ListenPartyStrings.timingHint)
                .pixlFont(.bodySmall)
                .foregroundStyle(theme.onSurfaceVariant)
        }
    }

    /// Closed until asked for: how this phone keeps time, twice a second, and a button that copies all of it.
    private func details(_ party: ListenPartyController) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                showsDetails.toggle()
                hasCopied = false
            } label: {
                HStack {
                    Text(ListenPartyStrings.details)
                        .pixlFont(.labelLarge)
                        .foregroundStyle(theme.onSurfaceVariant)
                    Spacer()
                    Image(systemName: showsDetails ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.onSurfaceVariant)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("listenParty.details")
            if showsDetails {
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(party.syncDetails()?.lines ?? [], id: \.self) { line in
                            Text(line)
                                .pixlFont(.bodyMedium)
                                .foregroundStyle(theme.onSurface)
                        }
                    }
                }
                Text(ListenPartyStrings.detailsHint)
                    .pixlFont(.bodySmall)
                    .foregroundStyle(theme.onSurfaceVariant)
                smallButton(hasCopied ? ListenPartyStrings.detailsCopied : ListenPartyStrings.detailsCopy, fill: theme.primary, text: theme.onPrimary) {
                    guard let details = party.syncDetails() else { return }
                    UIPasteboard.general.string = details.report
                    hasCopied = true
                }
                .accessibilityIdentifier("listenParty.copyDetails")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Pieces

    /// A song on a card: cover, what it is, title, artist.
    private func songLine(art: ArtworkSource?, title: String, artist: String?, caption: String) -> some View {
        HStack(spacing: 16) {
            ArtworkView(source: art, size: 96, cornerRadius: 20)
            VStack(alignment: .leading, spacing: 4) {
                Text(caption)
                    .pixlFont(.labelMedium)
                    .foregroundStyle(theme.primary)
                    .lineLimit(1)
                Text(title)
                    .pixlFont(.titleLarge, weight: .bold)
                    .foregroundStyle(theme.onSurface)
                    .lineLimit(2)
                if let artist, !artist.isEmpty {
                    Text(artist)
                        .pixlFont(.bodyMedium)
                        .foregroundStyle(theme.onSurfaceVariant)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func statusIcon(_ status: PartyStatus) -> some View {
        let (name, color): (String, Color) = switch status {
        case .inSync: ("checkmark.circle.fill", theme.primary)
        case .loading, .catchingUp: ("circle.dotted", theme.onSurfaceVariant)
        case .paused: ("pause.circle", theme.onSurfaceVariant)
        case .cannotPlay: ("exclamationmark.triangle.fill", theme.error)
        }
        return Image(systemName: name)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .pixlFont(.titleSmall)
            .foregroundStyle(theme.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func messageCard(_ text: String, action title: String, id: String, action: @escaping () -> Void) -> some View {
        GlassCard(cornerRadius: 24, tint: theme.surfaceContainerHigh) {
            VStack(alignment: .leading, spacing: 12) {
                Text(text)
                    .pixlFont(.bodyMedium)
                    .foregroundStyle(theme.onSurface)
                smallButton(title, fill: theme.primary, text: theme.onPrimary, action: action)
                    .accessibilityIdentifier(id)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Buttons on a glass card are fills: no glass on glass (docs/design.md).
    private func filledButton(_ title: String, systemImage: String, fill: Color, text: Color, id: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .pixlFont(.titleMedium, weight: .semibold)
                .foregroundStyle(text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(fill))
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
        .accessibilityIdentifier(id)
    }

    private func smallButton(_ title: String, fill: Color, text: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .pixlFont(.labelLarge)
                .foregroundStyle(text)
                .padding(.horizontal, 18)
                .frame(minHeight: 40)
                .background(Capsule().fill(fill))
                .contentShape(.capsule)
        }
        .buttonStyle(PressScaleButtonStyle())
    }

    private func glassButton(_ title: String, systemImage: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .pixlFont(.titleMedium, weight: .semibold)
                .foregroundStyle(theme.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .pixlGlass(in: Capsule(), tint: nil, interactive: true)
        .accessibilityIdentifier(id)
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}
