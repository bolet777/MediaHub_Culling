import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Session d'analyse (slice 067) avec un hôte factice : ni `AppModel`, ni catalogue, ni modèle. Les parcours qui
/// demandent un vrai run (rappels périmés, changement de bibliothèque) restent dans `AppModelSemanticIndexingTests` et
/// `SemanticBackgroundRobustnessTests`.
@MainActor
final class SemanticSearchSessionTests: XCTestCase {
    private var suite: String!
    private var preferences: UserDefaults!
    private var host: FakeSemanticSessionHost!
    private var session: SemanticSearchSession!

    override func setUp() async throws {
        suite = "SemanticSearchSessionTests.\(UUID().uuidString)"
        preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        session = SemanticSearchSession(preferences: preferences)
        host = FakeSemanticSessionHost()
        session.host = host
        session.testingClock = FakeAutoStartClock()
    }

    override func tearDown() async throws {
        session?.shutDown()
        SemanticForceResumeHolder.shared.set(false)
        if let suite { UserDefaults().removePersistentDomain(forName: suite) }
    }

    private func decision(pause: Bool, reason: SystemThrottleReason?) -> SemanticWorkerCapDecision {
        SemanticWorkerCapDecision(maxWorkers: pause ? 0 : 1, shouldPause: pause, throttleReason: reason)
    }

    // MARK: Run

    func testStartWithoutCatalogReportsTheBlockAndStartsNothing() {
        session.start()
        XCTAssertEqual(host.blockedMessages, [ContentSearchText.Analysis.catalogUnavailable])
        XCTAssertFalse(session.isRunning)
        XCTAssertNil(session.runScope)
        XCTAssertEqual(session.status.phase, .idle)
    }

    func testPublishRecordsTheStatusAndProgressThenNotifiesTheHost() {
        session.publish(SemanticIndexingStatus(phase: .running(completed: 3, total: 10)))
        XCTAssertEqual(session.status.phase, .running(completed: 3, total: 10))
        XCTAssertEqual(session.progressSnapshot?.done, 3)
        XCTAssertEqual(session.progressSnapshot?.total, 10)
        session.publish(SemanticIndexingStatus(phase: .idle))
        XCTAssertEqual(session.progressSnapshot?.done, 3, "l'instantané survit au retour à l'arrêt")
        XCTAssertEqual(host.recorded.map(\.phase), [.running(completed: 3, total: 10), .idle])
    }

    func testCancelReturnsToIdleAndUnconfiguresOnlyWhenAskedAndWithoutABundle() {
        host.semanticModelReadiness = .ready
        session.publish(SemanticIndexingStatus(phase: .running(completed: 1, total: 4)))
        session.cancel(keepingModelReadiness: true)
        XCTAssertEqual(session.status.phase, .idle)
        XCTAssertEqual(host.semanticModelReadiness, .ready)
        session.cancel()
        XCTAssertEqual(host.semanticModelReadiness, .ready, "services avec paquet : la préparation reste")
        host.semanticServices = .productionUnconfigured()
        session.cancel()
        XCTAssertEqual(host.semanticModelReadiness, .unconfigured)
    }

    // MARK: Pause de la personne

    func testUserPauseIsRememberedAndOutranksAutomaticRestarts() {
        session.pause()
        XCTAssertTrue(session.loadPolicy().userPaused)
        XCTAssertNotNil(session.loadPolicy().userPausedAt)

        // Reprise système, reprise forcée et démarrage automatique s'arrêtent tous avant d'atteindre l'hôte.
        session.start(clearingUserPause: false)
        session.resumeDespiteSystemConditions()
        session.setAutoAnalyzeEnabled(true)
        XCTAssertTrue(host.blockedMessages.isEmpty)
        XCTAssertNil(session.autoStartScheduleToken)
        XCTAssertTrue(session.loadPolicy().userPaused)
    }

    func testResumeClearsThePauseThenStarts() {
        session.resume()
        XCTAssertTrue(host.blockedMessages.isEmpty, "rien à reprendre sans pause")
        session.pause()
        session.resume()
        XCTAssertFalse(session.loadPolicy().userPaused)
        XCTAssertNil(session.loadPolicy().userPausedAt)
        XCTAssertEqual(host.blockedMessages, [ContentSearchText.Analysis.catalogUnavailable], "le démarrage a été tenté")
    }

    func testExplicitStartClearsTheUserPause() {
        session.pause()
        session.start()
        XCTAssertFalse(session.loadPolicy().userPaused)
    }

    func testResumeDespiteSystemConfirmationFlag() {
        session.requestResumeDespiteSystemConditions()
        XCTAssertTrue(session.isResumeDespiteSystemConfirmationPresented)
        session.cancelResumeDespiteSystemConfirmation()
        XCTAssertFalse(session.isResumeDespiteSystemConfirmationPresented)
        session.requestResumeDespiteSystemConditions()
        session.confirmResumeDespiteSystemConditions()
        XCTAssertFalse(session.isResumeDespiteSystemConfirmationPresented)
        XCTAssertEqual(host.blockedMessages.count, 1, "la confirmation tente un démarrage")
    }

