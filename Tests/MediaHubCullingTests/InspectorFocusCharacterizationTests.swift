import AppKit
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier A4 : caractérisation de la règle de focus de l'inspecteur avant son extraction d'`AppModel`.
/// Complète `InspectorFocusTests` (clic, clavier, avance, réglages dans la fenêtre) : l'état « garder le focus »
/// ne vaut que pendant le geste, se rétablit après un geste imbriqué, et l'avance automatique en dehors d'un
/// geste rend le clavier à la grille. Catalogue et préférences temporaires, aucune fenêtre.
@MainActor
final class InspectorFocusCharacterizationTests: XCTestCase {
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-inspector-focus-\(UUID().uuidString)")
        preferencesName = "culling-test-inspector-focus-\(UUID().uuidString)"
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil }
        )
    }

    override func tearDown() async throws {
        model.shutDown()
        model = nil
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    func testTheKeyboardStateHoldsOnlyDuringTheGestureAndNestedGesturesRestoreIt() {
        XCTAssertFalse(model.inspectorFocus.keepsFocus)
        model.inspectorFocus.activationIsPointer = { false }
        var sawOuter = false
        var sawInner = true
        var sawAfterInner = false
        model.inspectorFocus.perform {
            sawOuter = model.inspectorFocus.keepsFocus
            model.inspectorFocus.activationIsPointer = { true }
            model.inspectorFocus.perform { sawInner = model.inspectorFocus.keepsFocus }
            sawAfterInner = model.inspectorFocus.keepsFocus
        }
        XCTAssertTrue(sawOuter, "activation au clavier : la commande garde le focus")
        XCTAssertFalse(sawInner, "un geste au pointeur imbriqué rend le clavier")
        XCTAssertTrue(sawAfterInner, "l'état d'avant revient après le geste imbriqué")
        XCTAssertFalse(model.inspectorFocus.keepsFocus, "hors geste, rien n'est gardé")
    }

    func testASettingIsAGestureOfTheInspector() {
        model.inspectorFocus.activationIsPointer = { false }
        var seen = false
        model.inspectorFocus.performSetting { seen = model.inspectorFocus.keepsFocus }
        XCTAssertTrue(seen)
        XCTAssertFalse(model.inspectorFocus.keepsFocus)
        model.inspectorFocus.activationIsPointer = { true }
        model.inspectorFocus.performSetting { seen = model.inspectorFocus.keepsFocus }
        XCTAssertFalse(seen)
    }

    func testOutsideAGestureTheSettingGivesTheKeyboardBackToTheGrid() {
        let token = model.gridFocusToken
        model.setAdvanceAfterDecision(true)
        XCTAssertGreaterThan(model.gridFocusToken, token, "réglage hors de l'inspecteur (menu) : la grille reprend")
        let next = model.gridFocusToken
        model.inspectorFocus.activationIsPointer = { false }
        model.inspectorFocus.performSetting { model.setAdvanceAfterDecision(false) }
        XCTAssertEqual(model.gridFocusToken, next, "au clavier dans l'inspecteur : le focus reste")
    }
}
