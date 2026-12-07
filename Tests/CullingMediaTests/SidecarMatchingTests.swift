import CullingCore
@testable import CullingMedia
import XCTest

/// Rattachement des sidecars aux photos (`contracts/lecture-mots-cles.md`, section 2),
/// sur des listes en mémoire : aucun fichier.
final class SidecarMatchingTests: XCTestCase {
    private var nextID: Int64 = 1

    private func photo(_ path: String) -> Photo {
        defer { nextID += 1 }
        return Photo(
            id: nextID, libraryId: 1, relativePath: path,
            fileExtension: (path as NSString).pathExtension.lowercased(), byteSize: 1,
            modifiedAt: Date(timeIntervalSince1970: 1), state: .present
        )
    }

    private func sidecar(_ path: String, mtime: Double = 100) -> SidecarFile {
        SidecarFile(relativePath: path, size: 10, mtime: mtime)
    }

    private func roles(_ result: [Int64: [SidecarObservation]], _ photo: Photo) -> [String] {
        (result[photo.id] ?? []).map { "\($0.relativePath):\($0.naming):\($0.role)" }.sorted()
    }

    func testFullNameSidecarIsAttachedToItsPhoto() {
        let a = photo("p/a.jpg")
        let result = SidecarMatcher.attach(photos: [a], sidecars: [sidecar("p/a.jpg.xmp")])
        XCTAssertEqual(roles(result, a), ["p/a.jpg.xmp:full:retained"])
    }

    func testBaseNameSidecarIsAttachedToTheOnlyPhotoOfThatName() {
        let a = photo("p/a.jpg"), b = photo("p/b.jpg")
        let result = SidecarMatcher.attach(photos: [a, b], sidecars: [sidecar("p/a.xmp")])
        XCTAssertEqual(roles(result, a), ["p/a.xmp:basename:retained"])
        XCTAssertNil(result[b.id])
    }

    func testBaseNameSidecarSharedByTwoPhotosIsAttachedToNoneAndSaidAmbiguous() {
        let jpg = photo("p/a.jpg"), heic = photo("p/a.heic")
        let result = SidecarMatcher.attach(photos: [jpg, heic], sidecars: [sidecar("p/a.xmp")])
        XCTAssertEqual(roles(result, jpg), ["p/a.xmp:basename:ambiguous"])
        XCTAssertEqual(roles(result, heic), ["p/a.xmp:basename:ambiguous"])
    }

    func testFullNameSidecarStaysAttachedEvenWhenTheBaseNameIsShared() {
        let jpg = photo("p/a.jpg"), heic = photo("p/a.heic")
        let result = SidecarMatcher.attach(photos: [jpg, heic], sidecars: [sidecar("p/a.jpg.xmp"), sidecar("p/a.xmp")])
        XCTAssertEqual(roles(result, jpg), ["p/a.jpg.xmp:full:retained", "p/a.xmp:basename:ambiguous"])
        XCTAssertEqual(roles(result, heic), ["p/a.xmp:basename:ambiguous"])
    }

    func testMostRecentOfTwoSidecarsIsRetainedAndTheTieGoesToTheFullName() {
        let a = photo("p/a.jpg")
        var result = SidecarMatcher.attach(photos: [a], sidecars: [sidecar("p/a.jpg.xmp", mtime: 10), sidecar("p/a.xmp", mtime: 20)])
        XCTAssertEqual(roles(result, a), ["p/a.jpg.xmp:full:superseded", "p/a.xmp:basename:retained"])
        result = SidecarMatcher.attach(photos: [a], sidecars: [sidecar("p/a.jpg.xmp", mtime: 20), sidecar("p/a.xmp", mtime: 10)])
        XCTAssertEqual(roles(result, a), ["p/a.jpg.xmp:full:retained", "p/a.xmp:basename:superseded"])
        result = SidecarMatcher.attach(photos: [a], sidecars: [sidecar("p/a.jpg.xmp", mtime: 10), sidecar("p/a.xmp", mtime: 10)])
        XCTAssertEqual(roles(result, a), ["p/a.jpg.xmp:full:retained", "p/a.xmp:basename:superseded"])
    }

    func testSidecarIsLookedForInThePhotosFolderOnly() {
        let a = photo("p/a.jpg")
        let result = SidecarMatcher.attach(photos: [a], sidecars: [sidecar("q/a.jpg.xmp"), sidecar("a.jpg.xmp"), sidecar("p/sub/a.xmp")])
        XCTAssertNil(result[a.id])
    }

    func testSidecarWithoutPhotoIsIgnoredAndHiddenOrForeignFilesToo() {
        let a = photo("a.jpg")
        let result = SidecarMatcher.attach(photos: [a], sidecars: [sidecar("orphan.xmp"), sidecar(".a.jpg.xmp"), sidecar("a.jpg.txt")])
        XCTAssertTrue(result.isEmpty)
    }

    func testNamesAreComparedIgnoringCaseAndUnicodeForm() {
        let a = photo("p/\u{00C9}glise.JPG")
        let result = SidecarMatcher.attach(photos: [a], sidecars: [sidecar("p/e\u{0301}glise.jpg.XMP".precomposedStringWithCanonicalMapping)])
        XCTAssertEqual(result[a.id]?.count, 1)
    }

    func testSamePhotoNameInTwoFoldersIsNotShared() {
        let a1 = photo("p/a.jpg"), a2 = photo("q/a.heic")
        let result = SidecarMatcher.attach(photos: [a1, a2], sidecars: [sidecar("p/a.xmp")])
        XCTAssertEqual(roles(result, a1), ["p/a.xmp:basename:retained"], "un homonyme d'un autre dossier ne rend pas le rattachement ambigu")
        XCTAssertNil(result[a2.id])
    }

    func testBasenameSidecarStaysOnTheJPEGOfADNGCoupleAndIsNotASourceOfTheDNG() {
        let jpeg = photo("p/nom.jpg")
        let dng = photo("p/nom.dng")
        let result = SidecarMatcher.attach(photos: [jpeg, dng], sidecars: [sidecar("p/nom.xmp")])
        XCTAssertEqual(roles(result, jpeg), ["p/nom.xmp:basename:retained"])
        XCTAssertNil(result[dng.id], "nom.xmp n'est pas une source du DNG")
    }

    func testThreePhotosOfTheSameNameStayAmbiguous() {
        let jpeg = photo("p/nom.jpg")
        let dng = photo("p/nom.dng")
        let png = photo("p/nom.png")
        let result = SidecarMatcher.attach(photos: [jpeg, dng, png], sidecars: [sidecar("p/nom.xmp")])
        XCTAssertEqual(roles(result, jpeg), ["p/nom.xmp:basename:ambiguous"])
        XCTAssertEqual(roles(result, dng), ["p/nom.xmp:basename:ambiguous"])
        XCTAssertEqual(roles(result, png), ["p/nom.xmp:basename:ambiguous"])
    }

    func testFullNameSidecarIsUnchangedWhenACoupleSharesTheBasename() {
        let jpeg = photo("p/nom.jpg")
        let dng = photo("p/nom.dng")
        let result = SidecarMatcher.attach(
            photos: [jpeg, dng],
            sidecars: [sidecar("p/nom.jpg.xmp"), sidecar("p/nom.dng.xmp"), sidecar("p/nom.xmp")]
        )
        XCTAssertTrue(roles(result, jpeg).contains("p/nom.jpg.xmp:full:retained"))
        XCTAssertTrue(roles(result, dng).contains("p/nom.dng.xmp:full:retained"))
        XCTAssertFalse(roles(result, dng).contains { $0.hasPrefix("p/nom.xmp:") })
    }
}
