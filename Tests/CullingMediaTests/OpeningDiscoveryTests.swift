@testable import CullingCore
@testable import CullingMedia
import CullingTestSupport
import GRDB
import XCTest

/// Slice 084 : une photo inchangée (extension, taille, date) n'est ni rouverte ni réécrite à l'ouverture ; les
/// changements restent vus ; « Réessayer » rouvre les illisibles, « Actualiser » chaque fichier.
final class OpeningDiscoveryTests: XCTestCase {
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

    // MARK: - Aides

    private final class CountingReadability: ImageReadabilityChecking, @unchecked Sendable {
        private let lock = NSLock()
        private var names: [String] = []
        func isReadable(_ url: URL) -> Bool {
            lock.withLock { names.append(url.lastPathComponent) }
            return ImageDecoder.isReadable(url)
        }
        var opened: [String] { lock.withLock { names } }
        func reset() { lock.withLock { names = [] } }
    }

    /// Compte les changements de lignes des tables observées par l'application.
    private final class TableChanges: TransactionObserver, @unchecked Sendable {
        private let lock = NSLock()
        private var counts: [String: Int] = [:]
        func observes(eventsOfKind eventKind: DatabaseEventKind) -> Bool { true }
        func databaseDidChange(with event: DatabaseEvent) { lock.withLock { counts[event.tableName, default: 0] += 1 } }
        func databaseDidCommit(_ db: Database) {}
        func databaseDidRollback(_ db: Database) {}
        func count(_ table: String) -> Int { lock.withLock { counts[table] ?? 0 } }
    }

