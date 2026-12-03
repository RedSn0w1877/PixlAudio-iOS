import PixlFoundation
import QuartzCore
import SwiftUI
import UIKit

// Segmented track with a springy selection pill (Android `SegmentedPillTabs.kt`, branch library-motion, owner item
// 2): the Library tabs and the Search filters. Android's layout, sizes, springs, thresholds and haptics, with the
// Material surfaces as Liquid Glass (docs/design.md: the selected tab is tinted glass that glides).
//
//   track   48 pt, fully round, glass tinted `surfaceContainerHigh`; tabs side by side, 4 pt in from the ends. Each
//           tab = its label (14 pt) + 16 pt each side (Search 10). When all tabs fit they share the width equally (or
//           grow by an equal share of what is left); otherwise they keep their natural width and the track scrolls
//           sideways, keeping the pill's tab 24 pt inside the edge.
//   pill    interactive glass tinted `primary`, 40 pt (48 − 2 × 4), fully round, under the labels. It chases its target
//           (`PillMotion` FOLLOW spring 900 / 0.72), stretches with speed (up to +32 % wide, −7 % tall, leaning 30 %
//           of the stretch forward), squashes on landing (SQUASH spring 700 / 0.42), blurs sideways when fast (up to
//           6 pt, `MotionBlurProfile.pill`).
//   labels  `onSurfaceVariant` → `onPrimary` and SF Pro bold / standard → heavy / wider (Android wght 500 / wdth 100 →
//           wght 720 / wdth 112 through `PixlWeightBoost`) by how much of the pill is under them, in 5 cached faces.
//
// Gestures: a touch on the pill (within 8 pt) grabs it — it follows the finger and so does the page content; a release
// snaps (a fling goes one tab that way). Tapping a tab travels the pill there. Haptics: a tick on press, a selection
// tick each time the pill crosses a tab while engaged, a confirm when it lands. Reduce Motion: no stretch, squash,
// press shrink or blur; the pill jumps and fades in over 150 ms.
//
// Performance: one display link that runs only while the pill moves; the pill and the labels read the model (only
// they re-run per frame, never the screen); faces and label widths are cached; no allocation per frame.

/// Where the pill heads and what its gestures do (Android `PillTabsDriver`).
protocol PillTabsDriver: AnyObject {
    /// Fractional tab index the pill heads for.
    func target() -> Double
    func tap(_ index: Int)
    func dragStarted()
    /// `position` = fractional tab index under the finger.
    func dragged(to position: Double)
    func dragEnded(snap: Int)
    /// Set by the pill: call it whenever `target()` changes (it wakes the frame loop).
    var onTargetChange: (() -> Void)? { get set }
}

/// The pill over a plain selection (Search filters, Android `SelectionPillDriver`): it follows the finger while dragged
/// and the selection changes once, on release (results don't re-filter under the finger).
final class SelectionPillDriver: PillTabsDriver {
    private(set) var selected: Int
    private var dragging = false
    private var dragPosition = 0.0
    var onSelect: (Int) -> Void = { _ in }
    var onTargetChange: (() -> Void)?

    init(selected: Int) {
        self.selected = selected
    }

    func target() -> Double { dragging ? dragPosition : Double(selected) }

    /// The selection changed elsewhere.
    func sync(selected index: Int) {
        guard index != selected, !dragging else { return }
        selected = index
        onTargetChange?()
    }

    func tap(_ index: Int) {
        selected = index
        onTargetChange?()
        onSelect(index)
    }

    func dragStarted() {
        dragPosition = Double(selected)
        dragging = true
        onTargetChange?()
    }

    func dragged(to position: Double) {
        dragPosition = position
        onTargetChange?()
    }

    func dragEnded(snap: Int) {
        dragging = false
        let changed = snap != selected
        selected = snap
        onTargetChange?()
        if changed { onSelect(snap) }
    }
}

