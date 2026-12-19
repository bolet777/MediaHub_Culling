import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// ⌘A sélectionne le résultat affiché, pas le catalogue ni les seules cellules visibles.
/// Un brouillon non appliqué ne change pas ce résultat. Un champ de texte garde son ⌘A.
@MainActor
final class SelectAllTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    private let a = "2024/03/a.jpg", b = "2024/03/b.jpg", c = "2024/03/c.jpg", d = "2024/04/d.jpg"
    private let e = "vrac/e.jpg"

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() {
        host?.close()
        host = nil
    }

    func testSelectAllWithoutAFilterSelectsTheWholeDisplayedLibrary() throws {
        try host.select([b])
        model.selectAllDisplayed()
        XCTAssertEqual(Set(model.selection.ids), Set(model.displayedPhotos.map(\.id)))
        XCTAssertEqual(model.selectionCount, 8)
        XCTAssertEqual(model.selectedPhotoID, try host.id(b), "la principale déjà affichée reste la principale")
        XCTAssertEqual(model.selection.order.last, model.selectedPhotoID)
    }

    func testSelectAllFollowsAnAppliedFilterASearchAndBothTogether() async throws {
        try await decide(a, .keep, expecting: .keep)
        try await decide(b, .keep, expecting: .keep)
        try await decide(c, .maybe, expecting: .maybe)

        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(Set(shown()), [a, b])
        model.selectAllDisplayed()
        assertSelectionEqualsDisplayed()
        XCTAssertFalse(model.selection.ids.contains(try host.id(c)))

        model.clearAllFilters()
        model.setFilterSearchText("b.jpg")
        XCTAssertEqual(Set(shown()), [b])
        model.selectAllDisplayed()
        assertSelectionEqualsDisplayed()

        model.toggleDecisionFilter(.keep)
        XCTAssertEqual(Set(shown()), [b], "la recherche et le filtre se combinent")
        model.selectAllDisplayed()
        assertSelectionEqualsDisplayed()
        XCTAssertFalse(model.selection.ids.contains(try host.id(a)), "a est conservée mais ne correspond pas à la recherche")
        XCTAssertFalse(model.selection.ids.contains(try host.id(c)))
    }

    func testSelectAllStaysInsideACollectionAPersonAndAPeriod() async throws {
        model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertEqual(Set(shown()), [a, b, c])
        model.selectAllDisplayed()
        assertSelectionEqualsDisplayed()
        model.leavePeriod()

        let collection = try manual(of: [a, e])
        model.selectManualCollection(id: collection)
        awaitShown(2)
        model.selectAllDisplayed()
        XCTAssertEqual(Set(shown()), [a, e])
        assertSelectionEqualsDisplayed()
        model.leaveCollection()
        awaitShown(SelectionTestHost.paths.count)

        try tagPerson(b, "Camille")
        try tagPerson(d, "Camille")
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        let catalog = try XCTUnwrap(model.catalog)
        let camille = try XCTUnwrap(try catalog.people(inLibrary: libraryID).first { $0.displayName == "Camille" })
        model.selectPerson(nameKey: camille.nameKey, displayName: camille.displayName)
        XCTAssertEqual(Set(shown()), [b, d])
        model.selectAllDisplayed()
        assertSelectionEqualsDisplayed()
        XCTAssertFalse(model.selection.ids.contains(try host.id(a)))
    }

    func testAnEmptyResultClearsTheSelectionAndSelectAllKeepsItEmpty() throws {
        try host.select([a, b, c])
        model.setFilterSearchText("aucun-fichier")
        XCTAssertTrue(model.displayedPhotos.isEmpty)
        XCTAssertEqual(model.selection, .empty, "les photos qui sortent du résultat quittent la sélection")
        model.selectAllDisplayed()
        XCTAssertEqual(model.selection, .empty)

        model.clearAllFilters()
        try host.select([a])
        model.toggleFormatFilter(.png)
        XCTAssertTrue(model.displayedPhotos.isEmpty, "aucune photo de la bibliothèque n'est un PNG")
        XCTAssertEqual(model.selection, .empty)
        model.selectAllDisplayed()
        XCTAssertEqual(model.selection, .empty)
    }

    func testAnUnappliedDraftDoesNotChangeWhatSelectAllCovers() throws {
        try host.select([a, c])
        let displayed = model.displayedPhotos.map(\.id)
        let selection = model.selection
        model.openFilterPanel()
        model.toggleDraftDecision(.reject)
        XCTAssertEqual(model.filterPanel.draft?.decisions, [.reject])
        XCTAssertTrue(model.filterBar.filters.isEmpty, "le brouillon n'est pas appliqué")
        XCTAssertEqual(model.displayedPhotos.map(\.id), displayed)
        XCTAssertEqual(model.selection, selection)
        model.selectAllDisplayed()
        XCTAssertEqual(Set(model.selection.ids), Set(displayed), "⌘A couvre la bibliothèque affichée, pas le brouillon")
        XCTAssertEqual(model.selectionCount, 8)
        model.abandonFilterDraft()
        XCTAssertEqual(model.selectionCount, 8)
        XCTAssertNil(model.filterPanel.draft)
    }

    func testSelectAllDropsHiddenPhotosAndADecisionLeavesThemUnchanged() async throws {
        try await decide(a, .keep, expecting: .keep)
        try await decide(b, .keep, expecting: .keep)
        try await decide(c, .maybe, expecting: .maybe)
        try await rate(a, 5)
        try await rate(b, 5)
        try await rate(c, 3)
        try host.select([a, c, e])
        let folder = try SelectionFixtures.fingerprint(of: host.library.root)

        model.toggleDecisionFilter(.keep)
        model.setStarFilter(.atLeast(4))
        XCTAssertEqual(Set(shown()), [a, b], "c est Conservée, mais sa note de 3 reste sous le seuil de 4")
        XCTAssertFalse(model.selection.ids.contains(try host.id(c)))
        XCTAssertFalse(model.selection.ids.contains(try host.id(e)))

        model.selectAllDisplayed()
        assertSelectionEqualsDisplayed()
        model.decide(.reject)
        let aID = try host.id(a), bID = try host.id(b), cID = try host.id(c)
        await host.waitUntil { self.model.decisionState.decisions[aID] == .reject && self.model.decisionState.decisions[bID] == .reject }
        XCTAssertEqual(model.decisionState.decisions[cID], .keep, "c est masquée par le seuil d'étoiles : sa conservation ne change pas")
        XCTAssertNil(model.decisionState.decisions[try host.id(e)], "e était sélectionnée, puis masquée : sa décision ne change pas")
        XCTAssertNil(model.decisionState.decisions[try host.id(d)])
        XCTAssertFalse(model.selection.ids.contains(cID))
        XCTAssertEqual(try SelectionFixtures.fingerprint(of: host.library.root), folder)
    }

    func testTheSearchFieldAndTheCollectionNameKeepCommandAForTheirText() async throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640)))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        defer { window.orderOut(nil) }
        view.layoutSubtreeIfNeeded()
        await host.waitUntil { self.find(PhotoGridView.self, in: view).first != nil }

        let grid = try XCTUnwrap(find(PhotoGridView.self, in: view).first)
        grid.collectionView.windowIsMainAndActive = { _ in true }
        XCTAssertTrue(window.makeFirstResponder(grid.collectionView))
        deliverSelectAll(in: window, fallback: grid.collectionView)
        XCTAssertEqual(Set(model.selection.ids), Set(model.displayedPhotos.map(\.id)))
        XCTAssertEqual(model.selectionCount, 8)

        model.setFilterSearchText("a.jpg")
        view.layoutSubtreeIfNeeded()
        await host.waitUntil { Set(self.shown()) == [self.a] }
        XCTAssertEqual(model.selectionCount, 1, "la recherche retire les photos qui n'y sont plus")
        let duringSearch = model.selection
        try await focusSearchField(in: view, window: window)
        deliverSelectAll(in: window, fallback: window.firstResponder ?? grid.collectionView)
        XCTAssertEqual(model.selection, duringSearch, "⌘A dans la recherche ne change pas les photos")
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView)
        XCTAssertFalse(editor.string.isEmpty)
        XCTAssertEqual(editor.selectedRange().length, editor.string.count)

        model.setFilterSearchText("")
        await host.waitUntil { self.model.displayedPhotoCount == 8 }
        XCTAssertEqual(model.selection, duringSearch)
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Lot")
        await host.waitUntil { window.attachedSheet != nil }
        let sheet = try XCTUnwrap(window.attachedSheet)
        await host.waitUntil { (sheet.firstResponder as? NSTextView)?.isFieldEditor == true }
        let name = try XCTUnwrap(sheet.firstResponder as? NSTextView)
        let beforeSheet = model.selection
        grid.collectionView.selectAll(nil)
        XCTAssertEqual(model.selection, beforeSheet, "la feuille ouverte empêche ⌘A de la grille")
        name.selectAll(nil)
        XCTAssertEqual(model.selection, beforeSheet)
        XCTAssertEqual(name.string, "Lot")
        XCTAssertEqual(name.selectedRange().length, "Lot".count)
    }

    // MARK: - Aides

    private func shown() -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }

    private func assertSelectionEqualsDisplayed(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(Set(model.selection.ids), Set(model.displayedPhotos.map(\.id)), file: file, line: line)
        XCTAssertEqual(model.selection.ids.count, model.selection.order.count, "pas de doublon", file: file, line: line)
        for id in model.selection.ids {
            XCTAssertTrue(model.displayedPhotos.contains { $0.id == id }, file: file, line: line)
        }
    }

    private func decide(_ path: String, _ action: DecisionAction, expecting: PhotoDecision?) async throws {
        try host.select([path])
        let id = try host.id(path)
        model.decide(action)
        await host.waitUntil { self.model.decisionState.decisions[id] == expecting }
    }

    private func rate(_ path: String, _ stars: Int) async throws {
        try host.select([path])
        let id = try host.id(path)
        model.rate(PhotoRating(stars))
        await host.waitUntil { self.model.notes.ratings[id]?.value == stars }
    }

    private func tagPerson(_ path: String, _ name: String) throws {
        let photo = try host.photo(path)
        let catalog = try XCTUnwrap(model.catalog)
        let person = RawPerson(schema: .iptc, ord: 0, value: name, isRegion: false)
        XCTAssertEqual(try catalog.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: [],
            people: PeopleExtraction(people: [person])
        ), forPhoto: photo.id), .written)
    }

    private func manual(of paths: [String]) throws -> Int64 {
        model.selectedPhotoID = nil
        model.beginCreatingManualCollection(addingSelectedPhoto: false)
        model.setCollectionDraftName("Lot \(paths.count)")
        model.submitCollectionDraft()
        let id = try XCTUnwrap(model.collectionLists.manualCollections.last?.id)
        for path in paths {
            model.selectedPhotoID = try host.id(path)
            model.addSelectedPhoto(toCollection: id)
        }
        return id
    }

    private func awaitShown(_ count: Int) {
        let deadline = Date().addingTimeInterval(2)
        while model.displayedPhotos.count != count, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        XCTAssertEqual(model.displayedPhotos.count, count)
    }

    private func deliverSelectAll(in window: NSWindow, fallback: NSResponder) {
        if window.isKeyWindow {
            EditSelectionCommand.selectAll()
        } else {
            fallback.perform(#selector(NSResponder.selectAll(_:)), with: nil)
        }
    }

    private func focusSearchField(in view: NSView, window: NSWindow) async throws {
        view.layoutSubtreeIfNeeded()
        if let field = find(NSTextField.self, in: view).first(where: {
            $0.isEditable && $0.stringValue.contains("a.jpg")
        }) {
            XCTAssertTrue(window.makeFirstResponder(field))
        } else if let marker = markers("filter-search-field", in: view).first {
            let area = marker.convert(marker.bounds, to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: area.midX, y: area.midY), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1
                ))
                window.sendEvent(event)
            }
        }
        await awaitFieldEditor(in: window)
        let editor = try XCTUnwrap(window.firstResponder as? NSTextView, "le champ de recherche n'a pas le focus")
        XCTAssertTrue(editor.string.contains("a.jpg") || editor.string.contains("a"))
    }

    private func awaitFieldEditor(in window: NSWindow) async {
        let deadline = Date().addingTimeInterval(2)
        while !(window.firstResponder is NSTextView), Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    private func markers(_ name: String, in root: NSView) -> [LayoutMarker.MarkerView] {
        var found: [LayoutMarker.MarkerView] = []
        func walk(_ view: NSView) {
            if let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name { found.append(marker) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return found
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }
}
