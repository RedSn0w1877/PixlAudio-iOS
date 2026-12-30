import PixlFoundation
import QuartzCore
import SwiftUI

// Motion blur (Android `MotionBlur.kt`, branch library-motion, owner item 3), the SwiftUI side.
//
// - Directional: our `pixlMotionBlur` Metal shader (MotionBlur.metal) as a `layerEffect`, a one-axis Gaussian along
//   the motion — sideways for pages and covers, vertical for the player sheet.
// - Proportional to speed and zero at rest: a sampler reads the position each frame while it moves, smooths the
//   velocity and maps it to a bucket (PixlFoundation `MotionBlurSampler`, the numbers in `MotionBlurMath`). Below the
//   target's minimum speed, two frames after movement stops, and when a scroll goes idle, the bucket is 0 and the
//   effect is disabled (no offscreen pass at all).
// - Cheap: the view reads only the bucket, so the shader changes a handful of times per fling; nothing is built per
//   frame. Reduce Motion turns it off.
//
// Never around a scroll view of pages with scroll views or controls in them: the layer effect takes UIKit-backed views
// out of the live hierarchy even while disabled. The Library pager had it and its pages could come up empty (2026-12-30).
//
// Targets: the full player's cover swipe (sideways),
// the mini player's cover lean (sideways), the player sheet flung open / closed (vertical, `.sheet`), the tab pill
// (sideways, `.pill`). Never vertical list scrolling.

nonisolated enum MotionBlurAxis: Sendable, Hashable {
    case horizontal, vertical
}

/// A reference-held `MotionBlurSampler` for views whose bodies run per frame (animatable modifiers) or whose scroll
/// geometry action feeds it: sampling never invalidates a view, only a bucket change written to state does.
final class MotionBlurProbe {
    private(set) var sampler: MotionBlurSampler

    init(profile: MotionBlurProfile = .standard) {
        sampler = MotionBlurSampler(profile: profile)
    }

    /// Feeds a position (pt) now; returns the bucket.
    @discardableResult
    func sample(_ position: CGFloat) -> Int {
        sampler.sample(Double(position), at: CACurrentMediaTime())
    }

    func reset() { sampler.reset() }
}

extension View {
    /// The directional blur of `bucket` (0 = none: the effect is disabled). Reduce Motion: never.
    func motionBlur(bucket: Int, axis: MotionBlurAxis) -> some View {
        modifier(MotionBlurEffect(bucket: bucket, axis: axis))
    }

    /// Blurs this scroll view along `axis` while it is flung or dragged fast (the Library pager, the player's covers).
    func scrollMotionBlur(axis: MotionBlurAxis = .horizontal, profile: MotionBlurProfile = .standard) -> some View {
        modifier(ScrollMotionBlur(axis: axis, profile: profile))
    }
}

private struct MotionBlurEffect: ViewModifier {
    let bucket: Int
    let axis: MotionBlurAxis
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let active = bucket > 0 && !reduceMotion
        let radius = active ? CGFloat(MotionBlurMath.radius(bucket: bucket)) : 0
        let tap = radius / 6
        content.layerEffect(
            ShaderLibrary.pixlMotionBlur(.float2(axis == .horizontal ? tap : 0, axis == .vertical ? tap : 0)),
            maxSampleOffset: CGSize(width: axis == .horizontal ? radius : 0, height: axis == .vertical ? radius : 0),
            isEnabled: active
        )
    }
}

private struct ScrollMotionBlur: ViewModifier {
    let axis: MotionBlurAxis
    let profile: MotionBlurProfile

    @State private var probe: MotionBlurProbe
    @State private var bucket = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(axis: MotionBlurAxis, profile: MotionBlurProfile) {
        self.axis = axis
        self.profile = profile
        _probe = State(initialValue: MotionBlurProbe(profile: profile))
    }

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content
                .onScrollGeometryChange(for: CGFloat.self) { [axis] geometry in
                    axis == .horizontal ? geometry.contentOffset.x : geometry.contentOffset.y
                } action: { _, offset in
                    let next = probe.sample(offset)
                    if next != bucket { bucket = next }
                }
                .onScrollPhaseChange { _, phase in
                    guard phase == .idle else { return }
                    probe.reset()
                    if bucket != 0 { bucket = 0 }
                }
                .motionBlur(bucket: bucket, axis: axis)
        }
    }
}
