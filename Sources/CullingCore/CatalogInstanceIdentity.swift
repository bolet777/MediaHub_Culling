import Foundation
import GRDB

extension Catalog {
    private static let instanceMetaKey = "catalog_instance_id"

    /// Identité stable de ce fichier `catalog.sqlite` (UUID créé une fois).
    public func catalogInstanceID() throws -> UUID {
        try pool.read { db in
            guard let raw = try String.fetchOne(
                db,
                sql: "SELECT value FROM cull_catalog_meta WHERE key = ?",
                arguments: [Self.instanceMetaKey]
            ), let uuid = UUID(uuidString: raw) else {
                throw SemanticIndexError.missingCatalogInstanceID
            }
            return uuid
        }
    }

    /// Dossier contenant `catalog.sqlite` (parent de `databaseURL`).
    public var catalogDirectory: URL {
        databaseURL.deletingLastPathComponent()
    }

    static func installCatalogInstanceMeta(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE IF NOT EXISTS cull_catalog_meta (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL CHECK (length(value) > 0)
            );
            """)
        let exists = try String.fetchOne(
            db, sql: "SELECT value FROM cull_catalog_meta WHERE key = ?",
            arguments: [instanceMetaKey]
        )
        if exists == nil {
            try db.execute(
                sql: "INSERT INTO cull_catalog_meta (key, value) VALUES (?, ?)",
                arguments: [instanceMetaKey, UUID().uuidString]
            )
        }
    }
}