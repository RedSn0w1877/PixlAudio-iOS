import PixlFoundation
import PixlModel
import SwiftUI

/// Search's results filter (Android `SearchFilterGroup`, branch library-motion): the Library's segmented track with the
/// springy pill (`SegmentedPillTabs`, 48 pt, `primary` glass pill), equal-width segments with 10 pt label padding so the
/// five fit a phone, in the order All, Songs, Artists, Albums, Playlists. Dragging the pill changes the filter once, on
/// release, so results never re-filter under the finger. The catalogue and YouTube Music are result sections, never
/// segments (as on Android).
struct SearchFilterChips: View {
    @Binding var selection: SearchFilterType

    @State private var driver: SelectionPillDriver

    init(selection: Binding<SearchFilterType>) {
        _selection = selection
        _driver = State(initialValue: SelectionPillDriver(selected: Self.index(of: selection.wrappedValue)))
    }

    /// Android `SearchFilterGroupOrder`.
    static let filters: [SearchFilterType] = [.all, .songs, .artists, .albums, .playlists]

    static func title(_ filter: SearchFilterType) -> String {
        switch filter {
        case .all: "All"
        case .songs: "Songs"
        case .albums: "Albums"
        case .artists: "Artists"
        case .playlists: "Playlists"
        case .catalog, .youtubeMusic: "Songs" // never a segment (Android maps them to the Songs label too)
        }
    }

    static func index(of filter: SearchFilterType) -> Int { filters.firstIndex(of: filter) ?? 0 }

    var body: some View {
        let selected = Self.index(of: selection)
        SegmentedPillTabs(titles: Self.filters.map(Self.title), selectedIndex: selected, driver: driver,
                          slotPadding: CGFloat(PillMotion.searchSlotPadding),
                          identifiers: Self.filters.map { "search.filter.\($0.rawValue.lowercased())" })
            .onAppear {
                driver.onSelect = { index in
                    if Self.filters.indices.contains(index) { selection = Self.filters[index] }
                }
            }
            .onChange(of: selection) { _, filter in driver.sync(selected: Self.index(of: filter)) }
    }
}

/// A wrapping row (Compose `FlowRow`): children left to right, wrapping to a new line when the width runs out.
nonisolated struct SearchFlowLayout: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + verticalSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                                      anchor: .topLeading, proposal: ProposedViewSize(size))
                x += size.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }

    nonisolated private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + horizontalSpacing + size.width
            if !current.indices.isEmpty, needed > maxWidth {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + horizontalSpacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
