import AppKit
@testable import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest
@testable import MediaHubCulling

/// Slice 012, T017 et T018 : pendant une lecture ou une découverte **par lots**, l'utilisateur garde la main.
/// Vrai `AppModel` hors écran, catalogue et dossiers temporaires, petites images synthétiques, lecteur et observateur de
/// fichiers **contrôlés** (ils bloquent à un numéro de lecture précis : aucune attente arbitraire, toute attente est
/// bornée et échoue explicitement). Ce sont des preuves de logique, pas des mesures : voir `measures.md`.
@MainActor
final class IndexingResponsivenessTests: XCTestCase {
    private var folders: [TemporaryLibrary] = []
    private var support: URL!
    private var preferencesName = ""
    private var models: [AppModel] = []
    private var gates: [Gate] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-responsiveness-\(UUID().uuidString)")
        preferencesName = "culling-responsiveness-\(UUID().uuidString)"
    }

    override func tearDown() async throws {
        // Libère tout lecteur encore bloqué avant l'arrêt du modèle.
        gates.forEach { $0.releaseForever() }
        models.forEach { $0.shutDown() }
        models = []
        folders.forEach { $0.remove() }
        folders = []
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: Aides

    /// Point d'arrêt contrôlé : bloque au `number`-ième passage (filtré par un morceau de chemin), jusqu'à la libération.
    final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        private var open = false
        private let reachedSemaphore = DispatchSemaphore(value: 0)
        private let releaseSemaphore = DispatchSemaphore(value: 0)
        let blockAt: Int
        let onlyInPath: String?
        init(blockAt: Int, onlyInPath: String? = nil) { self.blockAt = blockAt; self.onlyInPath = onlyInPath }

        func pass(path: String) {
            if let onlyInPath, !path.contains(onlyInPath) { return }
            lock.lock(); count += 1; let now = count; let isOpen = open; lock.unlock()
            guard now == blockAt, !isOpen else { return }
            reachedSemaphore.signal()
            _ = releaseSemaphore.wait(timeout: .now() + 60)   // borne de sécurité : jamais bloqué pour toujours
        }

        var passes: Int { lock.lock(); defer { lock.unlock() }; return count }
        func release() { releaseSemaphore.signal() }
        func releaseForever() { lock.lock(); open = true; lock.unlock(); releaseSemaphore.signal() }

        /// Attend (borné) que le point d'arrêt soit atteint.
        func waitUntilReached(timeout: TimeInterval = 30) async -> Bool {
            await withCheckedContinuation { continuation in
                DispatchQueue.global().async { [reachedSemaphore] in
                    continuation.resume(returning: reachedSemaphore.wait(timeout: .now() + timeout) == .success)
                }
            }
        }
    }

    private struct GatedReader: KeywordMetadataReading {
        let inner = PerfFixtures.SyntheticReader(.uniform)
        let gate: Gate
        func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult { inner.readImage(at: url, fileExtension: fileExtension) }
        func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
            gate.pass(path: url.path)
            return inner.readImageWithPeople(at: url, fileExtension: fileExtension)
        }
    }

    private struct GatedFileObserver: FileObserving {
        let gate: Gate
        let system = SystemFileObserver()
        func rootIdentity(of root: URL) -> RootIdentity { system.rootIdentity(of: root) }
        func observe(fileAt url: URL, root: RootIdentity, at date: Date) -> Observation? {
            gate.pass(path: url.path)
            return system.observe(fileAt: url, root: root, at: date)
        }
    }

    private func folder(photos: Int) throws -> TemporaryLibrary {
        let library = try TemporaryLibrary(prefix: "culling-responsiveness-lib")
        _ = try PerformanceDemo.populate(library, count: photos)
        folders.append(library)
        return library
    }

    private func makeModel(reader: KeywordMetadataReading? = nil, batchSize: Int = 10) async -> AppModel {
        let preferences = UserDefaults(suiteName: preferencesName)!
        let indexer: @Sendable (Catalog) -> any KeywordIndexing = { catalog in
            guard let reader else { return KeywordIndexer(catalog: catalog) }
            return KeywordIndexer(
                catalog: catalog, reader: reader,
                policy: IndexerBatchPolicy(batchSize: batchSize, maximumWriteDelay: 1_000_000),
                clock: { Date(timeIntervalSince1970: 0) })
        }
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"), cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: preferences, keywordIndexer: indexer, chooseFolder: { nil })
        models.append(model)
        await model.start()?.value
        return model
    }

    private func metaRows(_ catalog: Catalog, library: Int64) throws -> Int {
        try catalog.pool.read {
            try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM src_meta JOIN src_asset ON src_asset.id = asset_id WHERE root_id = ?", arguments: [library]) ?? -1
        }
    }

    // MARK: T017 : décision pendant une lecture par lots

    func testADecisionPostedWhileBatchesAreBeingReadIsWrittenWholeAndReadingCompletesWithoutLoss() async throws {
        let gate = Gate(blockAt: 25)
        gates.append(gate)
        let model = await makeModel(reader: GatedReader(gate: gate))
        await model.add(folder: try folder(photos: 60).root)
        let reached = await gate.waitUntilReached()
        XCTAssertTrue(reached, "la lecture atteint son point d'arrêt (25e photo)")
        try await PerfModel.wait("60 photos affichées", timeout: 30) { model.photos.count == 60 }
        let catalog = try XCTUnwrap(PerfModel.catalog(of: model))
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertEqual(try metaRows(catalog, library: libraryID), 20, "deux lots validés ; les 5 photos suivantes attendent leur lot")

        // Décisions posées PENDANT la lecture : une photo déjà rangée, une pas encore lue.
        let readOne = model.photos[0].id, notYetRead = model.photos[59].id
        model.selectedPhotoID = readOne
        model.decide(.keep)
        model.selectedPhotoID = notYetRead
        model.decide(.reject)
        XCTAssertNil(model.decisionState.decisionError)
        try await PerfModel.wait("décisions publiées", timeout: 10) { model.decisionState.decisions[readOne] == .keep && model.decisionState.decisions[notYetRead] == .reject }
        XCTAssertEqual(try catalog.decisions(inLibrary: libraryID)[readOne], .keep)
        XCTAssertEqual(try catalog.decisions(inLibrary: libraryID)[notYetRead], .reject)

        gate.release()
        try await PerfModel.wait("lecture terminée", timeout: 60) { model.libraryRun.activeRun == nil && model.libraryRun.keywordIndexing == .idle }
        XCTAssertEqual(try metaRows(catalog, library: libraryID), 60, "aucune photo perdue")
        XCTAssertEqual(try catalog.decisions(inLibrary: libraryID)[readOne], .keep, "relue identique après la lecture")
        XCTAssertEqual(try catalog.decisions(inLibrary: libraryID)[notYetRead], .reject)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
        XCTAssertNil(model.keywordError)
        XCTAssertNil(model.decisionState.decisionError)
    }

    // MARK: T017 : changement de bibliothèque pendant la lecture

    func testChangingLibraryWhileReadingStartsNoTransactionForTheOldScopeAndLeavesTheNewOneUntouched() async throws {
        let first = try folder(photos: 60)
        let second = try folder(photos: 20)
        let gate = Gate(blockAt: 12, onlyInPath: first.root.lastPathComponent)
        gates.append(gate)
        let model = await makeModel(reader: GatedReader(gate: gate))
        await model.add(folder: first.root)
        let reached = await gate.waitUntilReached()
        XCTAssertTrue(reached)
        let catalog = try XCTUnwrap(PerfModel.catalog(of: model))
        let firstID = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertEqual(try metaRows(catalog, library: firstID), 10, "un lot validé ; 2 photos lues attendent")

        await model.add(folder: second.root)           // changement de bibliothèque : l'ancienne portée est annulée
        let secondID = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertNotEqual(firstID, secondID)
        gate.release()                                  // la lecture bloquée de l'ancienne portée reprend, annulée

        try await PerfModel.wait("seconde bibliothèque lue", timeout: 60) {
            model.photos.count == 20 && model.libraryRun.activeRun == nil && model.libraryRun.keywordIndexing == .idle
        }
        XCTAssertEqual(try metaRows(catalog, library: secondID), 20, "la nouvelle bibliothèque est lue en entier")
        XCTAssertEqual(try metaRows(catalog, library: firstID), 10, "aucune transaction ne commence après l'annulation : les 2 photos en attente sont abandonnées")
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current, "le bilan de l'ancienne portée n'a aucun effet sur la nouvelle")
        XCTAssertNil(model.keywordError)
    }

    // MARK: T018 : gardes de bout en bout pendant une découverte par lots

    func testSingleAndGroupDecisionsDuringBatchDiscoveryAreNeitherLostNorRefused() async throws {
        let gate = Gate(blockAt: 30)
        gates.append(gate)
        let model = await makeModel()
        model.fileObserver = GatedFileObserver(gate: gate)
        await model.add(folder: try folder(photos: 100).root)
        let reached = await gate.waitUntilReached()
        XCTAssertTrue(reached, "la découverte atteint son point d'arrêt (30e fichier)")
        try await PerfModel.wait("premier lot affiché", timeout: 30) { model.photos.count == 20 }
        let catalog = try XCTUnwrap(PerfModel.catalog(of: model))
        let libraryID = try XCTUnwrap(model.selectedLibraryID)

        let single = model.photos[0].id
        let group = [model.photos[1].id, model.photos[2].id, model.photos[3].id]
        model.selectedPhotoID = single
        model.decide(.keep)
        model.applySelection(SelectionState(order: group, anchor: group[0]))
        model.decideGroup(.reject)
        XCTAssertNil(model.decisionState.decisionError, "aucune décision refusée pendant la découverte")
        try await PerfModel.wait("décisions publiées", timeout: 10) {
            model.decisionState.decisions[single] == .keep && group.allSatisfy { model.decisionState.decisions[$0] == .reject }
        }

        gate.release()
        try await PerfModel.wait("découverte terminée", timeout: 60) { model.photos.count == 100 && model.libraryRun.activeRun == nil }
        let stored = try catalog.decisions(inLibrary: libraryID)
        XCTAssertEqual(stored[single], .keep)
        for id in group { XCTAssertEqual(stored[id], .reject) }
        XCTAssertEqual(stored.count, 4, "ni décision perdue, ni décision inventée")
        XCTAssertNil(model.decisionState.decisionError)
    }

    func testAFailingDecisionDuringIndexingKeepsTheNonModalMessageAndTheReadingGoesOn() async throws {
        let gate = Gate(blockAt: 15)
        gates.append(gate)
        let model = await makeModel(reader: GatedReader(gate: gate))
        await model.add(folder: try folder(photos: 40).root)
        let reached = await gate.waitUntilReached()
        XCTAssertTrue(reached)
        try await PerfModel.wait("40 photos", timeout: 30) { model.photos.count == 40 }
        let catalog = try XCTUnwrap(PerfModel.catalog(of: model))
        try TestCatalog.rawExecute(
            "CREATE TRIGGER refuse_decision BEFORE INSERT ON cull_decision BEGIN SELECT RAISE(ABORT, 'disque plein'); END;",
            at: catalog.databaseURL)

        model.selectedPhotoID = model.photos[0].id
        model.decide(.keep)
        let message = try XCTUnwrap(model.decisionState.decisionError, "l'échec est signalé, sans alerte")
        XCTAssertTrue(message.hasPrefix("La décision n'a pas pu être enregistrée"), message)
        XCTAssertTrue(message.hasSuffix("La photo garde sa décision précédente."))
        XCTAssertNil(model.decisionState.decisions[model.photos[0].id], "rien n'est affiché qui ne soit au catalogue")

        gate.release()
        try await PerfModel.wait("lecture terminée", timeout: 60) { model.libraryRun.activeRun == nil && model.libraryRun.keywordIndexing == .idle }
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertEqual(try metaRows(catalog, library: libraryID), 40, "la lecture par lots n'est pas arrêtée par un échec de décision")
    }

    /// V-44-15 : décision possible pendant une indexation sémantique (barrière encodeur).
    func testDecisionDuringSemanticIndexingIsNotRefused() async throws {
        let barrier = SignallingBarrierSemanticImageEncoder()
        let entered = EncodeInvocationTracker()
        barrier.onEncodeEntered { entered.recordEncode() }
        let preferences = UserDefaults(suiteName: preferencesName)!
        let services: SemanticIndexingServices = .testMock(encoder: { _ in barrier })
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: services,
            chooseFolder: { nil }
        )
        model.semanticSession.systemConditionMonitoring = SystemConditionMonitoring(
            thermal: FakeThermalStateProvider(thermalState: .nominal),
            power: FakePowerStateProvider()
        )
        models.append(model)
        await model.start()?.value
        let library = try folder(photos: 4)
        await model.add(folder: library.root)
        try await PerfModel.wait("photos chargées", timeout: 30) { model.photos.count == 4 }
        model.applySemanticModelReadiness(.ready)
        model.startSemanticIndexing()
        try await PerfModel.wait("encodeur bloqué", timeout: 15) { entered.encodeCallCount >= 1 }
        model.selectedPhotoID = model.photos[0].id
        model.decide(.keep)
        XCTAssertNil(model.decisionState.decisionError)
        try await PerfModel.wait("décision publiée", timeout: 10) { model.decisionState.decisions[model.photos[0].id] == .keep }
        barrier.releaseBarrier()
    }
}
