import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

@MainActor
final class SimilarPhotoSearchConcurrencyTests: XCTestCase {
    private actor Gate {
        private var continuation:
            CheckedContinuation<SimilarPhotoRankingOutput, Error>?
        private(set) var started = false

        func wait() async throws -> SimilarPhotoRankingOutput {
            started = true
            return try await withCheckedThrowingContinuation {
                continuation = $0
            }
        }

        func finish() {
            continuation?.resume(
                returning: SimilarPhotoRankingOutput(
                    ranked: [
                        RankedEntry(
                            entryIdentity: 2,
                            analyzedFileID: 2,
                            rank: 1,
                            provenance: .own,
                            score: 1
                        ),
                    ],
                    coverage: CoverageReport(
                        entriesInView: 1,
                        eligible: 1,
                        shown: 1
                    )
                )
            )
            continuation = nil
        }
    }

    func testLibraryChangeInvalidatesWorkWithoutBlockingMainActor() async {
        let gate = Gate()
        let controller = SimilarPhotoSearchController(
            dependencies: .init(
                resolveReference: { request in
                    .available(Self.reference(request))
                },
                rank: { _ in try await gate.wait() }
            )
        )
        let request = SimilarPhotoReferenceRequest(
            entryIdentity: 1,
            libraryID: 7,
            displayFileName: "reference.jpg"
        )

        controller.start(reference: request)
        var mainActorRemainedAvailable = false
        mainActorRemainedAvailable = true
        let deadline = Date().addingTimeInterval(3)
        while !(await gate.started), Date() < deadline {
            await Task.yield()
        }
        controller.libraryWillChange()
        await gate.finish()
        await Task.yield()

        XCTAssertTrue(mainActorRemainedAvailable)
        XCTAssertEqual(controller.state, .inactive)
        XCTAssertTrue(controller.rankedEntries.isEmpty)
    }

    nonisolated private static func reference(
        _ request: SimilarPhotoReferenceRequest
    ) -> SimilarPhotoReference {
        SimilarPhotoReference(
            entryIdentity: request.entryIdentity,
            analyzedAssetID: request.entryIdentity,
            libraryID: request.libraryID,
            displayFileName: request.displayFileName,
            vectorSpaceID: SemanticVectorSpace.testMockV1.id,
            sourceBinding: SemanticSourceBinding(
                libraryId: request.libraryID,
                relativePath: request.displayFileName,
                fingerprint: SemanticSourceFingerprint(
                    byteSize: 1,
                    contentModificationTime: 1
                )
            ),
            vector: [1, 0],
            provenance: .own
        )
    }
}
