import AppKit
@testable import MediaHubCulling
import XCTest

/// Slice 010 (T012) : la touche C et la touche Tab, **sous la même garde** que les raccourcis de tri.
final class CompareShortcutTests: XCTestCase {
    private func environment(
        first: Bool = true, active: Bool = true, sheet: Bool = false, modal: Bool = false, selection: Bool = true
    ) -> DecisionShortcut.Environment {
        .init(
            gridIsFirstResponder: first, windowIsMainAndActive: active, hasAttachedSheet: sheet, hasModalPanel: modal,
            hasSelection: selection
        )
    }

    private func key(
        _ code: UInt16 = 8, _ characters: String = "c", modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false,
        env: DecisionShortcut.Environment? = nil
    ) -> CompareKey? {
        DecisionShortcut.compareKey(
            keyCode: code, characters: characters, modifiers: modifiers, isRepeat: isRepeat, environment: env ?? environment()
        )
    }

    func testPureMappingRecognisesCAnyCaseAndTabAndNothingElse() {
        XCTAssertEqual(DecisionShortcut.compareKey(keyCode: 8, characters: "c"), .mark)
        XCTAssertEqual(DecisionShortcut.compareKey(keyCode: 8, characters: "C"), .mark)
        XCTAssertEqual(DecisionShortcut.compareKey(keyCode: 48, characters: "\t"), .switchPane(reverse: false))
        for other in ["p", "r", "x", "u", "z", " ", "", "cc"] {
            XCTAssertNil(DecisionShortcut.compareKey(keyCode: 0, characters: other), other)
        }
        XCTAssertNil(DecisionShortcut.compareKey(keyCode: 8, characters: nil))
    }

    func testGuardedKeyRequiresEveryConditionOfTheSortingShortcuts() {
        XCTAssertEqual(key(), .mark)
        XCTAssertNil(key(isRepeat: true), "répétition")
        XCTAssertNil(key(modifiers: .command))
        XCTAssertNil(key(modifiers: .control))
        XCTAssertNil(key(modifiers: .option))
        XCTAssertNil(key(env: environment(first: false)), "un champ de saisie est le premier répondeur")
        XCTAssertNil(key(env: environment(active: false)), "fenêtre non principale ou application inactive")
        XCTAssertNil(key(env: environment(sheet: true)), "feuille attachée")
        XCTAssertNil(key(env: environment(modal: true)), "panneau modal")
        XCTAssertNil(key(env: environment(selection: false)), "aucune photo sélectionnée")
    }

    func testTabAndShiftTabSwitchPaneButControlTabIsNeverTaken() {
        XCTAssertEqual(key(48, "\t"), .switchPane(reverse: false))
        XCTAssertEqual(key(48, "\t", modifiers: .shift), .switchPane(reverse: true))
        XCTAssertNil(key(48, "\t", modifiers: .control), "Contrôle + Tab reste au système : sortie de la zone")
        XCTAssertNil(key(48, "\t", modifiers: .command))
        XCTAssertNil(key(48, "\t", env: environment(first: false)), "focus hors de la zone de comparaison")
    }

    func testExistingShortcutsAreUnchanged() {
        let env = environment()
        XCTAssertEqual(DecisionShortcut.action(characters: "p", modifiers: [], isRepeat: false, environment: env), .keep)
        XCTAssertEqual(DecisionShortcut.action(characters: "r", modifiers: [], isRepeat: false, environment: env), .maybe)
        XCTAssertEqual(DecisionShortcut.action(characters: "x", modifiers: [], isRepeat: false, environment: env), .reject)
        XCTAssertEqual(DecisionShortcut.action(characters: "u", modifiers: [], isRepeat: false, environment: env), .clear)
        XCTAssertNil(DecisionShortcut.action(characters: "c", modifiers: [], isRepeat: false, environment: env), "C n'est pas une décision")
        XCTAssertEqual(DecisionShortcut.viewerKey(keyCode: 49, characters: " ", modifiers: [], isRepeat: false, environment: env), .space)
        XCTAssertEqual(DecisionShortcut.viewerKey(keyCode: 53, characters: "", modifiers: [], isRepeat: false, environment: env), .escape)
        XCTAssertEqual(DecisionShortcut.viewerKey(keyCode: 6, characters: "z", modifiers: [], isRepeat: false, environment: env), .zoom)
    }
}
