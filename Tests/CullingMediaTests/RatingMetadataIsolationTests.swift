import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

/// Une étoile écrite dans le fichier ne devient pas une note, et le dossier n'est pas modifié.
final class RatingMetadataIsolationTests: XCTestCase {
    func testDiscoveryAndKeywordReadingLeaveTheFileAndWriteNoRating() async throws {
        let folder = try TemporaryLibrary(prefix: "culling-rating-xmp")
        defer { folder.remove() }
        let data = try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>3</xmp:Rating>"))
        try data.write(to: folder.url("fichier-note.jpg"))
        let before = try folder.snapshot()
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
        let sidecars = await LibraryDiscovery(catalog: store.catalog)
            .runCollectingSidecars(library: library, root: folder.root) { _ in }.sidecars
        let outcome = await KeywordIndexer(catalog: store.catalog).run(
            library: library, root: folder.root, sidecarFiles: sidecars, retryUnreadable: false
        ) { _, _ in }
        guard case .completed = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating"), [["0"]])
        XCTAssertEqual(try store.rawQuery("SELECT image_token, image_failed FROM src_file_rating"), [["stars:3", "0"]])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating_clear"), [["0"]])
        XCTAssertEqual(try folder.snapshot(), before)
        XCTAssertEqual(try store.catalog.photos(inLibrary: library.id).count, 1)
    }
}
