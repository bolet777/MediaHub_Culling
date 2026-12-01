import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Lecture des mots-clés vue du modèle réel (slice 003, jalon 1) : la grille
/// n'attend pas la lecture, la photo sélectionnée n'affiche jamais les mots-clés
/// d'une autre, une lecture lente ou en échec ne laisse rien d'ancien à l'écran.
/// Dossiers, catalogue et préférences temporaires.
@MainActor
final class KeywordPanelTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var other: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-keyword-model-\(UUID().uuidString)")
        preferencesName = "culling-test-preferences-\(UUID().uuidString)"
        folder = try TemporaryLibrary(prefix: "culling-keyword-panel")
        other = try TemporaryLibrary(prefix: "culling-keyword-panel-other")
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"], digiKamTagsList: ["Lieux/Architecture"]), shade: 0.2), to: "a.jpg", in: folder)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Paris"]), shade: 0.4), to: "b.jpg", in: folder)
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.6), to: "c.jpg", in: folder)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Autre"]), shade: 0.8), to: "z.jpg", in: other)
    }

    override func tearDown() async throws {
        models.forEach { $0.shutDown() }
        models = []
        folder.remove()
        other.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Aides

    private actor Gate {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async {
            if isOpen { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func open() {
            isOpen = true
            waiters.forEach { $0.resume() }
            waiters = []
        }
    }

    private final class Calls: @unchecked Sendable {
        private let lock = NSLock()
        private var retries: [Bool] = []
        func add(_ retry: Bool) { lock.lock(); retries.append(retry); lock.unlock() }
        var all: [Bool] { lock.lock(); defer { lock.unlock() }; return retries }
    }

    /// Indexeur scripté : ne lit aucune photo, exécute ce que le test lui dit.
    private struct ScriptedIndexer: KeywordIndexing {
        let calls: Calls
        let script: @Sendable (Bibliotheque, @Sendable (Int, Int) -> Void) async -> KeywordIndexOutcome
        func run(
            library: Bibliotheque, root: URL, sidecarFiles: [SidecarFile], retryUnreadable: Bool,
            progress: @Sendable (Int, Int) -> Void
        ) async -> KeywordIndexOutcome {
            calls.add(retryUnreadable)
            return await script(library, progress)
        }
    }

    private var catalogDirectory: URL { support.appendingPathComponent("catalog") }
    private var preferences: UserDefaults { UserDefaults(suiteName: preferencesName)! }

    private func makeModel(indexer: (@Sendable (Catalog) -> any KeywordIndexing)? = nil) async -> AppModel {
        let model = AppModel(
            catalogDirectory: catalogDirectory, cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: preferences, keywordIndexer: indexer, chooseFolder: { nil }
        )
        models.append(model)
        await model.start()?.value
        return model
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 8) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func select(_ name: String, in model: AppModel) throws {
        model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.fileName == name }).id
    }

    private func summary(_ model: AppModel) -> [String] { model.selectedKeywordInfo.summary }

    // MARK: - Lecture réelle

    func testKeywordsOfTheSelectedPhotoAppearOnceReadAndFollowTheSelection() async throws {
        let model = await makeModel()
        await model.add(folder: folder.root)
        await waitUntil { model.photos.count == 3 && model.keywordIndexing == .idle && model.discovery == .idle }

        try select("a.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }
        XCTAssertEqual(summary(model), ["Lieux › Architecture [image]"])

        try select("b.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }
        XCTAssertEqual(summary(model), ["Paris [image]"])

        try select("c.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .noKeyword }
        XCTAssertEqual(model.selectedKeywordInfo.state, .noKeyword)
        XCTAssertEqual(KeywordPanel.statusText(model.selectedKeywordInfo, indexing: .idle), "Aucun mot-clé")

        model.selectedPhotoID = nil
        XCTAssertEqual(model.selectedKeywordInfo, .pending, "aucune sélection : rien à montrer")
    }

    func testRereadingEverythingLeavesDecisionRowsIdenticalToTheByte() async throws {
        let model = await makeModel()
        await model.add(folder: folder.root)
        await waitUntil { model.photos.count == 3 && model.keywordIndexing == .idle && model.discovery == .idle }
        try select("a.jpg", in: model)
        model.decide(.keep)
        try select("b.jpg", in: model)
        model.decide(.reject)
        await waitUntil { model.decisions.count == 2 }
        let databaseURL = try XCTUnwrap(try Catalog(directory: catalogDirectory)).databaseURL
        let before = try TestCatalog.rawDecisionRows(at: databaseURL)
        XCTAssertEqual(before.count, 2)

        // Actualiser : redécouverte et relecture complète, fichiers illisibles compris.
        model.retry(libraryID: try XCTUnwrap(model.selectedLibraryID))
        await waitUntil { model.photos.count == 3 && model.discovery == .idle && model.keywordIndexing == .idle }
        try await Task.sleep(nanoseconds: 200_000_000)

        XCTAssertEqual(try TestCatalog.rawDecisionRows(at: databaseURL), before, "`updated_at` compris")
        XCTAssertEqual(model.decisions.count, 2)
    }

    // MARK: - La grille n'attend pas la lecture

    func testGridIsCompleteWhileKeywordReadingIsStillRunning() async throws {
        let gate = Gate()
        let calls = Calls()
        let model = await makeModel { _ in
            ScriptedIndexer(calls: calls) { _, progress in
                progress(0, 3)
                await gate.wait()
                return .completed(read: 0, failedPhotos: 0)
            }
        }
        await model.add(folder: folder.root)
        await waitUntil { model.photos.count == 3 && model.discovery == .idle && model.keywordIndexing != .idle }

        XCTAssertEqual(model.photos.count, 3, "la grille est là")
        XCTAssertEqual(model.discovery, .idle, "la découverte est terminée")
        XCTAssertNotEqual(model.keywordIndexing, .idle, "la lecture est encore en cours")

        // La personne peut déjà choisir, décider et parcourir.
        try select("a.jpg", in: model)
        model.decide(.maybe)
        await waitUntil { model.selectedDecision == .maybe }
        XCTAssertEqual(model.selectedDecision, .maybe)
        XCTAssertEqual(model.selectedKeywordInfo, .pending)
        XCTAssertEqual(
            KeywordPanel.statusText(model.selectedKeywordInfo, indexing: model.keywordIndexing),
            "Lecture des mots-clés en cours…"
        )

        await gate.open()
        await waitUntil { model.keywordIndexing == .idle }
        XCTAssertEqual(model.keywordIndexing, .idle)
        XCTAssertEqual(calls.all, [false])
    }

    // MARK: - Aucune sélection ancienne affichée

    func testAnotherPhotoNeverShowsThePreviousSelectionsKeywordsWhileItsOwnReadIsSlowOrFailed() async throws {
        let gate = Gate()
        let catalogBox = CatalogBox()
        let model = await makeModel { catalog in
            catalogBox.catalog = catalog
            return ScriptedIndexer(calls: Calls()) { library, _ in
                // Seule la photo « a » est lue tout de suite ; « b » reste lente, « c » échoue.
                let photos = (try? catalog.photos(inLibrary: library.id)) ?? []
                func photo(_ name: String) -> Photo? { photos.first { $0.fileName == name } }
                if let a = photo("a.jpg") {
                    _ = try? catalog.writeKeywordRead(PhotoKeywordRead(
                        imageSize: a.byteSize, imageMTime: a.modifiedAt.timeIntervalSince1970, imageStatus: .read, sidecars: [],
                        keywords: [RawKeyword(container: .image, field: .dcSubject, ord: 0, value: "Architecture")]
                    ), forPhoto: a.id)
                }
                if let c = photo("c.jpg") {
                    _ = try? catalog.writeKeywordRead(PhotoKeywordRead(
                        imageSize: c.byteSize, imageMTime: c.modifiedAt.timeIntervalSince1970, imageStatus: .unreadable, sidecars: [], keywords: []
                    ), forPhoto: c.id)
                }
                await gate.wait()
                return .completed(read: 2, failedPhotos: 1)
            }
        }
        await model.add(folder: folder.root)
        await waitUntil { model.photos.count == 3 && model.keywordIndexing != .idle }

        try select("a.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }
        XCTAssertEqual(summary(model), ["Architecture [image]"])

        // « b » : lecture lente. Dès le changement de sélection, rien d'ancien.
        try select("b.jpg", in: model)
        XCTAssertEqual(model.selectedKeywordInfo, .pending, "immédiatement, avant toute réponse du catalogue")
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(model.selectedKeywordInfo, .pending, "toujours en attente : jamais les mots-clés de « a »")
        XCTAssertTrue(summary(model).isEmpty)

        // « c » : lecture en échec. « Non lus », jamais « Aucun mot-clé » ni les mots-clés de « a ».
        try select("c.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .unread }
        XCTAssertEqual(model.selectedKeywordInfo.state, .unread)
        XCTAssertTrue(summary(model).isEmpty)
        XCTAssertNotEqual(KeywordPanel.statusText(model.selectedKeywordInfo, indexing: .idle), "Aucun mot-clé")

        // Retour à « a » : ses mots-clés sont les siens.
        try select("a.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }
        XCTAssertEqual(summary(model), ["Architecture [image]"])

        // Vingt changements rapides : à chaque instant, la photo n'affiche que ce que le catalogue contient pour elle.
        let names = ["a.jpg", "b.jpg", "c.jpg"]
        for index in 0..<20 {
            try select(names[index % 3], in: model)
            let shown = model.selectedKeywordInfo
            if names[index % 3] != "a.jpg" {
                XCTAssertFalse(shown.summary.contains("Architecture [image]"), "tour \(index)")
            }
        }
        await gate.open()
    }

    private final class CatalogBox: @unchecked Sendable { var catalog: Catalog? }

    // MARK: - Échec et interruption

    func testCatalogFailureGivesANonModalMessageAndLeavesPhotosAndDecisions() async throws {
        let calls = Calls()
        let model = await makeModel { _ in
            // Échoue pour la première lecture seulement.
            ScriptedIndexer(calls: calls) { _, _ in
                calls.all.count == 1 ? .catalogFailed(read: 4, message: "disque plein") : .completed(read: 0, failedPhotos: 0)
            }
        }
        await model.add(folder: folder.root)
        await waitUntil { model.keywordError != nil }
        let message = try XCTUnwrap(model.keywordError)
        XCTAssertTrue(message.contains("disque plein"))
        XCTAssertTrue(message.contains("décisions ne sont pas touchées"))
        XCTAssertEqual(model.keywordIndexing, .idle)
        XCTAssertEqual(model.photos.count, 3, "la liste de photos est intacte")
        XCTAssertNil(model.decisionError, "ce n'est pas une erreur de décision")

        model.dismissKeywordError()
        XCTAssertNil(model.keywordError)

        // Le message ne suit pas dans une autre bibliothèque.
        await model.add(folder: other.root)
        await waitUntil { model.photos.count == 1 }
        XCTAssertNil(model.keywordError)
    }

    func testLeavingALibraryStopsItsReadingAndItsEndNeverTouchesTheNextOnes() async throws {
        let gate = Gate()
        let calls = Calls()
        let model = await makeModel { _ in
            ScriptedIndexer(calls: calls) { library, progress in
                progress(0, 10)
                await gate.wait() // la première lecture reste bloquée, même annulée
                return .cancelled(read: 0)
            }
        }
        await model.add(folder: folder.root)
        await waitUntil { model.keywordIndexing != .idle }
        let first = try XCTUnwrap(model.selectedLibraryID)

        await model.add(folder: other.root)
        await waitUntil { model.selectedLibraryID != first && model.photos.count == 1 }
        await waitUntil { calls.all.count == 2 }
        XCTAssertNotEqual(model.keywordIndexing, .idle, "la lecture de la seconde bibliothèque est en cours")

        await gate.open() // la première se termine tard : elle ne change rien
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(model.photos.map(\.fileName), ["z.jpg"])
    }

    func testExplicitRefreshRetriesUnreadableFilesButOpeningDoesNot() async throws {
        let calls = Calls()
        let model = await makeModel { _ in
            ScriptedIndexer(calls: calls) { _, _ in .completed(read: 0, failedPhotos: 0) }
        }
        await model.add(folder: folder.root)
        await waitUntil { calls.all.count == 1 && model.keywordIndexing == .idle }
        let id = try XCTUnwrap(model.selectedLibraryID)
        model.retry(libraryID: id)
        await waitUntil { calls.all.count == 2 }
        XCTAssertEqual(calls.all, [false, true])
    }

    // MARK: - Textes

    // MARK: - IPTC non lu

    func testIPTCWarningTextIsTheValidatedOneAndNoKeywordIsNeverUnqualifiedWhenIncomplete() {
        XCTAssertEqual(
            KeywordPanel.noticeText(.iptcNotRead),
            "Lecture potentiellement incomplète : les mots-clés IPTC de cette image ne sont pas lus."
        )
        let plain = PhotoKeywordInfo(state: .noKeyword, keywords: [], notices: [], anomalies: 0)
        let incomplete = PhotoKeywordInfo(state: .noKeyword, keywords: [], notices: [.iptcNotRead], anomalies: 0)
        XCTAssertEqual(KeywordPanel.statusText(plain, indexing: .idle), "Aucun mot-clé")
        XCTAssertEqual(KeywordPanel.statusText(incomplete, indexing: .idle), "Aucun mot-clé lu", "pas « Aucun mot-clé » sans réserve")
        XCTAssertNotEqual(KeywordPanel.statusText(incomplete, indexing: .idle), "Mots-clés non lus", "lue, ce n'est pas « non lus »")
        // Ni la provenance ni l'état des autres photos ne portent l'avertissement.
        XCTAssertFalse(KeywordSources.image.text.contains("IPTC"))
        XCTAssertFalse(KeywordSources.both.text.contains("IPTC"))
        XCTAssertFalse(PhotoKeywordInfo.pending.isPotentiallyIncomplete)
    }

    func testModelExposesTheWarningNextToTheKeywordsOfTheSelectedPhoto() async throws {
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), iptc: ["Paris"], shade: 0.5), to: "double.jpg", in: folder)
        let model = await makeModel()
        await model.add(folder: folder.root)
        await waitUntil { model.photos.count == 4 && model.keywordIndexing == .idle && model.discovery == .idle }

        try select("double.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }
        XCTAssertEqual(summary(model), ["Architecture [image]"], "les mots-clés lus, sans l'IPTC")
        XCTAssertEqual(model.selectedKeywordInfo.notices, [.iptcNotRead])
        XCTAssertTrue(model.selectedKeywordInfo.isPotentiallyIncomplete)

        // Une autre photo n'hérite pas de l'avertissement, ni l'inverse.
        try select("b.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }
        XCTAssertFalse(model.selectedKeywordInfo.isPotentiallyIncomplete)
        try select("c.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .noKeyword }
        XCTAssertEqual(KeywordPanel.statusText(model.selectedKeywordInfo, indexing: .idle), "Aucun mot-clé")
        XCTAssertFalse(model.selectedKeywordInfo.isPotentiallyIncomplete)
    }

    func testStatusTextsNeverConfuseUnreadWithNoKeywordOrPending() {
        let pending = PhotoKeywordInfo.pending
        XCTAssertEqual(KeywordPanel.statusText(pending, indexing: .idle), "Mots-clés pas encore lus")
        XCTAssertEqual(KeywordPanel.statusText(pending, indexing: .running(done: 1, total: 5)), "Lecture des mots-clés en cours…")
        XCTAssertEqual(KeywordPanel.statusText(pending, indexing: .idle, discovering: .running(found: 3)), "Lecture des mots-clés à venir…")
        let texts = Set([
            KeywordPanel.statusText(pending, indexing: .idle),
            KeywordPanel.statusText(PhotoKeywordInfo(state: .noKeyword, keywords: [], notices: [], anomalies: 0), indexing: .idle),
            KeywordPanel.statusText(PhotoKeywordInfo(state: .unread, keywords: [], notices: [], anomalies: 0), indexing: .idle),
        ])
        XCTAssertEqual(texts.count, 3)
        XCTAssertTrue(texts.contains("Aucun mot-clé"))
        XCTAssertTrue(texts.contains("Mots-clés non lus"))
    }

    func testEveryNoticeAndAnomalyHasItsOwnText() {
        let notices: [KeywordNotice] = [
            .sidecarUnreadable("a.xmp"), .sidecarAmbiguous("a.xmp"), .sidecarSuperseded("a.xmp"), .imageUnreadable, .imageFormatUnsupported,
            .iptcNotRead,
        ]
        XCTAssertEqual(Set(notices.map(KeywordPanel.noticeText)).count, 6)
        XCTAssertTrue(KeywordPanel.noticeText(.sidecarUnreadable("a.xmp")).contains("a.xmp"))
        XCTAssertNotEqual(KeywordPanel.anomalyText(1), KeywordPanel.anomalyText(3))
        XCTAssertTrue(KeywordPanel.anomalyText(3).contains("3"))
    }
}