/// The tab slots (physical points inside the track's content, so right to left layouts have decreasing lefts).
nonisolated struct PillGeometry: Equatable, Sendable {
    var lefts: [Double] = []
    var widths: [Double] = []
    var centers: [Double] = []
    var contentWidth = 0.0
    var rtl = false

    var count: Int { lefts.count }
    var averageWidth: Double { widths.isEmpty ? 0 : widths.reduce(0, +) / Double(widths.count) }

    init() {}

    init(labelWidths: [Double], padding: Double, viewport: Double, rtl: Bool) {
        let slots = PillMotion.slotWidths(labelWidths: labelWidths, padding: padding, viewport: viewport)
        contentWidth = slots.contentWidth
        self.rtl = rtl
        var x = PillMotion.pillInset
        for w in slots.widths {
            let left = rtl ? contentWidth - x - w : x
            lefts.append(left)
            widths.append(w)
            centers.append(left + w / 2)
            x += w
        }
    }
}

/// What the pill draws this frame.
nonisolated struct PillFrame: Equatable, Sendable {
    var centerX = 0.0
    var width = 0.0
    var height = 0.0
    var alpha = 1.0
}

/// The pill's live state and its frame loop (Android `PillMotionState` + the `LaunchedEffect` loop).
@Observable
final class PillMotionModel {
    /// The follower's position (fractional tab): what the labels blend by.
    private(set) var position = 0.0
    private(set) var frame = PillFrame()
    private(set) var blurBucket = 0
    /// The tab the pill heads for: the row keeps it in view. Changes only on a new tab.
    private(set) var focusTab = 0

    @ObservationIgnored private(set) var geometry = PillGeometry()
    @ObservationIgnored private weak var driver: (any PillTabsDriver)?
    @ObservationIgnored var reduceMotion = false
    @ObservationIgnored private var follower = SpringFollower()
    @ObservationIgnored private var squash = SpringFollower(stiffness: PillMotion.squashStiffness,
                                                            dampingRatio: PillMotion.squashDamping)
    @ObservationIgnored private var press = SpringFollower(stiffness: 1400, dampingRatio: 0.6)
    @ObservationIgnored private var pressTarget = 1.0
    @ObservationIgnored private var alpha = 1.0
    @ObservationIgnored private var engaged = false
    @ObservationIgnored private var dragging = false
    @ObservationIgnored private var landing = -1
    @ObservationIgnored private var hasArrived = false
    @ObservationIgnored private var lastTab = 0
    @ObservationIgnored private var lastTimestamp: CFTimeInterval?
    @ObservationIgnored private var attached = false
    @ObservationIgnored private var touching = false
    @ObservationIgnored private var grab = 0.0
    @ObservationIgnored private var dragPosition = 0.0
    @ObservationIgnored private var ticker: DisplayLinkTicker!
    /// The overflowing row's scroll offset (pt), for keeping the pill's tab in view.
    @ObservationIgnored var scrollX = 0.0

    /// Compose's horizontal touch slop (8 dp).
    private static let touchSlop = 8.0

    init() {
        press.snap(to: 1)
        ticker = DisplayLinkTicker { [weak self] link in self?.step(link) }
    }

    func attach(_ driver: any PillTabsDriver) {
        if self.driver !== driver {
            self.driver = driver
            driver.onTargetChange = { [weak self] in self?.wake() }
        }
        if !attached {
            attached = true
            let target = driver.target()
            follower.snap(to: target)
            lastTab = PillMotion.nearestTab(target, count: geometry.count)
            focusTab = lastTab
            publish(bucket: 0)
        } else {
            wake()
        }
    }

    func setGeometry(_ geometry: PillGeometry) {
        guard geometry != self.geometry else { return }
        self.geometry = geometry
        publish(bucket: blurBucket)
        wake()
    }

    func stop() {
        ticker.stop()
        lastTimestamp = nil
    }

    // MARK: Input

