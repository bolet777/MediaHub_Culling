import CullingCore
import CullingTestSupport
import XCTest

/// Ajout groupé à une collection manuelle : sans doublon, dates intactes, tout annulé sur erreur.
final class GroupMembershipTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []
    private var collection: PhotoCollection!

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "Membres")
        photos = try store.insertPhotos(5, inLibrary: library.id)
        collection = try catalog.createManualCollection(libraryID: library.id, name: "Essai")
    }

    override func tearDownWithError() throws { store.remove() }

    func testAddsWithoutDuplicatesAndKeepsExistingDates() throws {
        let original = Date(timeIntervalSince1970: 1_600_000_000)
        try catalog.addPhoto(photos[0].id, toCollection: collection.id, at: original)
        try catalog.addPhoto(photos[1].id, toCollection: collection.id, at: original)
        let before = try memberRows()
        let later = Date(timeIntervalSince1970: 1_900_000_000)
        let result = try catalog.addPhotos(
            [photos[0].id, photos[2].id, photos[2].id, photos[3].id],
            toCollection: collection.id, at: later
        )
        XCTAssertEqual(result.added, [photos[2].id, photos[3].id])
        XCTAssertEqual(result.alreadyMember, [photos[0].id])
        XCTAssertTrue(result.missing.isEmpty)
        let after = try memberRows()
        XCTAssertEqual(after.filter { $0[0] == String(photos[0].id) }, before.filter { $0[0] == String(photos[0].id) })
        XCTAssertEqual(after.filter { $0[0] == String(photos[1].id) }, before.filter { $0[0] == String(photos[1].id) })
        XCTAssertEqual(Set(try catalog.photoIDs(inCollection: collection.id)), Set(photos.prefix(4).map(\.id)))
    }

    func testEveryoneAlreadyAMemberWritesNothing() throws {
        let date = Date(timeIntervalSince1970: 1_600_000_100)
        for photo in photos.prefix(2) { try catalog.addPhoto(photo.id, toCollection: collection.id, at: date) }
        let before = try memberRows()
        let result = try catalog.addPhotos(photos.prefix(2).map(\.id), toCollection: collection.id)
        XCTAssertEqual(result.added, [])
        XCTAssertEqual(result.alreadyMember, photos.prefix(2).map(\.id))
        XCTAssertEqual(try memberRows(), before)
    }

    func testAMissingCollectionOrASmartCollectionAddsNothing() throws {
        XCTAssertThrowsError(try catalog.addPhotos([photos[0].id], toCollection: 9_999)) { error in
            XCTAssertEqual(error as? CollectionError, .notFound)
        }
        let smart = try catalog.createSmartCollection(libraryID: library.id, name: "Filtre", components: ["Lieux"])
        XCTAssertThrowsError(try catalog.addPhotos([photos[0].id], toCollection: smart.id)) { error in
            XCTAssertEqual(error as? CollectionError, .notManual)
        }
        XCTAssertTrue(try catalog.photoIDs(inCollection: collection.id).isEmpty)
    }

    func testAPhotoFromAnotherLibraryRollsBackTheWholeAdd() throws {
        let other = try store.addLibrary(name: "Autre")
        let foreign = try store.insertPhotos(1, inLibrary: other.id, folder: "autre")
        XCTAssertThrowsError(
            try catalog.addPhotos([photos[0].id, foreign[0].id, photos[1].id], toCollection: collection.id)
        ) { error in
            XCTAssertEqual(error as? CollectionError, .photoInOtherLibrary)
        }
        XCTAssertTrue(try catalog.photoIDs(inCollection: collection.id).isEmpty, "rien de ce qui précédait l'erreur n'est gardé")
    }

    func testAMissingPhotoIsReportedAndTheOthersAreAdded() throws {
        let result = try catalog.addPhotos([photos[0].id, 9_999_999, photos[1].id], toCollection: collection.id)
        XCTAssertEqual(result.added, [photos[0].id, photos[1].id])
        XCTAssertEqual(result.missing, [9_999_999])
        XCTAssertEqual(try catalog.photoIDs(inCollection: collection.id), [photos[0].id, photos[1].id])
    }

    func testAFailureMidwayAddsNothing() throws {
        try store.rawExecute("""
            CREATE TRIGGER abort_member BEFORE INSERT ON cull_member
            WHEN NEW.asset_id = \(photos[2].id)
            BEGIN SELECT RAISE(ABORT, 'milieu'); END;
            """)
        XCTAssertThrowsError(
            try catalog.addPhotos(photos.map(\.id), toCollection: collection.id)
        )
        XCTAssertTrue(try catalog.photoIDs(inCollection: collection.id).isEmpty)
    }

    func testAnEmptyInputDoesNothingEvenForAnUnknownCollection() throws {
        let result = try catalog.addPhotos([], toCollection: 9_999)
        XCTAssertEqual(result, GroupMemberAddResult(added: [], alreadyMember: [], missing: []))
    }

    func testOnePhotoMatchesAddPhoto() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_700)
        try catalog.addPhoto(photos[0].id, toCollection: collection.id, at: date)
        let single = try memberRows()
        try catalog.removePhoto(photos[0].id, fromCollection: collection.id)
        _ = try catalog.addPhotos([photos[0].id], toCollection: collection.id, at: date)
        XCTAssertEqual(try memberRows(), single)
    }

    private func memberRows() throws -> [[String]] {
        try store.rawQuery("SELECT asset_id, added_at, rel_path FROM cull_member ORDER BY asset_id")
    }
}
