import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

@MainActor
final class SimilarPhotoSearchControllerTests: XCTestCase {
    private actor CallCounter {
        private(set) var value = 0
        func increment() { value += 1 }
    }

    private actor ControlledRanker {
        private var continuations: [UInt64: CheckedContinuation<SimilarPhotoRankingOutput, Error>] = [:]
        private var started: Set<UInt64> = []

        func rank(_ input: SimilarPhotoRankingInput) async throws -> SimilarPhotoRankingOutput {
            started.insert(input.generation)
            return try await withCheckedThrowingContinuation {
                continuations[input.generation] = $0
            }
        }

        func didStart(_ generation: UInt64) -> Bool {
            started.contains(generation)
        }

        func complete(_ generation: UInt64, entryID: Int64, eligible: Int = 1) {
            let ranked = eligible == 0 ? [] : [
                RankedEntry(
                    entryIdentity: entryID,
                    analyzedFileID: entryID,
                    rank: 1,
                    provenance: .own,
                    score: 1
                ),
            ]
            continuations.removeValue(forKey: generation)?.resume(
                returning: SimilarPhotoRankingOutput(
                    ranked: ranked,
                    coverage: CoverageReport(
                        entriesInView: eligible,
                        eligible: eligible,
                        shown: eligible
                    )
                )
            )
        }
    }

    private func request(id: Int64, libraryID: Int64 = 7) -> SimilarPhotoReferenceRequest {
        SimilarPhotoReferenceRequest(
            entryIdentity: id,
            libraryID: libraryID,
            displayFileName: "photo-\(id).jpg"
        )
    }

    private nonisolated static func reference(
        id: Int64,
        libraryID: Int64 = 7
    ) -> SimilarPhotoReference {
        SimilarPhotoReference(
            entryIdentity: id,
            analyzedAssetID: id,
            libraryID: libraryID,
            displayFileName: "photo-\(id).jpg",
            vectorSpaceID: SemanticVectorSpace.testMockV1.id,
            sourceBinding: SemanticSourceBinding(
                libraryId: libraryID,
                relativePath: "photo-\(id).jpg",
                fingerprint: SemanticSourceFingerprint(
                    byteSize: 100,
                    contentModificationTime: 1_700_000_000
                )
            ),
            vector: [1, 0],
            provenance: .own
        )
    }

    private func controller(
        rank: @escaping SimilarPhotoRankingWork
    ) -> SimilarPhotoSearchController {
        SimilarPhotoSearchController(
            dependencies: .init(
                resolveReference: { request in
                    .available(Self.reference(id: request.entryIdentity, libraryID: request.libraryID))
                },
                rank: rank
            )
        )
    }

    func testLatestGenerationWinsWhenRankingsFinishInReverseOrder() async {
        let ranker = ControlledRanker()
        let controller = controller(rank: { input in try await ranker.rank(input) })

        controller.start(reference: request(id: 1))
        await waitUntilAsync { await ranker.didStart(1) }
        controller.start(reference: request(id: 2))
        await waitUntilAsync { await ranker.didStart(2) }

        await ranker.complete(2, entryID: 202)
        await waitUntil { controller.rankedEntries.first?.entryIdentity == 202 }
        await ranker.complete(1, entryID: 101)
        await Task.yield()

        XCTAssertEqual(controller.rankedEntries.map(\.entryIdentity), [202])
        XCTAssertEqual(controller.session?.reference.entryIdentity, 2)
        XCTAssertEqual(controller.publishedGeneration, 2)
    }

    func testTwentyRapidReferencesPublishOnlyTheLast() async {
        let ranker = ControlledRanker()
        let controller = controller(rank: { input in try await ranker.rank(input) })

        for id in 1...20 {
            let generation = UInt64(id)
            controller.start(reference: request(id: Int64(id)))
            await waitUntilAsync { await ranker.didStart(generation) }
        }
        for generation in (1...20).reversed() {
            await ranker.complete(
                UInt64(generation),
                entryID: Int64(generation * 100)
            )
        }
        await waitUntil {
            controller.rankedEntries.first?.entryIdentity == 2_000
        }

        XCTAssertEqual(controller.session?.reference.entryIdentity, 20)
        XCTAssertEqual(controller.publishedGeneration, 20)
        XCTAssertEqual(controller.rankedEntries.map(\.entryIdentity), [2_000])
    }

