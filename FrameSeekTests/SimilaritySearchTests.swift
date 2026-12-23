import Testing
@testable import FrameSeek

struct SimilaritySearchTests {
    @Test func ranksTheClosestVectorFirst() {
        let matches = SimilaritySearch.topMatches(
            query: [1, 0],
            candidates: [("far", [0, 1]), ("same", [1, 0]), ("near", [0.8, 0.6])],
            limit: 3
        )
        #expect(matches.map(\.localIdentifier) == ["same", "near", "far"])
        #expect(abs(matches[1].score - 0.8) < 0.0001)
    }

    @Test func returnsAtMostTheLimit() {
        let candidates = (0..<10).map { (id: "\($0)", vector: [Float($0), 0]) }
        let matches = SimilaritySearch.topMatches(query: [1, 0], candidates: candidates, limit: 3)
        #expect(matches.map(\.localIdentifier) == ["9", "8", "7"])
    }

    @Test func handlesAnEmptyLibrary() {
        #expect(SimilaritySearch.topMatches(query: [1, 0], candidates: [], limit: 5).isEmpty)
    }

    @Test func normalizesToUnitLength() {
        let v = VectorMath.l2Normalized([3, 4])
        #expect(abs(v[0] - 0.6) < 0.0001)
        #expect(abs(v[1] - 0.8) < 0.0001)
    }

    @Test func leavesAZeroVectorAlone() {
        #expect(VectorMath.l2Normalized([0, 0, 0]) == [0, 0, 0])
    }
}