    /// A tab label was tapped (Android `onClick` of a `PillTabSlot`).
    func tapped(_ index: Int) {
        guard let driver else { return }
        if abs(driver.target() - Double(index)) > 0.01 {
            engaged = true
            landing = index
            hasArrived = false
        }
        driver.tap(index)
        wake()
    }

    /// The finger on the pill moved (or just went down): `x` and `startX` in the track's content space.
    func touchChanged(x: Double, startX: Double) {
        guard let driver, geometry.count > 0 else { return }
        if !touching {
            touching = true
            let slot = PillMotion.interpolateSlot(follower.position, lefts: geometry.lefts, widths: geometry.widths)
            grab = startX - (slot.left + slot.width / 2)
            PillHaptics.shared.segmentTick()
            if !reduceMotion { setPress(pressed: true) }
        }
        if !dragging {
            guard abs(x - startX) > Self.touchSlop else { return }
            dragging = true
            engaged = true
            landing = -1
            driver.dragStarted()
        }
        dragPosition = PillMotion.indexAt(x: x - grab, centers: geometry.centers)
        driver.dragged(to: dragPosition)
    }

    /// The finger left (`velocityX` pt/s), or the touch was cancelled (`nil`).
    func touchEnded(velocityX: Double?) {
        guard touching else { return }
        touching = false
        setPress(pressed: false)
        guard dragging, let driver else { return }
        let average = geometry.averageWidth
        let direction = geometry.rtl ? -1.0 : 1.0
        let velocity = (velocityX != nil && average > 0) ? (velocityX ?? 0) / average * direction : 0
        let snap = PillMotion.snapTarget(position: dragPosition, velocity: velocity, count: geometry.count)
        dragging = false
        landing = snap
        hasArrived = false
        driver.dragEnded(snap: snap)
        wake()
    }

    private func setPress(pressed: Bool) {
        // Press: damping 0.6, stiffness 1400; release: damping 0.45, stiffness 600.
        press.stiffness = pressed ? 1400 : 600
        press.dampingRatio = pressed ? 0.6 : 0.45
        pressTarget = pressed ? PillMotion.pressScale : 1
        wake()
    }

    // MARK: Frame loop

    private func wake() {
        guard driver != nil, geometry.count > 0, !ticker.isRunning else { return }
        lastTimestamp = nil
        ticker.start()
    }

    private func step(_ link: CADisplayLink) {
        guard let driver, geometry.count > 0 else {
            stop()
            return
        }
        let now = link.timestamp
        let dt = lastTimestamp.map { now - $0 } ?? max(link.targetTimestamp - link.timestamp, 1.0 / 120)
        lastTimestamp = now
        let n = geometry.count
        let target = min(max(driver.target(), 0), Double(n - 1))
        let previous = follower.position
        if reduceMotion {
            if abs(target - previous) > 0.5 { alpha = 0 }
            follower.snap(to: target)
            alpha = min(alpha + dt / PillMotion.reducedFadeSeconds, 1)
            press.snap(to: 1)
            pressTarget = 1
        } else {
            follower.step(toward: target, dt: dt)
            squash.step(toward: 0, dt: dt)
            press.step(toward: pressTarget, dt: dt)
        }
        let position = follower.position
        let slot = PillMotion.interpolateSlot(position, lefts: geometry.lefts, widths: geometry.widths)
        let speed = abs(follower.velocity) * slot.width

        let tab = PillMotion.nearestTab(position, count: n)
        if tab != lastTab {
            lastTab = tab
            if engaged { PillHaptics.shared.crossingTick() }
        }
        if engaged, landing >= 0, !hasArrived,
           PillMotion.arrived(previous: previous, current: position, landing: landing) {
            hasArrived = true
            PillHaptics.shared.landed()
            if !reduceMotion { squash.velocity += PillMotion.arrivalSquashKick(speed) }
        }
        let bucket = reduceMotion ? 0 : MotionBlurProfile.pill.bucket(for: speed)
        let settled = follower.isSettled(at: target) && squash.isSettled(at: 0) && alpha >= 1
            && press.isSettled(at: pressTarget)
        if settled {
            follower.snap(to: target)
            squash.snap(to: 0)
            press.snap(to: pressTarget)
            if !dragging { engaged = false }
        }
        publish(bucket: settled ? 0 : bucket)
        let focus = PillMotion.nearestTab(target, count: n)
        if focus != focusTab { focusTab = focus }
        if settled { stop() }
    }

