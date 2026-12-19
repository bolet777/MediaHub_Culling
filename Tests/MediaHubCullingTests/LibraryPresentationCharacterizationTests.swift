import AppKit
import Combine
import CullingCore
@testable import MediaHubCulling
import XCTest

/// Chantier C2 : caractérisation de la présentation de la bibliothèque avant son extraction d'`AppModel`.
/// Complète `LibraryPresentationModelTests` (sens du résultat) : les six préférences se lisent et s'écrivent,
/// le jeton de révélation ne bouge que sur un vrai changement, le menu Trier/Affichage s'ouvre et se ferme,
/// et les vues qui observent `AppModel` sont prévenues. Catalogue et préférences temporaires.
@MainActor
final class LibraryPresentationCharacterizationTests: XCTestCase {
    private var support: URL!
    private var models: [AppModel] = []
    private var preferencesName = ""

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-presentation-\(UUID().uuidString)")
        preferencesName = "culling-test-presentation-\(UUID().uuidString)"
    }

    override func tearDown() async throws {
        models.forEach { $0.shutDown() }
        models = []
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    private func makeModel() async -> AppModel {
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil }
        )
        models.append(model)
        await model.start()?.value
        return model
    }

    func testEveryPresentationPreferenceIsWrittenAndReadBackByANewModel() async {
        let first = await makeModel()
        XCTAssertFalse(first.presentation.advanceAfterDecision, "jamais activée sans geste")
        XCTAssertTrue(first.presentation.automaticTechnicalReading)
        XCTAssertEqual(first.presentation.sortDirection, .ascending)
        XCTAssertEqual(first.presentation.displayMode, .thumbnails)
        XCTAssertTrue(first.presentation.showThumbnailFileNames)
        XCTAssertTrue(first.presentation.keepInspectorVisible)

        first.setAdvanceAfterDecision(true)
        first.setAutomaticTechnicalReading(false)
        first.setSortDirection(.descending)
        first.setDisplayMode(.list)
        first.presentation.setShowThumbnailFileNames(false)
        first.presentation.setKeepInspectorVisible(false)

        let second = await makeModel()
        XCTAssertTrue(second.presentation.advanceAfterDecision)
        XCTAssertFalse(second.presentation.automaticTechnicalReading)
        XCTAssertEqual(second.presentation.sortDirection, .descending)
        XCTAssertEqual(second.presentation.displayMode, .list)
        XCTAssertFalse(second.presentation.showThumbnailFileNames)
        XCTAssertFalse(second.presentation.keepInspectorVisible)
        XCTAssertFalse(second.showsInspector, "sans sélection, la colonne se cache")
    }

    func testTheRevealTokenMovesOnlyOnARealChangeAndAChoiceClosesTheMenu() async {
        let model = await makeModel()
        let start = model.presentation.revealToken
        model.togglePresentationMenu(.display)
        XCTAssertEqual(model.presentation.openMenu, .display)
        model.setDisplayMode(.thumbnails)
        XCTAssertEqual(model.presentation.revealToken, start, "le mode déjà actif ne révèle rien")
        XCTAssertNil(model.presentation.openMenu, "un choix ferme le menu")
        model.setDisplayMode(.list)
        XCTAssertEqual(model.presentation.revealToken, start &+ 1)
        model.setSortDirection(.ascending)
        XCTAssertEqual(model.presentation.revealToken, start &+ 1, "le sens déjà actif ne révèle rien")
        model.setSortDirection(.descending)
        XCTAssertEqual(model.presentation.revealToken, start &+ 2)
        model.presentation.setShowThumbnailFileNames(false)
        model.presentation.setKeepInspectorVisible(false)
        XCTAssertEqual(model.presentation.revealToken, start &+ 2, "noms et inspecteur ne révèlent rien")
    }

    func testTheMenuTogglesAndClosingGivesTheKeyboardBackOnlyWhenItWasOpen() async {
        let model = await makeModel()
        var token = model.gridFocusToken
        model.closePresentationMenu()
        XCTAssertEqual(model.gridFocusToken, token, "rien d'ouvert : le clavier ne bouge pas")
        model.togglePresentationMenu(.sort)
        XCTAssertEqual(model.presentation.openMenu, .sort)
        model.togglePresentationMenu(.display)
        XCTAssertEqual(model.presentation.openMenu, .display, "l'autre menu remplace le premier")
        token = model.gridFocusToken
        model.togglePresentationMenu(.display)
        XCTAssertNil(model.presentation.openMenu, "second clic : fermé")
        XCTAssertNotEqual(model.gridFocusToken, token, "le clavier revient à la grille")
    }

    func testViewsObservingTheModelAreToldOfEveryPresentationChange() async {
        let model = await makeModel()
        var changes = 0
        let sink = model.objectWillChange.sink { changes += 1 }
        defer { sink.cancel() }
        model.presentation.setShowThumbnailFileNames(false)
        XCTAssertGreaterThan(changes, 0, "noms sous les vignettes")
        changes = 0
        model.presentation.setKeepInspectorVisible(false)
        XCTAssertGreaterThan(changes, 0, "colonne de l'inspecteur")
    }
}
