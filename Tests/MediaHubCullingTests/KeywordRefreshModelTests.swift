import AppKit
import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Actualisation des mots-clés vue du modèle réel (slice 003, story 3) : la grille, la
/// sélection et le filtre restent ; les compteurs et les résultats suivent les fichiers ;
/// les décisions ne bougent pas ; les demandes répétées, les changements de bibliothèque et
/// les résultats reçus dans le désordre ne laissent aucune tâche incontrôlée ni résultat ancien
/// par-dessus un résultat récent ; un échec n'est jamais un « aucun mot-clé ».
///
/// Les 29 photos de `KeywordFixtures.populate` sont lues par le vrai indexeur ; l'« autre outil »
/// qui modifie les fichiers est `KeywordFixtures.mutateForRefresh` (fixtures seulement). Dossiers,
/// catalogue et préférences sont temporaires. Aucune touche système.
@MainActor
final class KeywordRefreshModelTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var second: TemporaryLibrary!
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""
    private var cancellables: [AnyCancellable] = []

    private let lieuxArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Lieux", "Architecture"]), components: ["Lieux", "Architecture"]
    )
    private let architecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Architecture"]), components: ["Architecture"]
    )
    private let stylesArchitecture = KeywordFilter(
        pathKey: KeywordNormalization.key(of: ["Styles", "Architecture"]), components: ["Styles", "Architecture"]
    )

    private var catalogFile: URL { support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName) }

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-keyword-refresh-\(UUID().uuidString)")
        preferencesName = "culling-test-refresh-preferences-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-keyword-refresh-model")
        second = try TemporaryLibrary(prefix: "culling-keyword-refresh-other")
        try KeywordFixtures.populate(library)
        try KeywordFixtures.write(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Autre"]), shade: 0.3), to: "z1.jpg", in: second)
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.6), to: "z2.jpg", in: second)
    }

    override func tearDown() async throws {
        cancellables = []
        models.forEach { $0.shutDown() }
        models = []
        library.remove()
        second.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    // MARK: - Indexeur scripté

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

    private enum Behavior: Sendable {
        /// Le vrai indexeur.
        case real
        /// Répond tout de suite, sans rien lire.
        case outcome(KeywordIndexOutcome)
        /// Reste « en cours » jusqu'à l'ouverture de la porte, puis rapporte de la progression
        /// (tardive) et rend `then`, ou lit pour de vrai si `then` est nil.
        case gated(Gate, then: KeywordIndexOutcome?)
    }

    /// Compte les lectures lancées par le modèle et ce qu'elles ont demandé.
    private final class Runs: @unchecked Sendable {
        private let lock = NSLock()
        private var retries: [Bool] = []
        private var fullRereads: [Bool] = []
        func next(retry: Bool, rereadAll: Bool = false) -> Int {
            lock.lock(); defer { lock.unlock() }
            retries.append(retry)
            fullRereads.append(rereadAll)
            return retries.count
        }
        var retried: [Bool] { lock.lock(); defer { lock.unlock() }; return retries }
        /// Slice 084 : `rereadAll` demandé par chaque lecture.
        var rereadAll: [Bool] { lock.lock(); defer { lock.unlock() }; return fullRereads }
        var count: Int { retried.count }
    }

    private struct ScriptedIndexer: KeywordIndexing {
        let runs: Runs
        let catalog: Catalog
        let behavior: @Sendable (Int) -> Behavior
        func run(
            library: Bibliotheque, root: URL, retryUnreadable: Bool,
            progress: @Sendable (Int, Int) -> Void
        ) async -> KeywordIndexOutcome {
            await run(library: library, root: root, retryUnreadable: retryUnreadable, rereadAll: false, progress: progress)
        }

        func run(
            library: Bibliotheque, root: URL, retryUnreadable: Bool, rereadAll: Bool,
            progress: @Sendable (Int, Int) -> Void
        ) async -> KeywordIndexOutcome {
            let call = runs.next(retry: retryUnreadable, rereadAll: rereadAll)
            switch behavior(call) {
            case .real:
                return await KeywordIndexer(catalog: catalog).run(
                    library: library, root: root, retryUnreadable: retryUnreadable, rereadAll: rereadAll,
                    progress: progress
                )
            case let .outcome(outcome):
                return outcome
            case let .gated(gate, then):
                progress(0, 29)
                await gate.wait()
                progress(50, 100)
                if let then { return then }
                return await KeywordIndexer(catalog: catalog).run(
                    library: library, root: root, retryUnreadable: retryUnreadable, progress: progress
                )
            }
        }
    }

    // MARK: - Aides

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 10) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func makeModel(runs: Runs = Runs(), behavior: (@Sendable (Int) -> Behavior)? = nil) -> (AppModel, Runs) {
        var factory: (@Sendable (Catalog) -> any KeywordIndexing)?
        if let behavior { factory = { ScriptedIndexer(runs: runs, catalog: $0, behavior: behavior) } }
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: factory, chooseFolder: { nil }
        )
        models.append(model)
        return (model, runs)
    }

    /// Modèle sur la première bibliothèque, toutes ses photos affichées et tous ses mots-clés lus.
    private func readyModel(behavior: (@Sendable (Int) -> Behavior)? = nil) async -> (AppModel, Runs) {
        let (model, runs) = makeModel(behavior: behavior)
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { model.photos.count == KeywordFixtures.photoCount }
        model.openKeywordList()
        await waitUntil {
            model.keywordList.keywords.first { $0.pathKey == self.lieuxArchitecture.pathKey }?.photoCount == 8
                && model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle && model.libraryRun.activeRun == nil
        }
        model.closeKeywordList()
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount)
        XCTAssertNil(model.libraryRun.activeRun)
        return (model, runs)
    }

    private func select(_ name: String, in model: AppModel) throws {
        model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == name }, name).id
    }

    private func id(of name: String, in model: AppModel) throws -> Int64 {
        try XCTUnwrap(model.photos.first { $0.relativePath == name }, name).id
    }

    private func apply(_ filter: KeywordFilter, in model: AppModel) {
        model.applyKeywordFilter(pathKey: filter.pathKey, components: filter.components)
    }

    private func names(_ model: AppModel) -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }

    private func decisionRows() throws -> [RawDecisionRow] { try TestCatalog.rawDecisionRows(at: catalogFile) }

    /// Lance une actualisation et attend qu'elle soit finie ; rend ce qu'elle a vu de la grille pendant qu'elle tournait.
    private func refreshAndWait(_ model: AppModel) async {
        model.refresh()
        await waitUntil { model.libraryRun.activeRun == nil }
    }

    /// Enregistre ces décisions par les actions du modèle, une photo après l'autre, puis vide la sélection.
    private func decideAll(_ pairs: [(String, DecisionAction)], in model: AppModel) async throws {
        for (name, action) in pairs {
            try select(name, in: model)
            model.decide(action)
        }
        model.selectedPhotoID = nil
        await waitUntil { model.decisionState.decisions.count == pairs.count }
        XCTAssertEqual(model.decisionState.decisions.count, pairs.count)
    }

    private func finishedSettled(_ model: AppModel) async {
        // Laisse l'observation du catalogue livrer ses derniers résultats au modèle.
        try? await Task.sleep(nanoseconds: 150_000_000)
    }

    // MARK: - Grille, sélection, filtre

    func testRefreshKeepsGridSelectionAndFilterWhileResultsAndCountersFollowTheFiles() async throws {
        let (model, _) = await readyModel()
        try await decideAll([
            ("archi-champs-multiples.jpg", .keep), ("sidecar-seul.jpg", .reject), ("branche-b.jpg", .maybe), ("gothique.tiff", .keep),
        ], in: model)
        apply(lieuxArchitecture, in: model)
        XCTAssertEqual(model.displayedPhotoCount, 8)
        try select("gothique.tiff", in: model)
        let selected = try XCTUnwrap(model.selectedPhotoID)
        let decisions = try decisionRows()
        XCTAssertEqual(decisions.count, 4)

        // Ce que la grille et la sélection montrent à chaque instant de l'actualisation.
        var smallestGrid = Int.max
        var selections: [Int64?] = []
        cancellables.append(model.$photos.sink { smallestGrid = min(smallestGrid, $0.count) })
        cancellables.append(model.$selectedPhotoID.sink { selections.append($0) })

        try KeywordFixtures.mutateForRefresh(library)
        let folderBefore = try library.snapshot()

        model.refresh()
        XCTAssertEqual(model.libraryRun.activeRun, .refresh)
        XCTAssertFalse(model.canRefresh, "une seule actualisation à la fois")
        await waitUntil { model.libraryRun.activeRun == nil }
        await waitUntil { self.names(model).count == 7 }

        XCTAssertEqual(smallestGrid, KeywordFixtures.photoCount, "la grille n'a jamais été vidée, même un instant")
        XCTAssertEqual(Set(selections.compactMap { $0 }), [selected])
        XCTAssertFalse(selections.contains { $0 == nil }, "la sélection n'a jamais été vidée : sa photo est toujours dans les résultats")
        XCTAssertEqual(model.selectedPhotoID, selected)
        XCTAssertEqual(model.viewScope.keywordFilter, lieuxArchitecture, "le filtre reste actif")
        XCTAssertEqual(names(model), [
            "gothique.tiff", "reunion-commune.jpg", "architecture-ambigue.jpg", "sidecar-sans-mot-cle.jpg",
            "deux-sidecars.jpg", "branche-a.jpg", "sans-mot-cle.jpg",
        ], "deux photos sortent (image réécrite, sidecar supprimé), une entre (sidecar ajouté)")
        XCTAssertEqual(model.displayedPhotoCount, 7)
        XCTAssertEqual(model.libraryPhotoCount, KeywordFixtures.photoCount)
        XCTAssertEqual(
            KeywordFilterText.bar(try XCTUnwrap(model.viewScope.keywordFilter), shown: model.displayedPhotoCount, total: model.libraryPhotoCount, partial: model.isFilterResultPartial),
            "Filtre : Lieux › Architecture · 7 photos sur 29"
        )
        // La liste se recalcule avec les fichiers.
        model.openKeywordList()
        XCTAssertEqual(model.keywordList.keywords.first { $0.pathKey == lieuxArchitecture.pathKey }?.photoCount, 7)
        // « Architecture » passe de 6 à 5 : `architecture-ambigue.jpg` n'a plus qu'un chemin qui finit par ce nom,
        // son mot-clé plat « Architecture » est donc absorbé par « Lieux › Architecture » (règle de fusion, inchangée).
        XCTAssertEqual(model.keywordList.keywords.first { $0.pathKey == architecture.pathKey }?.photoCount, 5)
        XCTAssertNil(model.keywordList.keywords.first { $0.pathKey == stylesArchitecture.pathKey }, "plus aucune photo ne porte « Styles › Architecture »")
        model.closeKeywordList()

        XCTAssertEqual(try decisionRows(), decisions, "décisions identiques à l'octet près, `updated_at` compris")
        XCTAssertEqual(try library.snapshot(), folderBefore, "l'actualisation n'écrit rien dans le dossier de photos, sidecars compris")
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
        XCTAssertNil(model.keywordError)
        XCTAssertEqual(model.libraryRun.keywordIndexing, .idle)
        XCTAssertEqual(model.libraryRun.discovery, .idle)
        XCTAssertTrue(model.canRefresh)
    }

    /// Slice 084 : l'ouverture ne relit que ce qui a changé ; « Actualiser » relit toutes les photos.
    func testOpeningReadsOnlyChangesAndRefreshRereadsEveryPhoto() async throws {
        let (model, runs) = await readyModel(behavior: { _ in .real })
        XCTAssertEqual(runs.rereadAll, [false])
        model.refresh()
        await waitUntil { runs.count == 2 && model.libraryRun.activeRun == nil }
        XCTAssertEqual(runs.rereadAll, [false, true])
        XCTAssertEqual(model.libraryRun.refreshReport?.reread, KeywordFixtures.photoCount)
    }

    func testTheReportSaysWhatWasReadAndWhatCouldNotBe() async throws {
        let (model, runs) = await readyModel { _ in .real }
        XCTAssertNil(model.libraryRun.refreshReport, "l'ouverture n'a pas de bilan d'actualisation")
        try KeywordFixtures.mutateForRefresh(library)

        await refreshAndWait(model)

        XCTAssertEqual(runs.retried, [false, true], "l'ouverture ne retente pas les fichiers illisibles, l'actualisation si")
        // Slice 084 : « Actualiser » relit toutes les photos, modifiées ou non (avant : les 5 modifiées et les 2
        // illisibles). Les deux images illisibles (F16, F17) le restent.
        XCTAssertEqual(
            model.libraryRun.refreshReport,
            KeywordRefreshReport(reread: KeywordFixtures.photoCount, unreadablePhotos: 2, notReread: 0)
        )
        let text = KeywordRefreshText.report(try XCTUnwrap(model.libraryRun.refreshReport))
        XCTAssertTrue(text.hasPrefix("Actualisation terminée : \(KeywordFixtures.photoCount) photos relues."), text)
        XCTAssertTrue(text.contains("2 photos ont une image illisible"), text)

        model.dismissRefreshReport()
        XCTAssertNil(model.libraryRun.refreshReport)

        // Rien n'a changé depuis : tout est encore relu.
        await refreshAndWait(model)
        XCTAssertEqual(
            model.libraryRun.refreshReport,
            KeywordRefreshReport(reread: KeywordFixtures.photoCount, unreadablePhotos: 2, notReread: 0)
        )
    }

    func testTheSelectionLeavingTheResultsIsClearedWithItsPreviewAndNothingElseIsSelected() async throws {
        let (model, _) = await readyModel()
        apply(lieuxArchitecture, in: model)
        try select("archi-champs-multiples.jpg", in: model)
        XCTAssertNotNil(model.selectedPhoto)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }
        XCTAssertEqual(model.selectedKeywordInfo.summary, ["Lieux › Architecture [image]"])
        var selections: [Int64?] = []
        cancellables.append(model.$selectedPhotoID.sink { selections.append($0) })

        try KeywordFixtures.mutateForRefresh(library)
        await refreshAndWait(model)
        await waitUntil { self.names(model).count == 7 }

        XCTAssertNil(model.selectedPhotoID, "la photo n'est plus dans les résultats : sélection vidée")
        XCTAssertNil(model.selectedPhoto, "l'aperçu n'a plus de photo")
        XCTAssertEqual(model.selectedKeywordInfo, .pending, "le bloc de mots-clés n'affiche rien d'une autre photo")
        XCTAssertEqual(selections.compactMap { $0 }.count, 1, "aucune autre photo n'a été sélectionnée à la place")
        XCTAssertEqual(selections.last, .some(nil), "la dernière valeur publiée est « aucune sélection »")
        XCTAssertFalse(names(model).contains("archi-champs-multiples.jpg"))
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount, "la photo existe toujours dans la bibliothèque")
        XCTAssertNotNil(model.photos.first { $0.relativePath == "archi-champs-multiples.jpg" })
    }

    func testAFilterThatNoLongerFindsAnythingStaysActiveWithItsEmptyGrid() async throws {
        let (model, _) = await readyModel()
        apply(stylesArchitecture, in: model)
        XCTAssertEqual(model.displayedPhotoCount, 2)
        try select("branche-b.jpg", in: model)

        try KeywordFixtures.mutateForRefresh(library)
        await refreshAndWait(model)
        await waitUntil { model.displayedPhotoCount == 0 }

        XCTAssertEqual(model.viewScope.keywordFilter, stylesArchitecture, "le filtre ne se retire jamais seul")
        XCTAssertEqual(model.displayedPhotos, [])
        XCTAssertEqual(model.libraryPhotoCount, KeywordFixtures.photoCount)
        XCTAssertNil(model.selectedPhotoID)
        XCTAssertEqual(KeywordFilterText.noResult, "Aucune photo ne porte plus ce mot-clé.")
        // La personne le retire elle-même : la bibliothèque entière revient.
        model.clearKeywordFilter()
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount)
    }

    func testKeywordsOfTheSelectedPhotoFollowItsImageAndIgnoreItsXMP() async throws {
        let (model, _) = await readyModel()
        try select("image-et-sidecar.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }
        XCTAssertEqual(model.selectedKeywordInfo.summary, ["Architecture [image]"], "slice 074 : le `.xmp` n'est pas lu")

        try KeywordFixtures.mutateForRefresh(library)
        await refreshAndWait(model)

        // Le `.xmp` tronqué ne change rien et n'est pas signalé.
        XCTAssertEqual(model.selectedKeywordInfo.summary, ["Architecture [image]"])
        XCTAssertEqual(model.selectedKeywordInfo.notices, [])

        // Une image réécrite avec un mot-clé : il apparaît, avec sa provenance.
        try select("sans-mot-cle.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }
        XCTAssertEqual(model.selectedKeywordInfo.summary, ["Lieux › Architecture [image]"])
        // Une image réécrite sans mot-clé : plus aucun mot-clé, dit comme tel.
        try select("sidecar-seul.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .noKeyword }
        XCTAssertEqual(model.selectedKeywordInfo.state, .noKeyword)
    }

    // MARK: - Demandes répétées

    func testRepeatedRequestsAreIgnoredWhileARunIsActiveAndNoSecondRunIsStarted() async throws {
        let gate = Gate()
        let (model, runs) = await readyModel { call in call == 1 ? .real : .gated(gate, then: nil) }
        XCTAssertEqual(runs.count, 1)

        model.refresh()
        model.refresh()
        model.refresh()
        XCTAssertEqual(model.libraryRun.activeRun, .refresh)
        await waitUntil { runs.count == 2 && model.libraryRun.keywordIndexing != .idle }
        XCTAssertEqual(runs.count, 2, "trois demandes d'affilée : une seule lecture lancée")

        // Entre la découverte et la lecture, ou pendant la lecture : toujours ignorée.
        XCTAssertEqual(model.libraryRun.discovery, .idle)
        XCTAssertNotEqual(model.libraryRun.keywordIndexing, .idle)
        XCTAssertFalse(model.canRefresh)
        model.refresh()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(runs.count, 2)

        // La progression est compréhensible.
        let progress = try XCTUnwrap(KeywordRefreshText.progress(model.libraryRun.activeRun, discovery: model.libraryRun.discovery, indexing: model.libraryRun.keywordIndexing))
        XCTAssertTrue(progress.hasPrefix("Actualisation : lecture des mots-clés"), progress)
        XCTAssertEqual(model.displayedPhotoCount, KeywordFixtures.photoCount, "la grille reste affichée et utilisable pendant l'actualisation")

        await gate.open()
        await waitUntil { model.libraryRun.activeRun == nil }
        XCTAssertTrue(model.canRefresh)
        XCTAssertEqual(runs.count, 2)

        // Une fois finie, une nouvelle demande est acceptée.
        await refreshAndWait(model)
        XCTAssertEqual(runs.count, 3)
        XCTAssertEqual(runs.retried, [false, true, true])
    }

    func testARequestDuringTheOpeningReadIsIgnoredToo() async throws {
        let gate = Gate()
        let (model, runs) = makeModel { _ in .gated(gate, then: nil) }
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { runs.count == 1 }
        XCTAssertEqual(model.libraryRun.activeRun, .opening)
        XCTAssertFalse(model.canRefresh)
        model.refresh()
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(runs.count, 1, "l'ouverture est déjà en train de lire")
        XCTAssertNil(model.libraryRun.refreshReport)

        await gate.open()
        await waitUntil { model.libraryRun.activeRun == nil }
        XCTAssertNil(model.libraryRun.refreshReport, "l'ouverture n'est pas une actualisation : pas de bilan")
    }

    func testNothingHappensWithoutALibraryOrAfterTheCatalogFailed() async throws {
        let (model, runs) = makeModel()
        XCTAssertFalse(model.canRefresh)
        model.refresh()
        await model.start()?.value
        model.refresh()
        XCTAssertFalse(model.canRefresh)
        XCTAssertNil(model.libraryRun.activeRun)
        XCTAssertEqual(runs.count, 0)
    }

    // MARK: - Changement de bibliothèque et résultats tardifs

    func testSwitchingLibraryDuringARefreshReadStopsItAndItsLateResultChangesNothing() async throws {
        let gate = Gate()
        // 1 : ouverture de A ; 2 : actualisation de A (suspendue, puis échec tardif) ; 3 : ouverture de B.
        let (model, runs) = await readyModel { call in
            call == 2 ? .gated(gate, then: .catalogFailed(read: 4, message: "disque plein")) : .real
        }
        let libraryA = try XCTUnwrap(model.selectedLibraryID)
        model.refresh()
        await waitUntil { runs.count == 2 && model.libraryRun.keywordIndexing != .idle }
        XCTAssertEqual(model.libraryRun.activeRun, .refresh)

        await model.add(folder: second.root)
        let libraryB = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertNotEqual(libraryA, libraryB)
        await waitUntil { model.photos.count == 2 && model.libraryRun.activeRun == nil && model.libraryRun.keywordIndexing == .idle }
        XCTAssertEqual(runs.count, 3)
        XCTAssertNil(model.libraryRun.refreshReport, "le bilan de A n'est pas montré avec B")
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
        let before = (model.photos, model.decisionState.decisions, model.displayedPhotos)

        // La lecture de A, arrêtée par le changement de bibliothèque, se termine après coup, en échec.
        await gate.open()
        try await Task.sleep(nanoseconds: 300_000_000)

        XCTAssertEqual(model.selectedLibraryID, libraryB)
        XCTAssertNil(model.keywordError, "l'échec tardif de A n'apparaît pas dans B")
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
        XCTAssertNil(model.libraryRun.refreshReport)
        XCTAssertEqual(model.libraryRun.keywordIndexing, .idle, "la progression tardive de A n'a pas rallumé la lecture de B")
        XCTAssertNil(model.libraryRun.activeRun)
        XCTAssertEqual(model.photos, before.0)
        XCTAssertEqual(model.decisionState.decisions, before.1)
        XCTAssertEqual(model.displayedPhotos, before.2)
        XCTAssertTrue(model.canRefresh, "B peut être actualisée")
    }

    func testAnOlderRunFinishingAfterANewerOneOfTheSameLibraryChangesNothing() async throws {
        let gate = Gate()
        // 1 : ouverture ; 2 : actualisation suspendue ; 3 : nouvelle tentative (même bibliothèque), qui lit pour de vrai.
        let (model, runs) = await readyModel { call in
            call == 2 ? .gated(gate, then: .completed(read: 99, failedPhotos: 99, notReread: 5)) : .real
        }
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        model.refresh()
        await waitUntil { runs.count == 2 && model.libraryRun.keywordIndexing != .idle }

        // La personne relance la bibliothèque : l'actualisation suspendue est arrêtée et remplacée.
        model.retry(libraryID: libraryID)
        await waitUntil { runs.count == 3 && model.libraryRun.activeRun == nil && model.libraryRun.keywordIndexing == .idle }
        XCTAssertEqual(runs.count, 3)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)

        // Le résultat de la lecture arrêtée arrive après celui de la plus récente.
        await gate.open()
        try await Task.sleep(nanoseconds: 300_000_000)

        XCTAssertEqual(model.libraryRun.keywordFreshness, .current, "un résultat ancien ne rend pas les données « anciennes »")
        XCTAssertNil(model.libraryRun.refreshReport, "ni bilan inventé : les 99 photos relues d'une lecture arrêtée ne sont pas les nôtres")
        XCTAssertEqual(model.libraryRun.keywordIndexing, .idle)
        XCTAssertNil(model.libraryRun.activeRun)
        XCTAssertNil(model.keywordError)
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount)
    }

    // MARK: - Échecs : jamais « aucun mot-clé », et dire si les données sont anciennes

    func testAFailedRefreshSaysTheDisplayedDataMayBeOldAndKeepsThePhotosAndTheirKeywords() async throws {
        let (model, runs) = await readyModel { call in
            call == 2 ? .outcome(.catalogFailed(read: 3, message: "disque plein")) : .real
        }
        try select("archi-racine.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }

        await refreshAndWait(model)

        let banner = try XCTUnwrap(model.keywordError)
        XCTAssertTrue(banner.contains("disque plein") && banner.contains("vos décisions ne sont pas touchées"), banner)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .stale(.readStopped(read: 3)))
        let warning = try XCTUnwrap(KeywordRefreshText.stale(model.libraryRun.keywordFreshness))
        XCTAssertTrue(warning.hasPrefix("Données en partie anciennes"), warning)
        XCTAssertNil(model.libraryRun.refreshReport, "pas de bilan « terminé » pour une lecture qui s'est arrêtée")
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount)
        XCTAssertEqual(model.selectedKeywordInfo.summary, ["Architecture [image]"], "les mots-clés déjà lus restent affichés, jamais « aucun mot-clé »")

        // L'actualisation suivante efface le message, relit pour de vrai et rend les données à jour.
        await refreshAndWait(model)
        XCTAssertEqual(runs.count, 3)
        XCTAssertNil(model.keywordError)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
        XCTAssertNotNil(model.libraryRun.refreshReport)
    }

    func testACatalogWriteFailureDuringARefreshShowsANonModalBannerAndKeepsGridAndDecisions() async throws {
        let (model, _) = await readyModel()
        try await decideAll([("archi-champs-multiples.jpg", .keep), ("branche-b.jpg", .keep)], in: model)
        try select("archi-racine.jpg", in: model)
        let decisions = try decisionRows()
        try KeywordFixtures.mutateForRefresh(library)
        try TestCatalog.rawExecute(
            "CREATE TRIGGER test_block BEFORE INSERT ON src_meta BEGIN SELECT RAISE(ABORT, 'écriture refusée'); END",
            at: catalogFile
        )

        await refreshAndWait(model)

        XCTAssertNotNil(model.keywordError, "bannière non modale")
        XCTAssertNil(model.notice, "aucune alerte")
        XCTAssertTrue(try XCTUnwrap(model.keywordError).contains("écriture refusée"))
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount, "grille inchangée")
        XCTAssertEqual(model.selectedPhoto?.relativePath, "archi-racine.jpg")
        XCTAssertEqual(try decisionRows(), decisions, "décisions inchangées")
        XCTAssertEqual(model.libraryRun.keywordFreshness, .stale(.readStopped(read: 0)))
        XCTAssertEqual(model.selectedKeywordInfo.summary, ["Architecture [image]"], "photos déjà lues conservées")
        XCTAssertEqual(model.libraryRun.keywordIndexing, .idle)
        XCTAssertTrue(model.canRefresh)

        // Le catalogue redevient disponible : l'actualisation suivante va au bout.
        try TestCatalog.rawExecute("DROP TRIGGER test_block", at: catalogFile)
        await refreshAndWait(model)
        XCTAssertNil(model.keywordError)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
        XCTAssertEqual(try decisionRows(), decisions)
    }

    func testAnAbsentLibraryKeepsItsKeywordsFilterableAndSaysTheyAreOld() async throws {
        let (model, _) = await readyModel()
        try select("archi-racine.jpg", in: model)
        await waitUntil { model.selectedKeywordInfo.state == .withKeywords }

        // Le dossier disparaît (disque débranché, dossier déplacé).
        library.remove()
        await refreshAndWait(model)

        XCTAssertEqual(model.libraryRun.keywordFreshness, .stale(.libraryUnavailable(.missing)))
        XCTAssertEqual(
            KeywordRefreshText.stale(model.libraryRun.keywordFreshness),
            "Données anciennes : le dossier est introuvable. Les mots-clés affichés datent de la dernière lecture."
        )
        XCTAssertEqual(model.photos.count, KeywordFixtures.photoCount, "les photos connues restent")
        XCTAssertEqual(model.selectedKeywordInfo.summary, ["Architecture [image]"], "jamais « Aucun mot-clé » : rien n'a pu être relu")
        apply(lieuxArchitecture, in: model)
        XCTAssertEqual(model.displayedPhotoCount, 8, "les mots-clés déjà lus restent filtrables")
        XCTAssertNil(model.libraryRun.refreshReport)
        XCTAssertEqual(model.libraryRun.keywordIndexing, .idle)
        XCTAssertNil(model.libraryRun.activeRun)
    }

    func testAFileGoneBetweenDiscoveryAndReadingMakesTheDataPartlyOld() async throws {
        let (model, _) = await readyModel { call in
            call == 2 ? .outcome(.completed(read: 2, failedPhotos: 0, notReread: 1)) : .real
        }
        await refreshAndWait(model)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .stale(.filesNotReread(1)))
        XCTAssertEqual(
            KeywordRefreshText.stale(model.libraryRun.keywordFreshness),
            "Données en partie anciennes : 1 photo n'a pas pu être relue (fichier introuvable). Leurs mots-clés affichés datent de la lecture précédente."
        )
        XCTAssertEqual(model.libraryRun.refreshReport, KeywordRefreshReport(reread: 2, unreadablePhotos: 0, notReread: 1))
        // La lecture suivante qui va au bout les rend à jour.
        await refreshAndWait(model)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
    }

    // MARK: - Clavier, état

    func testTheKeyboardIsGivenBackToTheGridWhenARefreshIsRequestedAndDecisionsStillWork() async throws {
        let (model, _) = await readyModel()
        try select("archi-racine.jpg", in: model)
        let token = model.gridFocusToken
        model.refresh()
        XCTAssertGreaterThan(model.gridFocusToken, token)
        await waitUntil { model.libraryRun.activeRun == nil }
        // Pendant et après l'actualisation, une décision s'enregistre sur la photo sélectionnée.
        model.decide(.keep)
        let id = try XCTUnwrap(model.selectedPhotoID)
        await waitUntil { model.decisionState.decisions[id] == .keep }
        XCTAssertEqual(model.decisionState.decisions[id], .keep)
    }

    func testTheProgressTextIsOnlyForARequestedRefresh() {
        XCTAssertNil(KeywordRefreshText.progress(nil, discovery: .idle, indexing: .idle))
        XCTAssertNil(KeywordRefreshText.progress(.opening, discovery: .running(found: 3), indexing: .idle), "l'ouverture garde sa propre ligne")
        XCTAssertEqual(KeywordRefreshText.progress(.refresh, discovery: .running(found: 0), indexing: .idle), "Actualisation : recherche des photos…")
        XCTAssertEqual(KeywordRefreshText.progress(.refresh, discovery: .running(found: 12), indexing: .idle), "Actualisation : recherche des photos, 12 photos vues")
        XCTAssertEqual(KeywordRefreshText.progress(.refresh, discovery: .idle, indexing: .running(done: 3, total: 9)), "Actualisation : lecture des mots-clés et des personnes, 3 sur 9")
        XCTAssertEqual(KeywordRefreshText.progress(.refresh, discovery: .idle, indexing: .running(done: 0, total: 0)), "Actualisation : lecture des mots-clés et des personnes…")
        XCTAssertEqual(KeywordRefreshText.progress(.refresh, discovery: .idle, indexing: .idle), "Actualisation en cours…")
        XCTAssertEqual(KeywordRefreshText.report(KeywordRefreshReport(reread: 0, unreadablePhotos: 0, notReread: 0)), "Actualisation terminée : aucune photo relue, rien n'a changé.")
        XCTAssertEqual(KeywordRefreshText.report(KeywordRefreshReport(reread: 1, unreadablePhotos: 0, notReread: 0)), "Actualisation terminée : 1 photo relue.")
        XCTAssertNil(KeywordRefreshText.stale(.current))
        XCTAssertEqual(
            KeywordRefreshText.stale(.stale(.libraryUnavailable(.inaccessible))),
            "Données anciennes : macOS n'autorise plus la lecture du dossier. Les mots-clés affichés datent de la dernière lecture."
        )
    }
}