    /// Writes what the views draw (only the values that changed, so a still pill invalidates nothing).
    private func publish(bucket: Int) {
        if position != follower.position { position = follower.position }
        let slot = PillMotion.interpolateSlot(follower.position, lefts: geometry.lefts, widths: geometry.widths)
        let w = slot.width
        let velocity = follower.velocity
        let stretch = reduceMotion ? 0 : PillMotion.stretchFraction(abs(velocity) * w)
        let squashed = min(max(squash.position, -PillMotion.squashMax), PillMotion.squashMax)
        let pressed = press.position
        let pw = w * PillMotion.widthScale(stretch: stretch, squash: squashed) * pressed
        let ph = (PillMotion.trackHeight - PillMotion.pillInset * 2)
            * PillMotion.heightScale(stretch: stretch, squash: squashed) * pressed
        // Lean into the direction of travel: the stretch grows mostly forward.
        let sign = velocity > 0 ? 1.0 : (velocity < 0 ? -1.0 : 0)
        let direction = sign * (geometry.rtl ? -1 : 1)
        let cx = slot.left + w / 2 + (pw - w * pressed) * 0.3 * direction
        let next = PillFrame(centerX: cx, width: max(pw, 0), height: max(ph, 0), alpha: alpha)
        if next != frame { frame = next }
        if bucket != blurBucket { blurBucket = bucket }
    }
}

/// The labels' faces: 5 steps from rest to selected, built once per Dynamic Type scale, and the label widths measured
/// at the widest (selected) face, cached per title and scale, so a label changing weight under the pill never moves
/// the slots.
nonisolated enum PillLabelFaces {
    static let steps = 5
    static let size: CGFloat = 14

    /// SF weights: Android's wght 500 reads as bold here (`PixlWeightBoost`), 720 as heavy.
    private static let weights: [Font.Weight] = [.bold, .bold, .heavy, .heavy, .heavy]
    /// SF width per step (0 = standard; SF's expanded is 0.2, about Flex wdth 125): wdth 100 → 112 ≈ 0 → 0.1.
    private static let widthValues: [CGFloat] = [0, 0.025, 0.05, 0.075, 0.1]

    @MainActor private static var fontCache: [CGFloat: [Font]] = [:]
    @MainActor private static var widthCache: [String: Double] = [:]

    @MainActor static func fonts(scale: CGFloat) -> [Font] {
        if let cached = fontCache[scale] { return cached }
        let fonts = (0 ..< steps).map { step in
            Font.system(size: size * scale, weight: weights[step]).width(Font.Width(widthValues[step]))
        }
        fontCache[scale] = fonts
        return fonts
    }

    @MainActor static func width(of title: String, scale: CGFloat) -> Double {
        let key = "\(scale)|\(title)"
        if let cached = widthCache[key] { return cached }
        let font = UIFont.systemFont(ofSize: size * scale, weight: .heavy,
                                     width: UIFont.Width(rawValue: widthValues[steps - 1]))
        let width = Double((title as NSString).size(withAttributes: [.font: font]).width.rounded(.up))
        widthCache[key] = width
        return width
    }

    static func step(coverage: Double) -> Int {
        min(max(Int((coverage * Double(steps - 1)).rounded()), 0), steps - 1)
    }
}

