import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Correspondance touche vers action et garde du contrat, sans fenêtre.
final class DecisionShortcutMappingTests: XCTestCase {
    private let ready = DecisionShortcut.Environment(
        gridIsFirstResponder: true, windowIsMainAndActive: true, hasAttachedSheet: false,
        hasModalPanel: false, hasSelection: true
    )

    private func action(
        _ characters: String?, _ modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false,
        in environment: DecisionShortcut.Environment? = nil
    ) -> DecisionAction? {
        DecisionShortcut.action(
            characters: characters, modifiers: modifiers, isRepeat: isRepeat, environment: environment ?? ready
        )
    }

    func testLettersGiveTheExpectedActionInLowerAndUpperCase() {
        XCTAssertEqual(action("p"), .keep)
        XCTAssertEqual(action("P"), .keep)
        XCTAssertEqual(action("r"), .maybe)
        XCTAssertEqual(action("R"), .maybe)
        XCTAssertEqual(action("x"), .reject)
        XCTAssertEqual(action("X"), .reject)
        XCTAssertEqual(action("u"), .clear)
        XCTAssertEqual(action("U"), .clear)
        XCTAssertEqual(action("p", [.shift]), .keep, "Maj ne change pas le sens de la lettre")
        XCTAssertEqual(action("x", [.capsLock]), .reject)
    }

    func testActionsMapToTheStoredValues() {
        XCTAssertEqual(DecisionAction.keep.decision, .keep)
        XCTAssertEqual(DecisionAction.maybe.decision, .maybe)
        XCTAssertEqual(DecisionAction.reject.decision, .reject)
        XCTAssertNil(DecisionAction.clear.decision, "« Sans décision » n'est pas une valeur stockée")
        XCTAssertEqual(DecisionAction.allCases.map(\.shortcut), ["P", "R", "X", "U"])
    }

    func testOtherKeysGiveNothing() {
        for other in ["a", "1", "5", " ", "", "é", "\u{1B}", "\u{7F}", "pp", "→", nil] {
            XCTAssertNil(action(other), "touche \(String(describing: other))")
        }
    }

    func testCommandControlAndOptionNeverTriggerAnAction() {
        for modifier in [NSEvent.ModifierFlags.command, .control, .option] {
            for letter in ["p", "r", "x", "u"] {
                XCTAssertNil(action(letter, [modifier]), "\(letter) avec \(modifier)")
            }
        }
        XCTAssertNil(action("p", [.command, .shift]))
        XCTAssertNil(action("x", [.option, .shift]))
    }

    func testAutoRepeatNeverTriggersAnAction() {
        XCTAssertEqual(action("x"), .reject)
        XCTAssertNil(action("x", isRepeat: true))
    }

    func testEachConditionOfTheGuardBlocksTheAction() {
        var env = ready
        env.hasSelection = false
        XCTAssertNil(action("p", in: env), "sans sélection")
        env = ready
        env.hasAttachedSheet = true
        XCTAssertNil(action("p", in: env), "feuille attachée")
        env = ready
        env.hasModalPanel = true
        XCTAssertNil(action("p", in: env), "panneau modal")
        env = ready
        env.windowIsMainAndActive = false
        XCTAssertNil(action("p", in: env), "fenêtre non principale ou application inactive")
        env = ready
        env.gridIsFirstResponder = false
        XCTAssertNil(action("p", in: env), "la grille n'est pas le premier répondeur")
    }
}

