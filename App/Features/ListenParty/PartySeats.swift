import PixlLibrary
import SwiftUI

/// The party as four seats side by side: who is in, how each phone does, and how many more fit. Each phone's name is its own
/// (Settings › Song Tap). A host taps a guest's seat to take that phone out.
struct PartySeats: View {
    let members: [PartyMember]
    /// This phone's member id when it is known here (the host's screen).
    let me: String?
    /// Nil: nobody can be removed from here (a guest's screen).
    let onRemove: ((PartyMember) -> Void)?

    @Environment(\.appTheme) private var theme

    private static let shapes: [BadgeShapeKind] = [.cookie9, .sunny, .clover4, .flower]

    var body: some View {
        GlassCard(cornerRadius: 32, tint: theme.surfaceContainerHigh) {
            HStack(alignment: .top, spacing: 4) {
                ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                    seat(member, shape: Self.shapes[index % Self.shapes.count])
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                ForEach(members.count..<max(PartyRules.maxDevices, members.count), id: \.self) { _ in freeSeat }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 16)
        }
    }

    @ViewBuilder
    private func seat(_ member: PartyMember, shape: BadgeShapeKind) -> some View {
        if let onRemove, member.id != PartyHost.hostId {
            Menu {
                Button(ListenPartyStrings.remove(member.name), systemImage: "xmark.circle", role: .destructive) { onRemove(member) }
            } label: {
                face(member, shape: shape)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: member.name + ", " + line(member)))
            .accessibilityIdentifier("listenParty.seat")
        } else {
            face(member, shape: shape)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: member.name + ", " + line(member)))
        }
    }

    private func face(_ member: PartyMember, shape: BadgeShapeKind) -> some View {
        let isHost = member.id == PartyHost.hostId
        return VStack(spacing: 6) {
            ShapedIcon(systemImage: isHost ? "hifispeaker.fill" : "iphone", shape: shape, size: 56,
                       fill: isHost ? theme.primary : theme.secondaryContainer,
                       icon: isHost ? theme.onPrimary : theme.onSecondaryContainer)
                .overlay(alignment: .bottomTrailing) { if !isHost { statusDot(member.status) } }
            Text(member.id == me ? ListenPartyStrings.you : member.name)
                .pixlFont(.labelMedium)
                .foregroundStyle(theme.onSurface)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(line(member))
                .pixlFont(.bodySmall)
                .foregroundStyle(theme.onSurfaceVariant)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    private var freeSeat: some View {
        VStack(spacing: 6) {
            Circle()
                .strokeBorder(theme.outline.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 5]))
                .frame(width: 52, height: 52)
                .padding(2)
            Text(ListenPartyStrings.freeSeat)
                .pixlFont(.labelMedium)
                .foregroundStyle(theme.onSurfaceVariant)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func line(_ member: PartyMember) -> String {
        member.id == PartyHost.hostId ? ListenPartyStrings.hostRole : ListenPartyStrings.status(member.status)
    }

    private func statusDot(_ status: PartyStatus) -> some View {
        let (symbol, fill, icon): (String, Color, Color) = switch status {
        case .inSync: ("checkmark", theme.primary, theme.onPrimary)
        case .loading, .catchingUp: ("ellipsis", theme.surfaceContainerHighest, theme.onSurfaceVariant)
        case .paused: ("pause.fill", theme.surfaceContainerHighest, theme.onSurfaceVariant)
        case .cannotPlay: ("exclamationmark", theme.error, theme.onError)
        }
        return Image(systemName: symbol)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(icon)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 20, height: 20)
            .background(Circle().fill(fill))
            .offset(x: 2, y: 2)
            .accessibilityHidden(true)
    }
}

/// An icon on one of the app's expressive shapes, both in given colours (a fill: it sits on glass cards).
struct ShapedIcon: View {
    let systemImage: String
    let shape: BadgeShapeKind
    let size: CGFloat
    let fill: Color
    let icon: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.38, weight: .semibold))
            .foregroundStyle(icon)
            .frame(width: size, height: size)
            .background(ExpressiveBadgeShape(shape).fill(fill))
            .accessibilityHidden(true)
    }
}

/// Four phones around one song, still: the picture of the empty state.
struct PartyEmblem: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: -10) {
            ShapedIcon(systemImage: "iphone", shape: .sunny, size: 48, fill: theme.secondaryContainer, icon: theme.onSecondaryContainer)
            ShapedIcon(systemImage: "iphone", shape: .clover4, size: 60, fill: theme.tertiaryContainer, icon: theme.onTertiaryContainer)
            ShapedIcon(systemImage: "music.note", shape: .cookie9, size: 84, fill: theme.primary, icon: theme.onPrimary)
                .zIndex(1)
            ShapedIcon(systemImage: "iphone", shape: .flower, size: 60, fill: theme.tertiaryContainer, icon: theme.onTertiaryContainer)
            ShapedIcon(systemImage: "iphone", shape: .sunny, size: 48, fill: theme.secondaryContainer, icon: theme.onSecondaryContainer)
        }
        .accessibilityHidden(true)
    }
}
