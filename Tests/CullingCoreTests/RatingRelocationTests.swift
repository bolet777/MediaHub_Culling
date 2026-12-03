import CullingCore
import CullingTestSupport
import XCTest

/// La note suit les protections déjà là pour une décision : même identifiant,
/// choix avant rattachement, restitution, refus si un changement plus récent
/// rendrait la restauration conflictuelle.
final class RatingRelocationTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
    }

    override func tearDown() { store?.remove() }

    private func discovered(_ path: String) -> DiscoveredPhoto {
        DiscoveredPhoto(
            relativePath: path, fileExtension: "jpg", byteSize: 100,
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
        )
    }

    private func observation(_ fileNo: UInt64, at observedAt: Double) -> Observation {
        Observation(
            fileNo: fileNo, volumeUUID: "V", fsKind: .apfs, linkCount: 1, size: 100,
            mtimeNs: 1_700_000_000_000_000_000, observedAt: observedAt, basis: .observed
        )
    }

    @discardableResult
    private func add(_ path: String, fileNo: UInt64, observedAt: Double) throws -> Photo {
        try catalog.upsertPhotos(
            [discovered(path)], inLibrary: library.id, observations: [path: observation(fileNo, at: observedAt)]
        )
        return try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == path })
    }

    private func clearIdentity(of photoID: Int64) throws -> String? {
        try store.rawQuery("SELECT identity FROM cull_rating_clear WHERE asset_id = \(photoID)").first?.first
    }

    private func stars(of photoID: Int64) throws -> (stars: Int, at: Double)? {
        let rows = try store.rawQuery("SELECT stars, updated_at FROM cull_rating WHERE asset_id = \(photoID)")
        guard let row = rows.first else { return nil }
        return (Int(row[0]) ?? -1, Double(row[1]) ?? -1)
    }

    func testARecognizedMoveKeepsTheRatingOnTheSamePhoto() throws {
        let departed = try add("old/a.jpg", fileNo: 100, observedAt: 1_000)
        let when = Date(timeIntervalSince1970: 2_000)
        try catalog.setRating(PhotoRating(4), forPhoto: departed.id, at: when)
        try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        let result = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: ["new/b.jpg"], identityChanges: [], at: Date(timeIntervalSince1970: 5_000)
        )
        XCTAssertEqual(result.summary.relocated, 1)
        XCTAssertEqual(try catalog.photos(inLibrary: library.id).map(\.id), [departed.id])
        XCTAssertEqual(try catalog.rating(forPhoto: departed.id), PhotoRating(4))
        let kept = try XCTUnwrap(stars(of: departed.id))
        XCTAssertEqual(kept.stars, 4)
        XCTAssertEqual(kept.at, 2_000, accuracy: 0.001)
    }

    func testACandidateThatAlreadyHasARatingIsNotMerged() throws {
        let departed = try add("old/a.jpg", fileNo: 100, observedAt: 1_000)
        try catalog.setRating(PhotoRating(5), forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        let candidate = try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        try catalog.setRating(PhotoRating(1), forPhoto: candidate.id, at: Date(timeIntervalSince1970: 4_000))
        let result = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: ["new/b.jpg"], identityChanges: [], at: Date(timeIntervalSince1970: 6_000)
        )
        XCTAssertEqual(result.summary.relocated, 0)
        XCTAssertEqual(result.summary.setAside, 1)
        let kept = try XCTUnwrap(stars(of: departed.id))
        XCTAssertEqual(kept.stars, 5)
        XCTAssertEqual(kept.at, 2_000, accuracy: 0.001)
        XCTAssertEqual(try catalog.rating(forPhoto: candidate.id), PhotoRating(1))
    }

    func testARatingOlderThanTheObservationIsSetAsideAndNotApplied() throws {
        let departed = try add("old/a.jpg", fileNo: 100, observedAt: 1_000)
        try catalog.setRating(PhotoRating(3), forPhoto: departed.id, at: Date(timeIntervalSince1970: 500))
        let candidate = try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        let result = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: ["new/b.jpg"], identityChanges: [], at: Date(timeIntervalSince1970: 6_000)
        )
        XCTAssertEqual(result.summary, RelocationSummary(setAside: 1))
        XCTAssertNil(try catalog.rating(forPhoto: candidate.id))
        let kept = try XCTUnwrap(stars(of: departed.id))
        XCTAssertEqual(kept.stars, 3)
        XCTAssertEqual(kept.at, 500, accuracy: 0.001)
        XCTAssertEqual(try catalog.relocationOverview(inLibrary: library.id).setAside.first?.hasRating, true)
    }

    func testAManualAttachAsksBeforeTwoDifferentRatingsAndUndoRestoresBoth() throws {
        let departed = try add("old/a.jpg", fileNo: 100, observedAt: 1_000)
        try catalog.setRating(PhotoRating(4), forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        let candidate = try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        try catalog.setRating(PhotoRating(2), forPhoto: candidate.id, at: Date(timeIntervalSince1970: 4_000))
        _ = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: ["new/b.jpg"], identityChanges: [], at: Date(timeIntervalSince1970: 6_000)
        )
        let aside = try XCTUnwrap(catalog.relocationOverview(inLibrary: library.id).setAside.first)
        let preview = try XCTUnwrap(catalog.relocationAttachPreview(departureID: aside.id, candidatePhotoID: candidate.id))
        XCTAssertTrue(preview.needsRatingChoice)
        XCTAssertEqual(preview.departureRating, 4)
        XCTAssertEqual(preview.candidate.rating, 2)
        XCTAssertEqual(
            try catalog.confirmRelocation(
                departureID: aside.id, candidatePhotoID: candidate.id, keeping: nil, keepingRating: nil,
                expecting: preview.fingerprint
            ),
            .refused(.ratingChoiceRequired)
        )
        XCTAssertEqual(try stars(of: departed.id)?.stars, 4)
        XCTAssertEqual(try stars(of: candidate.id)?.stars, 2)

        XCTAssertEqual(
            try catalog.confirmRelocation(
                departureID: aside.id, candidatePhotoID: candidate.id, keeping: nil, keepingRating: .candidate,
                expecting: preview.fingerprint
            ),
            .applied(relocationID: aside.id)
        )
        XCTAssertEqual(try catalog.rating(forPhoto: departed.id), PhotoRating(2))
        XCTAssertEqual(try stars(of: departed.id)?.at ?? -1, 4_000, accuracy: 0.001)
        XCTAssertNil(try stars(of: candidate.id))

        XCTAssertEqual(try catalog.undoRelocation(id: aside.id, at: Date(timeIntervalSince1970: 7_000)), .undone)
        XCTAssertEqual(try stars(of: departed.id)?.stars, 4)
        XCTAssertEqual(try stars(of: departed.id)?.at ?? -1, 2_000, accuracy: 0.001)
        let fresh = try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == "new/b.jpg" })
        XCTAssertEqual(try stars(of: fresh.id)?.stars, 2)
        XCTAssertEqual(try stars(of: fresh.id)?.at ?? -1, 4_000, accuracy: 0.001)

        let again = try XCTUnwrap(catalog.relocationOverview(inLibrary: library.id).setAside.first)
        let second = try XCTUnwrap(catalog.relocationAttachPreview(departureID: again.id, candidatePhotoID: fresh.id))
        XCTAssertEqual(
            try catalog.confirmRelocation(
                departureID: again.id, candidatePhotoID: fresh.id, keeping: nil, keepingRating: .candidate,
                expecting: second.fingerprint
            ),
            .applied(relocationID: again.id)
        )
        try catalog.setRating(PhotoRating(5), forPhoto: departed.id, at: Date(timeIntervalSince1970: 8_000))
        let before = try stars(of: departed.id)
        XCTAssertEqual(try catalog.undoRelocation(id: again.id), .refused(.ratingChangedSince))
        XCTAssertEqual(try stars(of: departed.id)?.stars, before?.stars)
        XCTAssertEqual(try stars(of: departed.id)?.at ?? -1, before?.at ?? -2, accuracy: 0.001)
        XCTAssertNil(try stars(of: fresh.id))
    }

    func testEqualRatingsKeepTheDepartureAndUndoRestoresTheOtherRow() throws {
        let departed = try add("old/a.jpg", fileNo: 100, observedAt: 1_000)
        try catalog.setRating(PhotoRating(3), forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        let candidate = try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        try catalog.setRating(PhotoRating(3), forPhoto: candidate.id, at: Date(timeIntervalSince1970: 2_100))
        _ = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: ["new/b.jpg"], identityChanges: [], at: Date(timeIntervalSince1970: 6_000)
        )
        let aside = try XCTUnwrap(catalog.relocationOverview(inLibrary: library.id).setAside.first)
        let preview = try XCTUnwrap(catalog.relocationAttachPreview(departureID: aside.id, candidatePhotoID: candidate.id))
        XCTAssertFalse(preview.needsRatingChoice)
        XCTAssertEqual(
            try catalog.confirmRelocation(
                departureID: aside.id, candidatePhotoID: candidate.id, keeping: nil, expecting: preview.fingerprint
            ),
            .applied(relocationID: aside.id)
        )
        XCTAssertEqual(try stars(of: departed.id)?.at ?? -1, 2_000, accuracy: 0.001)
        XCTAssertEqual(try catalog.undoRelocation(id: aside.id, at: Date(timeIntervalSince1970: 7_000)), .undone)
        let fresh = try XCTUnwrap(catalog.photos(inLibrary: library.id).first { $0.relativePath == "new/b.jpg" })
        XCTAssertEqual(try stars(of: departed.id)?.at ?? -1, 2_000, accuracy: 0.001)
        XCTAssertEqual(try stars(of: fresh.id)?.at ?? -1, 2_100, accuracy: 0.001)
    }

    func testAnExplicitClearOlderThanTheObservationIsSetAside() throws {
        let departed = try add("old/a.jpg", fileNo: 100, observedAt: 1_000)
        _ = try catalog.clearRating(
            forPhoto: departed.id, identity: "absent", at: Date(timeIntervalSince1970: 500)
        )
        let candidate = try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        let result = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: ["new/b.jpg"], identityChanges: [], at: Date(timeIntervalSince1970: 6_000)
        )
        XCTAssertEqual(result.summary, RelocationSummary(setAside: 1))
        XCTAssertEqual(try clearIdentity(of: departed.id), "absent")
        XCTAssertNil(try clearIdentity(of: candidate.id))
        XCTAssertEqual(try catalog.relocationOverview(inLibrary: library.id).setAside.first?.hasRating, true)
    }

    func testStarsAgainstAnExplicitClearRequireAChoice() throws {
        let departed = try add("old/a.jpg", fileNo: 100, observedAt: 1_000)
        try catalog.setRating(PhotoRating(4), forPhoto: departed.id, at: Date(timeIntervalSince1970: 2_000))
        let candidate = try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        _ = try catalog.clearRating(
            forPhoto: candidate.id, identity: "stars:2", at: Date(timeIntervalSince1970: 4_000)
        )
        _ = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: ["new/b.jpg"], identityChanges: [], at: Date(timeIntervalSince1970: 6_000)
        )
        let aside = try XCTUnwrap(catalog.relocationOverview(inLibrary: library.id).setAside.first)
        let preview = try XCTUnwrap(catalog.relocationAttachPreview(departureID: aside.id, candidatePhotoID: candidate.id))
        XCTAssertTrue(preview.needsRatingChoice)
        XCTAssertEqual(preview.departureRating, 4)
        XCTAssertNil(preview.candidate.rating)
        XCTAssertTrue(preview.candidate.explicitClear)
        XCTAssertEqual(
            try catalog.confirmRelocation(
                departureID: aside.id, candidatePhotoID: candidate.id, keeping: nil, keepingRating: nil,
                expecting: preview.fingerprint
            ),
            .refused(.ratingChoiceRequired)
        )
    }

    func testTwoExplicitClearsKeepTheDepartureWithoutAChoice() throws {
        let departed = try add("old/a.jpg", fileNo: 100, observedAt: 1_000)
        _ = try catalog.clearRating(
            forPhoto: departed.id, identity: "absent", at: Date(timeIntervalSince1970: 2_000)
        )
        let candidate = try add("new/b.jpg", fileNo: 100, observedAt: 3_000)
        _ = try catalog.clearRating(
            forPhoto: candidate.id, identity: "stars:1", at: Date(timeIntervalSince1970: 4_000)
        )
        _ = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: ["new/b.jpg"], identityChanges: [], at: Date(timeIntervalSince1970: 6_000)
        )
        let aside = try XCTUnwrap(catalog.relocationOverview(inLibrary: library.id).setAside.first)
        let preview = try XCTUnwrap(catalog.relocationAttachPreview(departureID: aside.id, candidatePhotoID: candidate.id))
        XCTAssertFalse(preview.needsRatingChoice)
        XCTAssertEqual(
            try catalog.confirmRelocation(
                departureID: aside.id, candidatePhotoID: candidate.id, keeping: nil, expecting: preview.fingerprint
            ),
            .applied(relocationID: aside.id)
        )
        XCTAssertEqual(try clearIdentity(of: departed.id), "absent")
        XCTAssertNil(try catalog.rating(forPhoto: departed.id))
    }
}
