import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 009, T002 : **caractérisation** de ce que la vue agrandie va côtoyer dans la grille, écrite **avant** de
/// toucher `PhotoGrid` et `DecisionShortcut`, et verte sur le code qui existait alors. Aucune assertion ne doit être
/// modifiée pour accompagner la slice : si l'une échoue ensuite, c'est le code de la slice qui a changé un
/// comportement existant (SC-007).
///
/// Ce que la grille fait **aujourd'hui** des touches que la vue agrandie va utiliser (Espace, Échap, Z), et de la
/// garde des décisions. Le double-clic n'est pas caractérisé ici : `NSCollectionView.mouseDown` attend un
/// relâchement de la souris que ce harnais ne fournit pas ; il est couvert par `ViewerModelTests`.
/// Le suivi de la photo suivante de la grille **affichée** et le focus après une décision par bouton sont déjà
/// épinglés par `KeywordGridTests` et `DecisionSelectionTests`, que la tâche relance.
@MainActor
final class ViewerCharacterizationTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var selection: Int64?
    private var decisions: [DecisionAction] = []

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory.appendingPathComponent("culling-viewer-char-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520), styleMask: [.titled, .resizable],
            backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.onSelectionChange = { [unowned self] in selection = $0 }
        grid.onDecision = { [unowned self] in decisions.append($0) }
        grid.collectionView.windowIsMainAndActive = { _ in true }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        render()
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        grid = nil
        try? FileManager.default.removeItem(at: cache)
    }

    private func photos() -> [Photo] {
        (0..<12).map { index in
            Photo(
                id: 1000 + Int64(index), libraryId: 1, relativePath: "p/IMG_\(index).jpg", fileExtension: "jpg",
                byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .unavailable
            )
        }
    }

    private func render() {
        grid.apply(photos: photos(), libraryID: 1, rootURL: nil, thumbnails: thumbnails, selectedID: selection, focusToken: 0)
    }

    private func press(_ code: UInt16, _ characters: String, modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: isRepeat, keyCode: code
        )!
        window.firstResponder?.keyDown(with: event)
        render()
    }

    func testSpaceEscapeAndZDoNothingInTheGridToday() {
        grid.collectionView.selectionIndexPaths = [IndexPath(item: 2, section: 0)]
        grid.collectionView(grid.collectionView, didSelectItemsAt: [IndexPath(item: 2, section: 0)])
        XCTAssertEqual(selection, 1002)
        let before = grid.collectionView.selectionIndexPaths
        press(49, " ")
        press(53, "\u{1B}")
        press(6, "z")
        XCTAssertEqual(selection, 1002, "la sélection ne change pas")
        XCTAssertEqual(grid.collectionView.selectionIndexPaths, before)
        XCTAssertEqual(decisions, [], "aucune de ces touches ne décide")
        XCTAssertTrue(grid.hasFocus, "la grille garde le clavier")
    }

    func testTheFourDecisionLettersStillActOnTheSelectedPhotoOnlyUnderTheGuard() {
        grid.collectionView.selectionIndexPaths = [IndexPath(item: 4, section: 0)]
        grid.collectionView(grid.collectionView, didSelectItemsAt: [IndexPath(item: 4, section: 0)])
        for (code, letter) in [(35, "p"), (15, "r"), (7, "x"), (32, "u")] { press(UInt16(code), letter) }
        XCTAssertEqual(decisions, [.keep, .maybe, .reject, .clear])
        decisions = []
        press(35, "p", isRepeat: true)
        press(35, "p", modifiers: .command)
        XCTAssertEqual(decisions, [], "répétition de touche et commande : rien")
        grid.collectionView.windowIsMainAndActive = { _ in false }
        press(35, "p")
        XCTAssertEqual(decisions, [], "fenêtre non principale : rien")
    }

    func testArrowsStillMoveTheSelectionWithoutWrapping() {
        press(124, "")
        XCTAssertEqual(selection, 1000, "sans sélection, une flèche choisit la première photo")
        press(124, "")
        press(124, "")
        XCTAssertEqual(selection, 1002)
        press(123, "")
        XCTAssertEqual(selection, 1001)
    }
}