/// La même garde, livrée par un vrai `keyDown` à la grille d'une fenêtre hors
/// écran. Les événements sont construits par le test et remis directement au
/// premier répondeur de la fenêtre : rien n'est envoyé au système.
@MainActor
final class DecisionShortcutGridTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var decisions: [DecisionAction] = []
    private var selection: Int64?
    private var windowActive = true

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-shortcut-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.onSelectionChange = { [unowned self] in selection = $0 }
        grid.onDecision = { [unowned self] in decisions.append($0) }
        grid.collectionView.windowIsMainAndActive = { [unowned self] _ in windowActive }
        windowActive = true
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        grid.apply(
            photos: photos(12), libraryID: 1, rootURL: nil, thumbnails: thumbnails,
            selectedID: nil, focusToken: 0
        )
        grid.layoutSubtreeIfNeeded()
        settle()
    }

    override func tearDown() async throws {
        if let sheet = window.attachedSheet { window.endSheet(sheet) }
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    private func photos(_ count: Int) -> [Photo] {
        (0..<count).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 1,
                relativePath: "p/IMG_\(String(format: "%04d", index)).jpg", fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
            )
        }
    }

    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }

    private static let keyCodes: [String: UInt16] = ["p": 35, "r": 15, "x": 7, "u": 32, "a": 0]

    private func type(
        _ character: String, modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false
    ) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil,
            characters: character, charactersIgnoringModifiers: character.lowercased(),
            isARepeat: isRepeat, keyCode: Self.keyCodes[character.lowercased()] ?? 0
        )!
        // Le clavier remet l'événement au premier répondeur de la fenêtre.
        window.firstResponder?.keyDown(with: event)
    }

    private func pressRight() {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: 124
        )!
        window.firstResponder?.keyDown(with: event)
    }

    private func selectFirstPhoto() {
        pressRight()
        XCTAssertEqual(selection, 1000)
    }

    func testLettersReachTheModelInLowerAndUpperCase() {
        selectFirstPhoto()
        for (letter, expected) in [("p", DecisionAction.keep), ("R", .maybe), ("x", .reject), ("U", .clear),
                                   ("P", .keep), ("r", .maybe), ("X", .reject), ("u", .clear)] {
            decisions = []
            type(letter)
            XCTAssertEqual(decisions, [expected], "touche \(letter)")
        }
    }

    func testNothingWithCommandControlOrOption() {
        selectFirstPhoto()
        for modifier in [NSEvent.ModifierFlags.command, .control, .option] {
            for letter in ["p", "r", "x", "u"] { type(letter, modifiers: modifier) }
        }
        XCTAssertEqual(decisions, [])
    }

    func testNothingForAnAutomaticRepeat() {
        selectFirstPhoto()
        type("x")
        for _ in 0..<10 { type("x", isRepeat: true) }
        XCTAssertEqual(decisions, [.reject], "maintenir X : une seule décision")
    }

    func testNothingWithoutASelection() {
        XCTAssertNil(selection)
        for letter in ["p", "r", "x", "u"] { type(letter) }
        XCTAssertEqual(decisions, [])
    }

    func testNothingWhileASheetIsAttachedToTheWindow() {
        selectFirstPhoto()
        let sheet = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false
        )
        window.beginSheet(sheet)
        XCTAssertNotNil(window.attachedSheet)
        type("p")
        XCTAssertEqual(decisions, [])
        window.endSheet(sheet)
        sheet.orderOut(nil)
        settle()
        XCTAssertNil(window.attachedSheet)
        window.makeFirstResponder(grid.collectionView)
        type("p")
        XCTAssertEqual(decisions, [.keep], "la feuille fermée, les raccourcis agissent de nouveau")
    }

    func testNothingWhenTheWindowIsNotTheActiveMainWindow() {
        selectFirstPhoto()
        windowActive = false
        for letter in ["p", "r", "x", "u"] { type(letter) }
        XCTAssertEqual(decisions, [])
        windowActive = true
        type("p")
        XCTAssertEqual(decisions, [.keep])
    }

    func testAPlaceholderTextFieldAsFirstResponderReceivesTheTypingAndNoDecisionChanges() {
        selectFirstPhoto()
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 160, height: 22))
        grid.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))
        XCTAssertFalse(grid.hasFocus)

        for letter in ["p", "r", "x", "u"] { type(letter) }

        XCTAssertEqual(decisions, [], "la grille n'a rien reçu")
        XCTAssertEqual(field.currentEditor()?.string, "prxu", "la saisie est allée au champ")
        field.removeFromSuperview()
    }

    func testOtherLettersAndArrowsKeepTheirSliceOneBehaviour() {
        type("a")
        XCTAssertEqual(decisions, [])
        XCTAssertNil(selection)
        pressRight()
        XCTAssertEqual(selection, 1000)
        pressRight()
        XCTAssertEqual(selection, 1001)
        type("p")
        XCTAssertEqual(selection, 1001, "une décision ne déplace pas la sélection")
        XCTAssertEqual(decisions, [.keep])
        type("a")
        XCTAssertEqual(decisions, [.keep])
    }
}
