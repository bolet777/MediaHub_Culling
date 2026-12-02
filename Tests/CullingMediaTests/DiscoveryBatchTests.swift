import CullingCore
@testable import CullingMedia
import CullingTestSupport
import GRDB
import XCTest
@testable import CullingCore

/// Slice 012, T013 : la découverte écrit par lots **croissants** (`DiscoveryBatchSchedule`), un lot = une transaction
/// tout ou rien, `found` seulement après validation (`contracts/ecritures-par-lots.md`, § 3). Dossiers et catalogues
/// temporaires, petites images synthétiques.
final class DiscoveryBatchTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var store: TestCatalog!

    override func setUpWithError() throws {
        library = try TemporaryLibrary()
        store = try TestCatalog()
    }

    override func tearDown() {
        library.remove()
        store.remove()
    }

    // MARK: Aides

    private final class Recorder: @unchecked Sendable {
        private let lock = NSLock()
        private var found: [Int] = []
        private var commitsAtProgress: [Int] = []
        let commits: CommitCounter
        init(commits: CommitCounter) { self.commits = commits }
        func record(_ value: Int) {
            lock.lock(); defer { lock.unlock() }
            found.append(value)
            commitsAtProgress.append(commits.count)
        }
        var foundValues: [Int] { lock.lock(); defer { lock.unlock() }; return found }
        var commitsSeen: [Int] { lock.lock(); defer { lock.unlock() }; return commitsAtProgress }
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

    private func populate(_ count: Int) throws {
        _ = try PerformanceDemo.populate(library, count: count)
    }

    private func addLibrary() throws -> Bibliotheque {
        try LibraryAccess(catalog: store.catalog).add(folder: library.root)
    }

    private func counter() -> CommitCounter {
        let counter = CommitCounter()
        store.catalog.pool.add(transactionObserver: counter)
        return counter
    }

    private func decisionsAndMembers() throws -> [[String]] {
        try store.rawQuery("SELECT * FROM cull_decision ORDER BY 1") + store.rawQuery("SELECT * FROM cull_member ORDER BY 1, 2")
    }

    // MARK: Calendrier observé

    func testBatchesGrowFromTheFirstSizeUpToTheCeilingAndEachIsOneTransaction() async throws {
        try populate(130)
        let bibliotheque = try addLibrary()
        let commits = counter()
        let recorder = Recorder(commits: commits)
        let start = commits.count

        let outcome = await LibraryDiscovery(catalog: store.catalog, batchSize: 10, maximumBatchSize: 40)
            .run(library: bibliotheque, root: library.root) { recorder.record($0) }

        XCTAssertEqual(outcome, .completed(found: 130, removed: 0))
        XCTAssertEqual(recorder.foundValues, [10, 30, 70, 110, 130], "lots de 10, 20, 40, 40, 20")
        XCTAssertEqual(recorder.commitsSeen.map { $0 - start }, [1, 2, 3, 4, 5], "une transaction par lot, validée avant l'annonce")
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: bibliotheque.id), 130)
    }

    func testACeilingBelowTheFirstBatchKeepsTheFirstBatchSize() async throws {
        try populate(50)
        let bibliotheque = try addLibrary()
        let recorder = Recorder(commits: counter())
        let outcome = await LibraryDiscovery(catalog: store.catalog, batchSize: 20, maximumBatchSize: 5)
            .run(library: bibliotheque, root: library.root) { recorder.record($0) }
        XCTAssertEqual(outcome, .completed(found: 50, removed: 0))
        XCTAssertEqual(recorder.foundValues, [20, 40, 50])
    }

    func testTheDefaultScheduleStartsAtTwentyAndGrowsTowardFiveHundred() async throws {
        XCTAssertEqual(LibraryDiscovery.defaultMaximumBatchSize, 500)
        try populate(100)
        let bibliotheque = try addLibrary()
        let recorder = Recorder(commits: counter())
        _ = await LibraryDiscovery(catalog: store.catalog).run(library: bibliotheque, root: library.root) { recorder.record($0) }
        XCTAssertEqual(recorder.foundValues, [20, 60, 100], "20, 40, puis le reste")
    }

    // MARK: Échec au milieu

    func testAFailingBatchKeepsThePreviousOnesAndIsNeverCounted() async throws {
        try populate(130)
        let bibliotheque = try addLibrary()
        // Les deux premiers lots (10 + 20 photos) passent ; le troisième atteint 30 lignes et échoue en entier.
        try store.rawExecute("""
            CREATE TRIGGER fail_third_batch BEFORE INSERT ON src_asset WHEN (SELECT COUNT(*) FROM src_asset) >= 30
            BEGIN SELECT RAISE(ABORT, 'échec provoqué'); END
            """)
        let recorder = Recorder(commits: counter())

        let outcome = await LibraryDiscovery(catalog: store.catalog, batchSize: 10, maximumBatchSize: 40)
            .run(library: bibliotheque, root: library.root) { recorder.record($0) }

        guard case .failed = outcome else { return XCTFail("échec attendu, obtenu \(outcome)") }
        XCTAssertEqual(recorder.foundValues, [10, 30], "`found` ne compte que des lots validés")
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: bibliotheque.id), 30, "lots précédents conservés, lot en échec absent")
    }

    // MARK: Annulation

    private final class CancellingObserver: FileObserving, @unchecked Sendable {
        private let lock = NSLock()
        private var calls = 0
        var task: Task<DiscoveryOutcome, Never>?
        let cancelAt: Int
        private let system = SystemFileObserver()
        init(cancelAt: Int) { self.cancelAt = cancelAt }
        func rootIdentity(of root: URL) -> RootIdentity { system.rootIdentity(of: root) }
        func observe(fileAt url: URL, root: RootIdentity, at date: Date) -> Observation? {
            lock.lock(); calls += 1; let now = calls; lock.unlock()
            if now == cancelAt { task?.cancel() }
            return system.observe(fileAt: url, root: root, at: date)
        }
    }

    func testCancellationAbandonsTheUnwrittenPhotosAndStartsNoFurtherBatch() async throws {
        try populate(120)
        let bibliotheque = try addLibrary()
        let commits = counter()
        let start = commits.count
        let observer = CancellingObserver(cancelAt: 15)   // 10 photos écrites, 5 accumulées, puis l'annulation
        let task = Task.detached { [store = store!, root = library.root] () -> DiscoveryOutcome in
            await LibraryDiscovery(catalog: store.catalog, batchSize: 10, observer: observer, maximumBatchSize: 40)
                .run(library: bibliotheque, root: root) { _ in }
        }
        observer.task = task
        let outcome = await task.value

        XCTAssertEqual(outcome, .cancelled(found: 10))
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: bibliotheque.id), 10, "les 5 photos accumulées sont abandonnées")
        XCTAssertEqual(commits.count - start, 1, "aucune transaction après l'annulation constatée")
    }

    // MARK: Identifiants, décisions, appartenances

    func testRediscoveryInGrowingBatchesKeepsIdentifiersDecisionsAndMembers() async throws {
        try populate(60)
        let bibliotheque = try addLibrary()
        let first = await LibraryDiscovery(catalog: store.catalog, batchSize: 10, maximumBatchSize: 40)
            .run(library: bibliotheque, root: library.root) { _ in }
        XCTAssertEqual(first, .completed(found: 60, removed: 0))
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        try store.catalog.setDecision(.keep, forPhoto: photos[3].id, at: Date(timeIntervalSince1970: 1_700_000_100))
        try store.catalog.setDecision(.reject, forPhoto: photos[40].id, at: Date(timeIntervalSince1970: 1_700_000_200))
        let decisionsBefore = try decisionsAndMembers()

        let second = await LibraryDiscovery(catalog: store.catalog, batchSize: 7, maximumBatchSize: 25)
            .run(library: bibliotheque, root: library.root) { _ in }

        XCTAssertEqual(second, .completed(found: 60, removed: 0))
        XCTAssertEqual(try store.catalog.photos(inLibrary: bibliotheque.id), photos, "mêmes identifiants, mêmes valeurs")
        XCTAssertEqual(try decisionsAndMembers(), decisionsBefore, "relevé cull_* identique")
    }
}
