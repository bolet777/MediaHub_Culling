import CullingTestSupport
import XCTest
@testable import CullingCore

/// Double de l'accès aux dossiers : un signet réel ne se fabrique pas sans
/// geste de la personne dans l'application sandboxée.
private final class FakeFolderAccess: FolderAccessing, @unchecked Sendable {
    var outcome: FolderAccessOutcome = .unavailable(.missing)
    var stale: Data?

    func makeGrant(for url: URL) throws -> BookmarkGrant {
        BookmarkGrant(bookmark: Data([9, 9]), volumeUUID: nil,
                      canonicalPath: PathNormalization.canonicalPath(of: url), name: url.lastPathComponent)
    }
    func open(_ library: Bibliotheque) -> FolderAccessOutcome { outcome }
}

final class AvailabilityTests: XCTestCase {
    private var store: TestCatalog!
    private var fake: FakeFolderAccess!
    private var access: LibraryAccess!
    private var library: Bibliotheque!

    override func setUpWithError() throws {
        store = try TestCatalog()
        fake = FakeFolderAccess()
        access = LibraryAccess(catalog: store.catalog, folders: fake)
        library = try store.catalog.addOrUpdateLibrary(
            path: "/Volumes/Disque/Photos", name: "Photos", bookmark: Data([1, 2]), volumeUUID: "UUID"
        )
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(relativePath: "a.jpg", fileExtension: "jpg", byteSize: 1, modifiedAt: Date(), state: .present),
            DiscoveredPhoto(relativePath: "b.png", fileExtension: "png", byteSize: 1, modifiedAt: Date(), state: .present),
        ], inLibrary: library.id)
    }

    override func tearDown() {
        store.remove()
    }

    private func state() throws -> LibraryState { try XCTUnwrap(store.catalog.library(id: library.id)).state }
    private func photoStates() throws -> [PhotoState] {
        try store.catalog.photos(inLibrary: library.id).map(\.state)
    }

    func testMissingFolderKeepsLibraryAndPhotosAsUnavailable() throws {
        fake.outcome = .unavailable(.missing)
        XCTAssertNil(try access.reopen(library))
        XCTAssertEqual(try state(), .missing)
        XCTAssertEqual(try photoStates(), [.unavailable, .unavailable])
        XCTAssertEqual(try store.catalog.photoCount(inLibrary: library.id), 2)
    }

    func testInaccessibleFolderIsDistinctFromMissing() throws {
        fake.outcome = .unavailable(.inaccessible)
        XCTAssertNil(try access.reopen(library))
        XCTAssertEqual(try state(), .inaccessible)
        XCTAssertEqual(try photoStates(), [.unavailable, .unavailable])
    }

    func testFolderReadableAgainGoesOnlineAndPhotosComeBack() throws {
        fake.outcome = .unavailable(.missing)
        _ = try access.reopen(library)
        let missing = try XCTUnwrap(store.catalog.library(id: library.id))

        fake.outcome = .granted(FolderSession(url: URL(fileURLWithPath: "/tmp"), needsStop: false), refreshedBookmark: nil)
        let session = try access.reopen(missing)
        XCTAssertNotNil(session)
        XCTAssertEqual(try state(), .online)
        XCTAssertEqual(try photoStates(), [.present, .present])
    }

    func testTransitionsBetweenMissingAndInaccessibleKeepPhotos() throws {
        for next in [LibraryState.missing, .inaccessible, .missing, .inaccessible] {
            fake.outcome = .unavailable(next)
            XCTAssertNil(try access.reopen(try XCTUnwrap(store.catalog.library(id: library.id))))
            XCTAssertEqual(try state(), next)
            XCTAssertEqual(try store.catalog.photoCount(inLibrary: library.id), 2)
        }
    }

    func testStaleBookmarkIsRefreshedInTheCatalog() throws {
        fake.outcome = .granted(FolderSession(url: URL(fileURLWithPath: "/tmp"), needsStop: false),
                                refreshedBookmark: Data([7, 7, 7]))
        _ = try access.reopen(library)
        XCTAssertEqual(try XCTUnwrap(store.catalog.library(id: library.id)).bookmark, Data([7, 7, 7]))
    }

    func testReAddingAMissingFolderBringsItBackOnline() throws {
        fake.outcome = .unavailable(.missing)
        _ = try access.reopen(library)
        let readded = try store.catalog.addOrUpdateLibrary(
            path: library.lastPath, name: "Photos", bookmark: Data([5]), volumeUUID: "UUID"
        )
        XCTAssertEqual(readded.id, library.id)
        XCTAssertEqual(readded.state, .online)
        XCTAssertEqual(try photoStates(), [.present, .present])
    }

    // MARK: - Signets réels, dans le processus de test (non sandboxé)

    func testRealBookmarkFollowsAMovedFolderAsMissingAndComesBackWhenPutBack() throws {
        let folder = try TemporaryLibrary(prefix: "culling-avail")
        defer { folder.remove() }
        let real = LibraryAccess(catalog: store.catalog)
        let added = try real.add(folder: folder.root)

        XCTAssertNotNil(try real.reopen(added))
        XCTAssertEqual(try store.catalog.library(id: added.id)?.state, .online)

        let away = folder.root.deletingLastPathComponent().appendingPathComponent("culling-away-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: away) }
        try FileManager.default.moveItem(at: folder.root, to: away)
        XCTAssertNil(try real.reopen(added))
        XCTAssertEqual(try store.catalog.library(id: added.id)?.state, .missing)

        try FileManager.default.moveItem(at: away, to: folder.root)
        let session = try real.reopen(try XCTUnwrap(store.catalog.library(id: added.id)))
        XCTAssertNotNil(session)
        XCTAssertEqual(try store.catalog.library(id: added.id)?.state, .online)
    }

    func testRealBookmarkOfADeletedFolderIsMissing() throws {
        let folder = try TemporaryLibrary(prefix: "culling-deleted")
        let real = LibraryAccess(catalog: store.catalog)
        let added = try real.add(folder: folder.root)
        folder.remove()
        XCTAssertNil(try real.reopen(added))
        XCTAssertEqual(try store.catalog.library(id: added.id)?.state, .missing)
    }

    func testRealUnreadableFolderIsInaccessible() throws {
        let folder = try TemporaryLibrary(prefix: "culling-denied")
        defer {
            chmod(folder.root.path, 0o755)
            folder.remove()
        }
        let real = LibraryAccess(catalog: store.catalog)
        let added = try real.add(folder: folder.root)
        chmod(folder.root.path, 0o000)
        XCTAssertNil(try real.reopen(added))
        XCTAssertEqual(try store.catalog.library(id: added.id)?.state, .inaccessible)
    }

    func testGrantResolvesToTheChosenFolder() throws {
        let folder = try TemporaryLibrary(prefix: "culling-ro")
        defer { folder.remove() }
        let grant = try SystemFolderAccess().makeGrant(for: folder.root)
        var stale = false
        let url = try URL(resolvingBookmarkData: grant.bookmark, options: [.withSecurityScope],
                          relativeTo: nil, bookmarkDataIsStale: &stale)
        XCTAssertEqual(PathNormalization.canonicalPath(of: url), grant.canonicalPath)
    }
}
