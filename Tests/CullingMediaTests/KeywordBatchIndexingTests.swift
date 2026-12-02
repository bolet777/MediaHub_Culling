import CullingCore
@testable import CullingMedia
import CullingTestSupport
import GRDB
import XCTest
@testable import CullingCore

/// Slice 012, T015 : l'indexeur range les lectures **par lots** (`contracts/ecritures-par-lots.md`, § 2 et 4 ; W2, W5, W6).
/// Dossier de petites images synthétiques, lecteur synthétique (aucune lecture de métadonnées réelle), horloge injectée,
/// catalogue temporaire. Aucune attente arbitraire : l'annulation et les échecs sont déclenchés par la lecture elle-même.
final class KeywordBatchIndexingTests: XCTestCase {
    private static let photoCount = 40
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-keyword-batches")
        store = try TestCatalog()
        _ = try PerformanceDemo.populate(folder, count: Self.photoCount)
        library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    // MARK: Aides

    private final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var _progress: [(done: Int, total: Int, rows: Int)] = []
        private var _reads = 0
        func record(_ done: Int, _ total: Int, rows: Int) { lock.lock(); _progress.append((done, total, rows)); lock.unlock() }
        func read() -> Int { lock.lock(); defer { lock.unlock() }; _reads += 1; return _reads }
        var progress: [(done: Int, total: Int, rows: Int)] { lock.lock(); defer { lock.unlock() }; return _progress }
        var reads: Int { lock.lock(); defer { lock.unlock() }; return _reads }
    }

    /// Lecteur synthétique avec un crochet appelé **à chaque lecture d'image** (numéro de lecture, de 1 à n).
    private struct HookReader: KeywordMetadataReading {
        let inner = PerfFixtures.SyntheticReader(.uniform)
        let log: Log
        let onRead: @Sendable (Int, URL) -> Void
        func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult { inner.readImage(at: url, fileExtension: fileExtension) }
        func readSidecar(at url: URL) -> SidecarKeywordResult { inner.readSidecar(at: url) }
        func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
            onRead(log.read(), url)
            return inner.readImageWithPeople(at: url, fileExtension: fileExtension)
        }
        func readSidecarWithPeople(at url: URL) -> (keywords: SidecarKeywordResult, people: PeopleExtraction?) { inner.readSidecarWithPeople(at: url) }
    }

    private final class CommitCounter: TransactionObserver, @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        var count: Int { lock.lock(); defer { lock.unlock() }; return value }
        func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool { true }
        func databaseDidChange(with event: DatabaseEvent) {}
        func databaseWillCommit() throws {}
        func databaseDidCommit(_ db: Database) { lock.lock(); value += 1; lock.unlock() }
        func databaseDidRollback(_ db: Database) {}
    }

    private final class RefusingObserver: TransactionObserver, @unchecked Sendable {
        struct Refused: Error {}
        func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool { true }
        func databaseDidChange(with event: DatabaseEvent) {}
        func databaseWillCommit() throws { throw Refused() }
        func databaseDidCommit(_ db: Database) {}
        func databaseDidRollback(_ db: Database) {}
    }

    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var seconds: TimeInterval = 0
        private let step: TimeInterval
        init(step: TimeInterval) { self.step = step }
        func now() -> Date { lock.lock(); defer { lock.unlock() }; seconds += step; return Date(timeIntervalSince1970: 1_700_000_000 + seconds) }
    }

    private func discover() async -> [SidecarFile] {
        await LibraryDiscovery(catalog: store.catalog)
            .runCollectingSidecars(library: library, root: folder.root) { _ in }.sidecars
    }

    private func rowCount(_ catalog: Catalog? = nil) -> Int {
        (try? (catalog ?? store.catalog).pool.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM src_meta") ?? -1 }) ?? -1
    }

    private func index(
        _ sidecars: [SidecarFile], policy: IndexerBatchPolicy, clock: @escaping @Sendable () -> Date = { Date() },
        log: Log = Log(), onRead: @escaping @Sendable (Int, URL) -> Void = { _, _ in }
    ) async -> (outcome: KeywordIndexOutcome, log: Log) {
        let catalog = store.catalog
        let reader = HookReader(log: log, onRead: onRead)
        let outcome = await KeywordIndexer(catalog: catalog, reader: reader, policy: policy, clock: clock)
            .run(library: library, root: folder.root, sidecarFiles: sidecars) { done, total in
                log.record(done, total, rows: (try? catalog.pool.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM src_meta") ?? -1 }) ?? -1)
            }
        return (outcome, log)
    }

    private func neverDelay(_ size: Int) -> IndexerBatchPolicy { IndexerBatchPolicy(batchSize: size, maximumWriteDelay: 1_000_000) }

    // MARK: Lots formés, progression cohérente

    func testBatchesAreFormedByCountAndEachBatchIsOneTransaction() async throws {
        let sidecars = await discover()
        let commits = CommitCounter()
        store.catalog.pool.add(transactionObserver: commits)
        let start = commits.count

        let (outcome, log) = await index(sidecars, policy: neverDelay(15), clock: { Date(timeIntervalSince1970: 0) })

        XCTAssertEqual(outcome, .completed(read: Self.photoCount, failedPhotos: 0))
        XCTAssertEqual(commits.count - start, 3, "40 photos en lots de 15, 15, 10 : trois transactions")
        XCTAssertEqual(log.progress.map(\.done), [0, 15, 30, 40])
        XCTAssertEqual(rowCount(), Self.photoCount)
    }

    func testProgressNeverExceedsTheRowsOfValidatedPhotosAtEveryCall() async throws {
        let sidecars = await discover()
        let (outcome, log) = await index(sidecars, policy: neverDelay(7), clock: { Date(timeIntervalSince1970: 0) })
        XCTAssertEqual(outcome, .completed(read: Self.photoCount, failedPhotos: 0))
        for entry in log.progress {
            XCTAssertEqual(entry.total, Self.photoCount)
            XCTAssertLessThanOrEqual(entry.done, entry.rows, "W2 : aucune photo annoncée avant sa validation")
            XCTAssertEqual(entry.done, entry.rows, "ici, chaque photo validée est écrite : l'annonce est exacte")
        }
        XCTAssertEqual(log.progress.last?.done, Self.photoCount)
    }

    func testTheDelayWritesAfterEachPhotoWhenTheClockAdvancesPastIt() async throws {
        let sidecars = await discover()
        let commits = CommitCounter()
        store.catalog.pool.add(transactionObserver: commits)
        let start = commits.count
        let clock = Clock(step: 1)    // chaque appel de l'horloge avance d'une seconde : délai toujours dépassé
        let (outcome, _) = await index(sidecars, policy: IndexerBatchPolicy(batchSize: 1_000, maximumWriteDelay: 0.25), clock: clock.now)
        XCTAssertEqual(outcome, .completed(read: Self.photoCount, failedPhotos: 0))
        XCTAssertEqual(commits.count - start, Self.photoCount, "une transaction par photo quand le délai est toujours dépassé")
    }

    func testAFrozenClockAndAHugeBatchWriteOnlyAtTheEnd() async throws {
        let sidecars = await discover()
        let commits = CommitCounter()
        store.catalog.pool.add(transactionObserver: commits)
        let start = commits.count
        let (outcome, log) = await index(sidecars, policy: neverDelay(1_000), clock: { Date(timeIntervalSince1970: 0) })
        XCTAssertEqual(outcome, .completed(read: Self.photoCount, failedPhotos: 0))
        XCTAssertEqual(commits.count - start, 1, "fin de lecture : tout est rangé en une transaction")
        XCTAssertEqual(log.progress.map(\.done), [0, Self.photoCount])
    }

    // MARK: Annulation (W5, W6)

    func testCancellationAbandonsTheUnsavedReadsWithAnExactTallyAndTheNextRunResumes() async throws {
        let sidecars = await discover()
        let commits = CommitCounter()
        store.catalog.pool.add(transactionObserver: commits)
        let start = commits.count

        let task = Task { () -> KeywordIndexOutcome in
            await index(sidecars, policy: neverDelay(10), clock: { Date(timeIntervalSince1970: 0) }) { number, _ in
                if number == 25 { withUnsafeCurrentTask { $0?.cancel() } }
            }.outcome
        }
        let outcome = await task.value

        XCTAssertEqual(outcome, .cancelled(read: 20), "deux lots validés ; les 5 photos lues du troisième sont abandonnées")
        XCTAssertEqual(rowCount(), 20)
        XCTAssertEqual(commits.count - start, 2, "aucune transaction après l'annulation constatée")

        let (rest, _) = await index(sidecars, policy: neverDelay(10), clock: { Date(timeIntervalSince1970: 0) })
        XCTAssertEqual(rest, .completed(read: 20, failedPhotos: 0), "la reprise relit exactement les photos abandonnées")
        XCTAssertEqual(rowCount(), Self.photoCount)
    }

    /// L'annulation survient **pendant la lecture qui remplit le lot** : la règle de rangement le déclenche aussitôt
    /// après, mais l'annulation constatée juste avant d'ouvrir la transaction l'empêche (W5).
    func testCancellationDuringTheReadThatFillsABatchStartsNoTransactionForIt() async throws {
        let sidecars = await discover()
        let commits = CommitCounter()
        store.catalog.pool.add(transactionObserver: commits)
        let start = commits.count
        let task = Task { () -> KeywordIndexOutcome in
            await index(sidecars, policy: neverDelay(10), clock: { Date(timeIntervalSince1970: 0) }) { number, _ in
                if number == 30 { withUnsafeCurrentTask { $0?.cancel() } }
            }.outcome
        }
        let outcome = await task.value
        XCTAssertEqual(outcome, .cancelled(read: 20), "le troisième lot, plein au moment de l'annulation, n'est pas rangé")
        XCTAssertEqual(rowCount(), 20)
        XCTAssertEqual(commits.count - start, 2, "aucune transaction après l'annulation constatée")
    }

    func testCancellationBeforeTheFirstBatchWritesNothing() async throws {
        let sidecars = await discover()
        let commits = CommitCounter()
        store.catalog.pool.add(transactionObserver: commits)
        let start = commits.count
        let task = Task { () -> KeywordIndexOutcome in
            await index(sidecars, policy: neverDelay(100), clock: { Date(timeIntervalSince1970: 0) }) { number, _ in
                if number == 3 { withUnsafeCurrentTask { $0?.cancel() } }
            }.outcome
        }
        let outcome = await task.value
        XCTAssertEqual(outcome, .cancelled(read: 0))
        XCTAssertEqual(rowCount(), 0)
        XCTAssertEqual(commits.count - start, 0)
    }

    // MARK: Lecture périmée

    func testAStaleReadIsRefusedInsideTheBatchAndStillCountsAsSettledProgress() async throws {
        let sidecars = await discover()
        let catalog = store.catalog
        let photos = try catalog.photos(inLibrary: library.id)
        let newerID = photos[5].id
        // Pendant la lecture de la 10e photo, une lecture plus récente de la 6e photo est rangée par ailleurs.
        let (outcome, log) = await index(sidecars, policy: neverDelay(20), clock: { Date(timeIntervalSince1970: 0) }) { number, _ in
            guard number == 10 else { return }
            let newer = PhotoKeywordRead(
                imageSize: 1, imageMTime: 1, imageStatus: .read, sidecars: [], keywords: [], iptcNotRead: false,
                people: PeopleExtraction(), readAt: Date().addingTimeInterval(3_600))
            _ = try? catalog.writeKeywordRead(newer, forPhoto: newerID)
        }
        XCTAssertEqual(outcome, .completed(read: Self.photoCount - 1, failedPhotos: 0), "la lecture périmée n'est pas comptée")
        XCTAssertEqual(rowCount(), Self.photoCount)
        XCTAssertEqual(log.progress.last?.done, Self.photoCount, "mais la photo est réglée : la progression atteint le total")
        let keywords = try store.rawQuery("SELECT COUNT(*) FROM src_keyword WHERE asset_id = \(newerID)")
        XCTAssertEqual(keywords, [["0"]], "la lecture plus récente (sans mot-clé) est intacte")
    }

    // MARK: Premier échec du catalogue

    func testTheFirstCatalogFailureStopsReadingAndKeepsOnlyValidatedPhotos() async throws {
        let sidecars = await discover()
        try store.rawExecute("CREATE TRIGGER stop BEFORE INSERT ON src_meta WHEN (SELECT COUNT(*) FROM src_meta) >= 13 BEGIN SELECT RAISE(ABORT, 'disque plein'); END;")
        let (outcome, log) = await index(sidecars, policy: neverDelay(10), clock: { Date(timeIntervalSince1970: 0) })
        guard case let .catalogFailed(read, message) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(read, 13, "10 du premier lot + 3 du deuxième, validés avec lui")
        XCTAssertTrue(message.contains("disque plein"))
        XCTAssertEqual(rowCount(), 13)
        XCTAssertEqual(log.progress.last?.done, 13, "la progression ne compte que les photos validées")
        XCTAssertLessThanOrEqual(log.reads, 20, "la lecture s'arrête au premier échec : les photos suivantes ne sont pas lues")
    }

    func testAnEngineRollbackLeavesTheBatchAbsentAndKeepsEarlierBatches() async throws {
        let sidecars = await discover()
        try store.rawExecute("CREATE TRIGGER wipe BEFORE INSERT ON src_meta WHEN (SELECT COUNT(*) FROM src_meta) >= 13 BEGIN SELECT RAISE(ROLLBACK, 'annulation'); END;")
        let (outcome, log) = await index(sidecars, policy: neverDelay(10), clock: { Date(timeIntervalSince1970: 0) })
        guard case let .catalogFailed(read, _) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(read, 10, "le premier lot est validé ; le deuxième est annulé en entier")
        XCTAssertEqual(rowCount(), 10)
        XCTAssertEqual(log.progress.last?.done, 10)
    }

    func testACommitFailureCountsNothingOfTheBatch() async throws {
        let sidecars = await discover()
        let refusing = RefusingObserver()    // GRDB ne retient pas l'observateur : on le garde vivant
        store.catalog.pool.add(transactionObserver: refusing)
        let (outcome, log) = await index(sidecars, policy: neverDelay(10), clock: { Date(timeIntervalSince1970: 0) })
        guard case let .catalogFailed(read, _) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(read, 0)
        XCTAssertEqual(rowCount(), 0)
        XCTAssertEqual(log.progress.map(\.done), [0], "aucune annonce de photo non validée")
        withExtendedLifetime(refusing) {}
    }

    // MARK: Fichier disparu

    func testAVanishedFileIsCountedAsNotRereadAndSettled() async throws {
        let sidecars = await discover()
        let root = folder.root
        let (outcome, log) = await index(sidecars, policy: neverDelay(10), clock: { Date(timeIntervalSince1970: 0) }) { number, url in
            // Pendant la 3e lecture, on supprime le fichier d'une photo **pas encore lue** (dossier jetable du test).
            guard number == 3 else { return }
            let target = root.appendingPathComponent(PerfFixtures.relativePath(30))
            if target != url { try? FileManager.default.removeItem(at: target) }
        }
        guard case let .completed(read, failed, notReread) = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(read + notReread, Self.photoCount)
        XCTAssertEqual(notReread, 1)
        XCTAssertEqual(failed, 0)
        XCTAssertEqual(log.progress.last?.done, Self.photoCount)
    }
}
