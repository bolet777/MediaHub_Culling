import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchWeakMatchGridTests: XCTestCase {
    func testVisibleCountKeepsStablePrefixOrder() async throws {
        let ranked = (1...450).map { index in
            RankedEntry(
                entryIdentity: Int64(index),
                analyzedFileID: Int64(index),
                rank: index,
                provenance: .own,
                score: Float(450 - index)
            )
        }
        let coverage = CoverageReport(entriesInView: 450, eligible: 450, shown: 200)
        let controller = ContentSearchController(
            dependencies: .init(
                tokenizer: FixedTokenizer(),
                textEncoder: MockSemanticTextEncoder(),
                vectorSpace: .testMockV1,
                prepareTextEncoder: {},
                rank: { _ in ContentSearchRankingOutput(ranked: ranked, coverage: coverage) }
            )
        )
        controller.validate(description: "large", readiness: .ready, libraryOnline: true)
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if case .result = controller.state { break }
            await Task.yield()
        }
        guard case .result = controller.state else {
            return XCTFail("résultat attendu")
        }
        XCTAssertEqual(controller.displayWindow.visibleCount, 200)
        let firstWindow = controller.rankedEntries.prefix(200).map(\.entryIdentity)

        XCTAssertTrue(controller.showTwoHundredMoreEntriesIfPossible())
        XCTAssertEqual(controller.displayWindow.visibleCount, 400)
        let secondWindow = controller.rankedEntries.prefix(400).map(\.entryIdentity)
        XCTAssertEqual(Array(secondWindow.prefix(200)), Array(firstWindow))

        XCTAssertTrue(controller.showTwoHundredMoreEntriesIfPossible())
        XCTAssertEqual(controller.displayWindow.visibleCount, 450)
        XCTAssertFalse(controller.showTwoHundredMoreEntriesIfPossible())
    }

    private final class FixedTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: [1, 2], truncated: false, isEmpty: false)
        }
    }
}