import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Correspondance entre sélection, décision lue et décision écrite, sur le
/// modèle réel, un catalogue temporaire et un dossier de photos temporaire.
@MainActor
final class DecisionSelectionTests: XCTestCase {
    private var folders: [TemporaryLibrary] = []
    private var support: URL!
    private var models: [AppModel] = []
    /// Suite de préférences temporaire, supprimée à la fin : l'option « passer à
    /// la suivante » ne touche jamais les préférences réelles.
    private var preferencesName = ""
    private var movedAway: [URL] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-decision-model-\(UUID().uuidString)")
        preferencesName = "culling-test-preferences-\(UUID().uuidString)"
        for index in 0..<2 {
            let library = try TemporaryLibrary(prefix: "culling-decision-folder\(index)")
            for photo in 0..<30 { try library.addImage("p/IMG_\(String(format: "%02d", photo)).jpg", shade: Double(photo) / 40) }
            folders.append(library)
        }
    }

    override func tearDown() async throws {
        models.forEach { $0.shutDown() }
        models = []
        folders.forEach { $0.remove() }
        folders = []
        movedAway.forEach { try? FileManager.default.removeItem(at: $0) }
        movedAway = []
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    private var preferences: UserDefaults { UserDefaults(suiteName: preferencesName)! }

    private var catalogDirectory: URL { support.appendingPathComponent("catalog") }

    private func makeModel(folders access: FolderAccessing = OpenFolderAccess()) async -> AppModel {
        let model = AppModel(
            catalogDirectory: catalogDirectory, cacheDirectory: support.appendingPathComponent("cache"),
            folders: access, preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        models.append(model)
        await model.start()?.value
        return model
    }

    /// Modèle avec la première bibliothèque ouverte et ses trente photos chargées.
    private func openedModel() async -> AppModel {
        let model = await makeModel()
        await model.add(folder: folders[0].root)
        await waitUntil { model.photos.count == 30 }
        XCTAssertEqual(model.photos.count, 30)
        return model
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    /// Ce que fait la grille : elle change la sélection du modèle.
    private func select(_ index: Int, in model: AppModel) {
        model.selectedPhotoID = model.photos[index].id
    }

    /// Décide, puis attend que le catalogue ait publié la valeur attendue.
    private func decide(_ action: DecisionAction, in model: AppModel) async {
        let id = model.selectedPhotoID
        model.decide(action)
        if let id { await waitUntil { model.decisionState.decisions[id] == action.decision } }
    }

    // MARK: - « Sans décision » distinct de « À revoir »

    func testNoDecisionIsDistinctFromToReview() async {
        let model = await openedModel()
        select(0, in: model)
        XCTAssertNil(model.selectedDecision, "photo jamais évaluée : aucune valeur")
        XCTAssertNotEqual(model.selectedDecision, .maybe)
        XCTAssertNotEqual(DecisionPanel.stateText(nil), DecisionPanel.stateText(.maybe))

        await decide(.maybe, in: model)
        XCTAssertEqual(model.selectedDecision, .maybe)
        await decide(.clear, in: model)
        XCTAssertNil(model.selectedDecision, "revenue à « Sans décision » : plus aucune valeur")
        XCTAssertTrue(model.decisionState.decisions.isEmpty)
    }

    func testTextAndSymbolOfEachStateAreDistinctAndNeverATrash() {
        let texts = [nil, .keep, .maybe, .reject].map { DecisionPanel.stateText($0) }
        XCTAssertEqual(Set(texts).count, 4)
        let symbols = DecisionAction.allCases.map(\.symbol)
        XCTAssertEqual(Set(symbols).count, 4, "quatre symboles distincts, lisibles sans la couleur")
        XCTAssertFalse(symbols.contains { $0.contains("trash") || $0.contains("bin") })
        XCTAssertEqual(DecisionAction.reject.symbol, "xmark")
    }

    // MARK: - Une décision sur la bonne photo

    func testDecisionReadForTheSelectedPhotoIsThatPhotosAfterTwentyArrowSelectionsWithDecisionsBetween() async throws {
        let model = await openedModel()
        let pattern: [DecisionAction?] = [.keep, nil, .reject, .maybe, nil, .keep, .reject, nil, .maybe, .maybe,
                                          nil, .reject, .keep, nil, .maybe, .reject, .keep, nil, .keep, .reject]
        var expected: [Int64: PhotoDecision] = [:]
        for (step, action) in pattern.enumerated() {
            select(step, in: model)
            let id = model.photos[step].id
            XCTAssertEqual(model.selectedDecision, expected[id], "avant : la photo \(step) n'a pas encore de décision")
            if let action {
                await decide(action, in: model)
                expected[id] = action.decision
            }
            XCTAssertEqual(model.selectedPhotoID, id, "décider ne déplace pas la sélection")
            XCTAssertEqual(model.selectedDecision, expected[id], "pas \(step + 1) : l'aperçu lit la décision de la photo sélectionnée")
        }
        // Retour sur chaque photo : chacune a exactement sa décision.
        for step in 0..<pattern.count {
            select(step, in: model)
            XCTAssertEqual(model.selectedDecision, expected[model.photos[step].id], "relecture de la photo \(step)")
        }
        XCTAssertEqual(model.decisionState.decisions, expected)
        XCTAssertEqual(try Catalog(directory: catalogDirectory).decisions(inLibrary: try XCTUnwrap(model.selectedLibraryID)), expected,
                       "ce que montre le modèle est ce que contient le catalogue")
    }

    func testTwoChainedDecisionsWithASelectionBetweenThemEachApplyToTheRightPhoto() async {
        let model = await openedModel()
        select(3, in: model)
        model.decide(.keep)
        select(4, in: model)          // la sélection change entre les deux frappes
        model.decide(.reject)
        select(9, in: model)
        model.decide(.maybe)
        await waitUntil { model.decisionState.decisions.count == 3 }
        XCTAssertEqual(model.decisionState.decisions, [
            model.photos[3].id: .keep, model.photos[4].id: .reject, model.photos[9].id: .maybe,
        ])
        for index in [0, 1, 2, 5, 6, 7, 8, 10, 29] { XCTAssertNil(model.decisionState.decisions[model.photos[index].id]) }
    }

    func testTheActionIsAppliedToThePhotoSelectedWhenItIsCalled() async {
        let model = await openedModel()
        select(5, in: model)
        let first = model.selectedPhotoID
        model.decide(.reject)
        select(6, in: model)       // changement immédiat, avant l'arrivée de l'observation
        await waitUntil { model.decisionState.decisions.count == 1 }
        XCTAssertEqual(model.decisionState.decisions, [first!: .reject])
        XCTAssertNil(model.selectedDecision, "la photo 6 n'a rien reçu")
    }

    func testADecisionWithoutASelectionDoesNothing() async {
        let model = await openedModel()
        XCTAssertNil(model.selectedPhotoID)
        let token = model.gridFocusToken
        for action in DecisionAction.allCases { model.decide(action) }
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(model.decisionState.decisions.isEmpty)
        XCTAssertNil(model.notice)
        XCTAssertEqual(model.gridFocusToken, token)
        XCTAssertEqual(try? TestCatalog.rawDecisionRows(at: catalogDirectory.appendingPathComponent(Catalog.databaseFileName)), [])
    }

    func testRejectingDoesNotMoveOrHideThePhoto() async {
        let model = await openedModel()
        let before = model.photos
        select(7, in: model)
        await decide(.reject, in: model)
        XCTAssertEqual(model.photos, before, "la photo rejetée reste dans la grille, au même rang")
        XCTAssertEqual(model.selectedPhotoID, before[7].id)
        XCTAssertEqual(try? FileManager.default.contentsOfDirectory(atPath: folders[0].url("p").path).count, 30)
    }

    // MARK: - Focus

    func testGridFocusTokenChangesAfterEveryDecisionAction() async {
        let model = await openedModel()
        select(0, in: model)
        var last = model.gridFocusToken
        for action in [DecisionAction.keep, .keep, .maybe, .reject, .clear, .clear] { // y compris les actions sans effet
            model.decide(action)
            XCTAssertGreaterThan(model.gridFocusToken, last, "\(action)")
            last = model.gridFocusToken
        }
    }

    // MARK: - Échecs

    func testAFailedWriteProducesAMessageAndKeepsTheDisplayedCatalogState() async throws {
        let model = await openedModel()
        select(0, in: model)
        await decide(.keep, in: model)
        XCTAssertNil(model.notice)

        // Le catalogue de test perd sa table : toute écriture suivante échoue.
        try TestCatalog.rawExecute("DROP TABLE cull_decision",
                                   at: catalogDirectory.appendingPathComponent(Catalog.databaseFileName))
        select(1, in: model)
        model.decide(.reject)

        XCTAssertNotNil(model.decisionState.decisionError, "l'échec est signalé")
        XCTAssertNil(model.notice, "sans alerte modale")
        XCTAssertNil(model.selectedDecision, "rien n'est affiché qui ne soit au catalogue")
        XCTAssertEqual(model.decisionState.decisions[model.photos[0].id], .keep, "l'état affiché reste le dernier état du catalogue")
        XCTAssertNil(model.decisionState.decisions[model.photos[1].id])
        XCTAssertEqual(model.selectedPhotoID, model.photos[1].id)
    }

    func testAPhotoVanishedBetweenSelectionAndActionWritesNothing() async {
        let model = await openedModel()
        model.selectedPhotoID = 424_242     // identifiant qui n'existe pas au catalogue
        model.decide(.keep)
        XCTAssertNil(model.selectedPhotoID, "la photo n'est plus sélectionnée")
        XCTAssertTrue(model.decisionState.decisions.isEmpty)
        XCTAssertNil(model.notice)
        XCTAssertEqual(try? TestCatalog.rawDecisionRows(at: catalogDirectory.appendingPathComponent(Catalog.databaseFileName)), [])
    }

    // MARK: - Relancement (User Story 2)

    /// Ferme complètement le modèle (comme ⌘Q) puis en démarre un nouveau sur le
    /// même catalogue temporaire.
    private func relaunch(_ model: AppModel, folders access: FolderAccessing = OpenFolderAccess()) async -> AppModel {
        model.shutDown()
        models.removeAll { $0 === model }
        return await makeModel(folders: access)
    }

    private var rawRows: [RawDecisionRow] {
        (try? TestCatalog.rawDecisionRows(at: catalogDirectory.appendingPathComponent(Catalog.databaseFileName))) ?? []
    }

    func testDecisionsAreFoundAgainAfterARelaunchAndUndecidedStaysDistinctFromToReview() async throws {
        let first = await openedModel()
        let ids = first.photos.map(\.id)
        let chosen: [(Int, DecisionAction)] = [(3, .keep), (5, .maybe), (8, .reject)]
        for (index, action) in chosen {
            select(index, in: first)
            await decide(action, in: first)
        }
        select(12, in: first)                      // décidée puis ramenée à « Sans décision »
        await decide(.keep, in: first)
        await decide(.clear, in: first)
        XCTAssertEqual(rawRows.count, 3, "trois lignes : « Sans décision » n'en laisse aucune")
        let expected = Dictionary(uniqueKeysWithValues: chosen.map { (ids[$0.0], $0.1.decision!) })

        let second = await relaunch(first)
        await waitUntil { second.photos.count == 30 && second.decisionState.decisions.count == 3 }

        XCTAssertEqual(second.photos.map(\.id), ids, "mêmes photos, mêmes identifiants")
        XCTAssertEqual(second.decisionState.decisions, expected, "mêmes décisions sur les mêmes photos, et aucune autre")
        select(5, in: second)
        XCTAssertEqual(second.selectedDecision, .maybe)
        select(12, in: second)
        XCTAssertNil(second.selectedDecision, "la photo ramenée à « Sans décision » l'est restée")
        XCTAssertNotEqual(second.selectedDecision, .maybe, "« Sans décision » n'est pas devenu « À revoir »")
        select(0, in: second)
        XCTAssertNil(second.selectedDecision, "une photo jamais évaluée l'est restée")
        XCTAssertFalse(rawRows.contains { $0.photoId == ids[12] }, "aucune ligne pour la photo ramenée à « Sans décision »")
    }

    func testAFullDiscoveryAfterARelaunchChangesNoDecision() async throws {
        let first = await openedModel()
        for (index, action) in [(1, DecisionAction.keep), (2, .maybe), (20, .reject)] {
            select(index, in: first)
            await decide(action, in: first)
        }
        let before = rawRows
        XCTAssertEqual(before.count, 3)
        // Un fichier de plus : la découverte du relancement a vraiment du travail.
        try folders[0].addImage("p/IMG_30.jpg", shade: 0.95)

        let second = await relaunch(first)
        await waitUntil { second.photos.count == 31 && second.libraryRun.discovery == .idle }

        XCTAssertEqual(second.photos.count, 31, "la découverte complète a tourné")
        XCTAssertEqual(second.libraryRun.discovery, .idle)
        XCTAssertEqual(rawRows, before, "aucune ligne de décision modifiée, pas même updated_at")
        XCTAssertEqual(second.decisionState.decisions.count, 3)
    }

    func testSwitchingLibrariesOnlyExposesTheDecisionsOfTheDisplayedLibrary() async throws {
        let model = await openedModel()
        let libraryA = try XCTUnwrap(model.selectedLibraryID)
        select(2, in: model)
        await decide(.keep, in: model)
        let idsA = Set(model.photos.map(\.id))

        // Le second dossier a les mêmes noms de fichiers : seul l'identifiant les distingue.
        await model.add(folder: folders[1].root)
        let libraryB = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertNotEqual(libraryA, libraryB)
        XCTAssertTrue(model.decisionState.decisions.isEmpty, "changement de bibliothèque : aucune décision de l'autre n'est montrée")
        await waitUntil { model.photos.count == 30 }
        let idsB = Set(model.photos.map(\.id))
        XCTAssertTrue(idsA.isDisjoint(with: idsB))
        XCTAssertTrue(model.decisionState.decisions.isEmpty, "même nom de fichier, autre bibliothèque : sans décision")
        select(2, in: model)
        await decide(.reject, in: model)
        select(3, in: model)
        await decide(.maybe, in: model)
        XCTAssertEqual(Set(model.decisionState.decisions.keys).subtracting(idsB), [], "seules les photos de la grille affichée")
        XCTAssertEqual(model.decisionState.decisions.count, 2)

        model.select(libraryID: libraryA)
        XCTAssertTrue(model.decisionState.decisions.isEmpty, "remise à zéro au changement, avant l'arrivée des décisions de A")
        await waitUntil { model.decisionState.decisions.count == 1 }
        XCTAssertEqual(model.decisionState.decisions.count, 1)
        XCTAssertTrue(Set(model.decisionState.decisions.keys).isSubset(of: idsA))
        XCTAssertEqual(Set(model.decisionState.decisions.values), [.keep])

        // Après un relancement, chaque bibliothèque retrouve les siennes.
        let second = await relaunch(model)
        await waitUntil { second.selectedLibraryID != nil && second.photos.count == 30 }
        let shown = try XCTUnwrap(second.selectedLibraryID)
        await waitUntil { !second.decisionState.decisions.isEmpty }
        XCTAssertEqual(second.decisionState.decisions.count, shown == libraryA ? 1 : 2)
        let other = shown == libraryA ? libraryB : libraryA
        second.select(libraryID: other)
        await waitUntil { second.photos.count == 30 && !second.decisionState.decisions.isEmpty }
        XCTAssertEqual(second.decisionState.decisions.count, shown == libraryA ? 2 : 1)
        XCTAssertEqual(rawRows.count, 3)
    }

    func testDecisionsOfAnAbsentLibraryStayReadableOnItsUnavailablePhotos() async throws {
        let access = SwitchableFolderAccess()
        let first = await makeModel(folders: access)
        await first.add(folder: folders[0].root)
        await waitUntil { first.photos.count == 30 }
        select(4, in: first)
        await decide(.keep, in: first)
        select(7, in: first)
        await decide(.reject, in: first)
        let expected = first.decisionState.decisions
        XCTAssertEqual(expected.count, 2)

        // Relancement avec le dossier devenu inaccessible (disque débranché).
        access.isAvailable = false
        let second = await relaunch(first, folders: access)
        await waitUntil { second.photos.count == 30 && second.selectedLibrary?.state == .missing && second.decisionState.decisions.count == 2 }
        XCTAssertEqual(second.selectedLibrary?.state, .missing)
        XCTAssertEqual(second.photos.count, 30, "les photos restent listées")
        XCTAssertTrue(second.photos.allSatisfy { $0.state == .unavailable })
        XCTAssertEqual(second.decisionState.decisions, expected, "les décisions restent lisibles")
        select(7, in: second)
        XCTAssertEqual(second.selectedDecision, .reject)

        // Décider reste possible sur une photo indisponible (FR-018).
        select(9, in: second)
        await decide(.maybe, in: second)
        XCTAssertEqual(second.selectedDecision, .maybe)
        XCTAssertNil(second.notice)

        access.isAvailable = true
        let third = await relaunch(second, folders: access)
        await waitUntil { third.photos.count == 30 && third.decisionState.decisions.count == 3 }
        XCTAssertEqual(third.decisionState.decisions.count, 3, "dossier de retour : rien n'a été perdu")
        XCTAssertEqual(third.decisionState.decisions[second.photos[9].id], .maybe)
    }

    // MARK: - Passer à la suivante (User Story 4)

    func testAdvanceIsOffByDefaultAndDecidingKeepsTheSelection() async {
        let model = await openedModel()
        XCTAssertFalse(model.presentation.advanceAfterDecision, "désactivée par défaut")
        XCTAssertNil(preferences.object(forKey: LibraryPresentationModel.advancePreferenceKey), "rien n'est écrit sans geste")
        select(4, in: model)
        for action in [DecisionAction.keep, .maybe, .reject, .clear] {
            await decide(action, in: model)
            XCTAssertEqual(model.selectedPhotoID, model.photos[4].id, "\(action) : la sélection ne bouge pas")
        }
    }

    func testEnabledAdvancesExactlyOnceAfterEachOfTheThreeDecisionsButNeverAfterClear() async {
        let model = await openedModel()
        model.setAdvanceAfterDecision(true)
        select(0, in: model)
        for (step, action) in [DecisionAction.keep, .maybe, .reject].enumerated() {
            await decide(action, in: model)
            XCTAssertEqual(model.selectedPhotoID, model.photos[step + 1].id, "\(action) : une photo plus loin, pas deux")
        }
        XCTAssertEqual(model.decisionState.decisions, [
            model.photos[0].id: .keep, model.photos[1].id: .maybe, model.photos[2].id: .reject,
        ])
        // « Sans décision » : jamais d'avance, qu'il y ait une décision à retirer ou non.
        await decide(.clear, in: model)
        XCTAssertEqual(model.selectedPhotoID, model.photos[3].id, "photo sans décision : rien à retirer, la sélection reste")
        select(1, in: model)
        await decide(.clear, in: model)
        XCTAssertEqual(model.selectedPhotoID, model.photos[1].id, "décision retirée : la sélection reste")
        XCTAssertNil(model.decisionState.decisions[model.photos[1].id])
    }

    func testEnabledOnTheLastPhotoRecordsTheDecisionAndStaysOnIt() async {
        let model = await openedModel()
        model.setAdvanceAfterDecision(true)
        select(29, in: model)
        await decide(.keep, in: model)
        XCTAssertEqual(model.selectedPhotoID, model.photos[29].id)
        XCTAssertEqual(model.decisionState.decisions[model.photos[29].id], .keep, "la décision est enregistrée")
        XCTAssertNil(model.notice)
        await decide(.reject, in: model)             // toujours sur la dernière : elle remplace, sans avancer
        XCTAssertEqual(model.selectedPhotoID, model.photos[29].id)
        XCTAssertEqual(model.decisionState.decisions[model.photos[29].id], .reject)
    }

    /// Décision validée le 2026-12-01 : avance activée, appliquer une décision déjà
    /// présente confirme le choix et fait avancer, sans réécriture. « Sans
    /// décision » ne fait jamais avancer, même identique.
    func testEnabledAdvancesAlsoWhenTheChosenDecisionWasAlreadyRecordedWithoutRewritingIt() async {
        let model = await openedModel()
        model.setAdvanceAfterDecision(false)
        for (index, action) in [(2, DecisionAction.keep), (5, .maybe), (8, .reject)] {
            select(index, in: model)
            await decide(action, in: model)
        }
        let before = rawRows
        XCTAssertEqual(before.count, 3)
        model.setAdvanceAfterDecision(true)
        for (index, action) in [(2, DecisionAction.keep), (5, .maybe), (8, .reject)] {
            select(index, in: model)
            model.decide(action)                       // déjà enregistrée à l'identique
            XCTAssertEqual(model.selectedPhotoID, model.photos[index + 1].id, "\(action) identique : on avance")
            XCTAssertEqual(model.decisionState.decisions[model.photos[index].id], action.decision, "la décision n'est pas retirée (FR-004)")
            XCTAssertNil(model.decisionState.decisionError)
        }
        XCTAssertEqual(rawRows, before, "aucune réécriture : lignes et updated_at intacts")

        // « Sans décision » : jamais d'avance, qu'il y ait quelque chose à retirer ou non.
        select(10, in: model)
        model.decide(.clear)                           // photo sans décision : identique
        XCTAssertEqual(model.selectedPhotoID, model.photos[10].id)
        select(2, in: model)
        await decide(.clear, in: model)                // retire une vraie décision
        XCTAssertEqual(model.selectedPhotoID, model.photos[2].id)
        XCTAssertNil(model.decisionState.decisions[model.photos[2].id])
    }

    func testAWriteErrorNeverAdvancesAndKeepsTheStoredState() async throws {
        let model = await openedModel()
        model.setAdvanceAfterDecision(true)
        select(0, in: model)
        await decide(.keep, in: model)
        XCTAssertEqual(model.selectedPhotoID, model.photos[1].id)

        try TestCatalog.rawExecute("DROP TABLE cull_decision",
                                   at: catalogDirectory.appendingPathComponent(Catalog.databaseFileName))
        for action in [DecisionAction.keep, .maybe, .reject, .clear] {
            model.dismissDecisionError()
            model.decide(action)
            XCTAssertNotNil(model.decisionState.decisionError, "\(action) : l'échec est signalé")
            XCTAssertNil(model.notice, "\(action) : sans alerte modale")
            XCTAssertEqual(model.selectedPhotoID, model.photos[1].id, "\(action) : pas d'avance après un échec")
        }
        XCTAssertEqual(model.decisionState.decisions[model.photos[0].id], .keep, "l'état affiché reste celui du catalogue")
        XCTAssertNil(model.decisionState.decisions[model.photos[1].id])
    }

    /// Provoque un échec d'écriture réversible : un déclencheur refuse l'insertion.
    private func blockWrites() throws {
        try TestCatalog.rawExecute(
            "CREATE TRIGGER test_block BEFORE INSERT ON cull_decision BEGIN SELECT RAISE(ABORT, 'écriture refusée'); END",
            at: catalogDirectory.appendingPathComponent(Catalog.databaseFileName))
    }

    private func allowWrites() throws {
        try TestCatalog.rawExecute("DROP TRIGGER test_block",
                                   at: catalogDirectory.appendingPathComponent(Catalog.databaseFileName))
    }

    func testAWriteErrorIsANonModalMessageThatNeverChangesTheDisplayedDecisionNorAdvances() async throws {
        let model = await openedModel()
        model.setAdvanceAfterDecision(true)
        select(0, in: model)
        await decide(.keep, in: model)                      // photo 1 sélectionnée ensuite
        try blockWrites()

        let selected = model.selectedPhotoID
        let displayed = model.decisionState.decisions
        model.decide(.reject)

        let message = try XCTUnwrap(model.decisionState.decisionError, "message visible")
        XCTAssertTrue(message.contains("n'a pas pu être enregistrée"))
        XCTAssertTrue(message.contains("garde sa décision précédente"), "dit ce qui reste vrai")
        XCTAssertNil(model.notice, "aucune alerte modale")
        XCTAssertEqual(model.selectedPhotoID, selected, "aucune avance automatique")
        XCTAssertEqual(model.decisionState.decisions, displayed, "décision affichée inchangée")
        XCTAssertNil(model.selectedDecision)
        XCTAssertEqual(rawRows.count, 1)

        // Le message ne retient rien : on peut le fermer, ou continuer à décider.
        model.dismissDecisionError()
        XCTAssertNil(model.decisionState.decisionError)
        model.decide(.maybe)
        XCTAssertNotNil(model.decisionState.decisionError, "toujours refusé : de nouveau signalé")
        try allowWrites()
        model.decide(.maybe)                                // le catalogue accepte : l'erreur s'efface
        XCTAssertNil(model.decisionState.decisionError, "effacée par la décision suivante enregistrée")
        await waitUntil { model.decisionState.decisions[selected!] == .maybe }
        XCTAssertEqual(model.decisionState.decisions[selected!], .maybe)
        XCTAssertEqual(model.selectedPhotoID, model.photos[2].id, "l'avance reprend après un enregistrement réussi")
    }

    func testTheErrorMessageIsClearedByAChangeOfLibrary() async throws {
        let model = await openedModel()
        let first = try XCTUnwrap(model.selectedLibraryID)
        select(0, in: model)
        try blockWrites()
        model.decide(.keep)
        XCTAssertNotNil(model.decisionState.decisionError)
        await model.add(folder: folders[1].root)
        XCTAssertNotEqual(model.selectedLibraryID, first)
        XCTAssertNil(model.decisionState.decisionError)
    }

    /// La bannière est une vue de la fenêtre, pas une alerte : hébergée hors écran,
    /// elle prend de la place seulement quand il y a une erreur, sans feuille ni
    /// session modale. Ses libellés d'accessibilité ne sont PAS lus ici (SwiftUI ne
    /// construit pas son arbre d'accessibilité hors écran) : essai manuel.
    func testTheBannerIsAnInWindowViewThatTakesRoomOnlyWhenThereIsAnError() async throws {
        let model = await openedModel()
        select(0, in: model)
        let host = NSHostingView(rootView: DecisionErrorBanner(model: model))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        XCTAssertLessThan(host.fittingSize.height, 2, "sans erreur : aucune place prise")

        try blockWrites()
        model.decide(.keep)
        try await Task.sleep(nanoseconds: 100_000_000)
        host.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(host.fittingSize.height, 20, "avec erreur : bannière visible")
        XCTAssertNil(window.attachedSheet, "ni feuille ni alerte")
        XCTAssertNil(NSApp.modalWindow, "aucune session modale")
    }

    func testAVanishedPhotoNeverAdvances() async {
        let model = await openedModel()
        model.setAdvanceAfterDecision(true)
        model.selectedPhotoID = 424_242
        model.decide(.keep)
        XCTAssertNil(model.selectedPhotoID, "la photo n'existe plus : plus de sélection, et pas de suivante")
        XCTAssertTrue(model.decisionState.decisions.isEmpty)
        XCTAssertEqual(rawRows, [])
    }

    func testRapidActionsWithAdvanceAndSelectionChangesEachLandOnTheRightPhoto() async {
        let model = await openedModel()
        model.setAdvanceAfterDecision(true)
        enum Step { case act(DecisionAction), select(Int) }
        var steps: [Step] = [.select(0)]
        let cycle: [DecisionAction] = [.keep, .maybe, .reject, .clear, .keep, .reject]
        for index in 0..<44 {
            steps.append(.act(cycle[index % cycle.count]))
            if index % 11 == 10 { steps.append(.select((index * 7) % 30)) }   // un coup de flèche ou de souris au milieu
        }
        // Les pas sont enchaînés sans attendre l'observation du catalogue.
        // Simulation indépendante du modèle : où se trouve la sélection, qui porte quoi.
        let photoIDs = model.photos.map(\.id)
        var position = 0
        var expected: [Int64: PhotoDecision] = [:]
        for step in steps {
            switch step {
            case let .select(index):
                position = index
                model.selectedPhotoID = photoIDs[index]
            case let .act(action):
                model.decide(action)
                expected[photoIDs[position]] = action.decision
                if action != .clear, position < photoIDs.count - 1 { position += 1 }
            }
        }
        await waitUntil { model.decisionState.decisions == expected }
        XCTAssertEqual(model.decisionState.decisions, expected)
        XCTAssertEqual(model.selectedPhotoID, photoIDs[position])
        XCTAssertNil(model.notice)
    }

    func testThePreviewFollowsTheSelectionAfterEachAdvance() async {
        let model = await openedModel()
        model.setAdvanceAfterDecision(true)
        select(0, in: model)
        let cycle: [DecisionAction] = [.keep, .reject, .maybe]
        var expected: [Int64: PhotoDecision] = [:]
        for index in 0..<12 {
            let action = cycle[index % cycle.count]
            await decide(action, in: model)
            expected[model.photos[index].id] = action.decision
            let next = model.photos[index + 1]
            XCTAssertEqual(model.selectedPhoto?.id, next.id, "l'aperçu montre la photo sélectionnée")
            XCTAssertEqual(model.selectedPhoto?.fileName, next.fileName)
            XCTAssertEqual(model.selectedDecision, expected[next.id], "et la décision de cette photo-là, pas de la précédente")
        }
    }

    func testTheOptionIsRememberedByANewModelAndNeverEnabledWithoutAGesture() async {
        let first = await makeModel()
        XCTAssertFalse(first.presentation.advanceAfterDecision)
        first.setAdvanceAfterDecision(true)
        XCTAssertTrue(first.presentation.advanceAfterDecision)

        let second = await relaunch(first)
        XCTAssertTrue(second.presentation.advanceAfterDecision, "l'état laissé par la personne est retrouvé")
        second.setAdvanceAfterDecision(false)

        let third = await relaunch(second)
        XCTAssertFalse(third.presentation.advanceAfterDecision)

        // Une autre suite de préférences, jamais touchée : désactivée.
        let other = AppModel(
            catalogDirectory: catalogDirectory, cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName + "-other")!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        models.append(other)
        defer { UserDefaults().removePersistentDomain(forName: preferencesName + "-other") }
        XCTAssertFalse(other.presentation.advanceAfterDecision)
    }

    func testChangingTheOptionHandsTheKeyboardBackToTheGrid() async {
        let model = await openedModel()
        let token = model.gridFocusToken
        model.setAdvanceAfterDecision(true)
        XCTAssertGreaterThan(model.gridFocusToken, token)
        let next = model.gridFocusToken
        model.setAdvanceAfterDecision(false)
        XCTAssertGreaterThan(model.gridFocusToken, next)
    }
}

/// Double d'accès aux dossiers dont on peut « débrancher » le dossier.
private final class SwitchableFolderAccess: FolderAccessing, @unchecked Sendable {
    var isAvailable = true
    func makeGrant(for url: URL) throws -> BookmarkGrant { try OpenFolderAccess().makeGrant(for: url) }
    func open(_ library: Bibliotheque) -> FolderAccessOutcome {
        isAvailable ? OpenFolderAccess().open(library) : .unavailable(.missing)
    }
}
