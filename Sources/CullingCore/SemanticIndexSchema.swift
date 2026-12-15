import Foundation
import GRDB

/// Schéma de l'index sémantique : configuration des pools, migrations `ai-v1` à `ai-v5`, identité du fichier
/// (`ai_meta.catalog_instance_id`). Interne au module ; aucune migration n'y est ajoutée par la slice 068.
enum SemanticIndexSchema {
    /// `busyMode` global aux pools sémantiques : attente GRDB (secondes) sur `SQLITE_BUSY` uniquement
    /// pendant I/O fichier index (pas pendant encodage modèle, pas sur `catalog.sqlite`).
    static func makeDatabaseConfiguration() -> Configuration {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        configuration.busyMode = .timeout(5)
        return configuration
    }

    static func openDatabasePool(path: String, configuration: Configuration) throws -> DatabasePool {
        if let hook = SemanticIndex.testingDatabasePoolOpener {
            return try hook(path, configuration)
        }
        return try DatabasePool(path: path, configuration: configuration)
    }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("ai-v1-embedding") { db in
            try db.execute(sql: """
                CREATE TABLE ai_meta (
                    key TEXT PRIMARY KEY,
                    value TEXT NOT NULL
                );
                INSERT INTO ai_meta (key, value) VALUES ('schema_version', '1');

                CREATE TABLE ai_vector_space (
                    id TEXT PRIMARY KEY,
                    model_revision TEXT NOT NULL,
                    preprocess_recipe TEXT NOT NULL,
                    tokenizer_revision TEXT NOT NULL,
                    weight_precision TEXT NOT NULL,
                    dimension INTEGER NOT NULL,
                    normalization TEXT NOT NULL,
                    schema_version INTEGER NOT NULL,
                    model_bundle_fingerprint TEXT NOT NULL
                );

                CREATE TABLE ai_embedding (
                    asset_id INTEGER NOT NULL,
                    vector_space_id TEXT NOT NULL REFERENCES ai_vector_space(id),
                    state TEXT NOT NULL CHECK (state IN (
                        'pending', 'inProgress', 'valid', 'stale', 'failed', 'unsupported'
                    )),
                    byte_size INTEGER NOT NULL,
                    content_mtime REAL NOT NULL,
                    vector BLOB CHECK (
                        (state = 'valid' AND vector IS NOT NULL AND length(vector) > 0)
                        OR (state != 'valid')
                    ),
                    failure_reason TEXT,
                    attempt_count INTEGER NOT NULL DEFAULT 0,
                    updated_at REAL NOT NULL,
                    PRIMARY KEY (asset_id, vector_space_id)
                );
                CREATE INDEX ai_embedding_state ON ai_embedding(vector_space_id, state);
                """)
        }
        migrator.registerMigration("ai-v2-source-binding") { db in
            try db.execute(sql: """
                ALTER TABLE ai_embedding ADD COLUMN library_id INTEGER NOT NULL DEFAULT 0;
                ALTER TABLE ai_embedding ADD COLUMN rel_path TEXT NOT NULL DEFAULT '';
                """)
        }
        migrator.registerMigration("ai-v3-encoding-seq") { db in
            try db.execute(sql: """
                ALTER TABLE ai_embedding ADD COLUMN encoding_seq INTEGER NOT NULL DEFAULT 0;
                """)
        }
        migrator.registerMigration("ai-v4-space-encoding-epoch") { db in
            try db.execute(sql: """
                ALTER TABLE ai_vector_space ADD COLUMN encoding_epoch INTEGER NOT NULL DEFAULT 0;
                """)
        }
        migrator.registerMigration("ai-v5-encoding-session") { db in
            try db.execute(sql: """
                ALTER TABLE ai_embedding ADD COLUMN encoding_session_id TEXT;
                """)
        }
        return migrator
    }

    static func assertCatalogInstanceID(_ expected: UUID, in db: Database) throws {
        let key = "catalog_instance_id"
        if let raw = try String.fetchOne(db, sql: "SELECT value FROM ai_meta WHERE key = ?", arguments: [key]),
           let found = UUID(uuidString: raw) {
            guard found == expected else { throw SemanticIndexError.catalogInstanceMismatch }
            return
        }
        try db.execute(
            sql: "INSERT INTO ai_meta (key, value) VALUES (?, ?)",
            arguments: [key, expected.uuidString]
        )
    }

    static func readStoredCatalogInstanceID(at url: URL) throws -> UUID? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let configuration = makeDatabaseConfiguration()
        let pool = try openDatabasePool(path: url.path, configuration: configuration)
        defer { try? pool.close() }
        return try pool.read { db in
            guard try db.tableExists("ai_meta") else { return nil }
            guard let raw = try String.fetchOne(
                db, sql: "SELECT value FROM ai_meta WHERE key = ?", arguments: ["catalog_instance_id"]
            ) else { return nil }
            return UUID(uuidString: raw)
        }
    }
}
