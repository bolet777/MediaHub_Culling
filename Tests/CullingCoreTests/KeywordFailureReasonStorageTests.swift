import CullingTestSupport
import XCTest
@testable import CullingCore

final class KeywordFailureReasonStorageTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photo: Photo!

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        photo = try store.insertPhotos(1, inLibrary: library.id).first!
        _ = try store.catalog.associateKeyword(
            pathKey: "test", displayPath: "Test", photoIDs: [photo.id], libraryID: library.id
        )
    }

    override func tearDown() { store.remove() }

    func testStoresStableCodeNotFrenchLabel() throws {
        try store.catalog.setKeywordRelation(
            pathKey: "test", photoID: photo.id, relation: .failed, failureReason: "hierarchyNotWritten"
        )
        XCTAssertEqual(try store.catalog.keywordStoredFailureReason(photoID: photo.id, pathKey: "test"), "hierarchyNotWritten")
    }

    func testDefaultFailureReasonIsVerificationCodeWhenNil() throws {
        try store.catalog.setKeywordRelation(pathKey: "test", photoID: photo.id, relation: .failed, failureReason: nil)
        XCTAssertEqual(try store.catalog.keywordStoredFailureReason(photoID: photo.id, pathKey: "test"), "verificationFailed")
    }
}