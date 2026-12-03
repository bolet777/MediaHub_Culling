import CullingTestSupport
import XCTest
@testable import CullingCore

/// Retrait d'une bibliothèque : la ligne est masquée, pas détruite. L'identité du catalogue
/// est le chemin canonique (`last_path`). Un volume connu des deux côtés et différent n'est
/// pas cette bibliothèque : rien n'est écrit, et ce n'est pas une restauration. Catalogue
/// temporaire, dossier temporaire, aucun fichier supprimé.
final class LibraryWithdrawalTests: XCTestCase {
    private var store: TestCatalog!
    private var folder: TemporaryLibrary!

    override func setUpWithError() throws {
        store = try TestCatalog()
        folder = try TemporaryLibrary(prefix: "culling-withdraw")
        try folder.addImage("a.jpg")
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    func testAMissingVolumeIsNotProofAndADifferentKnownVolumeIsRefused() {
        XCTAssertEqual(
            LibraryAdditionRules.decide(storedHidden: nil, storedVolume: nil, incomingVolume: "V"),
            .insert(volumeUUID: "V")
        )
        XCTAssertEqual(
            LibraryAdditionRules.decide(storedHidden: false, storedVolume: "A", incomingVolume: "B"),
            .update(volumeUUID: "B"),
            "une bibliothèque encore listée garde le comportement d'ajout actuel"
        )
        XCTAssertEqual(
            LibraryAdditionRules.decide(storedHidden: true, storedVolume: "A", incomingVolume: "A"),
            .unhide(volumeUUID: "A")
        )
        XCTAssertEqual(
            LibraryAdditionRules.decide(storedHidden: true, storedVolume: "A", incomingVolume: "B"),
            .refuseDifferentVolume
        )
        XCTAssertEqual(
            LibraryAdditionRules.decide(storedHidden: true, storedVolume: "A", incomingVolume: nil),
            .unhide(volumeUUID: "A"),
            "un volume absent ne prouve pas que le disque a changé, et n'efface pas celui qui est connu"
        )
        XCTAssertEqual(
            LibraryAdditionRules.decide(storedHidden: true, storedVolume: nil, incomingVolume: nil),
            .unhide(volumeUUID: nil)
        )
    }

    func testWithdrawingHidesTheLibraryAndKeepsDecisionsCollectionsAndFiles() throws {
        let fingerprint = try folder.snapshot()
        let access = LibraryAccess(catalog: store.catalog)
        let library = try access.add(folder: folder.root)
        let photo = try store.insertPhotos(1, inLibrary: library.id)[0]
        try store.catalog.setDecision(.keep, forPhoto: photo.id, at: Date(timeIntervalSince1970: 1_700_000_100))
        _ = try store.catalog.createManualCollection(libraryID: library.id, name: "Tirage", addingPhotoID: photo.id)
        _ = try store.catalog.createSmartCollection(libraryID: library.id, name: "Lieux", components: ["Lieux"])
        let decisions = try store.rawDecisionRows()
        let rows = try stableRows()

        try store.catalog.withdrawLibrary(id: library.id)

        XCTAssertEqual(try folder.snapshot(), fingerprint)
        XCTAssertEqual(try store.catalog.libraries(), [])
        let hidden = try XCTUnwrap(store.catalog.library(id: library.id))
        XCTAssertTrue(hidden.hidden)
        XCTAssertEqual(hidden.id, library.id)
        XCTAssertEqual(try store.catalog.photos(inLibrary: library.id).map(\.id), [photo.id])
        XCTAssertEqual(try store.catalog.decision(forPhoto: photo.id), .keep)
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
        XCTAssertEqual(try stableRows(), rows, "nom, volume, chemin et état : seuls le masquage change")
        XCTAssertEqual(try store.rawQuery("SELECT hidden FROM src_root"), [["1"]])
        XCTAssertEqual(try store.catalog.collections(inLibrary: library.id).map(\.name), ["Lieux"])
        XCTAssertEqual(try store.catalog.manualCollectionSummaries(inLibrary: library.id).map(\.collection.name), ["Tirage"])

        let reopened = try store.reopen()
        XCTAssertEqual(try reopened.libraries(), [])
        XCTAssertEqual(try reopened.library(id: library.id)?.hidden, true)
        XCTAssertEqual(try reopened.decision(forPhoto: photo.id), .keep)
        XCTAssertEqual(try reopened.photos(inLibrary: library.id).map(\.id), [photo.id])
    }

    func testTheSameCanonicalPathUnhidesTheSameLibrary() throws {
        let composed = "/culling-test/été".precomposedStringWithCanonicalMapping
        let decomposed = "/culling-test/été".decomposedStringWithCanonicalMapping
        XCTAssertNotEqual(Array(composed.utf8), Array(decomposed.utf8))
        let first = try store.catalog.addOrUpdateLibrary(
            path: composed, name: "Été", bookmark: Data([1]), volumeUUID: "VOL"
        )
        let photo = try store.insertPhotos(1, inLibrary: first.id)[0]
        try store.catalog.setDecision(.maybe, forPhoto: photo.id)
        try store.catalog.withdrawLibrary(id: first.id)

        let again = try store.catalog.addOrUpdateLibrary(
            path: decomposed, name: "Été bis", bookmark: Data([4]), volumeUUID: "VOL"
        )

        XCTAssertEqual(again.id, first.id)
        XCTAssertFalse(again.hidden)
        XCTAssertEqual(again.volumeUUID, "VOL")
        XCTAssertEqual(try store.catalog.libraries().map(\.id), [first.id])
        XCTAssertEqual(try store.catalog.decision(forPhoto: photo.id), .maybe)
        XCTAssertEqual(try store.catalog.photos(inLibrary: first.id).map(\.id), [photo.id])
    }

    func testADifferentKnownVolumeWritesNothing() throws {
        let first = try store.catalog.addOrUpdateLibrary(
            path: "/culling-test/une", name: "Une", bookmark: Data([1]), volumeUUID: "DISQUE-A"
        )
        let photo = try store.insertPhotos(1, inLibrary: first.id)[0]
        try store.catalog.setDecision(.reject, forPhoto: photo.id)
        _ = try store.catalog.createManualCollection(libraryID: first.id, name: "Tirage", addingPhotoID: photo.id)
        try store.catalog.withdrawLibrary(id: first.id)
        let rows = try stableRows()
        let decisions = try store.rawDecisionRows()

        XCTAssertThrowsError(try store.catalog.addOrUpdateLibrary(
            path: "/culling-test/une", name: "Autre", bookmark: Data([9]), volumeUUID: "DISQUE-B"
        )) { error in
            XCTAssertEqual(error as? CatalogError, .withdrawnOnDifferentVolume)
        }

        XCTAssertEqual(try stableRows(), rows)
        XCTAssertEqual(try store.rawDecisionRows(), decisions)
        XCTAssertEqual(try store.catalog.libraries(), [])
        XCTAssertEqual(try store.catalog.library(id: first.id)?.hidden, true)
        XCTAssertEqual(try store.catalog.library(id: first.id)?.volumeUUID, "DISQUE-A")
        XCTAssertEqual(try store.catalog.library(id: first.id)?.name, "Une")
        XCTAssertEqual(try store.catalog.manualCollectionSummaries(inLibrary: first.id).count, 1)
    }

    func testADifferentPathDoesNotRestoreTheHiddenLibrary() throws {
        let first = try store.catalog.addOrUpdateLibrary(
            path: "/culling-test/une", name: "Une", bookmark: Data([1]), volumeUUID: "VOL"
        )
        try store.catalog.setDecision(.keep, forPhoto: try store.insertPhotos(1, inLibrary: first.id)[0].id)
        try store.catalog.withdrawLibrary(id: first.id)

        let second = try store.catalog.addOrUpdateLibrary(
            path: "/culling-test/deux", name: "Deux", bookmark: Data([2]), volumeUUID: "VOL"
        )

        XCTAssertNotEqual(second.id, first.id)
        XCTAssertEqual(try store.catalog.libraries().map(\.id), [second.id])
        XCTAssertEqual(try store.catalog.library(id: first.id)?.hidden, true)
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: second.id), 0)
        XCTAssertEqual(try store.rawDecisionRows().map(\.libraryId), [first.id])
    }

    func testAVisibleLibraryStillUpdatesWhenTheVolumeChanges() throws {
        let first = try store.catalog.addOrUpdateLibrary(
            path: "/culling-test/une", name: "Une", bookmark: Data([1]), volumeUUID: "A"
        )
        let second = try store.catalog.addOrUpdateLibrary(
            path: "/culling-test/une", name: "Une", bookmark: Data([2]), volumeUUID: "B"
        )
        XCTAssertEqual(second.id, first.id)
        XCTAssertEqual(second.volumeUUID, "B")
        XCTAssertFalse(second.hidden)
        XCTAssertEqual(try store.catalog.libraries().count, 1)
    }

    func testAnUnknownLibraryCannotBeWithdrawn() {
        XCTAssertThrowsError(try store.catalog.withdrawLibrary(id: 404)) { error in
            XCTAssertEqual(error as? CatalogError, .libraryNotFound)
        }
    }

    private func stableRows() throws -> [[String]] {
        try store.rawQuery("""
            SELECT id, name, volume_uuid, last_path, state FROM src_root ORDER BY id
            """)
    }
}
