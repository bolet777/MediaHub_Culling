import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 093 : un seul import de modèle à la fois, même après une annulation ; la fin d'un import
/// qui n'est plus le courant ne touche pas l'état ; pas de restauration pendant un import.
@MainActor
final class SemanticModelImportRaceTests: XCTestCase {
    private var support: URL!
    private var storeDirectory: URL!
    private var imports: ScriptedImports!

    override func setUpWithError() throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-import-race-\(UUID().uuidString)", isDirectory: true)
        storeDirectory = support.appendingPathComponent("SemanticModel", isDirectory: true)
        try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
        imports = ScriptedImports()
    }

    override func tearDown() {
        imports?.releaseAll(with: .failure(.cancelled))
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: storeDirectory.path)
        try? FileManager.default.removeItem(at: support)
    }

    /// US1.1, US1.2 : annuler puis relancer ne lance pas un second import tant que le premier tourne.
    func testCancelThenRestartWaitsForTheFirstImportToStop() async throws {
        let model = try makeModel(store: emptyStore())
        model.beginSemanticModelImport()
        try await waitUntil { self.imports.calls == 1 }
        model.cancelSemanticModelImport()
        model.beginSemanticModelImport()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(imports.calls, 1, "le second import attend la fin du premier")
        XCTAssertTrue(isImporting(model), "l'import annulé est encore affiché tant qu'il tourne")

        imports.release(0, with: .failure(.cancelled))
        try await waitUntil { model.semanticModel.semanticModelImportScope == nil }
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .absent)
        XCTAssertNil(model.semanticModel.contentSearchImportFailure)

        model.beginSemanticModelImport()
        try await waitUntil { self.imports.calls == 2 }
    }

    /// FR-002 : après une annulation, un refus rendu par l'import n'affiche pas de message.
    func testARefusalAfterCancellationShowsNoMessage() async throws {
        let model = try makeModel(store: emptyStore())
        model.beginSemanticModelImport()
        try await waitUntil { self.imports.calls == 1 }
        model.cancelSemanticModelImport()
        model.beginSemanticModelImport()
        imports.release(0, with: .failure(.manifestMissing))
        try await waitUntil { !self.isImporting(model) }
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNil(model.semanticModel.contentSearchImportFailure)
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .absent)
    }

    /// US1.4 : une étape tardive d'un import fini ne change pas l'état de l'import courant.
    func testAStepFromAFinishedImportIsIgnored() async throws {
        let model = try makeModel(store: emptyStore())
        model.beginSemanticModelImport()
        try await waitUntil { self.imports.calls == 1 }
        let lateStep = try XCTUnwrap(imports.step(0))
        model.cancelSemanticModelImport()
        imports.release(0, with: .failure(.cancelled))
        try await waitUntil { model.semanticModel.semanticModelImportScope == nil }
        model.beginSemanticModelImport()
        try await waitUntil { self.imports.calls == 2 }
        let current = model.semanticModel.contentSearchModelAvailability
        lateStep(.checkingText)
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, current)
    }

    /// US1.3 : un succès rendu malgré l'annulation est appliqué ; le disque contient ce modèle.
    func testASuccessAfterCancellationIsApplied() async throws {
        let (store, package) = try storeWithImportedPackage()
        try store.clearUserReplacementMarker()
        let model = try makeModel(store: store)
        model.beginSemanticModelImport()
        try await waitUntil { self.imports.calls == 1 }
        model.cancelSemanticModelImport()
        imports.release(0, with: .success(package))
        try await waitUntil { model.semanticModel.semanticModelImportScope == nil }
        XCTAssertTrue(hasReplacementMarker())
        XCTAssertEqual(model.semanticModel.contentSearchModelSource, .userReplacement)
    }

    /// US2.1 : la restauration est refusée pendant un import ; l'import peut ensuite finir.
    func testRestoreIsRefusedWhileImporting() async throws {
        let (store, package) = try storeWithImportedPackage()
        let model = try makeModel(store: store)
        model.beginSemanticModelImport()
        try await waitUntil { self.imports.calls == 1 }
        model.confirmSemanticModelRestore()
        model.confirmRedundantImportRemoval()
        XCTAssertTrue(hasReplacementMarker(), "le marqueur n'est pas retiré pendant l'import")
        XCTAssertNotNil(try store.activePackage(), "le paquet n'est pas retiré pendant l'import")
        imports.release(0, with: .success(package))
        try await waitUntil { model.semanticModel.semanticModelImportScope == nil }
        XCTAssertTrue(hasReplacementMarker())
    }

    /// US3.1 : une restauration qui ne peut rien retirer le dit, et la source reste le remplacement.
    func testAFailedRestoreIsReported() async throws {
        let (store, _) = try storeWithImportedPackage()
        let model = try makeModel(store: store)
        model.semanticModel.setSource(.userReplacement)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: storeDirectory.path)
        model.confirmSemanticModelRestore()
        XCTAssertEqual(model.semanticModel.semanticModelMaintenanceFailure, ContentSearchText.Settings.restoreFailed)
        XCTAssertTrue(hasReplacementMarker())
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: storeDirectory.path)
        model.beginSemanticModelImport()
        XCTAssertNil(model.semanticModel.semanticModelMaintenanceFailure, "effacé à l'action suivante sur le modèle")
    }

    // MARK: - Aides

    private func isImporting(_ model: AppModel) -> Bool {
        if case .importing = model.semanticModel.contentSearchModelAvailability { return true }
        return false
    }

    private func hasReplacementMarker() -> Bool {
        FileManager.default.fileExists(
            atPath: storeDirectory.appendingPathComponent(SemanticModelStore.userReplacementMarkerFileName).path
        )
    }

    private func emptyStore() -> SemanticModelStore {
        SemanticModelStore(semanticModelDirectory: storeDirectory, pairedImageSpace: .testMockV1)
    }

    private func storeWithImportedPackage() throws -> (SemanticModelStore, SemanticModelStoredPackage) {
        let built = try SemanticTextPackageFixtures.writeImportablePackage()
        addTeardownBlock { try? FileManager.default.removeItem(at: built.root) }
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: built.imageSpace,
            trialLoader: AcceptingTrialLoader(),
            diskSpace: AmpleDiskSpace()
        )
        let semaphore = DispatchSemaphore(value: 0)
        let box = ResultBox()
        Task.detached {
            box.value = await store.importPackage(
                from: built.root,
                textEncoder: MockSemanticTextEncoder(),
                tokenize: { _ in Array(repeating: Int32(1), count: 64) }
            )
            semaphore.signal()
        }
        semaphore.wait()
        guard case .success(let package) = box.value else { throw XCTSkip("paquet synthétique non importé") }
        try store.markUserReplacementActive(packageID: package.packageID)
        return (store, package)
    }

    private func makeModel(store: SemanticModelStore) throws -> AppModel {
        let folder = support.appendingPathComponent("source", isDirectory: true)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            preferences: UserDefaults(suiteName: "culling-import-race-\(UUID().uuidString)")!,
            chooseFolder: { nil },
            chooseSemanticModelFolder: { folder },
            chooseSemanticModelRemovalConfirmation: { true }
        )
        model.testingSetSemanticModelStore(store)
        model.semanticModel.testingTrustInjectedEmbeddedRoot = true
        model.semanticModel.testingIgnoreDevelopmentSemanticRoot = true
        model.semanticModel.semanticModelImportRunner = imports.runner
        return model
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(condition())
    }
}

