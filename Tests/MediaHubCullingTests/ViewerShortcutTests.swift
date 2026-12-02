import AppKit
@testable import MediaHubCulling
import XCTest

/// Slice 009 (T014) : les touches de la vue agrandie sont **ajoutées** à la correspondance existante, sans toucher
/// `P` `R` `X` `U`, et passent par la **même garde**. Pur : aucune fenêtre.
final class ViewerShortcutTests: XCTestCase {
    private let open = DecisionShortcut.Environment(
        gridIsFirstResponder: true, windowIsMainAndActive: true, hasAttachedSheet: false, hasModalPanel: false, hasSelection: true
    )

    func testSpaceEscapeAndZAreRecognizedByKeyCodeAndLetter() {
        XCTAssertEqual(DecisionShortcut.viewerKey(keyCode: 49, characters: " "), .space)
        XCTAssertEqual(DecisionShortcut.viewerKey(keyCode: 53, characters: nil), .escape)
        XCTAssertEqual(DecisionShortcut.viewerKey(keyCode: 6, characters: "z"), .zoom)
        XCTAssertEqual(DecisionShortcut.viewerKey(keyCode: 6, characters: "Z"), .zoom, "casse ignorée")
        XCTAssertNil(DecisionShortcut.viewerKey(keyCode: 0, characters: "a"))
    }

    func testDecisionLettersAreNotViewerKeysAndViewerKeysAreNotDecisions() {
        for letter in ["p", "r", "x", "u", "P", "R", "X", "U"] {
            XCTAssertNotNil(DecisionShortcut.action(forCharacters: letter), letter)
            XCTAssertNil(DecisionShortcut.viewerKey(keyCode: 35, characters: letter), "\(letter) reste une décision")
        }
        for characters in [" ", "z", "Z", "\u{1B}"] {
            XCTAssertNil(DecisionShortcut.action(forCharacters: characters), "« \(characters) » n'est pas une décision")
        }
        XCTAssertEqual(DecisionShortcut.action(forCharacters: "p"), .keep)
        XCTAssertEqual(DecisionShortcut.action(forCharacters: "r"), .maybe)
        XCTAssertEqual(DecisionShortcut.action(forCharacters: "x"), .reject)
        XCTAssertEqual(DecisionShortcut.action(forCharacters: "u"), .clear)
    }

    func testViewerKeysUseExactlyTheSameGuardAsTheDecisions() {
        var cases: [(String, DecisionShortcut.Environment, NSEvent.ModifierFlags, Bool)] = [("ouverte", open, [], false)]
        var env = open; env.gridIsFirstResponder = false; cases.append(("autre premier répondeur", env, [], false))
        env = open; env.windowIsMainAndActive = false; cases.append(("fenêtre inactive", env, [], false))
        env = open; env.hasAttachedSheet = true; cases.append(("feuille", env, [], false))
        env = open; env.hasModalPanel = true; cases.append(("panneau modal", env, [], false))
        env = open; env.hasSelection = false; cases.append(("sans sélection", env, [], false))
        cases.append(("répétition", open, [], true))
        for modifier in [NSEvent.ModifierFlags.command, .control, .option] { cases.append(("modificateur", open, modifier, false)) }

        for (name, environment, modifiers, isRepeat) in cases {
            let decision = DecisionShortcut.action(characters: "p", modifiers: modifiers, isRepeat: isRepeat, environment: environment)
            let viewer = DecisionShortcut.viewerKey(
                keyCode: 49, characters: " ", modifiers: modifiers, isRepeat: isRepeat, environment: environment
            )
            XCTAssertEqual(decision != nil, viewer != nil, "\(name) : même garde pour les décisions et pour la vue agrandie")
            XCTAssertEqual(viewer != nil, name == "ouverte", name)
        }
    }

    func testShiftDoesNotBlockTheViewerKeysLikeItDoesNotBlockTheDecisions() {
        XCTAssertEqual(
            DecisionShortcut.viewerKey(keyCode: 6, characters: "z", modifiers: .shift, isRepeat: false, environment: open), .zoom
        )
        XCTAssertNotNil(DecisionShortcut.action(characters: "p", modifiers: .shift, isRepeat: false, environment: open))
    }
}
