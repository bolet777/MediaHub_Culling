import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, C9 : état du modèle sémantique (confirmations, échecs, disponibilité publiée) gardé pendant
/// l'extraction de son type.
@MainActor
final class SemanticModelCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private func changes(_ action: () -> Void) -> Int {
        var count = 0
        let sink = host.model.objectWillChange.sink { count += 1 }
        action()
        sink.cancel()
        return count
    }

    func testConfirmationsAreAskedThenCancelled() {
        let model = host.model!
        XCTAssertFalse(model.semanticModel.pendingSemanticModelReplacement)
        let replacement = changes { model.requestSemanticModelReplacement() }
        XCTAssertTrue(model.semanticModel.pendingSemanticModelReplacement)
        let cancelled = changes { model.cancelSemanticModelReplacement() }
        XCTAssertFalse(model.semanticModel.pendingSemanticModelReplacement)

        let restore = changes { model.requestSemanticModelRestore() }
        XCTAssertTrue(model.semanticModel.pendingSemanticModelRestore)
        model.cancelSemanticModelRestore()
        XCTAssertFalse(model.semanticModel.pendingSemanticModelRestore)

        let removal = changes { model.requestRedundantImportRemoval() }
        XCTAssertTrue(model.semanticModel.pendingRedundantImportRemoval)
        XCTAssertNotEqual(model.semanticModel.contentSearchModelSource, .embedded)
        let confirmed = changes { model.confirmRedundantImportRemoval() }
        XCTAssertFalse(model.semanticModel.pendingRedundantImportRemoval, "la confirmation se ferme")
        XCTAssertNil(model.semanticModel.semanticModelMaintenanceFailure, "sans copie embarquée, rien n'est retiré")
        XCTAssertEqual([replacement, cancelled, restore, removal, confirmed], [1, 1, 1, 1, 1])
    }

    func testAPublishedAvailabilityIsTracedAndMovesTheReadiness() {
        let model = host.model!
        let before = model.semanticModel.contentSearchAvailabilityTrace.count
        let verifying = changes { model.applyContentSearchModelAvailability(.verifying) }
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .verifying)
        XCTAssertEqual(model.semanticModel.contentSearchAvailabilityTrace.count, before + 1)
        XCTAssertEqual(model.semanticModel.contentSearchAvailabilityTrace.last, .verifying)
        XCTAssertEqual(model.semanticModelReadiness, .unconfigured)

        let invalid = changes { model.applyContentSearchModelAvailability(.invalid(notice: .reimportRequired)) }
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .invalid(notice: .reimportRequired))
        if case .unavailable = model.semanticModelReadiness {} else { XCTFail("modèle indisponible") }

        let dismissed = changes { model.dismissContentSearchImportFailure() }
        XCTAssertNil(model.semanticModel.contentSearchImportFailure)
        XCTAssertNil(model.semanticModel.semanticModelImportScope, "aucun import en cours")
        model.cancelSemanticModelImport()
        XCTAssertNil(model.semanticModel.semanticModelImportScope)
        XCTAssertEqual([verifying, invalid, dismissed], [2, 2, 1])
    }

    func testARunningImportRefusesAReplacementAndARestoreThenFreesItsPlace() async throws {
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-semantic-char-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: support) }
        let storeDirectory = support.appendingPathComponent("SemanticModel", isDirectory: true)
        try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
        let folder = support.appendingPathComponent("source", isDirectory: true)
        let gate = ImportGate()
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            preferences: UserDefaults(suiteName: "culling-semantic-char-\(UUID().uuidString)")!,
            chooseFolder: { nil },
            chooseSemanticModelFolder: { folder },
            chooseSemanticModelRemovalConfirmation: { true }
        )
        model.testingSetSemanticModelStore(SemanticModelStore(semanticModelDirectory: storeDirectory, pairedImageSpace: .testMockV1))
        model.semanticModel.testingTrustInjectedEmbeddedRoot = true
        model.semanticModel.testingIgnoreDevelopmentSemanticRoot = true
        model.semanticModel.semanticModelImportRunner = gate.runner

        model.beginSemanticModelImport()
        await waitUntil { gate.calls == 1 }
        XCTAssertNotNil(model.semanticModel.semanticModelImportScope)
        model.requestSemanticModelReplacement()
        XCTAssertFalse(model.semanticModel.pendingSemanticModelReplacement, "pas de remplacement pendant un import")
        model.requestSemanticModelRestore()
        XCTAssertTrue(model.semanticModel.pendingSemanticModelRestore, "la demande s'affiche")
        model.confirmSemanticModelRestore()
        XCTAssertFalse(model.semanticModel.pendingSemanticModelRestore)
        if case .importing = model.semanticModel.contentSearchModelAvailability {} else { XCTFail("l'import continue") }

        gate.release(.failure(.cancelled))
        await waitUntil { model.semanticModel.semanticModelImportScope == nil }
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .absent)
        XCTAssertNil(model.semanticModel.contentSearchImportFailure, "un refus « annulé » n'a pas de message")
        model.requestSemanticModelReplacement()
        XCTAssertTrue(model.semanticModel.pendingSemanticModelReplacement, "la place est libre")
        model.cancelSemanticModelReplacement()
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        let deadline = Date().addingTimeInterval(5)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition())
    }
}

/// Import injecté qui attend que le test le libère.
private final class ImportGate: @unchecked Sendable {
    typealias Outcome = Result<SemanticModelStoredPackage, SemanticModelImportRefusal>
    private let lock = NSLock()
    private var waiting: [CheckedContinuation<Outcome, Never>] = []
    private var count = 0

    var calls: Int { lock.withLock { count } }

    var runner: SemanticModelImportRunner {
        SemanticModelImportRunner { [self] _, _, _, _ in
            await withCheckedContinuation { continuation in
                lock.withLock {
                    waiting.append(continuation)
                    count += 1
                }
            }
        }
    }

    func release(_ outcome: Outcome) {
        let pending: [CheckedContinuation<Outcome, Never>] = lock.withLock {
            defer { waiting.removeAll() }
            return waiting
        }
        pending.forEach { $0.resume(returning: outcome) }
    }
}
