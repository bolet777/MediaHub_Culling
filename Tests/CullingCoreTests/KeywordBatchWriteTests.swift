import CullingTestSupport
import GRDB
import XCTest
@testable import CullingCore

/// Slice 012, T008 : `Catalog.writeKeywordReads` (`contracts/ecritures-par-lots.md`, § 2 ; K1 à K9). Catalogue
/// temporaire, aucune photo réelle. Les échecs sont provoqués par des déclencheurs SQL et un observateur de transaction
/// posés **par le test**, jamais par un changement du code de production.
final class KeywordBatchWriteTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    private static let readTables = ["src_meta", "src_sidecar", "src_keyword", "src_tag", "src_person", "src_person_read"]
    private static let userTables = ["cull_decision", "cull_member", "cull_collection"]

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        photos = try store.insertPhotos(5, inLibrary: library.id)
    }

    override func tearDown() { store.remove() }

    // MARK: Aides

    private func read(_ keywords: [String], at readAt: Double = 1_700_000_000, status: ImageMetadataStatus = .read) -> PhotoKeywordRead {
        PhotoKeywordRead(
            imageSize: 10, imageMTime: 1_700_000_000, imageStatus: status,
            sidecars: [], keywords: keywords.enumerated().map {
                RawKeyword(container: .image, field: .dcSubject, ord: $0.offset, value: $0.element)
            },
            iptcNotRead: false, people: PeopleExtraction(), readAt: Date(timeIntervalSince1970: readAt))
    }

    private func batch(_ items: [(PhotoKeywordRead, Photo)]) -> [(read: PhotoKeywordRead, photoID: Int64)] {
        items.map { (read: $0.0, photoID: $0.1.id) }
    }

    private func dump(_ tables: [String], in harness: TestCatalog? = nil) throws -> [String: [[String]]] {
        var result: [String: [[String]]] = [:]
        for table in tables { result[table] = try (harness ?? store).rawQuery("SELECT * FROM \(table) ORDER BY 1, 2, 3") }
        return result
    }

    private func rows(of table: String, for photo: Photo) throws -> Int {
        try store.rawQuery("SELECT COUNT(*) FROM \(table) WHERE asset_id = \(photo.id)").first?.first.flatMap { Int($0) } ?? -1
    }

    private func isComplete(_ photo: Photo) throws -> Bool {
        try rows(of: "src_meta", for: photo) == 1 && rows(of: "src_keyword", for: photo) > 0 && rows(of: "src_tag", for: photo) > 0
    }

    private func isAbsent(_ photo: Photo) throws -> Bool {
        for table in ["src_meta", "src_sidecar", "src_keyword", "src_tag"] where try rows(of: table, for: photo) != 0 { return false }
        return true
    }

    private func seedUserData() throws {
        try store.catalog.setDecision(.keep, forPhoto: photos[0].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        try store.catalog.setDecision(.reject, forPhoto: photos[3].id, at: Date(timeIntervalSince1970: 1_700_000_200))
    }

    private final class CommitCounter: TransactionObserver {
        private(set) var commits = 0
        func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool { true }
        func databaseDidChange(with event: DatabaseEvent) {}
        func databaseWillCommit() throws {}
        func databaseDidCommit(_ db: Database) { commits += 1 }
        func databaseDidRollback(_ db: Database) {}
    }

    private final class RefusingObserver: TransactionObserver {
        struct Refused: Error {}
        private(set) var refusals = 0
        func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool { true }
        func databaseDidChange(with event: DatabaseEvent) {}
        func databaseWillCommit() throws { refusals += 1; throw Refused() }
        func databaseDidCommit(_ db: Database) {}
        func databaseDidRollback(_ db: Database) {}
    }

    // MARK: Succès (K1, K2, W1)

    func testASuccessfulBatchIsOneTransactionAndEveryPhotoIsComplete() throws {
        try seedUserData()
        let userBefore = try dump(Self.userTables)
        let counter = CommitCounter()
        store.catalog.pool.add(transactionObserver: counter)

        let outcome = store.catalog.writeKeywordReads(batch(photos.prefix(4).enumerated().map { (read(["a\($0.offset)", "b"]), $0.element) }))

        guard case let .validated(results) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(results, [.written, .written, .written, .written])
        XCTAssertEqual(counter.commits, 1, "K1 : une seule transaction pour tout le lot")
        for photo in photos.prefix(4) { XCTAssertTrue(try isComplete(photo)) }
        XCTAssertTrue(try isAbsent(photos[4]))
        XCTAssertEqual(try dump(Self.userTables), userBefore, "K7")
    }

    func testAnEmptyBatchOpensNoTransaction() throws {
        let counter = CommitCounter()
        store.catalog.pool.add(transactionObserver: counter)
        guard case let .validated(results) = store.catalog.writeKeywordReads([]) else { return XCTFail() }
        XCTAssertEqual(results, [])
        XCTAssertEqual(counter.commits, 0)
        XCTAssertEqual(try dump(Self.readTables).values.map(\.count), Array(repeating: 0, count: Self.readTables.count))
    }

    // MARK: Échec au milieu d'un lot (K2, K5, W1)

    func testAFailureInTheMiddleKeepsThePreviousPhotosAndStopsTheBatch() throws {
        try seedUserData()
        let userBefore = try dump(Self.userTables)
        try store.rawExecute("""
            CREATE TRIGGER fail_photo BEFORE INSERT ON src_tag WHEN NEW.asset_id = \(photos[2].id)
            BEGIN SELECT RAISE(ABORT, 'échec provoqué'); END
            """)
        let counter = CommitCounter()
        store.catalog.pool.add(transactionObserver: counter)

        let outcome = store.catalog.writeKeywordReads(batch(photos.prefix(4).map { (read(["k"]), $0) }))

        guard case let .photoFailed(validated, photoID, _) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(validated, [.written, .written], "seules les photos précédentes sont comptées")
        XCTAssertEqual(photoID, photos[2].id)
        XCTAssertEqual(counter.commits, 1, "les photos précédentes sont validées avec le lot")
        XCTAssertTrue(try isComplete(photos[0]))
        XCTAssertTrue(try isComplete(photos[1]))
        XCTAssertTrue(try isAbsent(photos[2]), "K2 : aucune ligne partielle (src_meta, écrite avant le déclencheur, est annulée)")
        XCTAssertTrue(try isAbsent(photos[3]), "les suivantes ne sont pas traitées")
        XCTAssertEqual(try dump(Self.userTables), userBefore)
    }

    func testAnInvalidReadInTheMiddleIsAPhotoFailureDetectedBeforeAnyWriteOfThatPhoto() throws {
        let invalid = read(["x"], status: .unreadable)
        let outcome = store.catalog.writeKeywordReads(batch([(read(["a"]), photos[0]), (invalid, photos[1]), (read(["c"]), photos[2])]))
        guard case let .photoFailed(validated, photoID, error) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(validated, [.written])
        XCTAssertEqual(photoID, photos[1].id)
        XCTAssertEqual(error as? KeywordCatalogError, .invalidRead("valeurs d'une image non lue"))
        XCTAssertTrue(try isComplete(photos[0]))
        XCTAssertTrue(try isAbsent(photos[1]))
        XCTAssertTrue(try isAbsent(photos[2]))
    }

    // MARK: Annulation globale (K6, W2)

    func testAnEngineRollbackLeavesNoPhotoOfTheBatchAndReportsBatchFailed() throws {
        try seedUserData()
        let before = try dump(Self.readTables + Self.userTables)
        try store.rawExecute("""
            CREATE TRIGGER rollback_all BEFORE INSERT ON src_meta WHEN NEW.asset_id = \(photos[2].id)
            BEGIN SELECT RAISE(ROLLBACK, 'annulation d''office'); END
            """)

        let outcome = store.catalog.writeKeywordReads(batch(photos.prefix(4).map { (read(["k"]), $0) }))

        guard case .batchFailed = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(try dump(Self.readTables + Self.userTables), before, "K6 : relevé complet identique à l'état d'avant")
        // Le catalogue reste utilisable ensuite.
        try store.rawExecute("DROP TRIGGER rollback_all")
        guard case .validated = store.catalog.writeKeywordReads(batch([(read(["k"]), photos[0])])) else { return XCTFail() }
        XCTAssertTrue(try isComplete(photos[0]))
    }

    // MARK: Échec de validation (K5, K6)

    func testACommitFailureDiscardsEveryPhotoAndTheComputedResults() throws {
        let before = try dump(Self.readTables + Self.userTables)
        let observer = RefusingObserver()   // GRDB ne retient pas l'observateur : on le garde vivant
        store.catalog.pool.add(transactionObserver: observer)

        let outcome = store.catalog.writeKeywordReads(batch(photos.prefix(3).map { (read(["k"]), $0) }))

        guard case .commitFailed = outcome else { return XCTFail("\(outcome)") }
        XCTAssertGreaterThanOrEqual(observer.refusals, 1)
        XCTAssertEqual(try dump(Self.readTables + Self.userTables), before, "K6")
    }

    func testACommitFailureAfterAPhotoFailureIsReportedAsCommitFailed() throws {
        try store.rawExecute("""
            CREATE TRIGGER fail_photo BEFORE INSERT ON src_tag WHEN NEW.asset_id = \(photos[1].id)
            BEGIN SELECT RAISE(ABORT, 'échec provoqué'); END
            """)
        let before = try dump(Self.readTables)
        let observer = RefusingObserver()   // GRDB ne retient pas l'observateur : on le garde vivant
        store.catalog.pool.add(transactionObserver: observer)

        let outcome = store.catalog.writeKeywordReads(batch(photos.prefix(3).map { (read(["k"]), $0) }))

        guard case .commitFailed = outcome else { return XCTFail("\(outcome)") }
        XCTAssertGreaterThanOrEqual(observer.refusals, 1)
        XCTAssertEqual(try dump(Self.readTables), before, "la photo précédente n'est pas écrite non plus")
    }

    // MARK: Périmé, disparue, doublon (K3, K4, K8, W3)

    func testAStaleReadIsRefusedInsideTheBatchAndLeavesTheNewerReadIntact() throws {
        try store.catalog.writeKeywordRead(read(["recent"], at: 2_000), forPhoto: photos[1].id)
        let newer = try dump(Self.readTables)

        let outcome = store.catalog.writeKeywordReads(batch([(read(["a"], at: 1_000), photos[0]), (read(["vieux"], at: 1_000), photos[1])]))

        guard case let .validated(results) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(results, [.written, .stale])
        let after = try dump(Self.readTables)
        XCTAssertEqual(after["src_meta"]?.filter { $0.first == "\(photos[1].id)" }, newer["src_meta"]?.filter { $0.first == "\(photos[1].id)" })
        XCTAssertEqual(after["src_keyword"]?.filter { $0.first == "\(photos[1].id)" }, newer["src_keyword"]?.filter { $0.first == "\(photos[1].id)" })
        XCTAssertTrue(try isComplete(photos[0]))
    }

    func testAMissingPhotoWritesNothingForItAndTheOthersAreWritten() throws {
        let outcome = store.catalog.writeKeywordReads([
            (read: read(["a"]), photoID: photos[0].id), (read: read(["b"]), photoID: 9_999_999), (read: read(["c"]), photoID: photos[1].id),
        ])
        guard case let .validated(results) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(results, [.written, .photoNotFound, .written])
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM src_meta WHERE asset_id = 9999999").first?.first, "0")
        XCTAssertTrue(try isComplete(photos[0]))
        XCTAssertTrue(try isComplete(photos[1]))
    }

    func testTheSamePhotoTwiceIsProcessedInOrderAndCountedForEachWrite() throws {
        let outcome = store.catalog.writeKeywordReads(batch([
            (read(["premier"], at: 3_000), photos[0]), (read(["second"], at: 2_000), photos[0]), (read(["troisieme"], at: 4_000), photos[0]),
        ]))
        guard case let .validated(results) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(results, [.written, .stale, .written], "K8 : la deuxième lecture, plus ancienne, est refusée")
        XCTAssertEqual(try store.rawQuery("SELECT raw_value FROM src_keyword WHERE asset_id = \(photos[0].id)").map { $0[0] }, ["troisieme"])
    }

    // MARK: Équivalence avec une photo à la fois (K9)

    func testABatchOfOneGivesTheSameRowsAndResultAsWriteKeywordRead() throws {
        let other = try TestCatalog()
        defer { other.remove() }
        let otherLibrary = try other.addLibrary()
        let otherPhotos = try other.insertPhotos(5, inLibrary: otherLibrary.id)
        XCTAssertEqual(photos.map(\.id), otherPhotos.map(\.id))

        let sample = read(["Famille|Cousins", "plage"], at: 1_700_000_050)
        let single = try other.catalog.writeKeywordRead(sample, forPhoto: otherPhotos[0].id)
        guard case let .validated(results) = store.catalog.writeKeywordReads(batch([(sample, photos[0])])) else { return XCTFail() }

        XCTAssertEqual(results, [single])
        XCTAssertEqual(try dump(Self.readTables), try dump(Self.readTables, in: other))
    }

    func testTheSingleWriterStillThrowsOnAnInvalidReadAndWritesNothing() throws {
        XCTAssertThrowsError(try store.catalog.writeKeywordRead(read(["x"], status: .unreadable), forPhoto: photos[0].id)) {
            XCTAssertEqual($0 as? KeywordCatalogError, .invalidRead("valeurs d'une image non lue"))
        }
        XCTAssertTrue(try isAbsent(photos[0]))
    }
}