/// The segmented track with the springy pill.
struct SegmentedPillTabs: View {
    let titles: [String]
    let selectedIndex: Int
    let driver: any PillTabsDriver
    /// Space each side of a label; Search's five filters use 10 pt so they fit a phone's width.
    var slotPadding = CGFloat(PillMotion.slotPadding)
    /// Accessibility identifiers per tab (UI tests).
    var identifiers: [String] = []

    @Environment(\.appTheme) private var theme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model = PillMotionModel()
    @State private var viewport: CGFloat = 0
    @State private var trackScroll = ScrollPosition(edge: .leading)

    private static let space = "pillTrack"

    var body: some View {
        let scale = DynamicTypeScale.factor(dynamicTypeSize)
        let labelWidths = titles.map { PillLabelFaces.width(of: $0, scale: scale) }
        let geometry = PillGeometry(labelWidths: labelWidths, padding: Double(slotPadding), viewport: Double(viewport),
                                    rtl: layoutDirection == .rightToLeft)
        let fonts = PillLabelFaces.fonts(scale: scale)
        let height = CGFloat(PillMotion.trackHeight)
        let overflows = geometry.contentWidth > Double(viewport) + 0.5
        ScrollView(.horizontal) {
            ZStack(alignment: .topLeading) {
                PillShape(model: model, tint: theme.primary.opacity(GlassTint.prominent), height: height)
                ForEach(titles.indices, id: \.self) { index in
                    if index < geometry.count {
                        PillTabLabel(title: titles[index], index: index, count: titles.count,
                                     isSelected: index == selectedIndex, fonts: fonts, model: model,
                                     rest: theme.onSurfaceVariant, selected: theme.onPrimary,
                                     pressShrinks: !reduceMotion)
                            .frame(width: CGFloat(geometry.widths[index]), height: height)
                            .offset(x: CGFloat(geometry.lefts[index]))
                            .accessibilityIdentifier(index < identifiers.count ? identifiers[index] : "pill.tab.\(index)")
                    }
                }
                PillGrabArea(model: model, geometry: geometry, height: height, space: Self.space)
            }
            .frame(width: CGFloat(geometry.contentWidth), height: height, alignment: .topLeading)
            .coordinateSpace(.named(Self.space))
        }
        .scrollPosition($trackScroll)
        .scrollDisabled(!overflows)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in model.scrollX = Double(x) }
        // The track's own geometry is physical (`PillGeometry` mirrors right to left itself).
        .environment(\.layoutDirection, .leftToRight)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewport = $0 }
        .clipShape(Capsule())
        .pixlGlass(in: Capsule(), tint: theme.surfaceContainerHigh.opacity(GlassTint.surface))
        .onAppear {
            model.reduceMotion = reduceMotion
            model.setGeometry(geometry)
            model.attach(driver)
        }
        .onChange(of: geometry) { _, new in
            model.setGeometry(new)
            keepInView(model.focusTab, geometry: new, animated: false)
        }
        .onChange(of: ObjectIdentifier(driver)) { _, _ in model.attach(driver) }
        .onChange(of: reduceMotion) { _, value in model.reduceMotion = value }
        .onChange(of: model.focusTab) { _, tab in keepInView(tab, geometry: geometry, animated: true) }
        .onDisappear { model.stop() }
        .accessibilityElement(children: .contain)
    }

    /// Scrolls the row so the pill's tab sits at least 24 pt inside the edge (overflowing rows only).
    private func keepInView(_ tab: Int, geometry: PillGeometry, animated: Bool) {
        let viewport = Double(self.viewport)
        guard geometry.contentWidth > viewport + 0.5, tab >= 0, tab < geometry.count else { return }
        let margin = PillMotion.scrollMargin
        let left = geometry.lefts[tab]
        let right = left + geometry.widths[tab]
        let start = model.scrollX
        let newStart: Double
        if left - margin < start {
            newStart = left - margin
        } else if right + margin > start + viewport {
            newStart = right + margin - viewport
        } else {
            return
        }
        let x = CGFloat(min(max(newStart, 0), geometry.contentWidth - viewport))
        if animated {
            withAnimation(PixlMotion.state) { trackScroll.scrollTo(x: x) }
        } else {
            trackScroll.scrollTo(x: x)
        }
    }
}