    func testRemovingSearchPreventsLatePublication() async {
        let ranker = ControlledRanker()
        let controller = controller(rank: { input in try await ranker.rank(input) })

        controller.start(reference: request(id: 3))
        await waitUntilAsync { await ranker.didStart(1) }
        controller.removeActiveSearch()
        await ranker.complete(1, entryID: 301)
        await Task.yield()

        XCTAssertEqual(controller.state, .inactive)
        XCTAssertTrue(controller.rankedEntries.isEmpty)
        XCTAssertNil(controller.session)
    }

    func testRefreshKeepsReferenceVectorAndCreatesNewGeneration() async {
        let ranker = ControlledRanker()
        let controller = controller(rank: { input in try await ranker.rank(input) })

        controller.start(reference: request(id: 4))
        await waitUntilAsync { await ranker.didStart(1) }
        await ranker.complete(1, entryID: 401)
        await waitUntil { controller.rankedEntries.first?.entryIdentity == 401 }
        let original = controller.session?.reference

        controller.refreshRanking()
        await waitUntilAsync { await ranker.didStart(2) }
        XCTAssertEqual(controller.session?.reference, original)
        await ranker.complete(2, entryID: 402)
        await waitUntil { controller.rankedEntries.first?.entryIdentity == 402 }

        XCTAssertEqual(controller.session?.reference, original)
        XCTAssertEqual(controller.latestGeneration, 2)
    }

    func testNoComparableCandidateUsesExplicitState() async {
        let controller = controller(rank: { _ in
            SimilarPhotoRankingOutput(
                ranked: [],
                coverage: CoverageReport(entriesInView: 5, eligible: 0, shown: 0, ineligible: [.notIndexed: 5])
            )
        })

        controller.start(reference: request(id: 5))
        await waitUntil {
            if case .noComparableCandidate = controller.state { return true }
            return false
        }

        guard case let .noComparableCandidate(reference, coverage, _) = controller.state else {
            return XCTFail("état explicite attendu")
        }
        XCTAssertEqual(reference.entryIdentity, 5)
        XCTAssertEqual(coverage.entriesInView, 5)
        XCTAssertTrue(coverage.satisfiesInvariant)
    }

    func testControllerCapsInjectedOutputAtThirtyWithoutWeakMatchPolicy() async {
        let controller = controller(rank: { _ in
            let ranked = (1...35).map {
                RankedEntry(
                    entryIdentity: Int64($0),
                    analyzedFileID: Int64($0),
                    rank: $0,
                    provenance: .own,
                    score: Float(36 - $0)
                )
            }
            return SimilarPhotoRankingOutput(
                ranked: ranked,
                coverage: CoverageReport(entriesInView: 35, eligible: 35, shown: 35)
            )
        })

        controller.start(reference: request(id: 99))
        await waitUntil { controller.rankedEntries.count == SimilarPhotoSearchCut.limit }

        XCTAssertEqual(controller.rankedEntries.map(\.entryIdentity), (1...30).map(Int64.init))
        XCTAssertEqual(controller.lastCoverage?.shown, 30)
    }

    func testMissingReferencePublishesAnalysisStateWithoutRanking() async {
        let rankingCalls = CallCounter()
        let controller = SimilarPhotoSearchController(
            dependencies: .init(
                resolveReference: { _ in .needsAnalysis(.notAnalyzed) },
                rank: { _ in
                    await rankingCalls.increment()
                    return SimilarPhotoRankingOutput(
                        ranked: [],
                        coverage: CoverageReport(
                            entriesInView: 0,
                            eligible: 0,
                            shown: 0
                        )
                    )
                }
            )
        )

        controller.start(reference: request(id: 88))
        await waitUntil {
            if case .referenceNeedsAnalysis = controller.state { return true }
            return false
        }

        let callCount = await rankingCalls.value
        XCTAssertEqual(callCount, 0)
        XCTAssertNil(controller.session)
    }

    private func waitUntil(
        _ condition: @MainActor () -> Bool,
        timeout: TimeInterval = 3
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
        }
        XCTAssertTrue(condition())
    }

    private func waitUntilAsync(
        _ condition: @escaping @Sendable () async -> Bool,
        timeout: TimeInterval = 3
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        var fulfilled = await condition()
        while !fulfilled, Date() < deadline {
            await Task.yield()
            fulfilled = await condition()
        }
        XCTAssertTrue(fulfilled)
    }
}
