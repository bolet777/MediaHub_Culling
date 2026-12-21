import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 100 (G7a) : cadence bornée de l'avancement intermédiaire publié par la session d'analyse. Les durées ne
/// sont jamais assertées : l'horloge de décision est figée, seule l'échéance d'attente s'écoule réellement.
@MainActor
final class SemanticProgressThrottleTests: XCTestCase {
    private var suite: String!
    private var session: SemanticSearchSession!
    private var host: FakeSemanticSessionHost!
    private var frozenNow: CFAbsoluteTime = 1_000

    override func setUp() async throws {
        suite = "SemanticProgressThrottleTests.\(UUID().uuidString)"
        session = SemanticSearchSession(preferences: try XCTUnwrap(UserDefaults(suiteName: suite)))
        host = FakeSemanticSessionHost()
        session.host = host
        session.testingClock = FakeAutoStartClock()
    }

    override func tearDown() async throws {
        session?.shutDown()
        if let suite { UserDefaults().removePersistentDomain(forName: suite) }
    }

    private func running(_ done: Int, _ total: Int) -> SemanticIndexingStatus {
        SemanticIndexingStatus(phase: .running(completed: done, total: total))
    }

    private func freezeClock() {
        session.progressThrottle.now = { [unowned self] in self.frozenNow }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<400 where !condition() {
            try await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    // MARK: Classement

    func testOnlyAnUnfinishedStepOfTheSameRunIsIntermediate() {
        let throttle = SemanticProgressThrottle.self
        XCTAssertTrue(throttle.isIntermediate(running(2, 10), after: running(1, 10)))
        XCTAssertTrue(throttle.isIntermediate(
            SemanticIndexingStatus(phase: .encoding(assetID: 7, completed: 3, total: 10)), after: running(2, 10)
        ))
        XCTAssertFalse(throttle.isIntermediate(running(1, 10), after: SemanticIndexingStatus(phase: .idle)))
        XCTAssertFalse(throttle.isIntermediate(running(1, 10), after: running(0, 0)), "premier avancement du run")
        XCTAssertFalse(throttle.isIntermediate(running(1, 12), after: running(1, 10)), "total changé")
        XCTAssertFalse(throttle.isIntermediate(running(10, 10), after: running(9, 10)), "fin du run")
        XCTAssertFalse(throttle.isIntermediate(SemanticIndexingStatus(phase: .idle), after: running(9, 10)))
    }

    // MARK: Publication

    func testTransitionsArePublishedAtOnceAndAStepWaits() {
        freezeClock()
        session.publish(running(0, 0))
        session.publishProgress(running(1, 100))
        XCTAssertEqual(session.status, running(1, 100), "premier avancement : tout de suite")

        session.publishProgress(running(2, 100))
        XCTAssertEqual(session.status, running(1, 100), "étape dans l'intervalle : en attente")
        XCTAssertTrue(session.progressThrottle.hasPending)
        XCTAssertEqual(session.progressSnapshot?.done, 2, "le compte interne suit chaque rappel")

        session.publishProgress(running(100, 100))
        XCTAssertEqual(session.status, running(100, 100), "fin : tout de suite")
        XCTAssertFalse(session.progressThrottle.hasPending, "la fin remplace l'attente")
        XCTAssertEqual(host.recorded.last, running(100, 100))
    }

    func testTheLatestWaitingStepIsPublishedOnceTheIntervalHasPassed() async throws {
        freezeClock()
        session.progressThrottle.interval = 0.05
        session.publish(running(0, 0))
        session.publishProgress(running(1, 100))
        session.publishProgress(running(2, 100))
        session.publishProgress(running(3, 100))
        session.publishProgress(running(4, 100))

        try await waitUntil { session.status == running(4, 100) }
        XCTAssertEqual(session.status, running(4, 100))
        XCTAssertFalse(host.recorded.contains(running(2, 100)))
        XCTAssertFalse(host.recorded.contains(running(3, 100)))
        XCTAssertFalse(session.progressThrottle.hasLiveTask)
    }

    func testIdleAbandonsTheWaitingStep() async throws {
        freezeClock()
        session.progressThrottle.interval = 0.05
        session.publish(running(0, 0))
        session.publishProgress(running(1, 100))
        session.publishProgress(running(2, 100))
        XCTAssertTrue(session.progressThrottle.hasPending)

        session.publish(SemanticIndexingStatus(phase: .idle))
        XCTAssertFalse(session.progressThrottle.hasPending)
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(session.status.phase, .idle, "aucune étape publiée après le repos")
        XCTAssertEqual(host.recorded.last, SemanticIndexingStatus(phase: .idle))
    }

    func testAWaitingStepOfAnEndedRunNeverReachesTheNextRun() async throws {
        freezeClock()
        session.progressThrottle.interval = 0.05
        session.publish(running(0, 0))
        session.publishProgress(running(1, 100))
        session.publishProgress(running(50, 100))

        session.cancel(keepingModelReadiness: true)
        session.publish(running(0, 0))
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(session.status, running(0, 0))
        XCTAssertFalse(host.recorded.contains(running(50, 100)))
    }

    func testShutDownLeavesNoWaitingStep() {
        freezeClock()
        session.publish(running(0, 0))
        session.publishProgress(running(1, 100))
        session.publishProgress(running(2, 100))
        XCTAssertTrue(session.hasLiveTasks)

        session.shutDown()
        XCTAssertFalse(session.progressThrottle.hasLiveTask)
        XCTAssertFalse(session.hasLiveTasks)
    }
}
