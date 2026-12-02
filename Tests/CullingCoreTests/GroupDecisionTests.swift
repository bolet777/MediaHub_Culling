import CullingCore
import CullingTestSupport
import Foundation
import XCTest

/// Écriture groupée des décisions : une transaction, pas de réécriture, photos absentes dites,
/// « Sans décision » ne retire qu'une décision, aller-retour exact.
final class GroupDecisionTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []
    private var folder: URL!

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "Groupe")
        photos = try store.insertPhotos(6, inLibrary: library.id)
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("culling-group-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("photo".utf8).write(to: folder.appendingPathComponent("a.jpg"))
    }

    override func tearDownWithError() throws {
        store.remove()
        try? FileManager.default.removeItem(at: folder)
    }

    func testAFailureMidwayLeavesEveryRowUntouched() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_100)
        for photo in photos { try catalog.setDecision(.keep, forPhoto: photo.id, at: date) }
        let before = try store.rawDecisionRows()
        let middle = photos[2].id
        try store.rawExecute("""
            CREATE TRIGGER abort_group BEFORE UPDATE ON cull_decision
            WHEN NEW.asset_id = \(middle)
            BEGIN SELECT RAISE(ABORT, 'milieu'); END;
            """)
        let changes = photos.map { DecisionChange(photoID: $0.id, decision: .reject) }
        XCTAssertThrowsError(try catalog.setDecisions(changes, at: Date(timeIntervalSince1970: 1_800_000_000)))
        XCTAssertEqual(try store.rawDecisionRows(), before, "aucune ligne ni updated_at modifié")
    }

    func testAnIdenticalDecisionIsNotRewrittenAndDuplicatesKeepTheFirst() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_200)
        try catalog.setDecision(.keep, forPhoto: photos[0].id, at: date)
        let before = try store.rawDecisionRows()
        let result = try catalog.setDecisions([
            DecisionChange(photoID: photos[0].id, decision: .keep),
            DecisionChange(photoID: photos[0].id, decision: .reject),
            DecisionChange(photoID: photos[1].id, decision: .maybe),
        ], at: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(result.unchanged, [photos[0].id])
        XCTAssertEqual(result.changed, [photos[1].id])
        XCTAssertEqual(try catalog.decision(forPhoto: photos[0].id), .keep)
        let after = try store.rawDecisionRows()
        XCTAssertEqual(after.first { $0.photoId == photos[0].id }?.updatedAt, before[0].updatedAt)
    }

    func testAMissingPhotoIsReportedAndTheOthersAreWritten() throws {
        let result = try catalog.setDecisions([
            DecisionChange(photoID: photos[0].id, decision: .keep),
            DecisionChange(photoID: 9_999_999, decision: .reject),
            DecisionChange(photoID: photos[1].id, decision: .maybe),
        ])
        XCTAssertEqual(result.missing, [9_999_999])
        XCTAssertEqual(result.changed, [photos[0].id, photos[1].id])
        XCTAssertEqual(try catalog.decision(forPhoto: photos[0].id), .keep)
        XCTAssertEqual(try catalog.decision(forPhoto: photos[1].id), .maybe)
    }

    func testAnEmptyInputDoesNothing() throws {
        let result = try catalog.setDecisions([])
        XCTAssertEqual(result, GroupDecisionResult(changed: [], unchanged: [], missing: [], previous: []))
        XCTAssertTrue(try store.rawDecisionRows().isEmpty)
    }

    func testClearingRemovesOnlyTheDecision() throws {
        let collection = try catalog.createManualCollection(libraryID: library.id, name: "Lot", addingPhotoID: photos[0].id)
        try catalog.setDecision(.reject, forPhoto: photos[0].id)
        try catalog.setDecision(.keep, forPhoto: photos[1].id)
        let members = try store.rawQuery("SELECT collection_id, asset_id, added_at, rel_path FROM cull_member ORDER BY asset_id")
        let assets = try store.rawQuery("SELECT id, rel_path, root_id FROM src_asset ORDER BY id")
        let result = try catalog.setDecisions([
            DecisionChange(photoID: photos[0].id, decision: nil),
            DecisionChange(photoID: photos[2].id, decision: nil),
        ])
        XCTAssertEqual(result.changed, [photos[0].id])
        XCTAssertEqual(result.unchanged, [photos[2].id])
        XCTAssertNil(try catalog.decision(forPhoto: photos[0].id))
        XCTAssertEqual(try catalog.decision(forPhoto: photos[1].id), .keep)
        XCTAssertEqual(
            try store.rawQuery("SELECT collection_id, asset_id, added_at, rel_path FROM cull_member ORDER BY asset_id"),
            members
        )
        XCTAssertEqual(try store.rawQuery("SELECT id, rel_path, root_id FROM src_asset ORDER BY id"), assets)
        XCTAssertEqual(try catalog.photoIDs(inCollection: collection.id), [photos[0].id])
    }

    func testPreviousIsCapturedInsideTheTransactionAndRoundTrips() throws {
        try catalog.setDecision(.keep, forPhoto: photos[0].id)
        try catalog.setDecision(.maybe, forPhoto: photos[1].id)
        let before = try store.rawDecisionRows()
        let written = try catalog.setDecisions([
            DecisionChange(photoID: photos[0].id, decision: .reject),
            DecisionChange(photoID: photos[1].id, decision: .reject),
            DecisionChange(photoID: photos[2].id, decision: .reject),
        ])
        XCTAssertEqual(written.previous.map(\.decision), [.keep, .maybe, nil])
        let back = written.previous.map { DecisionChange(photoID: $0.photoID, decision: $0.decision) }
        _ = try catalog.setDecisions(back, at: Date(timeIntervalSince1970: 1_900_000_000))
        let restored = try store.rawDecisionRows()
        XCTAssertEqual(restored.map { "\($0.photoId):\($0.flag)" }, before.map { "\($0.photoId):\($0.flag)" })
        XCTAssertTrue(restored.allSatisfy { $0.updatedAt == 1_900_000_000 }, "la date est celle de la restauration, la décision est celle d'avant")
    }

    func testOnePhotoMatchesSetDecisionAndTheFolderIsUntouched() throws {
        let date = Date(timeIntervalSince1970: 1_700_000_500)
        try catalog.setDecision(.maybe, forPhoto: photos[0].id, at: date)
        let single = try store.rawDecisionRows()
        try catalog.setDecision(nil, forPhoto: photos[0].id)
        _ = try catalog.setDecisions([DecisionChange(photoID: photos[0].id, decision: .maybe)], at: date)
        XCTAssertEqual(try store.rawDecisionRows(), single)
        let before = try ViewerFixtures.contentFingerprint(of: folder)
        _ = try catalog.setDecisions(photos.map { DecisionChange(photoID: $0.id, decision: .keep) })
        XCTAssertEqual(try ViewerFixtures.contentFingerprint(of: folder), before)
    }
}
