import CullingTestSupport
import XCTest
@testable import CullingCore

/// Slice 075 : migration `v22-no-sidecar-storage` depuis un catalogue d'avant 075, dans un catalogue temporaire.
/// La photo encore liée à un `.xmp` perd ses valeurs lues et devient « à lire » ; l'autre ne change pas ;
/// les familles `cull_` ne bougent pas, sauf un ancien motif d'échec « sidecar » devenu `externalChange`.
final class NoSidecarStorageMigrationTests: XCTestCase {
    private var store: TestCatalog!
    private var library: Bibliotheque!
    private var photos: [Photo] = []

    override func setUpWithError() throws {
        store = try TestCatalog()
        library = try store.addLibrary()
        photos = try store.insertPhotos(2, inLibrary: library.id)
    }

    override func tearDown() {
        store.remove()
    }

    private func columns(_ table: String) throws -> [String] {
        try store.rawQuery("SELECT name FROM pragma_table_info('\(table)') ORDER BY cid").map(\.[0])
    }

    /// Remet les tables `src_` concernées dans leur forme d'avant 075, avec une photo liée à un `.xmp` (`withXMP`)
    /// et une photo qui ne l'est pas (`plain`), puis retire la migration du journal.
    private func installPre075State() throws {
        let withXMP = photos[0], plain = photos[1]
        func meta(_ photo: Photo, _ source: String) -> String {
            "(\(photo.id), \(photo.byteSize), \(photo.modifiedAt.timeIntervalSince1970), 'read', '\(source)', 0, 0, 100)"
        }
        try store.rawExecute("""
            PRAGMA foreign_keys = OFF;
            BEGIN;
            DROP TABLE IF EXISTS src_sidecar;
            DROP TABLE src_keyword;
            DROP TABLE src_tag;
            DROP TABLE src_person;
            DROP TABLE src_file_rating;
            DELETE FROM src_meta;
            DELETE FROM src_person_read;
            CREATE TABLE src_sidecar (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                rel_path TEXT NOT NULL CHECK (length(rel_path) > 0 AND substr(rel_path, 1, 1) <> '/'),
                naming TEXT NOT NULL CHECK (naming IN ('full', 'basename')),
                size INTEGER NOT NULL CHECK (size >= 0),
                mtime REAL NOT NULL,
                state TEXT NOT NULL CHECK (state IN ('ok', 'unreadable', 'ambiguous', 'superseded')),
                PRIMARY KEY (asset_id, rel_path)
            );
            CREATE TABLE src_keyword (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                container TEXT NOT NULL CHECK (container IN ('image', 'sidecar')),
                field TEXT NOT NULL CHECK (field IN (
                    'dc:subject', 'lr:hierarchicalSubject', 'digiKam:TagsList',
                    'MicrosoftPhoto:LastKeywordXMP', 'iptc:Keywords')),
                ord INTEGER NOT NULL CHECK (ord >= 0),
                raw_value TEXT NOT NULL,
                PRIMARY KEY (asset_id, container, field, ord)
            );
            CREATE TABLE src_tag (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                path_key TEXT NOT NULL CHECK (length(path_key) > 0),
                display_path TEXT NOT NULL CHECK (length(display_path) > 0),
                depth INTEGER NOT NULL CHECK (depth >= 1),
                assigned INTEGER NOT NULL CHECK (assigned IN (0, 1)),
                in_image INTEGER NOT NULL CHECK (in_image IN (0, 1)),
                in_sidecar INTEGER NOT NULL CHECK (in_sidecar IN (0, 1)),
                CHECK (in_image + in_sidecar >= 1),
                PRIMARY KEY (asset_id, path_key)
            );
            CREATE INDEX src_tag_by_key ON src_tag(path_key, asset_id);
            CREATE TABLE src_person (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                container TEXT NOT NULL CHECK (container IN ('image', 'sidecar')),
                schema TEXT NOT NULL CHECK (schema IN ('mwg', 'mp', 'iptc')),
                ord INTEGER NOT NULL CHECK (ord >= 0),
                name_key TEXT NOT NULL CHECK (length(name_key) > 0),
                display_name TEXT NOT NULL CHECK (length(display_name) > 0),
                region TEXT NOT NULL CHECK (region IN ('valid', 'invalid', 'none')),
                CHECK (schema <> 'iptc' OR region = 'none'),
                PRIMARY KEY (asset_id, container, schema, ord)
            );
            CREATE INDEX src_person_by_key ON src_person(name_key, asset_id);
            CREATE TABLE src_file_rating (
                asset_id INTEGER PRIMARY KEY,
                image_token TEXT NOT NULL,
                image_failed INTEGER NOT NULL CHECK (image_failed IN (0, 1)),
                sidecar_token TEXT,
                sidecar_failed INTEGER NOT NULL CHECK (sidecar_failed IN (0, 1)),
                read_at REAL NOT NULL
            );
            INSERT INTO src_meta VALUES \(meta(withXMP, "both")), \(meta(plain, "image"));
            INSERT INTO src_sidecar VALUES (\(withXMP.id), 'a.jpg.xmp', 'full', 10, 1, 'ok');
            INSERT INTO src_keyword VALUES
                (\(withXMP.id), 'image', 'dc:subject', 0, 'Image'),
                (\(withXMP.id), 'sidecar', 'dc:subject', 0, 'Annexe'),
                (\(plain.id), 'image', 'dc:subject', 0, 'Garde');
            INSERT INTO src_tag VALUES
                (\(withXMP.id), 'image', 'Image', 1, 1, 1, 0),
                (\(withXMP.id), 'annexe', 'Annexe', 1, 1, 0, 1),
                (\(plain.id), 'garde', 'Garde', 1, 1, 1, 0);
            INSERT INTO src_person VALUES
                (\(withXMP.id), 'sidecar', 'iptc', 0, 'sophie', 'Sophie', 'none'),
                (\(plain.id), 'image', 'iptc', 0, 'camille', 'Camille', 'none');
            INSERT INTO src_person_read VALUES (\(withXMP.id), 0, 0, 0, 0, 100), (\(plain.id), 0, 0, 0, 0, 100);
            INSERT INTO src_file_rating VALUES (\(withXMP.id), 'stars:2', 0, 'stars:5', 0, 100), (\(plain.id), 'absent', 0, NULL, 0, 100);
            DELETE FROM grdb_migrations WHERE identifier = 'v22-no-sidecar-storage';
            COMMIT;
            PRAGMA foreign_keys = ON;
            """)
    }

