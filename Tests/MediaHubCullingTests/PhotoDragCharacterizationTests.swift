import Combine
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier C6 : caractérisation de l'état d'un glissement de photos avant son extraction d'`AppModel`.
/// Complète `PhotoDragModelTests` (dépôts) : le nombre figé au départ, la surbrillance de la ligne survolée,
/// l'effacement en fin de geste, et les vues qui observent `AppModel` sont prévenues. Rien n'est écrit.
@MainActor
final class PhotoDragCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() async throws {
        host.close()
        host = nil
    }

    private func manualCollection(_ name: String) throws -> Int64 {
        host.model.selectedPhotoID = nil
        host.model.beginCreatingManualCollection(addingSelectedPhoto: false)
        host.model.setCollectionDraftName(name)
        host.model.submitCollectionDraft()
        return try XCTUnwrap(host.model.collectionLists.manualCollections.first { $0.collection.name == name }?.id)
    }

    private func offer(_ selected: [String]) throws -> PhotoDrag.Payload {
        try host.select(selected)
        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        return try XCTUnwrap(PhotoDrag.payload(
            dragging: try host.id(selected[0]), libraryID: libraryID, selection: host.model.selection,
            displayed: host.model.displayedPhotos.map(\.id)
        ))
    }

    func testTheHoveredRowIsHighlightedOnlyDuringADragAndTheEndClearsEverything() throws {
        let id = try manualCollection("Tirage")
        host.model.setPhotoDropTarget(.manual(id))
        XCTAssertNil(host.model.photoDrag.cue, "sans glissement, aucune surbrillance")

        host.model.beginPhotoDrag(try offer(["2024/03/a.jpg", "2024/03/b.jpg"]))
        XCTAssertEqual(host.model.photoDrag.count, 2, "le nombre est figé au départ")
        XCTAssertNil(host.model.photoDrag.cue)

        host.model.setPhotoDropTarget(.manual(id))
        XCTAssertEqual(host.model.photoDrag.chrome(manualID: id), .accept)
        XCTAssertEqual(host.model.photoDrag.chrome(manualID: id + 1000), .none)
        host.model.setPhotoDropTarget(.smart(77))
        XCTAssertEqual(host.model.photoDrag.chrome(smartID: 77), .refuse)
        XCTAssertEqual(host.model.photoDrag.chrome(manualID: id), .none)
        host.model.setPhotoDropTarget(.none)
        XCTAssertEqual(host.model.photoDrag.cue, .refuseIncompatible)
        host.model.photoDrag.clearTarget()
        XCTAssertNil(host.model.photoDrag.cue)
        XCTAssertEqual(host.model.photoDrag.count, 2, "quitter une ligne garde le glissement")

        host.model.photoDrag.finish()
        XCTAssertNil(host.model.photoDrag.count)
        XCTAssertNil(host.model.photoDrag.cue)
        XCTAssertFalse(host.model.dropDraggedPhotos(on: id), "après la fin, plus rien à déposer")
    }

    func testViewsObservingTheModelAreToldWhenADragBeginsAndEnds() throws {
        let payload = try offer(["2024/03/a.jpg"])
        var changes = 0
        let sink = host.model.objectWillChange.sink { changes += 1 }
        defer { sink.cancel() }
        host.model.beginPhotoDrag(payload)
        XCTAssertGreaterThan(changes, 0, "début du glissement")
        changes = 0
        host.model.photoDrag.finish()
        XCTAssertGreaterThan(changes, 0, "fin du glissement")
    }
}
