import CullingCore
import CullingTestSupport
import XCTest

final class FileWriteCatalogTests: XCTestCase {
    func testMigrationAddsTheWriteTableAndLeavesTheReadBookmarkApart() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let columns = try store.rawQuery("PRAGMA table_info(cull_file_write)").map { $0[1] }
        for name in ["asset_id", "kind", "failure_reason", "stars", "requested_clear", "backup_name", "written_sha256", "temp_name", "intent", "size", "mtime_ns", "content_sha256", "updated_at"] {
            XCTAssertTrue(columns.contains(name), name)
        }
        let root = try store.rawQuery("PRAGMA table_info(src_root)").map { $0[1] }
        XCTAssertTrue(root.contains("bookmark"))
        XCTAssertTrue(root.contains("write_bookmark"))

        let folder = try TemporaryLibrary(prefix: "culling-write-rights")
        defer { folder.remove() }
        let access = LibraryAccess(catalog: store.catalog, folders: SystemFolderAccess())
        let library = try access.add(folder: folder.root)
        let readBookmark = library.bookmark
        let writeBookmark = try XCTUnwrap(library.writeBookmark)
        XCTAssertNotEqual(writeBookmark, readBookmark)
        XCTAssertNil(library.notesWriteEnabled)
        XCTAssertNil(library.decisionsWriteEnabled)
        XCTAssertThrowsError(try LibraryAccess(catalog: store.catalog, folders: ReadOnlyFakeFolders()).grantWrite(for: library, folder: folder.root)) {
            XCTAssertEqual($0 as? CatalogError, .writeGrantMismatch)
        }
        XCTAssertEqual(try store.catalog.library(id: library.id)?.writeBookmark, writeBookmark)
        XCTAssertEqual(try store.catalog.library(id: library.id)?.bookmark, readBookmark)
        XCTAssertNil(try store.catalog.library(id: library.id)?.notesWriteEnabled)
        XCTAssertNil(try store.catalog.library(id: library.id)?.decisionsWriteEnabled)

        let grant = Data("ecriture".utf8)
        try store.catalog.updateWriteBookmark(grant, forLibrary: library.id)
        let updated = try XCTUnwrap(store.catalog.library(id: library.id))
        XCTAssertEqual(updated.bookmark, readBookmark)
        XCTAssertEqual(updated.writeBookmark, grant)
        XCTAssertTrue(BookmarkAccess.readOnly.creationOptions.contains(.securityScopeAllowOnlyReadAccess))
        XCTAssertFalse(BookmarkAccess.write.creationOptions.contains(.securityScopeAllowOnlyReadAccess))
        XCTAssertEqual(BookmarkAccess.write.creationOptions, [.withSecurityScope])
    }
}

private struct ReadOnlyFakeFolders: FolderAccessing {
    func makeGrant(for url: URL) throws -> BookmarkGrant {
        BookmarkGrant(bookmark: Data("lecture".utf8), volumeUUID: nil, canonicalPath: url.path, name: "faux")
    }

    func open(_ library: Bibliotheque) -> FolderAccessOutcome { .unavailable(.inaccessible) }
}
