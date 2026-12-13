import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchWeakMatchModelTests: XCTestCase {
    private func runSearch(
        scores: [Float],
        eligible: Int,
        total: Int
    ) async throws -> ContentSearchController {
        let ranked = scores.enumerated().map { index, score in
            RankedEntry(
                entryIdentity: Int64(index + 1),
                analyzedFileID: Int64(index + 1),
                rank: index + 1,
                provenance: .own,
                score: score
            )
        }
        let coverage = CoverageReport(
            entriesInView: total,
            eligible: eligible,
            shown: min(eligible, SearchCut.limit)
        )
        let controller = ContentSearchController(
            dependencies: .init(
                tokenizer: WeakTokenizer(),
                textEncoder: MockSemanticTextEncoder(),
                vectorSpace: .testMockV1,
                prepareTextEncoder: {},
                rank: { _ in
                    ContentSearchRankingOutput(ranked: ranked, coverage: coverage)
                }
            )
        )
        controller.validate(description: "test", readiness: .ready, libraryOnline: true)
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if case .result = controller.state { return controller }
            await Task.yield()
        }
        XCTFail("résultat attendu")
        return controller
    }

    func testWeakBannerSuppressedWhenCoverageBelowTwentyPercent() async throws {
        let controller = try await runSearch(scores: [0.05], eligible: 10, total: 100)
        guard case let .result(_, coverage, strength, _, _) = controller.state else {
            return XCTFail("état résultat attendu")
        }
        let presentation = ContentSearchWeakMatchPresentation.make(
            matchStrength: strength,
            coverage: coverage,
            showDespiteWeakMatch: false
        )
        XCTAssertEqual(strength, .weak)
        XCTAssertNil(presentation.bannerTitle)
        XCTAssertFalse(presentation.gridDimmedForWeakMatch)
    }

    func testWeakBannerWhenCoverageOK() async throws {
        let controller = try await runSearch(scores: [0.05], eligible: 80, total: 100)
        guard case let .result(_, coverage, strength, _, _) = controller.state else {
            return XCTFail("état résultat attendu")
        }
        let presentation = ContentSearchWeakMatchPresentation.make(
            matchStrength: strength,
            coverage: coverage,
            showDespiteWeakMatch: false
        )
        XCTAssertEqual(strength, .weak)
        XCTAssertEqual(presentation.bannerTitle, .bannerTitle)
        XCTAssertEqual(
            presentation.bannerTitle.map(ContentSearchL10n.weakMatchText),
            ContentSearchText.WeakMatch.bannerTitle
        )
        XCTAssertTrue(presentation.gridDimmedForWeakMatch)
    }

    func testShowDespiteRemovesAttenuationWithoutReordering() async throws {
        let controller = try await runSearch(scores: [0.05, 0.04, 0.03], eligible: 80, total: 80)
        let before = controller.rankedEntries.map(\.entryIdentity)
        controller.setShowDespiteWeakMatch(true)
        XCTAssertEqual(controller.rankedEntries.map(\.entryIdentity), before)
        guard case let .result(_, coverage, strength, _, showDespite) = controller.state else {
            return XCTFail("état résultat attendu")
        }
        let presentation = ContentSearchWeakMatchPresentation.make(
            matchStrength: strength,
            coverage: coverage,
            showDespiteWeakMatch: showDespite
        )
        XCTAssertTrue(showDespite)
        XCTAssertFalse(presentation.gridDimmedForWeakMatch)
    }

    private final class WeakTokenizer: ContentQueryTokenizing {
        func encode(_ text: String) throws -> TokenizedQuery {
            TokenizedQuery(ids: Array(repeating: Int32(1), count: 8), truncated: false, isEmpty: false)
        }
    }
}