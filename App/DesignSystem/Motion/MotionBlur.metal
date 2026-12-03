// Directional motion blur (Android `BlurEffect(r, 0)` / `BlurEffect(0, r)` in `MotionBlur.kt`, owner item 3): a
// one-axis Gaussian of the layer along the motion, used by `.motionBlur(bucket:axis:)` only while something moves
// fast (the effect is disabled at rest, so no offscreen pass then). 13 taps across ±radius, σ = radius / 2.

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// `step` = the motion axis scaled by radius / 6 (points), so the taps cover ±radius.
[[ stitchable ]] half4 pixlMotionBlur(float2 position, SwiftUI::Layer layer, float2 step) {
    // Gaussian weights for offsets -6 … 6 at σ = 3 taps (radius / 2), normalised.
    const float weights[7] = { 0.13703, 0.12963, 0.10972, 0.08311, 0.05633, 0.03417, 0.01854 };
    half4 sum = layer.sample(position) * half(weights[0]);
    for (int i = 1; i < 7; i++) {
        float2 offset = step * float(i);
        half w = half(weights[i]);
        sum += layer.sample(position + offset) * w;
        sum += layer.sample(position - offset) * w;
    }
    return sum;
}
