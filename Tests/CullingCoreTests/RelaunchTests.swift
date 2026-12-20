import CullingTestSupport
import XCTest
@testable import CullingCore

final class RelaunchTests: XCTestCase {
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

    private func photo(_ path: String, _ ext: String = "jpg", state: PhotoState = .present) -> DiscoveredPhoto {
        DiscoveredPhoto(relativePath: path, fileExtension: ext, byteSize: 42,
                        modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: state)
    }

    func testReopeningTheCatalogKeepsLibrariesAndPhotosWithTheSameIdentifiers() throws {
        let other = try TemporaryLibrary()
        defer { other.remove() }
        let access = LibraryAccess(catalog: store.catalog)
        let first = try access.add(folder: library.root)
        let second = try access.add(folder: other.root)
        try store.catalog.upsertPhotos(
            [photo("a/one.jpg"), photo("b/two.png", "png"), photo("c.heic", "heic", state: .unreadable)],
            inLibrary: first.id
        )
        let before = try store.catalog.photos(inLibrary: first.id)

        // Fermeture et réouverture de la base, comme un relancement.
        let reopened = try store.reopen()

        XCTAssertEqual(try reopened.libraries().map(\.id).sorted(), [first.id, second.id].sorted())
        XCTAssertEqual(try reopened.library(id: first.id), first)
        XCTAssertEqual(try reopened.photos(inLibrary: first.id), before)
        XCTAssertEqual(try reopened.photos(inLibrary: first.id).map(\.id), before.map(\.id))
        XCTAssertEqual(try reopened.photoCount(inLibrary: second.id), 0)
    }

    func testStoredBookmarkReopensTheFolderWithoutAnotherChoice() throws {
        let access = LibraryAccess(catalog: store.catalog)
        let added = try access.add(folder: library.root)
        XCTAssertFalse(added.bookmark.isEmpty)

        let reopened = try store.reopen()
        let stored = try XCTUnwrap(reopened.library(id: added.id))
        let session = try LibraryAccess(catalog: reopened).reopen(stored)

        let opened = try XCTUnwrap(session, "le signet conservé doit rouvrir le dossier")
        XCTAssertEqual(PathNormalization.canonicalPath(of: opened.url), stored.lastPath)
        XCTAssertEqual(try reopened.library(id: added.id)?.state, .online)
        opened.stop()
    }

    func testCatalogLivesOutsideThePhotoFolder() throws {
        let access = LibraryAccess(catalog: store.catalog)
        _ = try access.add(folder: library.root)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: library.root.path), [])
        XCTAssertFalse(store.catalog.databaseURL.path.hasPrefix(library.root.path))
    }

    func testInvalidRowsAreRefused() throws {
        let lib = try store.catalog.addOrUpdateLibrary(path: "/x", name: "x", bookmark: Data([1]), volumeUUID: nil)
        XCTAssertThrowsError(try store.catalog.upsertPhotos([photo("a.cr2", "cr2")], inLibrary: lib.id))
        XCTAssertThrowsError(try store.catalog.upsertPhotos([photo("/abs.jpg")], inLibrary: lib.id))
        XCTAssertThrowsError(try store.catalog.addOrUpdateLibrary(path: "/y", name: "", bookmark: Data([1]), volumeUUID: nil))
        XCTAssertThrowsError(try store.catalog.addOrUpdateLibrary(path: "/y", name: "y", bookmark: Data(), volumeUUID: nil))
    }

    func testOnlyTheSlicesTablesExist() throws {
        // Constitution, principe IV : une slice ne crée que ses tables. La slice 003
        // ajoute quatre tables `src_` (mots-clés lus), la slice 004 une seule table
        // `cull_collection` (collections intelligentes : une règle, jamais une photo) ; la slice 005
        // une seule table `cull_member` (appartenances des collections manuelles) ; la slice 008
        // trois tables, `src_file_obs`, `cull_relocation` et `cull_relocation_veto` (migration v7) ;
        // la slice 013 une table `ai_technical` (migration v8), lecture recalculable, pas une décision ;
        // la slice 080 une table `src_capture` (migration v24), jour de prise de vue lu, recalculable ; la slice 085
        // une table `src_location` (migration v25), position GPS lue, recalculable ; la slice 098 une table
        // `cull_keyword_known` (migration v27), mots-clés posés dans Culling, gardés après leur dernier retrait.
        let tables = try SQLiteInspector.tableNames(at: store.catalog.databaseURL)
        XCTAssertEqual(tables.filter { !$0.hasPrefix("sqlite_") && $0 != "grdb_migrations" }.sorted(),
                       ["ai_technical", "cull_capture_pair", "cull_catalog_meta", "cull_collection", "cull_decision", "cull_file_write", "cull_keyword", "cull_keyword_file", "cull_keyword_known", "cull_member", "cull_pick_sync", "cull_rating", "cull_rating_clear", "cull_rating_sync", "cull_relocation", "cull_relocation_veto", "src_asset", "src_capture", "src_file_obs", "src_file_rating", "src_keyword", "src_location", "src_meta", "src_person", "src_person_read", "src_root", "src_tag"])
    }
}
