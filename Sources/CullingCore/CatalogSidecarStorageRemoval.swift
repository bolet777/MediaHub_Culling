import GRDB

extension Catalog {
    // MARK: - Migration v22 (slice 075)

    /// Retire le stockage des fichiers `.xmp`, que Culling ne lit plus depuis la slice 074.
    ///
    /// 1. Les photos encore liées à un `.xmp` perdent leurs valeurs lues (`src_meta`, `src_keyword`, `src_tag`,
    ///    `src_person`, `src_person_read`) : la lecture suivante les relit, comme une photo jamais lue. Leur note
    ///    de fichier (`src_file_rating`) et les familles `cull_` restent.
    /// 2. `src_sidecar` est supprimée ; `src_keyword`, `src_person`, `src_tag` et `src_file_rating` sont recréées
    ///    sans leurs colonnes `.xmp` (SQLite ne retire pas une colonne prise dans une contrainte ou une clé).
    /// 3. Un ancien motif d'échec d'écriture de mot-clé « sidecar » devient `externalChange`.
    ///
    /// Ne lit ni n'écrit aucun fichier de photo.
    static func removeSidecarStorage(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TEMP TABLE xmp_bound AS
                SELECT asset_id FROM src_sidecar
                UNION SELECT asset_id FROM src_keyword WHERE container = 'sidecar'
                UNION SELECT asset_id FROM src_person WHERE container = 'sidecar'
                UNION SELECT asset_id FROM src_tag WHERE in_sidecar = 1;
            DELETE FROM src_meta WHERE asset_id IN (SELECT asset_id FROM xmp_bound);
            DELETE FROM src_keyword WHERE asset_id IN (SELECT asset_id FROM xmp_bound);
            DELETE FROM src_tag WHERE asset_id IN (SELECT asset_id FROM xmp_bound);
            DELETE FROM src_person WHERE asset_id IN (SELECT asset_id FROM xmp_bound);
            DELETE FROM src_person_read WHERE asset_id IN (SELECT asset_id FROM xmp_bound);
            DROP TABLE xmp_bound;
            DROP TABLE src_sidecar;

            CREATE TABLE src_keyword_new (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                field TEXT NOT NULL CHECK (field IN (
                    'dc:subject', 'lr:hierarchicalSubject', 'digiKam:TagsList',
                    'MicrosoftPhoto:LastKeywordXMP', 'iptc:Keywords')),
                ord INTEGER NOT NULL CHECK (ord >= 0),
                raw_value TEXT NOT NULL,
                PRIMARY KEY (asset_id, field, ord)
            );
            INSERT INTO src_keyword_new (asset_id, field, ord, raw_value)
                SELECT asset_id, field, ord, raw_value FROM src_keyword WHERE container = 'image';
            DROP TABLE src_keyword;
            ALTER TABLE src_keyword_new RENAME TO src_keyword;

            CREATE TABLE src_person_new (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                schema TEXT NOT NULL CHECK (schema IN ('mwg', 'mp', 'iptc')),
                ord INTEGER NOT NULL CHECK (ord >= 0),
                name_key TEXT NOT NULL CHECK (length(name_key) > 0),
                display_name TEXT NOT NULL CHECK (length(display_name) > 0),
                region TEXT NOT NULL CHECK (region IN ('valid', 'invalid', 'none')),
                CHECK (schema <> 'iptc' OR region = 'none'),
                PRIMARY KEY (asset_id, schema, ord)
            );
            INSERT INTO src_person_new (asset_id, schema, ord, name_key, display_name, region)
                SELECT asset_id, schema, ord, name_key, display_name, region FROM src_person WHERE container = 'image';
            DROP TABLE src_person;
            ALTER TABLE src_person_new RENAME TO src_person;
            CREATE INDEX src_person_by_key ON src_person(name_key, asset_id);

            CREATE TABLE src_tag_new (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                path_key TEXT NOT NULL CHECK (length(path_key) > 0),
                display_path TEXT NOT NULL CHECK (length(display_path) > 0),
                depth INTEGER NOT NULL CHECK (depth >= 1),
                assigned INTEGER NOT NULL CHECK (assigned IN (0, 1)),
                PRIMARY KEY (asset_id, path_key)
            );
            INSERT INTO src_tag_new (asset_id, path_key, display_path, depth, assigned)
                SELECT asset_id, path_key, display_path, depth, assigned FROM src_tag WHERE in_image = 1;
            DROP TABLE src_tag;
            ALTER TABLE src_tag_new RENAME TO src_tag;
            CREATE INDEX src_tag_by_key ON src_tag(path_key, asset_id);

            CREATE TABLE src_file_rating_new (
                asset_id INTEGER PRIMARY KEY,
                image_token TEXT NOT NULL,
                image_failed INTEGER NOT NULL CHECK (image_failed IN (0, 1)),
                read_at REAL NOT NULL
            );
            INSERT INTO src_file_rating_new (asset_id, image_token, image_failed, read_at)
                SELECT asset_id, image_token, image_failed, read_at FROM src_file_rating;
            DROP TABLE src_file_rating;
            ALTER TABLE src_file_rating_new RENAME TO src_file_rating;

            UPDATE cull_keyword SET failure_reason = 'externalChange'
                WHERE failure_reason IN ('sidecarChanged', 'sidecar');
            """)
    }
}
