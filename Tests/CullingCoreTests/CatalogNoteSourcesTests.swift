import CullingCore
import CullingTestSupport
import XCTest

/// Slice 070 : les cinq sources de la note affichée arrivent ensemble.
@MainActor
final class CatalogNoteSourcesTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photo: Photo!
    private var others: [Photo] = []

    private var catalog: Catalog { store.catalog }

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary(name: "Notes")
        let photos = try store.insertPhotos(3, inLibrary: library.id)
        photo = photos[0]
        others = Array(photos.dropFirst())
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

    /// Slice 089 : la lecture par clé donne exactement l'entrée de la photo dans l'instantané complet.
    func testOnePhotoReadMatchesItsEntryInTheLibrarySnapshot() throws {
        let cleared = others[0]
        let bare = others[1]
        try catalog.setRating(PhotoRating(4), forPhoto: photo.id)
        try catalog.recordReadRatings([photo.id: read(.stars(2)), cleared.id: read(.stars(5))])
        try catalog.recordFileWrite(
            assetID: photo.id, kind: .failed, failure: .access, stars: 4, requestedClear: false,
            backupName: nil, writtenSHA256: nil, contentSHA256: nil, adoption: nil, imageToken: nil
        )
        _ = try catalog.clearRating(forPhoto: cleared.id, identity: "image:5")
        let all = try catalog.noteSources(inLibrary: library.id)
        for id in [photo.id, cleared.id, bare.id] {
            let one = try catalog.noteSources(forPhoto: id)
            XCTAssertEqual(one.ratings[id], all.ratings[id])
            XCTAssertEqual(one.clears[id], all.clears[id])
            XCTAssertEqual(one.fileRatings[id], all.fileRatings[id])
            XCTAssertEqual(one.sync[id], all.sync[id])
            XCTAssertEqual(one.fileWrites[id], all.fileWrites[id])
            XCTAssertLessThanOrEqual(one.ratings.count + one.clears.count + one.fileRatings.count, 3)
        }
        XCTAssertNotNil(all.ratings[photo.id])
        XCTAssertNotNil(all.clears[cleared.id])
        XCTAssertNotNil(all.fileWrites[photo.id])
        XCTAssertNil(all.fileRatings[bare.id])
    }

    /// Slice 089 : l'observation des notes relit hors du commit (`trackingConstantRegion`). Avec `tracking`,
    /// chaque écriture attend la relecture de toute la bibliothèque : une écriture coûterait alors au moins
    /// une relecture. Comparaison de minimums, avec une marge de 4 : pas de seuil en millisecondes.
    func testAWriteDoesNotWaitForTheLibraryReread() async throws {
        let large = try store.addLibrary(name: "Grande")
        let photos = try store.insertPhotos(5_000, inLibrary: large.id, folder: "grande")
        try catalog.recordReadRatings(Dictionary(uniqueKeysWithValues: photos.map { ($0.id, read(.absent)) }))
        var received = 0
        let subscription = catalog.observeNoteSources(inLibrary: large.id) { _ in received += 1 }
        defer { _ = subscription }
        try await waitUntil({ received >= 1 }, timeout: 30)

        var reread = Double.infinity
        for _ in 0..<3 {
            let start = DispatchTime.now().uptimeNanoseconds
            _ = try catalog.noteSources(inLibrary: large.id)
            reread = min(reread, Double(DispatchTime.now().uptimeNanoseconds - start))
        }
        var write = Double.infinity
        for stars in [1, 2, 3, 4, 5] {
            let start = DispatchTime.now().uptimeNanoseconds
            try catalog.setRating(PhotoRating(stars), forPhoto: photos[0].id)
            write = min(write, Double(DispatchTime.now().uptimeNanoseconds - start))
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertLessThan(
            write * 4, reread,
            "une écriture (\(Int(write / 1e6)) ms) ne doit pas attendre la relecture complète (\(Int(reread / 1e6)) ms)"
        )
    }

    private func read(_ token: ExternalRatingToken) -> FileRatingRead {
        FileRatingRead(imageToken: token, imageFailed: false)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else { return XCTFail("délai dépassé") }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
    }
}
