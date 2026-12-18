import CullingCore
@testable import MediaHubCulling
import XCTest

/// Décision pure du classement de la recherche par contenu (slice 094), sans `AppModel`.
@MainActor
final class ContentSearchRankingRouteTests: XCTestCase {
    private func route(
        entries: Int = 10, phase: ContentSearchRanking.Phase = .showingResult,
        alreadyRanked: Bool = false, cached: Bool = true, budget: Int = 12_000
    ) -> ContentSearchRanking.Route {
        ContentSearchRanking.route(
            entryCount: entries, phase: phase, alreadyRanked: alreadyRanked, corpusIsCached: cached, budget: budget
        )
    }

    func testBusyControllerWaits() {
        XCTAssertEqual(route(phase: .busy), ContentSearchRanking.Route.none)
        XCTAssertEqual(route(phase: .busy, cached: false), ContentSearchRanking.Route.none)
    }

    func testAlreadyRankedResultIsLeftAlone() {
        XCTAssertEqual(route(alreadyRanked: true), ContentSearchRanking.Route.none)
    }

    func testAlreadyRankedOnlyMattersForAResult() {
        XCTAssertEqual(route(phase: .other, alreadyRanked: true), .synchronous)
    }

    func testMissingCorpusGoesToTheBackground() {
        XCTAssertEqual(route(cached: false), .asynchronous)
        XCTAssertEqual(route(phase: .other, cached: false), .asynchronous)
    }

    func testTheBudgetIsInclusive() {
        XCTAssertEqual(route(entries: 100, budget: 100), .synchronous)
        XCTAssertEqual(route(entries: 101, budget: 100), .asynchronous)
    }

    func testLazyInputsAreNotReadWhenTheDecisionDoesNotNeedThem() {
        var corpusReads = 0
        var rankedReads = 0
        func cached() -> Bool { corpusReads += 1; return true }
        func ranked() -> Bool { rankedReads += 1; return true }
        _ = ContentSearchRanking.route(
            entryCount: 1, phase: .busy, alreadyRanked: ranked(), corpusIsCached: cached(), budget: 1
        )
        XCTAssertEqual(corpusReads + rankedReads, 0)
        _ = ContentSearchRanking.route(
            entryCount: 1, phase: .showingResult, alreadyRanked: ranked(), corpusIsCached: cached(), budget: 1
        )
        XCTAssertEqual(rankedReads, 1)
        XCTAssertEqual(corpusReads, 0, "une grille déjà classée ne lit pas le corpus")
        _ = ContentSearchRanking.route(
            entryCount: 1, phase: .other, alreadyRanked: ranked(), corpusIsCached: cached(), budget: 1
        )
        XCTAssertEqual(rankedReads, 1)
        XCTAssertEqual(corpusReads, 1)
    }

    func testCoversSameEntriesAndGrowthDuringDiscoveryOnly() {
        let previous: Set<Int64> = [1, 2]
        XCTAssertFalse(ContentSearchRanking.covers(previous: nil, identities: [1, 2], discoveryIsRunning: true))
        XCTAssertTrue(ContentSearchRanking.covers(previous: previous, identities: [1, 2], discoveryIsRunning: false))
        XCTAssertFalse(ContentSearchRanking.covers(previous: previous, identities: [1, 2, 3], discoveryIsRunning: false))
        XCTAssertTrue(ContentSearchRanking.covers(previous: previous, identities: [1, 2, 3], discoveryIsRunning: true))
        XCTAssertFalse(ContentSearchRanking.covers(previous: previous, identities: [1], discoveryIsRunning: true))
    }

    func testPhaseFollowsTheControllerState() {
        XCTAssertEqual(ContentSearchRanking.Phase(.preparing), .busy)
        XCTAssertEqual(ContentSearchRanking.Phase(.searching), .busy)
        XCTAssertEqual(ContentSearchRanking.Phase(.inactive), .other)
    }

    func testForgetCorpusClearsTheToken() {
        let ranking = ContentSearchRanking()
        ranking.recordCorpusToken(
            SemanticIndex.CorpusInvalidationToken(
                vectorSpaceID: "v", encodingEpoch: 1, validCount: 1, maxUpdatedAt: 1
            )
        )
        XCTAssertNotNil(ranking.latestCorpusToken)
        ranking.forgetCorpus()
        XCTAssertNil(ranking.latestCorpusToken)
    }
}