    // MARK: Conditions système

    func testSystemDecisionWithoutRunSetsThenClearsThePauseReason() {
        session.handleWorkerCapDecision(decision(pause: true, reason: .batteryLow))
        XCTAssertEqual(session.systemPauseReason, .batteryLow)
        XCTAssertNil(session.systemThrottleReason)

        session.handleWorkerCapDecision(decision(pause: false, reason: .thermalFair))
        XCTAssertNil(session.systemPauseReason)
        XCTAssertEqual(session.systemThrottleReason, .thermalFair)
    }

    func testForcedResumeHoldsUntilTheSystemReasonChanges() {
        session.resumeDespiteSystemConditions()
        session.handleWorkerCapDecision(decision(pause: true, reason: .batteryLow))
        XCTAssertNil(session.systemPauseReason, "reprise forcée : pas de pause système")
        XCTAssertEqual(session.systemThrottleReason, .batteryLow)

        // Les conditions changent : la reprise forcée est levée, la pause suivante compte de nouveau.
        session.handleWorkerCapDecision(decision(pause: false, reason: nil))
        session.handleWorkerCapDecision(decision(pause: true, reason: .thermalCritical))
        XCTAssertEqual(session.systemPauseReason, .thermalCritical)
    }

    func testTickReadsTheMonitoredConditions() {
        let power = FakePowerStateProvider(isOnACPower: false, batteryLevelPercent: 12, isLowPowerModeEnabled: false)
        session.systemConditionMonitoring = SystemConditionMonitoring(
            thermal: FakeThermalStateProvider(thermalState: .nominal), power: power
        )
        session.tickSystemConditions()
        XCTAssertEqual(session.systemPauseReason, .batteryLow)
    }

    // MARK: Démarrage automatique

    func testAutoStartIsNotScheduledWithoutACatalog() {
        session.setAutoAnalyzeEnabled(true)
        XCTAssertNil(session.autoStartScheduleToken)
        XCTAssertNil(session.autoStartCountdownSeconds())
    }

    func testCancellingAutoStartFromTheUserTurnsItOff() {
        session.setAutoAnalyzeEnabled(true)
        session.cancelAutoStartFromUser()
        XCTAssertFalse(session.loadPolicy().autoAnalyzeEnabled)
        XCTAssertNil(session.autoStartScheduleToken)
    }

    // MARK: Arrêt

    func testShutDownLeavesNoTaskBehind() {
        session.startSystemConditionMonitoring()
        session.publish(SemanticIndexingStatus(phase: .running(completed: 1, total: 2)))
        session.cancel(keepingModelReadiness: true)
        XCTAssertTrue(session.hasLiveTasks)
        session.shutDown()
        XCTAssertFalse(session.hasLiveTasks)
        XCTAssertFalse(session.isRunning)
        XCTAssertEqual(session.status.phase, .idle)
    }

    /// Avant la slice 067, la surveillance système (boucle d'une seconde) survivait à `AppModel.shutDown()`.
    func testAppModelShutDownStopsTheSession() async throws {
        let app = try SelectionTestHost()
        await app.open()
        XCTAssertTrue(app.model.semanticSession.hasLiveTasks, "surveillance système lancée au démarrage")
        app.close()
        XCTAssertFalse(app.model.semanticSession.hasLiveTasks)
        XCTAssertFalse(app.model.semanticSession.isRunning)
    }

    func testHostIsNotRetained() {
        weak var weakHost = host
        host = nil
        XCTAssertNil(weakHost)
        XCTAssertNil(session.host)
    }
}

@MainActor
private final class FakeSemanticSessionHost: SemanticSessionHost {
    var semanticHostCatalog: Catalog?
    var semanticHostAccess: LibraryAccess?
    var semanticHostIsUsable = true
    var selectedLibraryID: Int64?
    var listed: Set<Int64> = []
    var semanticServices: SemanticIndexingServices = .testMock(encoder: { _ in DeterministicSemanticImageEncoder() })
    var semanticModelReadiness: SemanticModelReadiness = .unconfigured
    var semanticHostModelIsReadyForIndexing = true
    private(set) var recorded: [SemanticIndexingStatus] = []
    private(set) var blockedMessages: [String] = []

    func semanticHostListsLibrary(_ id: Int64) -> Bool { listed.contains(id) }
    func applySemanticModelReadiness(_ readiness: SemanticModelReadiness) { semanticModelReadiness = readiness }
    func semanticSessionDidRecord(_ status: SemanticIndexingStatus) { recorded.append(status) }
    func publishContentSearchAnalysisStartBlocked(_ message: String) { blockedMessages.append(message) }
    func semanticHostClearStartBlocked() {}
    func refreshContentSearchPanelPresentation() {}
    func semanticHostFolderSession(_ id: Int64) -> FolderSession? { nil }
    func semanticHostStoreFolderSession(_ session: FolderSession, for id: Int64) {}
}
