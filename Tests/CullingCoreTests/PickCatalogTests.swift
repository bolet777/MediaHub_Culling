import CullingCore
import CullingTestSupport
import XCTest

final class PickCatalogTests: XCTestCase {
    func testAbsenceKeepsTheDecisionAndZeroFromTheFileClearsIt() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        try store.catalog.setDecision(.keep, forPhoto: photos[0].id)
        let before = try store.rawDecisionRows()

        let absent = try store.catalog.applyPickReads([
            PickReadApply(assetID: photos[0].id, kind: .label(.absent), size: photos[0].byteSize, mtime: photos[0].modifiedAt.timeIntervalSince1970),
        ])
        XCTAssertEqual(absent.applied, 1)
        XCTAssertEqual(try store.rawDecisionRows().map(\.flag), before.map(\.flag))
        let kept = try XCTUnwrap(store.catalog.pickStatus(forPhoto: photos[0].id))
        XCTAssertEqual(kept.relation, .offerWrite)

        try store.catalog.notePickWritten(
            assetID: photos[0].id, label: .keep, decision: .keep,
            observedSize: photos[0].byteSize, observedMTime: photos[0].modifiedAt, adoption: nil
        )
        let cleared = try store.catalog.applyPickReads([
            PickReadApply(
                assetID: photos[0].id, kind: .label(.none),
                size: photos[0].byteSize, mtime: photos[0].modifiedAt.timeIntervalSince1970
            ),
        ])
        XCTAssertEqual(cleared.stale, 0)
        XCTAssertNil(try store.catalog.decision(forPhoto: photos[0].id))
        XCTAssertEqual(try store.catalog.decision(forPhoto: photos[1].id), nil)
    }

    func testAConflictDoesNotChooseAndAStaleReadDoesNotWrite() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let photo = try XCTUnwrap(store.insertPhotos(1, inLibrary: library.id).first)
        try store.catalog.setDecision(.maybe, forPhoto: photo.id)
        _ = try store.catalog.applyPickReads([
            PickReadApply(assetID: photo.id, kind: .label(.keep), size: photo.byteSize, mtime: photo.modifiedAt.timeIntervalSince1970),
        ])
        XCTAssertEqual(try store.catalog.decision(forPhoto: photo.id), .maybe)
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photo.id)?.relation, .conflict)
        XCTAssertEqual(try store.catalog.pickAttention(inLibrary: library.id).conflicts, 1)

        let stale = try store.catalog.applyPickReads([
            PickReadApply(assetID: photo.id, kind: .label(.reject), size: photo.byteSize, mtime: photo.modifiedAt.timeIntervalSince1970 + 5),
        ])
        XCTAssertEqual(stale.stale, 1)
        XCTAssertEqual(try store.catalog.decision(forPhoto: photo.id), .maybe)
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photo.id)?.fileLabel, .keep)
    }

    func testAdoptingTheFileIsExplicitAndInvalidIsNotADecision() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        _ = try store.catalog.applyPickReads([
            PickReadApply(assetID: photos[0].id, kind: .label(.invalid), size: photos[0].byteSize, mtime: photos[0].modifiedAt.timeIntervalSince1970),
            PickReadApply(assetID: photos[1].id, kind: .label(.reject), size: photos[1].byteSize, mtime: photos[1].modifiedAt.timeIntervalSince1970),
        ])
        XCTAssertNil(try store.catalog.decision(forPhoto: photos[0].id))
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photos[0].id)?.relation, .invalid)
        XCTAssertEqual(try store.catalog.decision(forPhoto: photos[1].id), .reject)
        try store.catalog.setDecision(.keep, forPhoto: photos[1].id)
        try store.catalog.notePickLocalChange(
            assetID: photos[1].id, writable: true, size: photos[1].byteSize,
            mtime: photos[1].modifiedAt.timeIntervalSince1970
        )
        XCTAssertEqual(try store.catalog.decision(forPhoto: photos[1].id), .keep)
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photos[1].id)?.relation, .needsWrite)
        _ = try store.catalog.applyPickReads([
            PickReadApply(assetID: photos[1].id, kind: .label(.review), size: photos[1].byteSize, mtime: photos[1].modifiedAt.timeIntervalSince1970),
        ])
        XCTAssertEqual(try store.catalog.decision(forPhoto: photos[1].id), .keep)
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photos[1].id)?.relation, .conflict)
        XCTAssertEqual(try store.catalog.adoptPickFile(assetID: photos[1].id), .maybe)
        XCTAssertEqual(try store.catalog.decision(forPhoto: photos[1].id), .maybe)
        XCTAssertNil(try store.catalog.adoptPickFile(assetID: photos[0].id))
    }
}
