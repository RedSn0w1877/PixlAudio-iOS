import Testing
@testable import PixlModel

/// Mix covers (owner 2026-12-09): the same cases as Android's `MixCoverPickTest`.
@Suite("Mix cover pick")
struct MixCoverPickTests {
    private struct Row {
        var album: Int64
        var art: String?
    }

    private func pick(_ rows: Row..., max: Int = MixCoverPick.collageSize) -> [String] {
        MixCoverPick.pick(rows, max: max, albumId: { $0.album }, artUri: { $0.art })
    }

    @Test func firstFourDistinctAlbumsInMixOrder() {
        let covers = pick(Row(album: 1, art: "a1"), Row(album: 1, art: "a1"), Row(album: 2, art: "b"),
                          Row(album: 1, art: "a1-other-track"), Row(album: 3, art: "c"), Row(album: 4, art: "d"),
                          Row(album: 5, art: "e"))
        #expect(covers == ["a1", "b", "c", "d"])
    }

    @Test func theSameImageUnderTwoAlbumIdsCountsOnce() {
        #expect(pick(Row(album: 1, art: "x"), Row(album: 2, art: "x"), Row(album: 3, art: "y")) == ["x", "y"])
    }

    @Test func songsWithoutArtworkAreSkipped() {
        #expect(pick(Row(album: 1, art: nil), Row(album: 2, art: ""), Row(album: 3, art: "  "), Row(album: 4, art: "a"),
                     Row(album: 5, art: "b")) == ["a", "b"])
    }

    @Test func unknownAlbumIdsOnlyCountByURI() {
        #expect(pick(Row(album: 0, art: "a"), Row(album: 0, art: "b"), Row(album: -1, art: "c"),
                     Row(album: 0, art: "a")) == ["a", "b", "c"])
    }

    @Test func negativeUnifiedLibraryAlbumIdsAreRealAlbums() {
        let album: Int64 = -4_000_000_000_123
        #expect(pick(Row(album: album, art: "a"), Row(album: album, art: "a-again")) == ["a"])
    }

    @Test func theLayoutFollowsTheCount() {
        #expect(MixCoverPick.layout(for: 0) == .none)
        #expect(MixCoverPick.layout(for: 1) == .single)
        #expect(MixCoverPick.layout(for: 3) == .single)
        #expect(MixCoverPick.layout(for: 4) == .collage)
        #expect(MixCoverPick.layout(for: 9) == .collage)
    }

    @Test func urisOnlyAndEdgeCases() {
        #expect(MixCoverPick.pickUris(["a", "a", "b", "c", "d", "e"]) == ["a", "b", "c", "d"])
        #expect(MixCoverPick.pickUris([]).isEmpty)
        #expect(pick(Row(album: 1, art: "a"), max: 0).isEmpty)
        #expect(pick(Row(album: 1, art: "a"), Row(album: 2, art: "b"), max: 1) == ["a"])
    }

    @Test func eachCellAsksForItsOwnPixels() {
        #expect(MixCoverPick.cellPixels(viewPixels: 444, cells: 2, gapPixels: 6) == 219)
        #expect(MixCoverPick.cellPixels(viewPixels: 444, cells: 1, gapPixels: 6) == 444)
    }
}
