import CullingTestSupport
import XCTest
@testable import CullingCore

final class LibraryOrderTests: XCTestCase {
    private let ascending = [
        "2020/b.jpg", "2021/a.jpg", "A.jpg", "a.jpg", "a/b.jpg", "B/a.jpg", "e.jpg", "é.jpg",
    ]

    func testThePathComparisonMatchesTheDocumentedPairs() {
        let shuffled = ["B/a.jpg", "é.jpg", "a.jpg", "2021/a.jpg", "e.jpg", "A.jpg", "2020/b.jpg", "a/b.jpg"]
        let sorted = shuffled.sorted { LibraryPathOrder.comesBefore($0, $1) }
        XCTAssertEqual(sorted, ascending)
        XCTAssertEqual(
            Array(ascending.reversed()),
            ["é.jpg", "e.jpg", "B/a.jpg", "a/b.jpg", "a.jpg", "A.jpg", "2021/a.jpg", "2020/b.jpg"]
        )
    }

    func testDescendingIsTheExactReverseAndNotAnotherKey() {
        let descending = Array(ascending.reversed())
        for (lhs, rhs) in zip(descending, descending.dropFirst()) {
            XCTAssertTrue(LibraryPathOrder.comesBefore(rhs, lhs), "\(rhs) doit précéder \(lhs) au sens croissant")
        }
    }

    func testFetchPhotosUsesTheSameOrderAsThePureComparison() throws {
        let library = try TemporaryLibrary()
        defer { library.remove() }
        let store = try TestCatalog()
        defer { store.remove() }
        let access = LibraryAccess(catalog: store.catalog)
        let root = try access.add(folder: library.root)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let discovered = ["B/a.jpg", "a.jpg", "é.jpg", "2020/b.jpg", "A.jpg", "e.jpg", "a/b.jpg", "2021/a.jpg"].map { path in
            DiscoveredPhoto(
                relativePath: path, fileExtension: "jpg", byteSize: 12, modifiedAt: now, state: .present
            )
        }
        try store.catalog.upsertPhotos(discovered, inLibrary: root.id)
        let stored = try store.catalog.photos(inLibrary: root.id).map(\.relativePath)
        XCTAssertEqual(stored, ascending)
        XCTAssertEqual(Array(stored.reversed()), Array(ascending.reversed()))
    }

    func testAnAbsentOrUnknownPreferenceReadsTheFallbackWithoutAValueOfItsOwn() {
        XCTAssertEqual(LibrarySortDirection.read(stored: nil), .ascending)
        XCTAssertEqual(LibrarySortDirection.read(stored: "nope"), .ascending)
        XCTAssertEqual(LibrarySortDirection.read(stored: 3), .ascending)
        XCTAssertEqual(LibraryDisplayMode.read(stored: nil), .thumbnails)
        XCTAssertEqual(LibraryDisplayMode.read(stored: "grid"), .thumbnails)
        XCTAssertEqual(LibraryDisplayMode.read(stored: false), .thumbnails)
        let read = LibraryPresentationPreference.read(sortStored: "descending", modeStored: "list")
        XCTAssertEqual(read.sortDirection, .descending)
        XCTAssertEqual(read.displayMode, .list)
        XCTAssertEqual(LibraryPresentationPreference.read(sortStored: nil, modeStored: nil), .fallback)
        XCTAssertFalse(LibraryPresentationPreference.boolPreference(stored: NSNumber(booleanLiteral: false), default: true))
        XCTAssertTrue(LibraryPresentationPreference.boolPreference(stored: NSNumber(booleanLiteral: true), default: false))
    }

    func testReversingTwentyThousandPathsDoesNotRequireImages() {
        let paths = (0 ..< 20_000).map { String(format: "lot/%05d.jpg", $0) }
        let ascending = paths.sorted { LibraryPathOrder.comesBefore($0, $1) }
        let descending = Array(ascending.reversed())
        XCTAssertEqual(descending.count, 20_000)
        XCTAssertEqual(descending.first, ascending.last)
        XCTAssertEqual(descending.last, ascending.first)
        XCTAssertNotEqual(descending, ascending)
    }
}
