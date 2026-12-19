import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Porte unique, gestes, changements de vue et actualisation. Aucune écriture de décision.
@MainActor
final class SelectionModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        XCTAssertEqual(host.model.photos.count, SelectionTestHost.paths.count)
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    func testGesturesKeepPrimaryAnchorAndSelectedPhotosCoherent() throws {
        let before = try host.decisions()
        let members = try host.members()
        let folderBefore = try SelectionFixtures.fingerprint(of: host.library.root)
        let shown = host.model.displayedPhotos.map(\.id)
        host.model.applySelectionGesture(.click(shown[0]))
        host.model.applySelectionGesture(.command(shown[2]))
        XCTAssertEqual(host.model.selection.order, [shown[0], shown[2]])
        XCTAssertEqual(host.model.selection.anchor, shown[2])
        XCTAssertEqual(host.model.selectedPhotoID, shown[2])
        host.model.applySelectionGesture(.command(shown[2]))
        XCTAssertEqual(host.model.selection.order, [shown[0]])
        XCTAssertEqual(host.model.selection.anchor, shown[0])
        XCTAssertEqual(host.model.selectedPhotoID, shown[0])
        host.model.applySelectionGesture(.command(shown[3]))
        host.model.applySelectionGesture(.shift(shown[6]))
        XCTAssertEqual(host.model.selection.primary, shown[6])
        XCTAssertEqual(host.model.selection.anchor, shown[3])
        XCTAssertEqual(try host.decisions(), before)
        XCTAssertEqual(try host.members(), members)
        XCTAssertEqual(try SelectionFixtures.fingerprint(of: host.library.root), folderBefore)
    }

    func testADirectPrimaryWriteCollapsesTheSelection() throws {
        let shown = host.model.displayedPhotos.map(\.id)
        host.model.applySelectionGesture(.click(shown[1]))
        host.model.applySelectionGesture(.command(shown[4]))
        XCTAssertEqual(host.model.selectionCount, 2)
        host.model.selectedPhotoID = shown[4]
        XCTAssertEqual(host.model.selection, .single(shown[4]))
        host.model.selectedPhotoID = nil
        XCTAssertEqual(host.model.selection, .empty)
        XCTAssertEqual(host.model.selectionCount, 0)
    }

    func testSelectAllUsesOnlyTheDisplayedPhotosAndKeepsThePrimary() throws {
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "vrac/e.jpg"])
        let primary = try host.id("vrac/e.jpg")
        host.model.selectManualCollection(id: try manual(of: ["2024/03/a.jpg", "2024/03/b.jpg", "vrac/e.jpg"]))
        awaitShown(3)
        let displayed = Set(host.model.displayedPhotos.map(\.id))
        host.model.selectAllDisplayed()
        XCTAssertEqual(Set(host.model.selection.order), displayed)
        XCTAssertEqual(host.model.selectedPhotoID, primary)
        XCTAssertEqual(host.model.selection.order.last, primary)
        for id in host.model.selection.order { XCTAssertTrue(displayed.contains(id)) }
    }

    func testViewChangesKeepOnlyThePrimaryAndRefreshKeepsTheIntersection() async throws {
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        let primary = try host.id("2024/03/c.jpg")
        host.model.selectPeriod(.month(year: 2024, month: 3))
        XCTAssertEqual(host.model.selection, .single(primary))

        try host.select(["2024/03/a.jpg", "vrac/e.jpg"])
        host.model.selectPeriod(.month(year: 2024, month: 4))
        XCTAssertEqual(host.model.selection, .empty, "la principale n'est pas dans la période")

        host.model.leavePeriod()
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "vrac/h.jpg"])
        let kept = try host.id("vrac/h.jpg")
        host.model.applyKeywordFilter(pathKey: "absent", components: ["Absent"])
        XCTAssertEqual(host.model.selection, .empty)
        host.model.clearKeywordFilter()
        try host.select(["2024/03/a.jpg", "vrac/e.jpg"])
        host.model.selectPerson(nameKey: "personne-absente", displayName: "Personne absente")
        XCTAssertEqual(host.model.selection, .empty)
        host.model.leavePerson()

        let collection = try manual(of: ["2024/03/a.jpg", "vrac/e.jpg"])
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "vrac/e.jpg"])
        host.model.selectManualCollection(id: collection)
        awaitShown(2)
        XCTAssertEqual(host.model.selection, .single(try host.id("vrac/e.jpg")))
        host.model.leaveCollection()
        awaitShown(SelectionTestHost.paths.count)

        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        let gone = host.library.url("2024/03/c.jpg")
        try FileManager.default.removeItem(at: gone)
        host.model.refresh()
        await host.waitUntil { !self.host.model.photos.contains { $0.relativePath == "2024/03/c.jpg" } }
        XCTAssertEqual(host.model.selection.order, [try host.id("2024/03/a.jpg"), try host.id("2024/03/b.jpg")])
        XCTAssertEqual(host.model.selectedPhotoID, try host.id("2024/03/b.jpg"))
        XCTAssertFalse(host.model.selection.ids.contains(kept))
    }

    func testLibraryChangeDropsTheSelection() async throws {
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        let first = try XCTUnwrap(host.model.selectedLibraryID)
        await host.model.add(folder: host.other.root)
        await host.waitUntil { self.host.model.selectedLibraryID != first && self.host.model.photos.count == 2 }
        XCTAssertEqual(host.model.selectionCount, 0)
    }

    private func manual(of paths: [String]) throws -> Int64 {
        host.model.selectedPhotoID = nil
        host.model.beginCreatingManualCollection(addingSelectedPhoto: false)
        host.model.setCollectionDraftName("Lot \(paths.count)")
        host.model.submitCollectionDraft()
        let id = try XCTUnwrap(host.model.collectionLists.manualCollections.last?.id)
        for path in paths {
            host.model.selectedPhotoID = try host.id(path)
            host.model.addSelectedPhoto(toCollection: id)
        }
        return id
    }

    private func awaitShown(_ count: Int) {
        let deadline = Date().addingTimeInterval(2)
        while host.model.displayedPhotos.count != count, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        XCTAssertEqual(host.model.displayedPhotos.count, count)
    }
}
