import CullingTestSupport
import XCTest
@testable import CullingCore

/// Slice 012, T012 : `Catalog.observePhotos` ne publie une valeur que si la liste **diffère** de la précédente
/// (`contracts/ecritures-par-lots.md`, § 5 ; W7). Catalogue temporaire ; l'observation est livrée sur le fil principal.
@MainActor
final class PhotoObservationTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var received: [[Photo]] = []
    private var subscription: CatalogSubscription?
    private var waiter: XCTestExpectation?
    private var target = 0

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
    }

    override func tearDown() {
        subscription?.cancel()
        subscription = nil
        store.remove()
    }

    // MARK: Aides

    private func start() {
        subscription = store.catalog.observePhotos(inLibrary: library.id) { [weak self] photos in
            guard let self else { return }
            received.append(photos)
            if received.count >= target, let pending = waiter { waiter = nil; pending.fulfill() }
        }
    }

    /// Attend que la `count`-ième publication soit arrivée (échec explicite, pas d'attente arbitraire).
    private func waitForPublications(_ count: Int, file: StaticString = #filePath, line: UInt = #line) {
        if received.count >= count { return }
        target = count
        let pending = expectation(description: "publication \(count)")
        waiter = pending
        wait(for: [pending], timeout: 10)
        XCTAssertGreaterThanOrEqual(received.count, count, file: file, line: line)
    }

    private func discovered(_ photos: [Photo], size: ((Photo) -> Int64)? = nil, state: PhotoState? = nil) -> [DiscoveredPhoto] {
        photos.map {
            DiscoveredPhoto(
                relativePath: $0.relativePath, fileExtension: $0.fileExtension, byteSize: size?($0) ?? $0.byteSize,
                modifiedAt: $0.modifiedAt, state: state ?? $0.state)
        }
    }

    /// Écrit par le **même** catalogue que l'observation (une connexion SQLite extérieure n'est pas vue par GRDB).
    private func execute(_ sql: String) throws {
        try store.catalog.pool.write { db in try db.execute(sql: sql) }
    }

    private func sentinel(_ name: String = "p/SENTINELLE.jpg") -> DiscoveredPhoto {
        DiscoveredPhoto(relativePath: name, fileExtension: "jpg", byteSize: 1, modifiedAt: Date(timeIntervalSince1970: 1), state: .present)
    }

    // MARK: Tests

    func testTheFirstValueIsAlwaysPublishedEvenWhenTheLibraryIsEmpty() {
        start()
        waitForPublications(1)
        XCTAssertEqual(received.count, 1)
        XCTAssertEqual(received[0], [])
    }

    func testAnUnchangedRediscoveryInGrowingBatchesPublishesNothing() throws {
        let photos = try store.insertPhotos(40, inLibrary: library.id)
        start()
        waitForPublications(1)
        let same = discovered(photos)
        // Redécouverte inchangée en lots croissants (20, 40) : plusieurs transactions, aucune publication.
        for chunk in [Array(same.prefix(20)), same] { try store.catalog.upsertPhotos(chunk, inLibrary: library.id) }
        try store.catalog.upsertPhotos([sentinel()], inLibrary: library.id)
        waitForPublications(2)
        XCTAssertEqual(received.count, 2, "une seule publication de plus : la sentinelle")
        XCTAssertEqual(received[1].count, 41)
        XCTAssertEqual(received[1].map(\.relativePath).filter { $0 == "p/SENTINELLE.jpg" }.count, 1)
    }

    func testAModifiedPhotoPublishesOnce() throws {
        let photos = try store.insertPhotos(5, inLibrary: library.id)
        start()
        waitForPublications(1)
        try store.catalog.upsertPhotos(discovered(photos, size: { $0.id == photos[2].id ? 999 : $0.byteSize }), inLibrary: library.id)
        waitForPublications(2)
        XCTAssertEqual(received.count, 2)
        XCTAssertEqual(received[1].first { $0.id == photos[2].id }?.byteSize, 999)
    }

    func testAChangedStateAtAConstantIdentifierPublishes() throws {
        let photos = try store.insertPhotos(3, inLibrary: library.id)
        start()
        waitForPublications(1)
        try execute("UPDATE src_asset SET state = 'unreadable' WHERE id = \(photos[1].id)")
        waitForPublications(2)
        XCTAssertEqual(received[1].first { $0.id == photos[1].id }?.state, .unreadable)
    }

    func testAChangedPathAtAConstantIdentifierPublishes() throws {
        let photos = try store.insertPhotos(3, inLibrary: library.id)
        start()
        waitForPublications(1)
        try execute("UPDATE src_asset SET rel_path = 'p/RENOMMEE.jpg' WHERE id = \(photos[1].id)")
        waitForPublications(2)
        XCTAssertEqual(received[1].first { $0.id == photos[1].id }?.relativePath, "p/RENOMMEE.jpg")
        XCTAssertEqual(Set(received[1].map(\.id)), Set(photos.map(\.id)))
    }

    func testTheLastPublishedValueIsTheFinalStateOfTheCatalog() throws {
        let photos = try store.insertPhotos(10, inLibrary: library.id)
        start()
        waitForPublications(1)
        try store.catalog.upsertPhotos(discovered(photos), inLibrary: library.id)
        try store.catalog.upsertPhotos([sentinel("p/A.jpg")], inLibrary: library.id)
        try store.catalog.upsertPhotos([sentinel("p/B.jpg")], inLibrary: library.id)
        try execute("UPDATE src_asset SET size = 77 WHERE id = \(photos[0].id)")
        // Une dernière écriture, attendue : sa valeur est l'état final.
        try store.catalog.upsertPhotos([sentinel("p/Z.jpg")], inLibrary: library.id)
        let final = try store.catalog.photos(inLibrary: library.id)
        let deadline = Date().addingTimeInterval(10)
        while received.last != final, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        XCTAssertEqual(received.last, final)
        // Aucune valeur consécutive n'est identique.
        for (previous, next) in zip(received, received.dropFirst()) { XCTAssertNotEqual(previous, next) }
    }

    func testRestartingTheObservationRepublishesItsInitialValue() throws {
        _ = try store.insertPhotos(3, inLibrary: library.id)
        start()
        waitForPublications(1)
        subscription?.cancel()
        received = []
        target = 0
        start()
        waitForPublications(1)
        XCTAssertEqual(received.count, 1)
        XCTAssertEqual(received[0].count, 3)
    }
}