/// The pill: interactive glass tinted `primary`, drawn under the labels, sized and placed by the model each frame;
/// its sideways motion blur reads only the bucket.
private struct PillShape: View {
    let model: PillMotionModel
    let tint: Color
    let height: CGFloat

    var body: some View {
        let frame = model.frame
        Color.clear
            .frame(width: CGFloat(frame.width), height: CGFloat(frame.height))
            .glassEffect(Glass.regular.tint(tint).interactive(), in: Capsule())
            .opacity(frame.alpha)
            .motionBlur(bucket: model.blurBucket, axis: .horizontal)
            .position(x: CGFloat(frame.centerX), y: height / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// One tab: its label blends colour and face by how much of the pill is over it. A pressed non-selected label shrinks
/// to 0.94 (spring damping 0.5, stiffness 700) and ticks.
private struct PillTabLabel: View {
    let title: String
    let index: Int
    let count: Int
    let isSelected: Bool
    let fonts: [Font]
    let model: PillMotionModel
    let rest: Color
    let selected: Color
    let pressShrinks: Bool

    var body: some View {
        let coverage = PillMotion.coverage(model.position, index: index)
        Button {
            model.tapped(index)
        } label: {
            Text(title)
                .font(fonts[PillLabelFaces.step(coverage: coverage)])
                .foregroundStyle(coverage <= 0 ? rest : (coverage >= 1 ? selected : rest.mix(with: selected, by: coverage)))
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(PillLabelPressStyle(shrinks: pressShrinks && !isSelected, ticks: !isSelected))
        .accessibilityLabel(title)
        .accessibilityValue(Text("Tab \(index + 1) of \(count)"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

private struct PillLabelPressStyle: ButtonStyle {
    let shrinks: Bool
    let ticks: Bool

    static let spring = Animation.spring(response: ComposeSpring.response(stiffness: 700), dampingFraction: 0.5)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(shrinks && configuration.isPressed ? CGFloat(PillMotion.pressScale) : 1)
            .animation(Self.spring, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && ticks { PillHaptics.shared.segmentTick() }
            }
    }
}

/// The touch area of the pill (its tab's slot + 8 pt each side): a touch here grabs the pill. Above the labels, so the
/// selected tab's press is the pill's (as on Android); hidden from VoiceOver, whose taps go to the labels.
private struct PillGrabArea: View {
    let model: PillMotionModel
    let geometry: PillGeometry
    let height: CGFloat
    let space: String

    @GestureState private var isTouching = false

    var body: some View {
        let tab = model.focusTab
        let slot = tab < geometry.count ? (geometry.lefts[tab], geometry.widths[tab]) : (0, 0)
        let reach = PillMotion.grabReach
        Color.clear
            .contentShape(.rect)
            .frame(width: CGFloat(slot.1 + reach * 2), height: height)
            .offset(x: CGFloat(slot.0 - reach))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(space))
                    .updating($isTouching) { _, state, _ in state = true }
                    .onChanged { value in
                        model.touchChanged(x: Double(value.location.x), startX: Double(value.startLocation.x))
                    }
                    .onEnded { value in
                        model.touchEnded(velocityX: Double(value.velocity.width))
                    }
            )
            .onChange(of: isTouching) { _, touching in
                // A cancelled touch never reaches onEnded: settle as a release without a fling. Checked on the next
                // turn of the main queue, after any onEnded of the same touch (which clears it first).
                guard !touching else { return }
                Task { @MainActor in model.touchEnded(velocityX: nil) }
            }
            .accessibilityHidden(true)
    }
}
