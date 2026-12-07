import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

final class DiscoveryTests: XCTestCase {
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

    private func addLibrary() throws -> Bibliotheque {
        try LibraryAccess(catalog: store.catalog).add(folder: library.root)
    }

    private func discover(
        _ bibliotheque: Bibliotheque, batchSize: Int = 20,
        progress: @escaping @Sendable (Int) -> Void = { _ in }
    ) async -> DiscoveryOutcome {
        await LibraryDiscovery(catalog: store.catalog, batchSize: batchSize)
            .run(library: bibliotheque, root: library.root, progress: progress)
    }

    func testDiscoversNestedPhotosAndReportsProgressBeforeTheEnd() async throws {
        try library.populateStandardLibrary()
        let bibliotheque = try addLibrary()
        let counts = Counts()
        let outcome = await discover(bibliotheque, batchSize: 5) { counts.add($0) }

        XCTAssertEqual(outcome, .completed(found: 31, removed: 0))
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        XCTAssertEqual(photos.filter { $0.state == .present }.count, TemporaryLibrary.standardLibraryPhotoCount)
        XCTAssertEqual(Set(photos.map(\.relativeFolder)), ["a", "b"])
        // Le compteur avance par lots, avant la fin (SC-001).
        let seen = counts.values
        XCTAssertGreaterThan(seen.count, 1)
        XCTAssertLessThan(seen.first!, 31)
        XCTAssertEqual(seen, seen.sorted())
        XCTAssertEqual(seen.last, 31)
    }

    func testAcceptsAllSupportedExtensionsIncludingWebPAndRenamedHEIF() async throws {
        try library.addImage("x/one.jpg", format: .jpeg)
        try library.addImage("x/two.jpeg", format: .jpeg)
        try library.addImage("x/three.heic", format: .heic)
        // HEIF obtenu en renommant un HEIC.
        let heic = try library.addImage("x/source.heic", format: .heic)
        try FileManager.default.moveItem(at: heic, to: library.url("x/four.heif"))
        try library.addImage("x/five.png", format: .png)
        try library.addImage("x/six.tif", format: .tiff)
        try library.addImage("x/seven.tiff", format: .tiff)
        try library.addImage("x/eight.gif", format: .gif)
        try library.addImage("x/nine.webp", format: .webp)
        try library.addImage("x/TEN.JPG", format: .jpeg)

        let bibliotheque = try addLibrary()
        let outcome = await discover(bibliotheque)

        XCTAssertEqual(outcome, .completed(found: 10, removed: 0))
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        XCTAssertEqual(photos.count, 10)
        XCTAssertTrue(photos.allSatisfy { $0.state == .present }, "\(photos.filter { $0.state != .present })")
        XCTAssertEqual(
            Set(photos.map(\.fileExtension)),
            ["jpg", "jpeg", "heic", "heif", "png", "tif", "tiff", "gif", "webp"]
        )
    }

    func testRejectsRawSidecarsHiddenFilesAndOtherExtensions() async throws {
        try library.addImage("keep.jpg")
        try library.addFile("x/a.dng")
        for name in ["a.cr2", "a.cr3", "a.nef", "a.arw", "a.raf", "a.orf", "a.rw2",
                     "keep.jpg.xmp", "a.xmp", "notes.txt", "movie.mov", "a.jpg.bak", ".DS_Store"] {
            try library.addFile("x/\(name)")
        }
        try library.addImage(".hidden.jpg")
        try library.addImage("x/._appledouble.jpg")
        try library.addImage(".mediahub/thumbs/t.jpg")

        let bibliotheque = try addLibrary()
        let outcome = await discover(bibliotheque)

        XCTAssertEqual(outcome, .completed(found: 2, removed: 0))
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        XCTAssertEqual(photos.map(\.relativePath), ["keep.jpg", "x/a.dng"])
        XCTAssertEqual(photos.first { $0.relativePath == "x/a.dng" }?.state, .unreadable)
    }

    func testUnreadableFileIsFlaggedAndDiscoveryContinues() async throws {
        try library.addImage("a/first.jpg")
        try library.addFile("a/broken.jpg")
        try library.addFile("a/broken.png", contents: "")
        try library.addImage("a/last.jpg")
        try library.addImage("b/other.png", format: .png)

        let bibliotheque = try addLibrary()
        let outcome = await discover(bibliotheque, batchSize: 1)

        XCTAssertEqual(outcome, .completed(found: 5, removed: 0))
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        let byName = Dictionary(uniqueKeysWithValues: photos.map { ($0.relativePath, $0.state) })
        XCTAssertEqual(byName["a/broken.jpg"], .unreadable)
        XCTAssertEqual(byName["a/broken.png"], .unreadable)
        XCTAssertEqual(byName["a/first.jpg"], .present)
        XCTAssertEqual(byName["a/last.jpg"], .present)
        XCTAssertEqual(byName["b/other.png"], .present)
    }

    func testDiscoveryNeverWritesInTheFolder() async throws {
        try library.populateStandardLibrary()
        let before = try library.snapshot()
        let bibliotheque = try addLibrary()
        _ = await discover(bibliotheque)
        _ = await discover(bibliotheque)
        let after = try library.snapshot()
        XCTAssertEqual(after, before)
        XCTAssertEqual(Set(after.keys), Set(before.keys))
    }

