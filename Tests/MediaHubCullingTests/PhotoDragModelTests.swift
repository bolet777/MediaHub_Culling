import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Dépôt des photos transportées dans une collection manuelle. Catalogue et dossiers temporaires.
@MainActor
final class PhotoDragModelTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    func testDroppingOnePhotoAndSeveralAddsThemWithoutTouchingFilesOrDecisions() async throws {
        let id = try collection("Tirage", photos: [])
        let beforeFiles = try SelectionFixtures.fingerprint(of: host.library.root)
        let beforeDecisions = try host.decisions()
        let one = try offer(dragging: "2024/03/a.jpg", selected: ["2024/03/a.jpg"])
        host.model.beginPhotoDrag(one)
        XCTAssertTrue(host.model.dropDraggedPhotos(on: id))
        XCTAssertEqual(host.model.groupActions.groupResult?.text, "1 photo ajoutée à « Tirage ».")
        XCTAssertEqual(host.model.groupActions.groupResult?.undoAvailable, false)
        XCTAssertNil(host.model.photoDrag.count)

        let several = try offer(
            dragging: "2024/03/b.jpg",
            selected: ["2024/03/b.jpg", "2024/03/c.jpg", "vrac/e.jpg"]
        )
        let selection = host.model.selection
        host.model.beginPhotoDrag(several)
        XCTAssertTrue(host.model.dropDraggedPhotos(on: id))
        XCTAssertEqual(host.model.selection, selection, "le dépôt ne change pas la sélection")
        XCTAssertEqual(host.model.groupActions.groupResult?.text, "3 photos ajoutées à « Tirage ».")
        XCTAssertEqual(host.model.collectionLists.manualCollections.first { $0.id == id }?.presentCount, 4)
        host.model.selectManualCollection(id: id)
        await host.waitUntil { self.host.model.displayedPhotos.count == 4 }
        XCTAssertEqual(try host.decisions(), beforeDecisions)
        XCTAssertEqual(try SelectionFixtures.fingerprint(of: host.library.root), beforeFiles)
    }

    func testASelectionThatExtendsPastTheVisibleResultOnlyDropsDisplayedPhotos() async throws {
        try host.select(SelectionTestHost.paths)
        host.model.setFilterSearchText("a.jpg")
        await host.waitUntil { self.host.model.displayedPhotos.count == 1 }
        let offer = try offer(dragging: "2024/03/a.jpg", selected: nil)
        XCTAssertEqual(offer.photoIDs.count, 1)
        let id = try collection("Filtre", photos: [])
        host.model.beginPhotoDrag(offer)
        XCTAssertTrue(host.model.dropDraggedPhotos(on: id))
        XCTAssertEqual(host.model.collectionLists.manualCollections.first { $0.id == id }?.presentCount, 1)
        let members = try host.members()
        XCTAssertEqual(members.count, 1)
        XCTAssertTrue(members[0].contains("2024/03/a.jpg"))
    }

    func testAPeriodResultDoesNotIncludePhotosOutsideThatPeriod() async throws {
        host.model.selectPeriod(.month(year: 2024, month: 3))
        await host.waitUntil { self.host.model.displayedPhotos.count == 3 }
        host.model.selectAllDisplayed()
        let offer = try offer(dragging: "2024/03/b.jpg", selected: nil)
        XCTAssertEqual(offer.photoIDs.count, 3)
        let id = try collection("Mars", photos: [])
        host.model.beginPhotoDrag(offer)
        XCTAssertTrue(host.model.dropDraggedPhotos(on: id))
        let paths = Set(try host.members().compactMap(\.last))
        XCTAssertEqual(paths, ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
    }

    func testDraggingAnUnselectedPhotoAddsOnlyThatPhoto() async throws {
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        let dragged = try host.id("vrac/g.jpg")
        let next = PhotoDrag.selectionAfterStart(
            dragging: dragged, selection: host.model.selection, displayed: host.model.displayedPhotos.map(\.id)
        )
        XCTAssertEqual(next, .single(dragged))
        host.model.applySelection(next)
        let offer = try offer(dragging: "vrac/g.jpg", selected: nil)
        XCTAssertEqual(offer.photoIDs, [dragged])
        let id = try collection("Une", photos: [])
        host.model.beginPhotoDrag(offer)
        XCTAssertTrue(host.model.dropDraggedPhotos(on: id))
        XCTAssertEqual(host.model.collectionLists.manualCollections.first { $0.id == id }?.presentCount, 1)
    }

    func testDuplicatesAreNotInsertedAgain() async throws {
        let id = try collection("Déjà", photos: ["vrac/e.jpg", "vrac/f.jpg"])
        let before = try host.members()
        let offer = try offer(dragging: "vrac/e.jpg", selected: ["vrac/e.jpg", "vrac/f.jpg"])
        host.model.beginPhotoDrag(offer)
        XCTAssertTrue(host.model.dropDraggedPhotos(on: id))
        XCTAssertEqual(host.model.groupActions.groupResult?.text, "Rien à ajouter : les 2 photos sont déjà dans « Déjà ».")
        XCTAssertEqual(try host.members(), before, "date et chemin inchangés")
    }

    func testDroppingFromAnotherCollectionKeepsThePreviousMembership() async throws {
        let source = try collection("Source", photos: ["2024/03/a.jpg", "2024/03/b.jpg"])
        let destination = try collection("Destination", photos: ["vrac/h.jpg"])
        host.model.selectManualCollection(id: source)
        await host.waitUntil { self.host.model.displayedPhotos.count == 2 }
        let offer = try offer(dragging: "2024/03/a.jpg", selected: ["2024/03/a.jpg", "2024/03/b.jpg"])
        let shown = host.model.displayedPhotos.map(\.id)
        host.model.beginPhotoDrag(offer)
        XCTAssertTrue(host.model.dropDraggedPhotos(on: destination))
        XCTAssertEqual(host.model.displayedPhotos.map(\.id), shown, "la collection source reste affichée")
        let sourceIDs = try XCTUnwrap(host.model.catalog).photoIDs(inCollection: source)
        XCTAssertEqual(sourceIDs.count, 2)
        XCTAssertEqual(host.model.collectionLists.manualCollections.first { $0.id == destination }?.presentCount, 3)
    }

    func testASmartOrIncompatibleTargetAddsNothing() async throws {
        let manual = try collection("Manuelle", photos: ["2024/03/a.jpg"])
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        let smart = try XCTUnwrap(host.model.catalog).createSmartCollection(
            libraryID: libraryID, name: "Intelligente", components: ["Aucun"]
        )
        await host.waitUntil { self.host.model.collectionLists.collections.contains { $0.id == smart.id } }
        let before = try host.members()
        let offer = try offer(dragging: "2024/03/b.jpg", selected: ["2024/03/b.jpg", "2024/03/c.jpg"])
        host.model.beginPhotoDrag(offer)
        host.model.refusePhotoDrop(.smart(smart.id))
        XCTAssertEqual(host.model.groupActions.groupResult?.text, PhotoDragText.smartRefusal)
        XCTAssertNil(host.model.photoDrag.count)
        XCTAssertEqual(try host.members(), before)

        host.model.beginPhotoDrag(offer)
        XCTAssertFalse(host.model.dropDraggedPhotos(on: smart.id))
        XCTAssertTrue(host.model.groupActions.groupResult?.text.contains("Rien n'a été ajouté.") == true)
        XCTAssertEqual(try host.members(), before)

        host.model.beginPhotoDrag(offer)
        host.model.refusePhotoDrop(.none)
        XCTAssertEqual(host.model.groupActions.groupResult?.text, PhotoDragText.incompatibleRefusal)
        XCTAssertEqual(host.model.collectionLists.manualCollections.first { $0.id == manual }?.presentCount, 1)
    }

    func testCancellingWritesNothingAndAFailedWriteIsNotReportedAsSuccess() async throws {
        let id = try collection("Fragile", photos: ["2024/03/a.jpg"])
        let before = try host.members()
        let offer = try offer(dragging: "2024/03/b.jpg", selected: ["2024/03/b.jpg", "2024/03/c.jpg"])
        host.model.beginPhotoDrag(offer)
        host.model.photoDrag.finish()
        XCTAssertFalse(host.model.dropDraggedPhotos(on: id))
        XCTAssertNil(host.model.groupActions.groupResult)
        XCTAssertEqual(try host.members(), before)

        host.model.beginPhotoDrag(offer)
        host.model.groupActions.beforeGroupWrite = {
            try? TestCatalog.rawExecute(
                "CREATE TRIGGER test_block_drag BEFORE INSERT ON cull_member BEGIN SELECT RAISE(ABORT, 'écriture refusée'); END",
                at: self.host.databaseURL
            )
        }
        defer {
            try? TestCatalog.rawExecute("DROP TRIGGER IF EXISTS test_block_drag", at: self.host.databaseURL)
        }
        XCTAssertFalse(host.model.dropDraggedPhotos(on: id))
        XCTAssertTrue(host.model.groupActions.groupResult?.text.contains("Rien n'a été ajouté.") == true)
        XCTAssertEqual(try host.members(), before)
        XCTAssertEqual(host.model.collectionLists.manualCollections.first { $0.id == id }?.presentCount, 1)
    }

    func testAPhotoFromAnotherLibraryRollsBackTheWholeDrop() async throws {
        let id = try collection("Ici", photos: [])
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        await host.model.add(folder: host.other.root)
        await host.waitUntil { self.host.model.photos.contains { $0.relativePath == "z1.jpg" } }
        let foreign = try XCTUnwrap(host.model.photos.first { $0.relativePath == "z1.jpg" }?.id)
        host.model.select(libraryID: libraryID)
        await host.waitUntil { self.host.model.photos.count == SelectionTestHost.paths.count }
        let local = try host.id("2024/03/a.jpg")
        let before = try host.members()
        host.model.beginPhotoDrag(PhotoDrag.Payload(libraryID: libraryID, photoIDs: [local, foreign]))
        XCTAssertFalse(host.model.dropDraggedPhotos(on: id))
        XCTAssertTrue(host.model.groupActions.groupResult?.text.contains("Rien n'a été ajouté.") == true)
        XCTAssertEqual(try host.members(), before, "l'échec annule aussi la photo de cette bibliothèque")
        XCTAssertEqual(host.model.collectionLists.manualCollections.first { $0.id == id }?.presentCount, 0)
    }

    func testMembershipSurvivesANewModelOnTheSameCatalog() async throws {
        let id = try collection("Durable", photos: [])
        let offer = try offer(dragging: "2024/04/d.jpg", selected: ["2024/04/d.jpg", "vrac/f.jpg"])
        host.model.beginPhotoDrag(offer)
        XCTAssertTrue(host.model.dropDraggedPhotos(on: id))
        let members = try host.members()
        await host.reopen()
        await host.waitUntil {
            self.host.model.collectionLists.manualCollections.contains { $0.id == id } && self.host.model.photos.count == SelectionTestHost.paths.count
        }
        XCTAssertEqual(try host.members(), members)
        XCTAssertEqual(host.model.collectionLists.manualCollections.first { $0.id == id }?.presentCount, 2)
        host.model.selectManualCollection(id: id)
        await host.waitUntil { self.host.model.displayedPhotos.count == 2 }
    }

    private func collection(_ name: String, photos: [String]) throws -> Int64 {
        host.model.selectedPhotoID = nil
        host.model.beginCreatingManualCollection(addingSelectedPhoto: false)
        host.model.setCollectionDraftName(name)
        host.model.submitCollectionDraft()
        let id = try XCTUnwrap(host.model.collectionLists.manualCollections.first { $0.collection.name == name }?.id)
        for path in photos {
            host.model.selectedPhotoID = try host.id(path)
            host.model.addSelectedPhoto(toCollection: id)
        }
        return id
    }

    /// `selected == nil` : la sélection déjà en place. Sinon elle est posée avant le calcul.
    private func offer(dragging path: String, selected: [String]?) throws -> PhotoDrag.Payload {
        if let selected { try host.select(selected) }
        let id = try host.id(path)
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        return try XCTUnwrap(PhotoDrag.payload(
            dragging: id, libraryID: libraryID, selection: host.model.selection,
            displayed: host.model.displayedPhotos.map(\.id)
        ))
    }
}
