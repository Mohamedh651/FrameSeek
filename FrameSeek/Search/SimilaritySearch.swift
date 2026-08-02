import Accelerate

/// Ranks stored photo embeddings against a query embedding by cosine similarity.
/// Since every embedding is L2-normalized, a plain dot product equals cosine similarity.
nonisolated enum SimilaritySearch {
    struct Match {
        let localIdentifier: String
        let score: Float
    }

    static func topMatches(
        query: [Float],
        candidates: [(id: String, vector: [Float])],
        limit: Int
    ) -> [Match] {
        guard !candidates.isEmpty else { return [] }
        let dim = query.count
        let count = candidates.count

        var flatMatrix = [Float](repeating: 0, count: count * dim)
        for (i, candidate) in candidates.enumerated() {
            guard candidate.vector.count == dim else { continue }
            flatMatrix.replaceSubrange((i * dim)..<(i * dim + dim), with: candidate.vector)
        }

        var scores = [Float](repeating: 0, count: count)
        flatMatrix.withUnsafeBufferPointer { matrixPtr in
            query.withUnsafeBufferPointer { queryPtr in
                scores.withUnsafeMutableBufferPointer { scoresPtr in
                    // (count x dim) matrix times (dim x 1) vector -> (count x 1) scores
                    vDSP_mmul(
                        matrixPtr.baseAddress!, 1,
                        queryPtr.baseAddress!, 1,
                        scoresPtr.baseAddress!, 1,
                        vDSP_Length(count), vDSP_Length(1), vDSP_Length(dim)
                    )
                }
            }
        }

        let ranked = zip(candidates, scores)
            .map { Match(localIdentifier: $0.0.id, score: $0.1) }
            .sorted { $0.score > $1.score }

        return Array(ranked.prefix(limit))
    }
}
