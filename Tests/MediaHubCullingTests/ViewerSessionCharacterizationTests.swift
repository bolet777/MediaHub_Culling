import Combine
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, C7 : vue agrandie, comparaison et marque `C` gardées pendant l'extraction de leur type.
@MainActor
final class ViewerSessionCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private func changes(_ action: () -> Void) -> Int {
        var count = 0
        let sink = host.model.objectWillChange.sink { count += 1 }
        action()
        sink.cancel()
        return count
    }

    func testTheViewerOpensOnceClosesOnceAndClosesOnAViewChange() async throws {
        let model = host.model!
        XCTAssertFalse(model.viewerSession.isViewerOpen)
        try host.select(["2024/03/a.jpg"])
        let opened = changes { model.openViewer() }
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        let again = changes { model.openViewer() }
        model.stepViewer(1)
        XCTAssertEqual(model.selectedPhotoID, try host.id("2024/03/b.jpg"), "la sélection suit le pas")
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        let closed = changes { model.closeViewer() }
        XCTAssertFalse(model.viewerSession.isViewerOpen)
        let closedAgain = changes { model.closeViewer() }

        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        model.openViewer()
        XCTAssertTrue(model.viewerSession.isViewerOpen, "la sélection multiple se réduit à la principale")
        XCTAssertEqual(model.selectionCount, 1)
        let library = try XCTUnwrap(model.selectedLibraryID)
        await model.add(folder: host.other.root)
        await host.waitUntil { model.selectedLibraryID != library }
        XCTAssertFalse(model.viewerSession.isViewerOpen, "changer de vue ferme la vue agrandie")
        XCTAssertEqual([opened, again, closed, closedAgain], [2, 0, 2, 0])
    }

    func testAMarkPairsTwoPhotosIntoAComparisonThatClosesTheViewer() throws {
        let model = host.model!
        try host.select(["2024/03/a.jpg"])
        let marked = changes { model.markOrCompare() }
        XCTAssertEqual(model.viewerSession.compareMark, try host.id("2024/03/a.jpg"))
        let unmarked = changes { model.markOrCompare() }
        XCTAssertNil(model.viewerSession.compareMark, "la même photo retire la marque")
        model.markOrCompare()
        XCTAssertTrue(model.cancelCompareMark())
        XCTAssertNil(model.viewerSession.compareMark)
        XCTAssertFalse(model.cancelCompareMark(), "sans marque, Échap ne fait rien")

        model.markOrCompare()
        try host.select(["2024/03/c.jpg"])
        model.openViewer()
        XCTAssertTrue(model.viewerSession.isViewerOpen)
        let compared = changes { model.markOrCompare() }
        XCTAssertTrue(model.viewerSession.isComparing)
        XCTAssertFalse(model.viewerSession.isViewerOpen, "la comparaison ferme la vue agrandie")
        XCTAssertNil(model.viewerSession.compareMark)
        XCTAssertEqual(model.selectedPhotoID, try host.id("2024/03/c.jpg"), "la seconde photo est active")
        model.markOrCompare()
        XCTAssertNil(model.viewerSession.compareMark, "pas de marque pendant la comparaison")
        XCTAssertFalse(model.cancelCompareMark())
        let closed = changes { model.closeComparison() }
        XCTAssertFalse(model.viewerSession.isComparing)
        let closedAgain = changes { model.closeComparison() }
        XCTAssertEqual([marked, unmarked, compared, closed, closedAgain], [1, 1, 5, 2, 0])
    }

    func testAMarkLeavesWithItsPhotoFromTheGridAndWithTheLibrary() async throws {
        let model = host.model!
        try host.select(["vrac/e.jpg"])
        model.markOrCompare()
        XCTAssertEqual(model.viewerSession.compareMark, try host.id("vrac/e.jpg"))
        model.setFilterSearchText("2024")
        await host.waitUntil { !model.displayedPhotos.contains(where: { $0.id == (try? self.host.id("vrac/e.jpg")) }) }
        XCTAssertNil(model.viewerSession.compareMark, "la marque cachée par le filtre est effacée")

        model.setFilterSearchText("")
        await host.waitUntil { model.displayedPhotos.count == 8 }
        try host.select(["vrac/f.jpg"])
        model.markOrCompare()
        XCTAssertNotNil(model.viewerSession.compareMark)
        let library = try XCTUnwrap(model.selectedLibraryID)
        await model.add(folder: host.other.root)
        await host.waitUntil { model.selectedLibraryID != library }
        XCTAssertNil(model.viewerSession.compareMark, "la marque ne survit pas au changement de bibliothèque")
    }
}
