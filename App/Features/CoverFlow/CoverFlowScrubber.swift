import PixlFoundation
import SwiftUI

/// The thin slider for jumping through hundreds of covers (Android `CoverFlowScreen.Scrubber`): a 4 pt track
/// (`surfaceContainerHighest`, the part left of the thumb `primary`, each stopping 6 pt short of it), a 4 × 20 pt thumb
/// (4 × 28 while scrubbing), 44 pt touch height. Touch anywhere: the carousel chases that cover with a stiff spring.
/// While scrubbing a 56 pt `primary` glass bubble 12 pt above the thumb's top shows the middle cover's letter.
///
/// Performance: the track is one `Canvas` that reads the carousel's position (it redraws while the carousel moves and
/// nothing else does); the letter reads only `centre`.
struct CoverFlowScrubber: View {
    let model: CoverFlowModel
    let controller: CoverFlowController
    let enabled: Bool

    @State private var scrubbing = false
    @State private var width: CGFloat = 0
    @Environment(\.appTheme) private var theme

    var body: some View {
        let count = model.items.count
        CoverFlowScrubberTrack(controller: controller, count: count, scrubbing: scrubbing,
                               track: theme.surfaceContainerHighest, active: theme.primary)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .contentShape(Rectangle())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .gesture(scrub(count: count), including: enabled && count > 1 ? .all : .subviews)
            .overlay(alignment: .topLeading) {
                if scrubbing {
                    CoverFlowLetterBubble(model: model, controller: controller, width: width)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(CoverFlowStrings.scrubber)
            .accessibilityValue(count > 0 ? CoverFlowStrings.position(controller.centre + 1, of: count) : "")
            .accessibilityAdjustableAction { direction in
                let c = controller.centre
                switch direction {
                case .increment: controller.settleTo(min(c + 1, max(count - 1, 0)), initialVelocity: 0)
                case .decrement: controller.settleTo(max(c - 1, 0), initialVelocity: 0)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("coverFlow.scrubber")
    }

    private func scrub(count: Int) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if !scrubbing { scrubbing = true }
                controller.scrubTo(CoverFlowMath.scrubberIndex(Double(value.location.x), width: Double(width), count: count))
            }
            .onEnded { _ in scrubbing = false }
    }
}

/// The track and the thumb, drawn from the position.
private struct CoverFlowScrubberTrack: View {
    let controller: CoverFlowController
    let count: Int
    let scrubbing: Bool
    let track: Color
    let active: Color

    var body: some View {
        let fraction = CoverFlowMath.scrubberFraction(controller.position, count: count)
        Canvas { context, size in
            let x = CGFloat(fraction) * size.width
            let cy = size.height / 2
            let trackHeight: CGFloat = 4
            let gap: CGFloat = 6
            if x + gap < size.width {
                let rect = CGRect(x: x + gap, y: cy - trackHeight / 2, width: size.width - x - gap, height: trackHeight)
                context.fill(Path(roundedRect: rect, cornerRadius: trackHeight / 2), with: .color(track))
            }
            if x - gap > 0 {
                let rect = CGRect(x: 0, y: cy - trackHeight / 2, width: x - gap, height: trackHeight)
                context.fill(Path(roundedRect: rect, cornerRadius: trackHeight / 2), with: .color(active))
            }
            let h: CGFloat = scrubbing ? 28 : 20
            let thumb = CGRect(x: x - 2, y: cy - h / 2, width: 4, height: h)
            context.fill(Path(roundedRect: thumb, cornerRadius: 2), with: .color(active))
        }
    }
}

/// The letter bubble over the thumb (Android: bottom 12 dp above the scrubbing thumb's top).
private struct CoverFlowLetterBubble: View {
    let model: CoverFlowModel
    let controller: CoverFlowController
    let width: CGFloat

    @Environment(\.appTheme) private var theme

    var body: some View {
        let items = model.items
        let c = controller.centre
        let letter = items.indices.contains(c) ? items[c].letter : ""
        if !letter.isEmpty {
            Text(letter)
                .pixlFont(.custom(size: 26, weight: .bold, lineHeight: 30))
                .foregroundStyle(theme.onPrimary)
                .frame(width: 56, height: 56)
                .pixlGlass(in: Circle(), tint: theme.primary.opacity(GlassTint.prominent))
                .modifier(BubblePosition(controller: controller, count: items.count, width: width))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Follows the thumb each frame (only this modifier reads the position).
private struct BubblePosition: ViewModifier {
    let controller: CoverFlowController
    let count: Int
    let width: CGFloat

    func body(content: Content) -> some View {
        let f = CGFloat(CoverFlowMath.scrubberFraction(controller.position, count: count))
        // The scrubbing thumb's top is 22 - 14 = 8 pt from the row's top; the bubble's bottom 12 pt above it.
        content.offset(x: f * width - 28, y: 8 - 12 - 56)
    }
}
