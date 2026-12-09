import PixlModel
import SwiftUI

// A mix's real album art (owner 2026-12-09; Android `MixCoverArt.kt`, PR #83): four covers distinct by album make a 2 × 2
// collage, 1–3 show the first one full size (`MixCoverPick`). Used by Home's mix cards and the mix page's cover.
//
//   collage   2 × 2 cells, `MixCoverArt.gap` (2 pt) between them, no corners of their own: the caller's shape clips the whole
//             collage (Home card 28 pt, mix page edge to edge); the gaps show `placeholderColor` (the mix's container colour).
//             Each cell decodes at its own size (`ArtworkView` at the cell's longer side), a quarter of the card each.
//   single    one cover, the whole area.
//
// Nothing here runs per frame: one layout pass reads the size, each cell's image comes from `ArtworkPipeline`'s cache.

/// The mix's covers in `covers` (already picked: `MixCoverPick` or the plan's list), filling the proposed area.
struct MixCoverArt: View {
    /// Space between the collage's cells.
    static let gap: CGFloat = 2

    let covers: [String]
    let placeholderColor: Color

    var body: some View {
        let layout = MixCoverPick.layout(for: covers.count)
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            ZStack(alignment: .topLeading) {
                placeholderColor
                switch layout {
                case .none:
                    EmptyView()
                case .single:
                    cell(covers[0], width: w, height: h)
                case .collage:
                    let cw = max((w - Self.gap) / 2, 1), ch = max((h - Self.gap) / 2, 1)
                    VStack(spacing: Self.gap) {
                        HStack(spacing: Self.gap) {
                            cell(covers[0], width: cw, height: ch)
                            cell(covers[1], width: cw, height: ch)
                        }
                        HStack(spacing: Self.gap) {
                            cell(covers[2], width: cw, height: ch)
                            cell(covers[3], width: cw, height: ch)
                        }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// One cover filling `width × height` (decoded square at the longer side, centred, cropped).
    private func cell(_ uri: String, width: CGFloat, height: CGFloat) -> some View {
        ArtworkView(source: ArtworkSource(uriString: uri), size: max(width, height), cornerRadius: 0,
                    placeholderColor: placeholderColor)
            .frame(width: width, height: height)
            .clipped()
    }
}
