import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Comportements à une photo qui doivent rester ceux des slices précédentes.
@MainActor
final class SelectionCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    func testASingleDecisionCanAdvanceAndTheViewerStaysOnThatPhoto() async throws {
        host.model.setAdvanceAfterDecision(true)
        let shown = host.model.displayedPhotos.map(\.id)
        host.model.selectedPhotoID = shown[2]
        host.model.decide(.keep)
        await host.waitUntil { self.host.model.decisionState.decisions[shown[2]] == .keep }
        XCTAssertEqual(host.model.selectedPhotoID, shown[3])
        XCTAssertEqual(host.model.selectionCount, 1)
        host.model.openViewer()
        XCTAssertTrue(host.model.viewerSession.isViewerOpen)
        XCTAssertEqual(host.model.selectedPhotoID, shown[3])
        host.model.closeViewer()
        XCTAssertFalse(host.model.viewerSession.isViewerOpen)
    }

    func testRemovingFromTheShownCollectionSelectsTheNeighbor() throws {
        host.model.beginCreatingManualCollection(addingSelectedPhoto: false)
        host.model.setCollectionDraftName("Voisine")
        host.model.submitCollectionDraft()
        let id = try XCTUnwrap(host.model.collectionLists.manualCollections.first?.id)
        let shown = host.model.displayedPhotos.map(\.id)
        for index in 0..<3 {
            host.model.selectedPhotoID = shown[index]
            host.model.addSelectedPhoto(toCollection: id)
        }
        host.model.selectManualCollection(id: id)
        let deadline = Date().addingTimeInterval(2)
        while host.model.displayedPhotos.count != 3, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        host.model.selectedPhotoID = shown[0]
        host.model.removeSelectedPhotoFromActiveCollection()
        XCTAssertEqual(host.model.selectedPhotoID, shown[1])
        XCTAssertEqual(host.model.selection, .single(shown[1]))
    }

    func testEscapeWithoutAMarkDoesNotClearASinglePhoto() throws {
        let id = try host.id("vrac/e.jpg")
        host.model.selectedPhotoID = id
        XCTAssertFalse(host.model.cancelCompareMark())
        host.model.reduceSelectionToPrimary()
        XCTAssertEqual(host.model.selection, .single(id))
    }
}
