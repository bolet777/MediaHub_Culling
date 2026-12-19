import AppKit
import CullingCore
import CullingTestSupport
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 010 (T002) : ce que l'ajout de la comparaison ne change **pas** (grille, vue agrandie, tri, option d'avance).
///
/// Écrit **après** l'ajout de `CompareKey` à `DecisionShortcut` (additif : aucune ligne existante modifiée) et avant
/// toute modification de `decide` ; la caractérisation à l'identique de la 009 est aussi portée par
/// `ViewerCharacterizationTests`, `DecisionShortcutTests` et `ViewerModelTests`, restées vertes sans changement.
@MainActor
final class CompareCharacterizationTests: XCTestCase {
    private var support: URL!
    private var preferencesName = ""
    private var library: TemporaryLibrary!
    private var model: AppModel!
    private var window: NSWindow!
    private var hosting: NSHostingView<AnyView>!

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-compare-char-\(UUID().uuidString)")
        preferencesName = "culling-test-compare-char-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-compare-char")
        for index in 0..<8 {
            try library.addImage("p/IMG_\(index).jpg", width: 800, height: 600, shade: Double(index) / 10)
        }
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil }
        )
        await model.start()?.value
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800), styleMask: [.titled, .resizable, .closable],
            backing: .buffered, defer: false
        )
        hosting = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == 8 && self.grid() != nil }
        hosting.layoutSubtreeIfNeeded()
    }

    override func tearDown() async throws {
        model?.shutDown()
        window?.orderOut(nil)
        window = nil
        hosting = nil
        model = nil
        library?.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 8) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView? = nil) -> T? {
        let view = view ?? window.contentView
        if let match = view as? T { return match }
        for sub in view?.subviews ?? [] { if let match = find(type, in: sub) { return match } }
        return nil
    }

    private func grid() -> PhotoGridView? {
        let grid = find(PhotoGridView.self)
        grid?.collectionView.windowIsMainAndActive = { _ in true }
        return grid
    }

    private func press(_ code: UInt16, _ characters: String = "") {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code
        )!
        window.firstResponder?.keyDown(with: event)
    }

    private func focusedGrid(on index: Int) async {
        model.selectedPhotoID = model.displayedPhotos[index].id
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
    }

    func testSortingKeysArrowsAndSpaceKeepTheirBehaviourInTheGrid() async {
        await focusedGrid(on: 2)
        press(35, "p")
        await waitUntil { self.model.decisionState.decisions.count == 1 }
        XCTAssertEqual(model.decisionState.decisions[model.photos[2].id], .keep)
        XCTAssertEqual(model.selectedPhotoID, model.photos[2].id, "l'option d'avance est désactivée par défaut : pas d'avance")
        XCTAssertFalse(model.presentation.advanceAfterDecision)
        press(124)
        XCTAssertEqual(model.selectedPhotoID, model.photos[3].id, "→ avance d'une photo")
        press(49, " ")
        XCTAssertTrue(model.viewerSession.isViewerOpen, "Espace ouvre la vue agrandie")
        XCTAssertFalse(model.viewerSession.isComparing)
        XCTAssertNil(model.viewerSession.compareMark)
    }

    func testEscapeWithoutAMarkAndTabInTheGridDoNothingNew() async {
        await focusedGrid(on: 1)
        let before = model.selectedPhotoID
        press(53)
        press(48, "\t")
        XCTAssertEqual(model.selectedPhotoID, before)
        XCTAssertNil(model.viewerSession.compareMark)
        XCTAssertFalse(model.viewerSession.isComparing)
        XCTAssertFalse(model.viewerSession.isViewerOpen)
    }

    func testAdvanceOptionStillAdvancesInTheGridAfterAComparisonRoundTrip() async {
        model.setAdvanceAfterDecision(true)
        await focusedGrid(on: 1)
        model.markOrCompare()
        model.selectedPhotoID = model.displayedPhotos[4].id
        model.markOrCompare()
        XCTAssertTrue(model.viewerSession.isComparing)
        model.closeComparison()
        await waitUntil { self.grid()?.hasFocus == true && self.grid()?.selectedID == self.model.selectedPhotoID }
        press(35, "p")
        await waitUntil { self.model.selectedPhotoID == self.model.photos[5].id }
        XCTAssertEqual(model.selectedPhotoID, model.photos[5].id)
        XCTAssertTrue(model.presentation.advanceAfterDecision)
    }
}
