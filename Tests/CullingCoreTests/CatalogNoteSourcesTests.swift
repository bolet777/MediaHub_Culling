import CullingCore
import CullingTestSupport
import XCTest

/// Slice 070 : les cinq sources de la note affichée arrivent ensemble.
@MainActor
final class CatalogNoteSourcesTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photo: Photo!

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "Notes")
        photo = try store.insertPhotos(1, inLibrary: library.id)[0]
    }

    override func tearDown() { store?.remove() }

    func testTheSnapshotIsTheFiveSourcesReadTogether() throws {
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(2))])
        let snapshot = try catalog.noteSources(inLibrary: library.id)
        XCTAssertEqual(snapshot.ratings, try catalog.ratings(inLibrary: library.id))
        XCTAssertEqual(snapshot.fileRatings, try catalog.fileRatings(inLibrary: library.id))
        XCTAssertEqual(snapshot.fileWrites, try catalog.fileWrites(inLibrary: library.id))
        XCTAssertEqual(snapshot.sync[photo.id]?.relation, .needsWrite)
        XCTAssertTrue(snapshot.clears.isEmpty)
    }

    func testAVerifiedWriteAndItsNewFileReadingArriveInTheSamePublication() async throws {
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(2))])
        var received: [NoteSourcesSnapshot] = []
        let subscription = catalog.observeNoteSources(inLibrary: library.id) { received.append($0) }
        defer { _ = subscription }
        try await waitUntil { !received.isEmpty }
        try catalog.recordFileWrite(
            assetID: photo.id, kind: .verified, failure: nil, stars: 4, requestedClear: false,
            backupName: "sauvegarde", writtenSHA256: String(repeating: "a", count: 64),
            contentSHA256: String(repeating: "b", count: 64), adoption: nil, imageToken: .stars(4)
        )
        try await waitUntil { received.last?.fileWrites[self.photo.id]?.kind == .verified }
        for snapshot in received where snapshot.fileWrites[photo.id]?.kind == .verified {
            XCTAssertEqual(
                snapshot.fileRatings[photo.id]?.imageToken, .stars(4),
                "un état « écrit » n'arrive jamais avec l'ancienne lecture du fichier"
            )
        }
    }

    func testAnUnchangedCatalogPublishesNothingNew() async throws {
        var count = 0
        let subscription = catalog.observeNoteSources(inLibrary: library.id) { _ in count += 1 }
        defer { _ = subscription }
        try await waitUntil { count == 1 }
        try catalog.setRating(PhotoRating(3), forPhoto: photo.id)
        try await waitUntil { count == 2 }
        try catalog.setRating(PhotoRating(3), forPhoto: photo.id)
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(count, 2, "même instantané : aucune nouvelle publication")
    }

    private func read(_ token: ExternalRatingToken) -> FileRatingRead {
        FileRatingRead(imageToken: token, imageFailed: false, sidecarToken: nil, sidecarFailed: false)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else { return XCTFail("délai dépassé") }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}
