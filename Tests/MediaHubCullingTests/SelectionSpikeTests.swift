import AppKit
import XCTest

/// Slice 011, T003 : hypothèses AppKit à trancher **avant** de s'en servir.
///
/// Les événements sont construits et remis à la vue. Rien n'est envoyé au système.
/// Ce fichier constate ; `research.md` consigne la conclusion. Les tests permanents
/// (garde de ⌘A, bouton Annuler, `undoManager` de la grille) viennent ensuite.
@MainActor
final class SelectionSpikeTests: XCTestCase {
    private var window: NSWindow?

    override func tearDown() {
        window?.orderOut(nil)
        window = nil
    }

    private func makeWindow(size: NSSize = NSSize(width: 420, height: 280)) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        window.orderFrontRegardless()
        self.window = window
        return window
    }

    func testNativeSelectAllBypassesAnyModelWhenMultipleSelectionIsEnabled() {
        let window = makeWindow()
        let source = SpikeSource(count: 4)
        let collection = NSCollectionView(frame: NSRect(x: 0, y: 0, width: 420, height: 280))
        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = NSSize(width: 80, height: 60)
        collection.collectionViewLayout = layout
        collection.dataSource = source
        collection.isSelectable = true
        collection.allowsMultipleSelection = true
        collection.allowsEmptySelection = true
        window.contentView = collection
        collection.reloadData()
        collection.layoutSubtreeIfNeeded()

        XCTAssertTrue(collection.selectionIndexPaths.isEmpty)
        collection.selectAll(nil)
        XCTAssertEqual(
            collection.selectionIndexPaths.count, 4,
            "selectAll(_:) natif remplit la sélection sans aucun modèle"
        )
    }

    func testCommandASentToTheViewReachesKeyDownAndTheWindowEquivalentReachesTheFirstResponder() {
        let window = makeWindow()
        let probe = KeyProbe(frame: NSRect(x: 0, y: 0, width: 420, height: 280))
        window.contentView = probe
        XCTAssertTrue(window.makeFirstResponder(probe))

        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "a",
            charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0
        )!
        probe.keyDown(with: event)
        XCTAssertEqual(probe.keyDownCount, 1, "un keyDown remis à la vue est reçu par la vue")

        _ = window.performKeyEquivalent(with: event)
        XCTAssertEqual(
            probe.equivalentCount, 1,
            "performKeyEquivalent de la fenêtre atteint le premier répondeur avant le menu"
        )
    }

    func testATextFieldFirstResponderReceivesCommandAAndNotTheCollection() {
        let window = makeWindow()
        let collection = SelectAllProbe(frame: NSRect(x: 0, y: 40, width: 420, height: 200))
        collection.isSelectable = true
        collection.allowsMultipleSelection = true
        let field = NSTextField(frame: NSRect(x: 20, y: 8, width: 200, height: 24))
        field.stringValue = "saisie"
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 280))
        container.addSubview(collection)
        container.addSubview(field)
        window.contentView = container
        XCTAssertTrue(window.makeFirstResponder(field))
        XCTAssertTrue(window.firstResponder === field || window.firstResponder === field.currentEditor())

        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "a",
            charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0
        )!
        window.firstResponder?.keyDown(with: event)
        _ = window.performKeyEquivalent(with: event)
        XCTAssertEqual(collection.selectAllCount, 0, "⌘A dans un champ n'appelle pas selectAll de la grille")
        XCTAssertEqual(collection.keyDownCount, 0, "⌘A dans un champ n'est pas livré à la grille")
    }

    func testUndoManagerFollowsTheFirstResponderAndLeavesTheGridWhenAFieldIsFocused() {
        let window = makeWindow()
        let probe = UndoProbe(frame: NSRect(x: 0, y: 40, width: 420, height: 200))
        let field = NSTextField(frame: NSRect(x: 20, y: 8, width: 200, height: 24))
        field.stringValue = "saisie"
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 280))
        container.addSubview(probe)
        container.addSubview(field)
        window.contentView = container

        XCTAssertTrue(window.makeFirstResponder(probe))
        XCTAssertTrue(window.firstResponder === probe)
        XCTAssertTrue(
            probe.undoManager === probe.owned,
            "la surcharge de la vue est celle que le menu interroge sur le premier répondeur"
        )
        XCTAssertFalse(
            window.undoManager === probe.owned,
            "NSWindow.undoManager ne renvoie pas la surcharge : ne pas s'y fier pour ⌘Z"
        )
        probe.owned.registerUndo(withTarget: probe) { target in target.undoCalls += 1 }
        probe.owned.undo()
        XCTAssertEqual(probe.undoCalls, 1, "UndoManager.undo() de la vue exécute l'action enregistrée")

        XCTAssertTrue(window.makeFirstResponder(field))
        let responder = window.firstResponder
        XCTAssertFalse(responder === probe)
        XCTAssertFalse(
            responder?.undoManager === probe.owned,
            "le focus dans un champ quitte l'annulation de la grille : le bouton du message reste la voie explicite"
        )
        let callsBeforeField = probe.undoCalls
        field.keyDown(with: NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "z",
            charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6
        )!)
        XCTAssertEqual(probe.undoCalls, callsBeforeField, "⌘Z livré au champ n'atteint pas la vue")
    }
}

private final class SpikeSource: NSObject, NSCollectionViewDataSource {
    let count: Int
    init(count: Int) { self.count = count }
    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int { count }
    func collectionView(
        _ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath
    ) -> NSCollectionViewItem {
        let item = NSCollectionViewItem()
        item.view = NSView(frame: NSRect(x: 0, y: 0, width: 40, height: 30))
        return item
    }
}

private final class KeyProbe: NSView {
    var keyDownCount = 0
    var equivalentCount = 0
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) { keyDownCount += 1 }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        equivalentCount += 1
        return false
    }
}

private final class SelectAllProbe: NSCollectionView {
    var selectAllCount = 0
    var keyDownCount = 0
    override func selectAll(_ sender: Any?) { selectAllCount += 1 }
    override func keyDown(with event: NSEvent) { keyDownCount += 1 }
}

private final class UndoProbe: NSView {
    let owned = UndoManager()
    var undoCalls = 0
    override var acceptsFirstResponder: Bool { true }
    override var undoManager: UndoManager? { owned }
    @objc func undo(_ sender: Any?) { undoCalls += 1 }
}
