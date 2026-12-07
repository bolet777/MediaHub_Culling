import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Découverte des DNG sur fichiers synthétiques. Des octets quelconques nommés `.dng`
/// ne prouvent pas qu'un DNG d'appareil se décode.
final class DNGDiscoveryTests: XCTestCase {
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

    func testCaseLoneDNGAndAnotherFolderStayPhotosWhileCR2StaysOut() async throws {
        try library.addImage("autre/photo.jpg")
        try library.addFile("solo.DNG", contents: "pas un DNG d'appareil")
        try library.addFile("x/a.cr2")
        let before = try library.snapshot()
        let bibliotheque = try addLibrary()
        let outcome = await LibraryDiscovery(catalog: store.catalog)
            .run(library: bibliotheque, root: library.root) { _ in }
        XCTAssertEqual(outcome, .completed(found: 2, removed: 0))
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        XCTAssertEqual(Set(photos.map(\.relativePath)), ["autre/photo.jpg", "solo.DNG"])
        XCTAssertEqual(photos.first { $0.relativePath == "solo.DNG" }?.state, .unreadable)
        XCTAssertFalse(photos.contains { $0.fileExtension == "cr2" })
        XCTAssertEqual(try library.snapshot(), before)
    }

    func testAnUnreadableDNGIsKeptAndACompleteDiscoveryMayPairIt() async throws {
        try library.addImage("IMG_1001.jpg")
        try library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        let bibliotheque = try addLibrary()
        let outcome = await LibraryDiscovery(catalog: store.catalog)
            .run(library: bibliotheque, root: library.root) { _ in }
        XCTAssertEqual(outcome, .completed(found: 2, removed: 0))
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        let dng = try XCTUnwrap(photos.first { $0.fileExtension == "dng" })
        XCTAssertEqual(dng.state, .unreadable)
        let pairs = try store.catalog.capturePairs(inLibrary: bibliotheque.id)
        XCTAssertEqual(pairs.count, 1)
        XCTAssertEqual(pairs[0].jpegAssetID, photos.first { $0.fileExtension == "jpg" }?.id)
        XCTAssertEqual(pairs[0].dngAssetID, dng.id)
    }

    func testACancelledDiscoveryDoesNotCreateAPair() async throws {
        try library.addImage("IMG_1001.jpg")
        try library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        for index in 1...80 {
            try library.addImage("lot/p-\(String(format: "%03d", index)).png", format: .png, width: 8, height: 8)
        }
        let bibliotheque = try addLibrary()
        let holder = PairTaskHolder()
        let task = Task.detached { [store = store!, root = library.root] () -> DiscoveryOutcome in
            await LibraryDiscovery(catalog: store.catalog, batchSize: 10)
                .run(library: bibliotheque, root: root) { found in
                    if found >= 10 { holder.task?.cancel() }
                }
        }
        holder.task = task
        let outcome = await task.value
        guard case .cancelled = outcome else {
            return XCTFail("annulation attendue, obtenu \(outcome)")
        }
        XCTAssertTrue(try store.catalog.capturePairs(inLibrary: bibliotheque.id).isEmpty)
    }

    func testASuspectFolderDoesNotPairFilesWrittenDuringTheScan() async throws {
        let bibliotheque = try addLibrary()
        var ghosts: [DiscoveredPhoto] = []
        for index in 0..<LibraryDiscovery.suspectMinimumKnown {
            ghosts.append(DiscoveredPhoto(
                relativePath: "connu/p-\(index).jpg", fileExtension: "jpg", byteSize: 1,
                modifiedAt: Date(), state: .present
            ))
        }
        try store.catalog.upsertPhotos(ghosts, inLibrary: bibliotheque.id)
        try library.addImage("IMG_1001.jpg")
        try library.addFile("IMG_1001.dng", contents: "pas un DNG d'appareil")
        let outcome = await LibraryDiscovery(catalog: store.catalog)
            .run(library: bibliotheque, root: library.root) { _ in }
        guard case .completed = outcome else {
            return XCTFail("parcours terminé attendu, obtenu \(outcome)")
        }
        let photos = try store.catalog.photos(inLibrary: bibliotheque.id)
        XCTAssertTrue(photos.contains { $0.relativePath == "IMG_1001.dng" })
        XCTAssertTrue(try store.catalog.capturePairs(inLibrary: bibliotheque.id).isEmpty)
    }
}

private final class PairTaskHolder: @unchecked Sendable {
    var task: Task<DiscoveryOutcome, Never>?
}