/// Import injecté : chaque appel attend que le test le libère avec un résultat choisi.
private final class ScriptedImports: @unchecked Sendable {
    typealias Outcome = Result<SemanticModelStoredPackage, SemanticModelImportRefusal>
    private let lock = NSLock()
    private var waiting: [CheckedContinuation<Outcome, Never>?] = []
    private var steps: [@Sendable (SemanticModelImportStep) -> Void] = []

    var calls: Int { lock.withLock { waiting.count } }

    var runner: SemanticModelImportRunner {
        SemanticModelImportRunner { [self] _, _, _, onStep in
            await withCheckedContinuation { continuation in
                lock.withLock {
                    waiting.append(continuation)
                    steps.append(onStep)
                }
            }
        }
    }

    func step(_ index: Int) -> (@Sendable (SemanticModelImportStep) -> Void)? {
        lock.withLock { index < steps.count ? steps[index] : nil }
    }

    func release(_ index: Int, with outcome: Outcome) {
        let continuation: CheckedContinuation<Outcome, Never>? = lock.withLock {
            guard index < waiting.count else { return nil }
            defer { waiting[index] = nil }
            return waiting[index]
        }
        continuation?.resume(returning: outcome)
    }

    func releaseAll(with outcome: Outcome) {
        let count = lock.withLock { waiting.count }
        for index in 0..<count { release(index, with: outcome) }
    }
}

private final class ResultBox: @unchecked Sendable {
    var value: Result<SemanticModelStoredPackage, SemanticModelImportRefusal>?
}

private struct AcceptingTrialLoader: SemanticTextModelTrialLoading, Sendable {
    func verifyTrialLoad(textBundle: SemanticTextBundle) throws {}
}

private struct AmpleDiskSpace: SemanticModelDiskSpaceProviding, Sendable {
    func availableBytes(at directory: URL) throws -> Int64 { 2_000_000_000 }
}
