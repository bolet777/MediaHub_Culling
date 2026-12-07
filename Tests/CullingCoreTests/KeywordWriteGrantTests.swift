import CullingTestSupport
import XCTest
@testable import CullingCore

final class KeywordWriteGrantTests: XCTestCase {
    func testKeywordAgreementDoesNotChangeNotesOrDecisions() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        XCTAssertNil(library.keywordsWriteEnabled)
        XCTAssertNil(library.notesWriteEnabled)
        XCTAssertNil(library.decisionsWriteEnabled)
        try store.catalog.setKeywordsWriteEnabled(false, forLibrary: library.id)
        let refused = try XCTUnwrap(store.catalog.library(id: library.id))
        XCTAssertEqual(refused.keywordsWriteEnabled, false)
        XCTAssertNil(refused.notesWriteEnabled)
        XCTAssertNil(refused.decisionsWriteEnabled)
        try store.catalog.setKeywordsWriteEnabled(true, forLibrary: library.id)
        let enabled = try XCTUnwrap(store.catalog.library(id: library.id))
        XCTAssertEqual(enabled.keywordsWriteEnabled, true)
        XCTAssertNil(enabled.notesWriteEnabled)
        XCTAssertNil(enabled.decisionsWriteEnabled)
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        _ = try store.catalog.associateKeyword(
            pathKey: "reportage", displayPath: "Reportage", photoIDs: [photos[0].id], libraryID: library.id
        )
        try store.catalog.setKeywordsWriteEnabled(false, forLibrary: library.id)
        XCTAssertEqual(try store.catalog.keywordAssociations(forPhoto: photos[0].id).map(\.pathKey), ["reportage"])
    }
}
