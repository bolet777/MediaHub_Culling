import CullingCore
import CullingTestSupport
import XCTest

/// Slice 079, T-Catalog : collection manuelle créée et remplie en une transaction, avec le texte de la
/// recherche par contenu (`source_query`), et migration `v23-collection-source-query`.
final class ContentSearchCollectionCatalogTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "Recherche")
        photos = try store.insertPhotos(4, inLibrary: library.id)
    }

    override func tearDownWithError() throws { store.remove() }

    private func collectionCount() throws -> Int {
        try store.rawQuery("SELECT COUNT(*) FROM cull_collection").first.flatMap { Int($0[0]) } ?? -1
    }

    func testCreatesAndFillsInOneCallAndKeepsTheQuery() throws {
        let ids = [photos[2].id, photos[0].id, photos[2].id]
        let (created, result) = try catalog.createManualCollection(
            libraryID: library.id, name: "  chien sur la plage ", addingPhotoIDs: ids, sourceQuery: "chien sur la plage"
        )
        XCTAssertEqual(created.kind, .manual)
        XCTAssertEqual(created.name, "chien sur la plage")
        XCTAssertEqual(created.sourceQuery, "chien sur la plage")
        XCTAssertEqual(result.added, [photos[2].id, photos[0].id], "doublons écartés, ordre gardé")
        XCTAssertTrue(result.alreadyMember.isEmpty)
        XCTAssertTrue(result.missing.isEmpty)
        XCTAssertEqual(Set(try catalog.photoIDs(inCollection: created.id)), [photos[0].id, photos[2].id])

        let reread = try XCTUnwrap(try catalog.manualCollectionSummaries(inLibrary: library.id).first)
        XCTAssertEqual(reread.collection.sourceQuery, "chien sur la plage")
        XCTAssertEqual(reread.presentCount, 2)
    }

    func testAMissingPhotoIsCountedWithoutCancellingTheRest() throws {
        let (created, result) = try catalog.createManualCollection(
            libraryID: library.id, name: "Plage", addingPhotoIDs: [photos[0].id, 99_999], sourceQuery: "plage"
        )
        XCTAssertEqual(result.added, [photos[0].id])
        XCTAssertEqual(result.missing, [99_999])
        XCTAssertEqual(try catalog.photoIDs(inCollection: created.id), [photos[0].id])
    }

    func testAPhotoFromAnotherLibraryWritesNothingAtAll() throws {
        let other = try store.addLibrary(name: "Autre")
        let foreign = try store.insertPhotos(1, inLibrary: other.id, folder: "autre")
        XCTAssertThrowsError(try catalog.createManualCollection(
            libraryID: library.id, name: "Plage", addingPhotoIDs: [photos[0].id, foreign[0].id], sourceQuery: "plage"
        )) { error in
            XCTAssertEqual(error as? CollectionError, .photoInOtherLibrary)
        }
        XCTAssertEqual(try collectionCount(), 0, "aucune collection vide laissée")
        XCTAssertTrue(try store.rawQuery("SELECT * FROM cull_member").isEmpty)
    }

    func testATakenNameWritesNothing() throws {
        try catalog.createManualCollection(libraryID: library.id, name: "Plage")
        XCTAssertThrowsError(try catalog.createManualCollection(
            libraryID: library.id, name: "PLAGE", addingPhotoIDs: [photos[0].id], sourceQuery: "plage"
        )) { error in
            XCTAssertEqual(error as? CollectionError, .nameTaken)
        }
        XCTAssertEqual(try collectionCount(), 1)
        XCTAssertTrue(try store.rawQuery("SELECT * FROM cull_member").isEmpty)
    }

    func testOtherCollectionsHaveNoQueryAndRenamingKeepsIt() throws {
        let manual = try catalog.createManualCollection(libraryID: library.id, name: "Main", addingPhotoID: photos[0].id)
        let smart = try catalog.createSmartCollection(libraryID: library.id, name: "Filtre", components: ["Lieux"])
        XCTAssertNil(manual.sourceQuery)
        XCTAssertNil(smart.sourceQuery)
        let (fromSearch, _) = try catalog.createManualCollection(
            libraryID: library.id, name: "Plage", addingPhotoIDs: [photos[1].id], sourceQuery: "plage"
        )
        let renamed = try catalog.renameCollection(id: fromSearch.id, to: "Vacances")
        XCTAssertEqual(renamed.sourceQuery, "plage")
        XCTAssertEqual(
            try store.rawQuery("SELECT name, IFNULL(source_query, '<null>') FROM cull_collection ORDER BY id"),
            [["Main", "<null>"], ["Filtre", "<null>"], ["Vacances", "plage"]]
        )
    }

    func testMigrationAddsTheColumnWithoutLosingCollectionsOrMembers() throws {
        let manual = try catalog.createManualCollection(libraryID: library.id, name: "Main", addingPhotoID: photos[0].id)
        try catalog.createSmartCollection(libraryID: library.id, name: "Filtre", components: ["Lieux"])
        try store.rawExecute("""
            ALTER TABLE cull_collection DROP COLUMN source_query;
            DELETE FROM grdb_migrations WHERE identifier = 'v23-collection-source-query';
            """)
        let before = try store.rawQuery("SELECT id, library_id, name, name_key, kind, rule_version, rule_json, created_at FROM cull_collection ORDER BY id")
        let membersBefore = try store.rawQuery("SELECT * FROM cull_member ORDER BY 1, 2")

        let reopened = try store.reopen()

        XCTAssertEqual(
            try store.rawQuery("SELECT id, library_id, name, name_key, kind, rule_version, rule_json, created_at FROM cull_collection ORDER BY id"),
            before
        )
        XCTAssertEqual(try store.rawQuery("SELECT * FROM cull_member ORDER BY 1, 2"), membersBefore)
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_collection WHERE source_query IS NOT NULL"), [["0"]])
        XCTAssertEqual(try reopened.photoIDs(inCollection: manual.id), [photos[0].id])
    }
}