    private final class Progress: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [Int] = []
        func add(_ value: Int) { lock.withLock { values.append(value) } }
        var all: [Int] { lock.withLock { values } }
    }

    private func addLibrary() throws -> Bibliotheque {
        try LibraryAccess(catalog: store.catalog).add(folder: library.root)
    }

    @discardableResult
    private func discover(
        _ bibliotheque: Bibliotheque, recheck: DiscoveryRecheck = .changedFiles,
        readability: CountingReadability = CountingReadability(), progress: Progress = Progress(),
        bypassSuspect: Bool = false
    ) async -> DiscoveryOutcome {
        await LibraryDiscovery(
            catalog: store.catalog, bypassesSuspectFolderGuard: bypassSuspect,
            recheck: recheck, readability: readability
        ).run(library: bibliotheque, root: library.root) { progress.add($0) }
    }

    private func populate() throws {
        try library.addImage("a/1.jpg")
        try library.addImage("a/2.png", format: .png)
        try library.addImage("b/3.jpg", shade: 0.2)
        try library.addFile("b/abime.jpg")
    }

    // MARK: - US1

    func testAnUnchangedLibraryOpensNoImageAndWritesNothing() async throws {
        try populate()
        let bibliotheque = try addLibrary()
        let first = CountingReadability()
        await discover(bibliotheque, readability: first)
        XCTAssertEqual(first.opened.count, 4)
        let before = try store.catalog.photos(inLibrary: bibliotheque.id)

        let changes = TableChanges()
        store.catalog.pool.add(transactionObserver: changes, extent: .observerLifetime)
        let readability = CountingReadability()
        let outcome = await discover(bibliotheque, readability: readability)

        XCTAssertEqual(outcome, .completed(found: 4, removed: 0))
        XCTAssertEqual(readability.opened, [], "aucune image rouverte")
        XCTAssertEqual(changes.count("src_asset"), 0)
        XCTAssertEqual(changes.count("src_file_obs"), 0)
        XCTAssertEqual(changes.count("cull_capture_pair"), 0)
        XCTAssertEqual(try store.catalog.photos(inLibrary: bibliotheque.id), before)
        XCTAssertEqual(before.first { $0.relativePath == "b/abime.jpg" }?.state, .unreadable)
    }

    func testProgressReachesThePhotoCountOnAnUnchangedLibrary() async throws {
        try populate()
        let bibliotheque = try addLibrary()
        await discover(bibliotheque)
        let progress = Progress()
        await discover(bibliotheque, progress: progress)
        XCTAssertEqual(progress.all.last, 4)
    }

    // MARK: - US2

    func testANewOrChangedFileIsOpenedAndWritten() async throws {
        try populate()
        let bibliotheque = try addLibrary()
        await discover(bibliotheque)

        try library.addImage("c/nouvelle.jpg")
        let touched = library.url("a/1.jpg")
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_600_000_000)], ofItemAtPath: touched.path
        )
        try Data("plus une image".utf8).write(to: library.url("b/3.jpg"))
        let readability = CountingReadability()
        let outcome = await discover(bibliotheque, readability: readability)

        XCTAssertEqual(outcome, .completed(found: 5, removed: 0))
        XCTAssertEqual(Set(readability.opened), ["nouvelle.jpg", "1.jpg", "3.jpg"])
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        XCTAssertEqual(photos.first { $0.relativePath == "a/1.jpg" }?.modifiedAt.timeIntervalSince1970, 1_600_000_000)
        XCTAssertEqual(photos.first { $0.relativePath == "b/3.jpg" }?.state, .unreadable)
        XCTAssertEqual(photos.first { $0.relativePath == "c/nouvelle.jpg" }?.state, .present)
    }

    /// Même date, autre taille : le fichier est rouvert.
    func testASizeChangeAloneReopensTheFile() async throws {
        try populate()
        let target = library.url("a/1.jpg")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: target.path)
        let bibliotheque = try addLibrary()
        await discover(bibliotheque)
        try Data("autre contenu, autre taille".utf8).write(to: target)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: target.path)
        let readability = CountingReadability()
        await discover(bibliotheque, readability: readability)
        XCTAssertEqual(readability.opened, ["1.jpg"])
        XCTAssertEqual(try store.catalog.photos(inLibrary: bibliotheque.id).first { $0.relativePath == "a/1.jpg" }?.state, .unreadable)
    }

    func testARemovedFileIsStillRemoved() async throws {
        try populate()
        let bibliotheque = try addLibrary()
        await discover(bibliotheque)
        try FileManager.default.removeItem(at: library.url("a/2.png"))
        let outcome = await discover(bibliotheque)
        XCTAssertEqual(outcome, .completed(found: 3, removed: 1))
    }

    /// Même chemin, même taille, même date, autre fichier : l'observation diffère, le remplacement est vu (R13).
    func testAFileReplacedInPlaceWithSameSizeAndDateIsStillObserved() async throws {
        try populate()
        // Une date en secondes entières : remise telle quelle sur le fichier de remplacement.
        let target = library.url("a/1.jpg")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: target.path)
        let bibliotheque = try addLibrary()
        await discover(bibliotheque)
        let attributes = try FileManager.default.attributesOfItem(atPath: target.path)
        let oldInode = try XCTUnwrap(attributes[.systemFileNumber] as? UInt64)
        let copy = library.url("a/copie.tmp")
        try FileManager.default.copyItem(at: target, to: copy)
        try FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: copy, to: target)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: target.path)
        let newInode = try XCTUnwrap(
            try FileManager.default.attributesOfItem(atPath: target.path)[.systemFileNumber] as? UInt64
        )
        XCTAssertNotEqual(newInode, oldInode)

        let readability = CountingReadability()
        await discover(bibliotheque, readability: readability)
        XCTAssertEqual(readability.opened, [], "taille et date inchangées : pas rouvert")
        let known = try XCTUnwrap(try store.catalog.discoveryBaseline(inLibrary: bibliotheque.id)["a/1.jpg"])
        XCTAssertEqual(known.observation?.fileNo, newInode, "l'observation suit le nouveau fichier")
    }

    // MARK: - US3

    func testAnUnchangedUnreadableFileIsReopenedOnlyByRefreshWhichReopensEveryFile() async throws {
        try populate()
        let bibliotheque = try addLibrary()
        await discover(bibliotheque)

        let opening = CountingReadability()
        await discover(bibliotheque, readability: opening)
        XCTAssertEqual(opening.opened, [], "Q1 : une image illisible inchangée n'est revérifiée qu'avec ⌘R")

        let refresh = CountingReadability()
        await discover(bibliotheque, recheck: .everyFile, readability: refresh)
        XCTAssertEqual(Set(refresh.opened), ["1.jpg", "2.png", "3.jpg", "abime.jpg"])
    }

    func testAnUnreadableFileRepairedInPlaceIsSeenOnRefresh() async throws {
        try populate()
        let bibliotheque = try addLibrary()
        await discover(bibliotheque)
        let target = library.url("b/abime.jpg")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: target.path)
        await discover(bibliotheque)
        let size = try XCTUnwrap(try FileManager.default.attributesOfItem(atPath: target.path)[.size] as? Int)
        // Même taille et même date, autre contenu : seule une réouverture le voit. Aucune image valide ne tient
        // dans ces quelques octets ; on vérifie que l'ouverture ne rouvre pas le fichier et qu'« Actualiser » le fait.
        try Data(repeating: 0x41, count: size).write(to: target)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: target.path)
        let opening = CountingReadability()
        await discover(bibliotheque, readability: opening)
        XCTAssertEqual(opening.opened, [])
        let refresh = CountingReadability()
        await discover(bibliotheque, recheck: .everyFile, readability: refresh)
        XCTAssertTrue(refresh.opened.contains("abime.jpg"))
    }

    // MARK: - Couples

    func testAnUnchangedPairIsNotRecomputedAndANewPairIs() async throws {
        try library.addImage("IMG_1001.jpg")
        try library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        let bibliotheque = try addLibrary()
        await discover(bibliotheque)
        XCTAssertEqual(try store.catalog.capturePairs(inLibrary: bibliotheque.id).count, 1)

        try library.addImage("IMG_2002.jpg")
        try library.addFile("IMG_2002.dng", contents: "pas un DNG d'appareil")
        await discover(bibliotheque)
        let pairs = try store.catalog.capturePairs(inLibrary: bibliotheque.id)
        XCTAssertEqual(pairs.count, 2)
        XCTAssertTrue(pairs.allSatisfy { $0.jpegAssetID != nil && $0.dngAssetID != nil })
    }

    /// Des photos écrites par une découverte qui ne s'est pas terminée « complète » (ici : dossier suspect) ont leurs
    /// couples recalculés par la découverte complète suivante, même si leurs fichiers n'ont plus changé.
    func testPairsOfPhotosWrittenByAnIncompleteDiscoveryAreComputedLater() async throws {
        let bibliotheque = try addLibrary()
        var ghosts: [DiscoveredPhoto] = []
        for index in 0..<LibraryDiscovery.suspectMinimumKnown {
            ghosts.append(DiscoveredPhoto(
                relativePath: "connu/p-\(index).jpg", fileExtension: "jpg", byteSize: 1,
                modifiedAt: Date(), state: .present
            ))
        }
        try store.catalog.upsertPhotos(ghosts, inLibrary: bibliotheque.id)
        try store.catalog.clearCapturePairsPending(inLibrary: bibliotheque.id)
        try library.addImage("IMG_1001.jpg")
        try library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        await discover(bibliotheque)
        XCTAssertTrue(try store.catalog.capturePairs(inLibrary: bibliotheque.id).isEmpty, "dossier suspect")
        XCTAssertTrue(try store.catalog.capturePairsPending(inLibrary: bibliotheque.id))

        let outcome = await discover(bibliotheque, bypassSuspect: true)
        XCTAssertEqual(outcome, .completed(found: 2, removed: 20))
        let pairs = try store.catalog.capturePairs(inLibrary: bibliotheque.id)
        XCTAssertEqual(pairs.count, 1)
        XCTAssertNotNil(pairs.first?.jpegAssetID)
        XCTAssertFalse(try store.catalog.capturePairsPending(inLibrary: bibliotheque.id))
    }
}