    func testCancellationStopsDiscoveryAndKeepsWhatWasWritten() async throws {
        for i in 1...120 { try library.addImage("many/p-\(String(format: "%03d", i)).png", format: .png, width: 8, height: 8) }
        let bibliotheque = try addLibrary()
        // Une ligne déjà connue mais non revue ne doit PAS être supprimée si la
        // découverte est annulée.
        try store.catalog.upsertPhotos(
            [DiscoveredPhoto(relativePath: "gone.jpg", fileExtension: "jpg", byteSize: 1,
                             modifiedAt: Date(), state: .present)],
            inLibrary: bibliotheque.id
        )

        let holder = TaskHolder()
        let task = Task.detached { [store = store!, root = library.root] () -> DiscoveryOutcome in
            await LibraryDiscovery(catalog: store.catalog, batchSize: 10)
                .run(library: bibliotheque, root: root) { found in
                    if found >= 10 { holder.task?.cancel() }
                }
        }
        holder.task = task
        let outcome = await task.value

        guard case let .cancelled(found) = outcome else {
            return XCTFail("annulation attendue, obtenu \(outcome)")
        }
        XCTAssertLessThan(found, 120)
        let count = try store.catalog.photoCount(inLibrary: bibliotheque.id)
        XCTAssertGreaterThanOrEqual(count, 10)
        XCTAssertLessThan(count, 121)
        XCTAssertTrue(try store.catalog.photos(inLibrary: bibliotheque.id).contains { $0.relativePath == "gone.jpg" })
    }
}

private final class Counts: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Int] = []
    func add(_ value: Int) { lock.lock(); storage.append(value); lock.unlock() }
    var values: [Int] { lock.lock(); defer { lock.unlock() }; return storage }
}

private final class TaskHolder: @unchecked Sendable {
    var task: Task<DiscoveryOutcome, Never>?
}

// MARK: - Relancement : reprise de la découverte et dossier devenu illisible

final class ReconciliationTests: XCTestCase {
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

    func testRelaunchDiscoversNewFilesAndRemovesVanishedOnesKeepingIdentifiers() async throws {
        try library.addImage("a/keep.jpg")
        try library.addImage("a/vanish.jpg")
        let bibliotheque = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        let discovery = LibraryDiscovery(catalog: store.catalog)
        _ = await discovery.run(library: bibliotheque, root: library.root) { _ in }
        let first = try store.catalog.photos(inLibrary: bibliotheque.id)
        let keepId = try XCTUnwrap(first.first { $0.relativePath == "a/keep.jpg" }).id

        try FileManager.default.removeItem(at: library.url("a/vanish.jpg"))
        try library.addImage("b/new.png", format: .png)
        let reopened = try store.reopen()
        let outcome = await LibraryDiscovery(catalog: reopened)
            .run(library: bibliotheque, root: library.root) { _ in }

        XCTAssertEqual(outcome, .completed(found: 2, removed: 1))
        let second = try reopened.photos(inLibrary: bibliotheque.id)
        XCTAssertEqual(second.map(\.relativePath), ["a/keep.jpg", "b/new.png"])
        XCTAssertEqual(second.first { $0.relativePath == "a/keep.jpg" }?.id, keepId)
    }

    func testDiscoveryOfAMissingFolderMarksUnavailableAndKeepsPhotos() async throws {
        try library.addImage("a/one.jpg")
        let bibliotheque = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        let discovery = LibraryDiscovery(catalog: store.catalog)
        _ = await discovery.run(library: bibliotheque, root: library.root) { _ in }

        let root = library.root
        library.remove()
        let outcome = await discovery.run(library: bibliotheque, root: root) { _ in }

        XCTAssertEqual(outcome, .unavailable(.missing))
        XCTAssertEqual(try store.catalog.library(id: bibliotheque.id)?.state, .missing)
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        XCTAssertEqual(photos.map(\.state), [.unavailable])
    }

    func testRestoredFolderGoesOnlineAndPhotosAreRevalidated() async throws {
        try library.addImage("a/one.jpg")
        try library.addFile("a/broken.jpg")
        let access = LibraryAccess(catalog: store.catalog)
        let bibliotheque = try access.add(folder: library.root)
        let discovery = LibraryDiscovery(catalog: store.catalog)
        _ = await discovery.run(library: bibliotheque, root: library.root) { _ in }
        try store.catalog.setState(.missing, forLibrary: bibliotheque.id)
        XCTAssertEqual(Set(try store.catalog.photos(inLibrary: bibliotheque.id).map(\.state)), [.unavailable])

        try store.catalog.setState(.online, forLibrary: bibliotheque.id)
        let outcome = await discovery.run(library: bibliotheque, root: library.root) { _ in }

        XCTAssertEqual(outcome, .completed(found: 2, removed: 0))
        let states = Dictionary(uniqueKeysWithValues: try store.catalog.photos(inLibrary: bibliotheque.id).map { ($0.relativePath, $0.state) })
        XCTAssertEqual(states, ["a/one.jpg": .present, "a/broken.jpg": .unreadable])
    }

    func testUnreadableSubfolderPreventsRemovalOfItsPhotos() async throws {
        try library.addImage("open/one.jpg")
        try library.addImage("locked/two.jpg")
        let bibliotheque = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        let discovery = LibraryDiscovery(catalog: store.catalog)
        _ = await discovery.run(library: bibliotheque, root: library.root) { _ in }

        chmod(library.url("locked").path, 0o000)
        defer { chmod(library.url("locked").path, 0o755) }
        let outcome = await discovery.run(library: bibliotheque, root: library.root) { _ in }

        XCTAssertEqual(outcome, .completed(found: 1, removed: 0))
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: bibliotheque.id), 2)
    }
}
