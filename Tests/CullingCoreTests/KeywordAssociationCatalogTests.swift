import CullingTestSupport
import XCTest
@testable import CullingCore

final class KeywordAssociationCatalogTests: XCTestCase {
    func testAssociationSurvivesRereadAndDoesNotTouchFilesOrOtherAgreements() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let identifiers = try store.rawQuery("SELECT identifier FROM grdb_migrations").map(\.[0])
        XCTAssertTrue(identifiers.contains("v18-cull-keyword"))
        XCTAssertEqual(identifiers.sorted().last, "v9-src-root-hidden")
        let library = try store.addLibrary()
        try store.catalog.setNotesWriteEnabled(true, forLibrary: library.id)
        try store.catalog.setDecisionsWriteEnabled(false, forLibrary: library.id)
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let first = try store.catalog.associateKeyword(
            pathKey: "architecture", displayPath: "Architecture", photoIDs: [photos[0].id], libraryID: library.id,
            at: Date(timeIntervalSince1970: 10)
        )
        XCTAssertEqual(first.associated, [photos[0].id])
        let again = try store.catalog.associateKeyword(
            pathKey: "architecture", displayPath: "Architecture", photoIDs: [photos[0].id], libraryID: library.id,
            at: Date(timeIntervalSince1970: 99)
        )
        XCTAssertEqual(again.associated, [photos[0].id])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_keyword"), [["1"]])
        XCTAssertEqual(try store.rawQuery("SELECT added_at FROM cull_keyword"), [["10.0"]])

        _ = try store.catalog.writeKeywordRead(read(
            [RawKeyword(container: .image, field: .dcSubject, ord: 0, value: "Paris")]
        ), forPhoto: photos[0].id)
        let info = try store.catalog.keywordInfo(forPhoto: photos[0].id)
        XCTAssertTrue(info.keywords.contains { $0.pathKey == "architecture" && $0.addedInCulling })
        XCTAssertTrue(info.keywords.contains { $0.pathKey == "paris" && !$0.addedInCulling })

        _ = try store.catalog.writeKeywordRead(read([]), forPhoto: photos[0].id)
        let after = try store.catalog.keywordInfo(forPhoto: photos[0].id)
        XCTAssertTrue(after.keywords.contains { $0.pathKey == "architecture" })
        XCTAssertFalse(after.keywords.contains { $0.pathKey == "paris" })

        try store.catalog.clearKeywordIndex(inLibrary: library.id)
        XCTAssertEqual(try store.catalog.keywordAssociations(forPhoto: photos[0].id).map(\.pathKey), ["architecture"])

        let created = try store.catalog.createAndAssociateKeyword(
            rawName: "  Reportage  ", photoIDs: [photos[1].id, photos[1].id], libraryID: library.id
        )
        XCTAssertTrue(created.created)
        XCTAssertEqual(created.pathKey, NomSaisi("Reportage").comparisonKey)
        let reused = try store.catalog.createAndAssociateKeyword(
            rawName: "reportage", photoIDs: [photos[0].id], libraryID: library.id
        )
        XCTAssertFalse(reused.created)
        XCTAssertEqual(reused.displayPath, "Reportage")
        XCTAssertThrowsError(try store.catalog.createAndAssociateKeyword(rawName: "   ", photoIDs: [photos[0].id], libraryID: library.id))

        let kept = try XCTUnwrap(store.catalog.library(id: library.id))
        XCTAssertEqual(kept.notesWriteEnabled, true)
        XCTAssertEqual(kept.decisionsWriteEnabled, false)
        XCTAssertNil(kept.keywordsWriteEnabled)

        let ids = try store.catalog.photoIDs(inLibrary: library.id, withKeyword: created.pathKey)
        XCTAssertEqual(Set(ids), [photos[0].id, photos[1].id])
        _ = try store.reopen()
        XCTAssertEqual(try store.catalog.keywordAssociations(forPhoto: photos[0].id).map(\.pathKey).sorted(), ["architecture", created.pathKey].sorted())
    }

    private func read(_ keywords: [RawKeyword]) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: 10, imageMTime: 1, imageStatus: .read, sidecars: [], keywords: keywords, people: PeopleExtraction()
        )
    }
}
