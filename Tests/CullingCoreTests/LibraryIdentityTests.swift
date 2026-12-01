import CullingTestSupport
import XCTest
@testable import CullingCore

final class LibraryIdentityTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var store: TestCatalog!

    override func setUpWithError() throws {
        library = try TemporaryLibrary()
        store = try TestCatalog()
    }

    override func tearDown() {
        library.remove()
        store.remove()
    }

    func testAddingTheSameFolderTwiceKeepsOneLibrary() throws {
        let access = LibraryAccess(catalog: store.catalog)
        let first = try access.add(folder: library.root)
        try store.catalog.upsertPhotos(
            [DiscoveredPhoto(relativePath: "a.jpg", fileExtension: "jpg", byteSize: 3,
                             modifiedAt: Date(), state: .present)],
            inLibrary: first.id
        )
        let second = try access.add(folder: library.root)

        XCTAssertEqual(second.id, first.id)
        XCTAssertEqual(try store.catalog.libraries().count, 1)
        // Les photos déjà découvertes sont conservées.
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: first.id), 1)
    }

    func testAnotherPathToTheSameFolderIsTheSameLibrary() throws {
        let link = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("culling-link-\(UUID().uuidString)")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: library.root)
        defer { try? FileManager.default.removeItem(at: link) }

        let access = LibraryAccess(catalog: store.catalog)
        let direct = try access.add(folder: library.root)
        let viaLink = try access.add(folder: link)
        let dotted = try access.add(folder: library.root.appendingPathComponent("x/..", isDirectory: true).standardizedFileURL)

        XCTAssertEqual(viaLink.id, direct.id)
        XCTAssertEqual(dotted.id, direct.id)
        XCTAssertEqual(try store.catalog.libraries().count, 1)
    }

    func testPathsAreComparedInNFC() throws {
        let nfc = "/Volumes/Photos été".precomposedStringWithCanonicalMapping
        let nfd = "/Volumes/Photos été".decomposedStringWithCanonicalMapping
        XCTAssertNotEqual(Array(nfc.utf8), Array(nfd.utf8))
        let bookmark = Data([1, 2, 3])
        let first = try store.catalog.addOrUpdateLibrary(path: nfd, name: "e", bookmark: bookmark, volumeUUID: nil)
        let second = try store.catalog.addOrUpdateLibrary(path: nfc, name: "e", bookmark: Data([4]), volumeUUID: "V")
        XCTAssertEqual(first.id, second.id)
        XCTAssertEqual(second.bookmark, Data([4]))
        XCTAssertEqual(second.volumeUUID, "V")
        XCTAssertEqual(Array(second.lastPath.utf8), Array(nfc.utf8))
        XCTAssertEqual(try store.catalog.libraries().count, 1)
    }

    func testTwoDifferentFoldersAreTwoLibraries() throws {
        let other = try TemporaryLibrary()
        defer { other.remove() }
        let access = LibraryAccess(catalog: store.catalog)
        let a = try access.add(folder: library.root)
        let b = try access.add(folder: other.root)
        XCTAssertNotEqual(a.id, b.id)
        XCTAssertEqual(try store.catalog.libraries().count, 2)
    }
}
