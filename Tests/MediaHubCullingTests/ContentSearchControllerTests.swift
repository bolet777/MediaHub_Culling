import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchControllerTests: XCTestCase {
    private final class FixedTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: Array(repeating: Int32(text.count % 7 + 2), count: 64), truncated: false, isEmpty: false)
        }
    }

    private final class GatedTextEncoder: SemanticTextEncoding, @unchecked Sendable {
        let prepareGate = AsyncGate()
        let encodeGate = AsyncGate()
        var encodeCount = 0
        var dimension: Int { 768 }

        func encode(ids: [Int32]) async throws -> [Float] {
            await encodeGate.waitUntilReleased()
            encodeCount += 1
            return try await MockSemanticTextEncoder().encode(ids: ids)
        }
    }

    private actor AsyncGate {
        private var continuation: CheckedContinuation<Void, Never>?

        func waitUntilReleased() async {
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation = $0 }
            } onCancel: {
                Task { await self.resumeFromCancel() }
            }
        }

        private func resumeFromCancel() {
            continuation?.resume()
            continuation = nil
        }

        func release() {
            continuation?.resume()
            continuation = nil
        }
    }

    private func controller(
        encoder: SemanticTextEncoding = GatedTextEncoder(),
        rank: @escaping ContentSearchRankingWork = { input in
            ContentSearchRankingOutput(
                ranked: [RankedEntry(entryIdentity: 1, analyzedFileID: 1, rank: 1, provenance: .own, score: 1)],
                coverage: CoverageReport(entriesInView: 1, eligible: 1, shown: 1)
            )
        }
    ) -> (ContentSearchController, GatedTextEncoder?) {
        let gated = encoder as? GatedTextEncoder
        let ctl = ContentSearchController(
            dependencies: .init(
                tokenizer: FixedTokenizer(),
                textEncoder: encoder,
                vectorSpace: .testMockV1,
                prepareTextEncoder: {
                    if let gated { await gated.prepareGate.waitUntilReleased() }
                },
                rank: rank
            )
        )
        return (ctl, gated)
    }

    func testTwentyRapidQueriesPublishOnlyTheLast() async {
        let (ctl, _) = controller(
            encoder: MockSemanticTextEncoder(),
            rank: { input in
            ContentSearchRankingOutput(
                ranked: [
                    RankedEntry(
                        entryIdentity: Int64(input.generation), analyzedFileID: Int64(input.generation),
                        rank: 1, provenance: .own, score: Float(input.generation)
                    ),
                ],
                coverage: CoverageReport(entriesInView: 1, eligible: 1, shown: 1)
            )
        })
        for index in 1...20 {
            ctl.validate(description: "q\(index)", readiness: .ready, libraryOnline: true)
        }
        await waitUntil {
            if case let .result(query, _, _, _, _) = ctl.state { return query.generation == 20 }
            return false
        }
        XCTAssertEqual(ctl.activeQueryText, "q20")
        XCTAssertEqual(ctl.rankedEntries.first?.entryIdentity, 20)
    }

    func testStaleResultNeverPublishedWhenGenerationAdvances() async {
        let rankGate = AsyncGate()
        let (ctl, _) = controller(encoder: MockSemanticTextEncoder(), rank: { input in
            if input.generation == 1 {
                await rankGate.waitUntilReleased()
            }
            try Task.checkCancellation()
            return ContentSearchRankingOutput(
                ranked: [
                    RankedEntry(
                        entryIdentity: Int64(input.generation), analyzedFileID: Int64(input.generation),
                        rank: 1, provenance: .own, score: 1
                    ),
                ],
                coverage: CoverageReport(entriesInView: 1, eligible: 1, shown: 1)
            )
        })
        ctl.validate(description: "slow", readiness: .ready, libraryOnline: true)
        ctl.validate(description: "fast", readiness: .ready, libraryOnline: true)
        await waitUntil { if case .result = ctl.state { return true }; return false }
        XCTAssertEqual(ctl.activeQueryText, "fast")
        XCTAssertEqual(ctl.rankedEntries.first?.entryIdentity, 2)
        let generationBeforeStaleDrain = ctl.latestGeneration
        await rankGate.release()
        await Task.yield()
        XCTAssertEqual(ctl.activeQueryText, "fast")
        XCTAssertEqual(ctl.rankedEntries.first?.entryIdentity, 2)
        XCTAssertEqual(ctl.latestGeneration, generationBeforeStaleDrain)
    }

    func testLibraryChangeCancelsActiveSearch() async {
        let (ctl, _) = controller()
        ctl.validate(description: "stay", readiness: .ready, libraryOnline: true)
        ctl.libraryWillChange()
        XCTAssertEqual(ctl.state, .inactive)
        XCTAssertNil(ctl.activeQueryText)
    }

    func testSameGenerationDoesNotReplaceNewerPublishedRanking() async {
        let (ctl, _) = controller(
            encoder: MockSemanticTextEncoder(),
            rank: { input in
                ContentSearchRankingOutput(
                    ranked: [
                        RankedEntry(
                            entryIdentity: Int64(input.generation), analyzedFileID: Int64(input.generation),
                            rank: 1, provenance: .own, score: Float(input.generation)
                        ),
                    ],
                    coverage: CoverageReport(entriesInView: 1, eligible: 1, shown: 1)
                )
            }
        )
        ctl.validate(description: "one", readiness: .ready, libraryOnline: true)
        ctl.validate(description: "two", readiness: .ready, libraryOnline: true)
        await waitUntil { ctl.rankedEntries.first?.entryIdentity == 2 }
        let vector = ctl.cachedQueryVector!
        ctl.publishSuccess(
            generation: 2, text: "two", truncated: false, vector: vector,
            output: ContentSearchRankingOutput(
                ranked: [RankedEntry(entryIdentity: 9, analyzedFileID: 9, rank: 1, provenance: .own, score: 1)],
                coverage: CoverageReport(entriesInView: 1, eligible: 1, shown: 1)
            )
        )
        XCTAssertEqual(ctl.rankedEntries.first?.entryIdentity, 2)
    }

    func testModelLoadingIsCancellable() async {
        let gated = GatedTextEncoder()
        let (ctl, encoder) = controller(encoder: gated)
        ctl.validate(description: "load", readiness: .ready, libraryOnline: true)
        ctl.removeActiveSearch()
        await encoder?.prepareGate.release()
        await encoder?.encodeGate.release()
        XCTAssertEqual(encoder?.encodeCount, 0)
        XCTAssertEqual(ctl.state, .inactive)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 3) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await Task.yield()
        }
        XCTAssertTrue(condition())
    }
}