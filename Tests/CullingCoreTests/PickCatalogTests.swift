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

    /// Slice 092 : première lecture différente, la décision de Culling reste ; une lecture périmée n'écrit rien.
    func testAFirstDifferentReadKeepsCullingAndAStaleReadDoesNotWrite() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let photo = try XCTUnwrap(store.insertPhotos(1, inLibrary: library.id).first)
        try store.catalog.setDecision(.maybe, forPhoto: photo.id)
        _ = try store.catalog.applyPickReads([
            PickReadApply(assetID: photo.id, kind: .label(.keep), size: photo.byteSize, mtime: photo.modifiedAt.timeIntervalSince1970),
        ])
        XCTAssertEqual(try store.catalog.decision(forPhoto: photo.id), .maybe)
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photo.id)?.relation, .needsWrite)
        XCTAssertEqual(try store.catalog.pickBaseline(forPhoto: photo.id), PickBaseline(label: .keep, decision: .keep))

        let stale = try store.catalog.applyPickReads([
            PickReadApply(assetID: photo.id, kind: .label(.reject), size: photo.byteSize, mtime: photo.modifiedAt.timeIntervalSince1970 + 5),
        ])
        XCTAssertEqual(stale.stale, 1)
        XCTAssertEqual(try store.catalog.decision(forPhoto: photo.id), .maybe)
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photo.id)?.fileLabel, .keep)

        _ = try store.catalog.applyPickReads([
            PickReadApply(assetID: photo.id, kind: .label(.reject), size: photo.byteSize, mtime: photo.modifiedAt.timeIntervalSince1970),
        ])
        XCTAssertEqual(try store.catalog.decision(forPhoto: photo.id), .reject)
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photo.id)?.relation, .synced)
    }

    /// Slice 092 : Culling et le fichier ont changé tous les deux ; la valeur explicite du fichier gagne.
    /// L'adoption interne (à l'écriture) fait de même ; une valeur invalide n'est pas adoptée.
    func testBothSidesChangedAdoptsTheFileAndInvalidIsNotADecision() throws {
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
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photos[1].id)?.relation, .needsWrite)
        _ = try store.catalog.applyPickReads([
            PickReadApply(assetID: photos[1].id, kind: .label(.review), size: photos[1].byteSize, mtime: photos[1].modifiedAt.timeIntervalSince1970),
        ])
        XCTAssertEqual(try store.catalog.decision(forPhoto: photos[1].id), .maybe)
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photos[1].id)?.relation, .synced)
        XCTAssertEqual(try store.catalog.pickAttention(inLibrary: library.id), PickAttention(writeFailures: 0))

        try store.catalog.setDecision(.reject, forPhoto: photos[1].id)
        XCTAssertTrue(try store.catalog.adoptPickLabel(assetID: photos[1].id, label: .keep))
        XCTAssertEqual(try store.catalog.decision(forPhoto: photos[1].id), .keep)
        XCTAssertEqual(try store.catalog.pickStatus(forPhoto: photos[1].id)?.relation, .synced)
        XCTAssertEqual(try store.catalog.pickBaseline(forPhoto: photos[1].id), PickBaseline(label: .keep, decision: .keep))
        XCTAssertFalse(try store.catalog.adoptPickLabel(assetID: photos[0].id, label: .invalid))
        XCTAssertNil(try store.catalog.decision(forPhoto: photos[0].id))
    }

    /// Slice 092 : migration v26. Les conflits enregistrés avant la slice sont rapprochés, sans lire de fichier.
    func testTheMigrationSettlesOldConflicts() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        for photo in photos {
            try store.catalog.setDecision(.keep, forPhoto: photo.id)
            try store.catalog.notePickWritten(
                assetID: photo.id, label: .keep, decision: .keep,
                observedSize: photo.byteSize, observedMTime: photo.modifiedAt, adoption: nil
            )
        }
        try store.rawExecute("UPDATE cull_pick_sync SET relation = 'conflict', file_label = '1' WHERE asset_id = \(photos[0].id)")
        try store.rawExecute("UPDATE cull_pick_sync SET relation = 'conflict', file_label = 'invalid' WHERE asset_id = \(photos[1].id)")
        try store.rawExecute("DELETE FROM grdb_migrations WHERE identifier = 'v26-pick-conflicts-adopt'")
        let reopened = try store.reopen()
        XCTAssertEqual(try reopened.decision(forPhoto: photos[0].id), .reject)
        XCTAssertEqual(try reopened.pickStatus(forPhoto: photos[0].id)?.relation, .synced)
        XCTAssertEqual(try reopened.pickBaseline(forPhoto: photos[0].id), PickBaseline(label: .reject, decision: .reject))
        XCTAssertEqual(try reopened.decision(forPhoto: photos[1].id), .keep)
        XCTAssertEqual(try reopened.pickStatus(forPhoto: photos[1].id)?.relation, .invalid)
        XCTAssertEqual(try reopened.pickBaseline(forPhoto: photos[1].id), PickBaseline(label: .keep, decision: .keep))
    }
}