/// Slice 084 : une bibliothèque revenue en ligne a ses photos remises « present » sans réouverture ; la découverte
/// suivante rouvre chaque fichier, une fois.
final class RestoredLibraryRevalidationTests: XCTestCase {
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

    private final class Opened: ImageReadabilityChecking, @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        func isReadable(_ url: URL) -> Bool {
            lock.withLock { count += 1 }
            return ImageDecoder.isReadable(url)
        }
        var value: Int { lock.withLock { count } }
    }

    func testABackOnlineLibraryIsRevalidatedOnceThenOpensNothing() async throws {
        try library.addImage("a/one.jpg")
        try library.addFile("a/broken.jpg")
        let bibliotheque = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        func discover(_ opened: Opened) async {
            _ = await LibraryDiscovery(catalog: store.catalog, readability: opened)
                .run(library: bibliotheque, root: library.root) { _ in }
        }
        await discover(Opened())
        try store.catalog.setState(.missing, forLibrary: bibliotheque.id)
        try store.catalog.setState(.online, forLibrary: bibliotheque.id)
        XCTAssertTrue(try store.catalog.statesToRevalidate(inLibrary: bibliotheque.id))

        let first = Opened()
        await discover(first)
        XCTAssertEqual(first.value, 2)
        XCTAssertFalse(try store.catalog.statesToRevalidate(inLibrary: bibliotheque.id))
        let second = Opened()
        await discover(second)
        XCTAssertEqual(second.value, 0)
    }

    func testGoingOnlineWhenAlreadyOnlineMarksNothing() throws {
        let bibliotheque = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        try store.catalog.setState(.online, forLibrary: bibliotheque.id)
        XCTAssertFalse(try store.catalog.statesToRevalidate(inLibrary: bibliotheque.id))
    }
}
