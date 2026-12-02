import AppKit
@testable import MediaHubCulling
import XCTest

/// Garde de ⌘A. `isAllowed` (P R X U) n'est pas modifiée : les cas ci-dessous le relisent.
final class GroupShortcutTests: XCTestCase {
    private func environment(
        grid: Bool = true, active: Bool = true, sheet: Bool = false, modal: Bool = false, selection: Bool = false
    ) -> DecisionShortcut.Environment {
        DecisionShortcut.Environment(
            gridIsFirstResponder: grid, windowIsMainAndActive: active,
            hasAttachedSheet: sheet, hasModalPanel: modal, hasSelection: selection
        )
    }

    func testCommandAIsAcceptedWithoutASelection() {
        XCTAssertTrue(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: .command, isRepeat: false, environment: environment()
        ))
        XCTAssertTrue(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "A", modifiers: .command, isRepeat: false, environment: environment(selection: true)
        ))
    }

    func testCommandAIsRefusedWithExtraModifiersRepeatOrTheWrongPlace() {
        let ready = environment()
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: [.command, .shift], isRepeat: false, environment: ready
        ))
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: [.command, .option], isRepeat: false, environment: ready
        ))
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: [.command, .control], isRepeat: false, environment: ready
        ))
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: [], isRepeat: false, environment: ready
        ))
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: .command, isRepeat: true, environment: ready
        ))
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: .command, isRepeat: false, environment: environment(grid: false)
        ), "un champ de saisie est le premier répondeur : ⌘A ne sélectionne pas les photos")
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: .command, isRepeat: false, environment: environment(active: false)
        ))
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: .command, isRepeat: false, environment: environment(sheet: true)
        ))
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: .command, isRepeat: false, environment: environment(modal: true)
        ))
        XCTAssertFalse(DecisionShortcut.selectAllKey(
            keyCode: 35, characters: "p", modifiers: .command, isRepeat: false, environment: ready
        ))
    }

    func testDecisionKeysStayOnTheUnchangedGuard() {
        let withSelection = environment(selection: true)
        XCTAssertEqual(
            DecisionShortcut.action(characters: "p", modifiers: [], isRepeat: false, environment: withSelection),
            .keep
        )
        XCTAssertEqual(
            DecisionShortcut.action(characters: "X", modifiers: [], isRepeat: false, environment: withSelection),
            .reject
        )
        XCTAssertNil(DecisionShortcut.action(
            characters: "p", modifiers: .command, isRepeat: false, environment: withSelection
        ))
        XCTAssertNil(DecisionShortcut.action(
            characters: "u", modifiers: [], isRepeat: false, environment: environment()
        ), "sans sélection, U ne passe toujours pas")
        XCTAssertNil(DecisionShortcut.action(
            characters: "r", modifiers: [], isRepeat: true, environment: withSelection
        ))
    }
}
