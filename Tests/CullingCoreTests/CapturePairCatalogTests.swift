import CullingTestSupport
import XCTest
@testable import CullingCore

/// Migration `v19-dng-couple` depuis un schéma antérieur, dans un catalogue temporaire.
final class CapturePairCatalogTests: XCTestCase {
    func testMigrationFromThePreviousSchemaKeepsIdentityNotesAndSequence() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(3, inLibrary: library.id)
        let kept = photos[0]
        let dropped = photos[2]
        try store.catalog.setDecision(.keep, forPhoto: kept.id, at: Date(timeIntervalSince1970: 10))
        try store.catalog.setDecision(.reject, forPhoto: dropped.id, at: Date(timeIntervalSince1970: 11))
        try store.catalog.setRating(PhotoRating(4), forPhoto: kept.id)
        _ = try store.catalog.createAndAssociateKeyword(
            rawName: "Lieu", photoIDs: [kept.id], libraryID: library.id
        )
        _ = try store.catalog.createManualCollection(
            libraryID: library.id, name: "Tirage", addingPhotoID: kept.id
        )
        try store.catalog.removePhotos(
            inLibrary: library.id, notIn: Set(photos.filter { $0.id != dropped.id }.map(\.relativePath))
        )

        let sequenceBefore = try store.rawQuery("SELECT seq FROM sqlite_sequence WHERE name = 'src_asset'")
        let decisionsBefore = try store.rawQuery("SELECT asset_id, flag, lib_id, rel_path FROM cull_decision ORDER BY asset_id")
        let ratingsBefore = try store.rawQuery("SELECT asset_id, stars FROM cull_rating ORDER BY asset_id")
        let keywordsBefore = try store.rawQuery("SELECT asset_id, path_key FROM cull_keyword ORDER BY asset_id")
        let membersBefore = try store.rawQuery("SELECT asset_id, rel_path FROM cull_member ORDER BY asset_id")
        let assetsBefore = try store.rawQuery("SELECT id, rel_path, ext FROM src_asset ORDER BY id")
        XCTAssertEqual(sequenceBefore, [["3"]], "un identifiant supprimé ne fait pas reculer la séquence")
        XCTAssertFalse(assetsBefore.map(\.[0]).contains(String(dropped.id)))

        let seq = sequenceBefore[0][0]
        try store.rawExecute("""
            PRAGMA foreign_keys = OFF;
            BEGIN;
            CREATE TABLE src_asset_old (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                root_id INTEGER NOT NULL REFERENCES src_root(id) ON DELETE CASCADE,
                rel_path TEXT NOT NULL CHECK (length(rel_path) > 0 AND substr(rel_path, 1, 1) <> '/'),
                ext TEXT NOT NULL CHECK (ext IN ('jpg','jpeg','heic','heif','png','tif','tiff','gif','webp')),
                size INTEGER NOT NULL CHECK (size >= 0),
                mtime REAL NOT NULL,
                state TEXT NOT NULL CHECK (state IN ('present', 'unreadable', 'unavailable')),
                UNIQUE (root_id, rel_path)
            );
            INSERT INTO src_asset_old (id, root_id, rel_path, ext, size, mtime, state)
            SELECT id, root_id, rel_path, ext, size, mtime, state FROM src_asset;
            DROP TABLE src_asset;
            ALTER TABLE src_asset_old RENAME TO src_asset;
            CREATE INDEX src_asset_root_order ON src_asset(root_id, rel_path COLLATE NOCASE);
            DELETE FROM sqlite_sequence WHERE name IN ('src_asset', 'src_asset_old');
            INSERT INTO sqlite_sequence (name, seq) VALUES ('src_asset', \(seq));
            DROP TABLE cull_capture_pair;
            DELETE FROM grdb_migrations WHERE identifier = 'v19-dng-couple';
            COMMIT;
            PRAGMA foreign_keys = ON;
            """)
        XCTAssertEqual(
            try store.rawQuery("SELECT asset_id, flag FROM cull_decision ORDER BY asset_id"),
            decisionsBefore.map { [$0[0], $0[1]] },
            "le retour au schéma précédent ne perd pas les décisions"
        )