    func testTheMigrationRemovesTheXMPStorageAndRereadsOnlyThePhotoThatStillHadOne() throws {
        let withXMP = photos[0], plain = photos[1]
        try store.catalog.setDecision(.keep, forPhoto: withXMP.id, at: Date(timeIntervalSince1970: 10))
        try store.catalog.setRating(PhotoRating(4), forPhoto: withXMP.id)
        _ = try store.catalog.createAndAssociateKeyword(rawName: "Choisi", photoIDs: [withXMP.id], libraryID: library.id)
        try store.rawExecute("""
            UPDATE cull_keyword SET relation = 'failed', failure_reason = 'sidecarChanged' WHERE asset_id = \(withXMP.id)
            """)
        try installPre075State()
        let cullTables = ["cull_decision", "cull_rating", "cull_member", "cull_collection"]
        let cullBefore = try cullTables.map { try store.rawQuery("SELECT * FROM \($0) ORDER BY 1") }

        let catalog = try store.reopen()

        // Plus aucune trace de stockage `.xmp`.
        XCTAssertEqual(try store.rawQuery("SELECT name FROM sqlite_master WHERE name = 'src_sidecar'"), [])
        XCTAssertEqual(try columns("src_keyword"), ["asset_id", "field", "ord", "raw_value"])
        XCTAssertEqual(try columns("src_person"), ["asset_id", "schema", "ord", "name_key", "display_name", "region"])
        XCTAssertEqual(try columns("src_tag"), ["asset_id", "path_key", "display_path", "depth", "assigned"])
        XCTAssertEqual(try columns("src_file_rating"), ["asset_id", "image_token", "image_failed", "read_at"])
        XCTAssertEqual(
            try store.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index' AND name IN ('src_tag_by_key', 'src_person_by_key') ORDER BY name"),
            [["src_person_by_key"], ["src_tag_by_key"]]
        )

        // La photo liée à un `.xmp` perd ses valeurs lues et devient à lire ; l'autre ne change pas.
        for table in ["src_meta", "src_keyword", "src_tag", "src_person", "src_person_read"] {
            XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM \(table) WHERE asset_id = \(withXMP.id)"), [["0"]], table)
            XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM \(table) WHERE asset_id = \(plain.id)"), [["1"]], table)
        }
        XCTAssertEqual(try store.rawQuery("SELECT raw_value FROM src_keyword WHERE asset_id = \(plain.id)"), [["Garde"]])
        XCTAssertEqual(try store.rawQuery("SELECT display_name FROM src_person WHERE asset_id = \(plain.id)"), [["Camille"]])
        XCTAssertEqual(
            try store.rawQuery("SELECT asset_id, image_token FROM src_file_rating ORDER BY asset_id"),
            [["\(withXMP.id)", "stars:2"], ["\(plain.id)", "absent"]],
            "la note de l'image reste ; celle du fichier annexe disparaît avec sa colonne"
        )
        // Slice 080 (v24) : aucune photo n'a encore de date lue, donc la photo ordinaire est aussi à relire, une fois.
        XCTAssertEqual(Set(try catalog.photosNeedingKeywordRead(inLibrary: library.id).map(\.id)), [withXMP.id, plain.id])

        // Les familles `cull_` ne bougent pas ; l'ancien motif « sidecar » devient « fichier changé ».
        XCTAssertEqual(try cullTables.map { try store.rawQuery("SELECT * FROM \($0) ORDER BY 1") }, cullBefore)
        XCTAssertEqual(
            try store.rawQuery("SELECT path_key, relation, failure_reason FROM cull_keyword"),
            [["choisi", "failed", "externalChange"]]
        )
        XCTAssertEqual(try store.rawQuery("PRAGMA foreign_key_check"), [])
        XCTAssertEqual(
            try store.rawQuery("SELECT identifier FROM grdb_migrations ORDER BY identifier").map(\.[0]).last,
            "v9-src-root-hidden"
        )
    }
}
