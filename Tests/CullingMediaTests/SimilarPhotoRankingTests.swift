import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SimilarPhotoRankingTests: XCTestCase {
    func testSyntheticVectorsExcludeReferenceAndKeepExactTopThirty() throws {
        let space = SemanticVectorSpace.testMockV1
        let assetIDs = (1...35).map(Int64.init)
        var matrix = Data()
        var vectors: [[Float]] = []
        for seed in 1...35 {
            let data = try SemanticTestSupport.mockValidVector(
                space: space,
                seed: UInt8(seed)
            )
            matrix.append(data)
            vectors.append(try SemanticVectorFP16.decodeFloat32(data))
        }
        let corpus = SemanticSearchCorpus(
            catalogInstanceID: UUID(),
            vectorSpaceID: space.id,
            libraryID: 1,
            dimension: space.dimension,
            rows: assetIDs.count,
            assetIDs: assetIDs,
            bindings: assetIDs.map(binding),
            matrix: matrix,
            token: .init(
                vectorSpaceID: space.id,
                encodingEpoch: 1,
                validCount: assetIDs.count,
                maxUpdatedAt: 1
            )
        )
        let referenceRow = 0
        let allowedRows = Set(1..<assetIDs.count)
        let full = ExactScan.topK(
            corpus: corpus,
            query: vectors[referenceRow],
            allowedRows: allowedRows,
            k: allowedRows.count
        )
        let cut = ExactScan.topK(
            corpus: corpus,
            query: vectors[referenceRow],
            allowedRows: allowedRows,
            k: SimilarPhotoSearchCut.limit
        )

        XCTAssertFalse(full.contains { $0.assetID == assetIDs[referenceRow] })
        XCTAssertEqual(cut, Array(full.prefix(SimilarPhotoSearchCut.limit)))
        XCTAssertEqual(cut.count, 30)
    }

    func testFewerThanThirtySyntheticCandidatesReturnsEveryCandidate() throws {
        let space = SemanticVectorSpace.testMockV1
        let data = try SimilarPhotoTestSupport.encodedUnitVector(
            space: space,
            axis: 0
        )
        var matrix = Data()
        for _ in 0..<4 { matrix.append(data) }
        let corpus = SemanticSearchCorpus(
            catalogInstanceID: UUID(),
            vectorSpaceID: space.id,
            libraryID: 1,
            dimension: space.dimension,
            rows: 4,
            assetIDs: [1, 2, 3, 4],
            bindings: [1, 2, 3, 4].map(binding),
            matrix: matrix,
            token: .init(
                vectorSpaceID: space.id,
                encodingEpoch: 1,
                validCount: 4,
                maxUpdatedAt: 1
            )
        )

        let ranked = ExactScan.topK(
            corpus: corpus,
            query: try SemanticVectorFP16.decodeFloat32(data),
            allowedRows: [1, 2, 3],
            k: SimilarPhotoSearchCut.limit
        )

        XCTAssertEqual(ranked.map(\.assetID), [2, 3, 4])
    }

    private func binding(_ assetID: Int64) -> SemanticSourceBinding {
        SemanticSourceBinding(
            libraryId: 1,
            relativePath: "\(assetID).jpg",
            fingerprint: SemanticSourceFingerprint(
                byteSize: assetID,
                contentModificationTime: 1
            )
        )
    }
}