        _ = try store.reopen()
        XCTAssertEqual(
            try store.rawQuery("SELECT identifier FROM grdb_migrations ORDER BY identifier").map(\.[0]).last,
            "v9-src-root-hidden"
        )
        XCTAssertEqual(try store.rawQuery("SELECT seq FROM sqlite_sequence WHERE name = 'src_asset'"), sequenceBefore)
        XCTAssertEqual(try store.rawQuery("SELECT id, rel_path, ext FROM src_asset ORDER BY id"), assetsBefore)
        XCTAssertEqual(
            try store.rawQuery("SELECT asset_id, flag, lib_id, rel_path FROM cull_decision ORDER BY asset_id"),
            decisionsBefore
        )
        XCTAssertEqual(try store.rawQuery("SELECT asset_id, stars FROM cull_rating ORDER BY asset_id"), ratingsBefore)
        XCTAssertEqual(try store.rawQuery("SELECT asset_id, path_key FROM cull_keyword ORDER BY asset_id"), keywordsBefore)
        XCTAssertEqual(try store.rawQuery("SELECT asset_id, rel_path FROM cull_member ORDER BY asset_id"), membersBefore)
        XCTAssertEqual(try store.rawQuery("PRAGMA foreign_key_check"), [])

        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "p/nouveau.dng", fileExtension: "dng", byteSize: 4,
                modifiedAt: Date(timeIntervalSince1970: 20), state: .unreadable
            ),
        ], inLibrary: library.id)
        let created = try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first { $0.fileExtension == "dng" })
        XCTAssertNotEqual(created.id, dropped.id, "l'identifiant supprimé n'est pas réattribué")
        XCTAssertGreaterThan(created.id, Int64(seq) ?? 0)

        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: "p/a.jpg", fileExtension: "jpg", byteSize: 4,
                modifiedAt: Date(timeIntervalSince1970: 20), state: .present
            ),
            DiscoveredPhoto(
                relativePath: "p/a.dng", fileExtension: "dng", byteSize: 4,
                modifiedAt: Date(timeIntervalSince1970: 21), state: .unreadable
            ),
        ], inLibrary: library.id)
        let pairPhotos = try store.catalog.photos(inLibrary: library.id).filter { $0.fileName.hasPrefix("a.") }
        let jpeg = try XCTUnwrap(pairPhotos.first { $0.fileExtension == "jpg" })
        let dng = try XCTUnwrap(pairPhotos.first { $0.fileExtension == "dng" })
        try store.catalog.setDecision(.maybe, forPhoto: jpeg.id)
        try store.catalog.setDecision(.keep, forPhoto: dng.id)
        try store.catalog.syncCapturePairs(inLibrary: library.id)
        XCTAssertEqual(try store.catalog.capturePairs(inLibrary: library.id).count, 1)

        XCTAssertThrowsError(try store.rawExecute("""
            INSERT INTO cull_capture_pair (library_id, folder_key, stem_key, jpeg_asset_id, dng_asset_id, separated)
            VALUES (\(library.id), 'p', 'a', \(jpeg.id), \(dng.id), 0)
            """))

        try store.catalog.removePhotos(inLibrary: library.id, notIn: Set(
            try store.catalog.photos(inLibrary: library.id).filter { $0.id != jpeg.id }.map(\.relativePath)
        ))
        let afterDelete = try XCTUnwrap(try store.catalog.capturePairs(inLibrary: library.id).first)
        XCTAssertNil(afterDelete.jpegAssetID)
        XCTAssertEqual(afterDelete.dngAssetID, dng.id)
        XCTAssertNotNil(try store.catalog.photo(id: dng.id))
        XCTAssertEqual(
            try store.rawQuery("SELECT flag FROM cull_decision WHERE asset_id = \(dng.id)"),
            [["keep"]]
        )
        XCTAssertEqual(
            try store.rawQuery("SELECT flag FROM cull_decision WHERE asset_id = \(jpeg.id)"),
            [["maybe"]],
            "la décision du JPEG supprimé reste, sans se rattacher au DNG"
        )
    }

    func testSeparatedStaysSetAndValuesAreNotCopied() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary()
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(relativePath: "p/a.jpg", fileExtension: "jpg", byteSize: 1, modifiedAt: Date(), state: .present),
            DiscoveredPhoto(relativePath: "p/a.dng", fileExtension: "dng", byteSize: 1, modifiedAt: Date(), state: .unreadable),
        ], inLibrary: library.id)
        let photos = try store.catalog.photos(inLibrary: library.id)
        let jpeg = try XCTUnwrap(photos.first { $0.fileExtension == "jpg" })
        let dng = try XCTUnwrap(photos.first { $0.fileExtension == "dng" })
        try store.catalog.setRating(PhotoRating(2), forPhoto: jpeg.id)
        try store.catalog.setRating(PhotoRating(5), forPhoto: dng.id)
        try store.catalog.syncCapturePairs(inLibrary: library.id)
        let pair = try XCTUnwrap(try store.catalog.capturePairs(inLibrary: library.id).first)
        XCTAssertTrue(try store.catalog.setCapturePairSeparated(
            true, libraryID: library.id, folderKey: pair.folderKey, stemKey: pair.stemKey
        ))
        try store.catalog.syncCapturePairs(inLibrary: library.id, facts: [
            jpeg.id: CaptureFacts(serial: "A"), dng.id: CaptureFacts(serial: "A"),
        ])
        let again = try XCTUnwrap(try store.catalog.capturePairs(inLibrary: library.id).first)
        XCTAssertTrue(again.separated)
        XCTAssertEqual(again.jpegAssetID, jpeg.id)
        XCTAssertEqual(again.dngAssetID, dng.id)
        XCTAssertEqual(try store.rawQuery("SELECT asset_id, stars FROM cull_rating ORDER BY asset_id"), [
            [String(jpeg.id), "2"], [String(dng.id), "5"],
        ])
        XCTAssertFalse(try store.catalog.setCapturePairSeparated(
            false, libraryID: library.id, folderKey: pair.folderKey, stemKey: "absent"
        ))
    }
}
