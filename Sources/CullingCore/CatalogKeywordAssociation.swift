import Foundation
import GRDB

public struct KeywordAssociationOutcome: Equatable, Sendable {
    public var pathKey: String
    public var displayPath: String
    public var associated: [Int64]
    /// Photos qui n'avaient pas encore cette association : ce qu'un « Annuler » retire. Sous-ensemble d'`associated`.
    public var inserted: [Int64] = []
    public var missing: [Int64]
    public var created: Bool
}

public enum KeywordAssociationError: Error, Equatable {
    case wrongLibrary
    case emptyName
}

extension Catalog {
    public func setKeywordsWriteEnabled(_ enabled: Bool, forLibrary id: Int64) throws {
        try pool.write { db in
            guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_root WHERE id = ?", arguments: [id]) != nil
            else { throw CatalogError.libraryNotFound }
            try db.execute(
                sql: "UPDATE src_root SET keywords_write_enabled = ? WHERE id = ?",
                arguments: [enabled ? 1 : 0, id]
            )
        }
    }

    /// Associe un mot-clé déjà connu. Une seconde fois ne change pas `added_at`.
    /// `specs/036-mots-cles-inspecteur/data-model.md` : `AssociationCulling.asset_id`, `path_key`, `display_path`, `added_at`.
    public func associateKeyword(
        pathKey: String, displayPath: String, photoIDs: [Int64], libraryID: Int64, at date: Date = Date()
    ) throws -> KeywordAssociationOutcome {
        guard !pathKey.isEmpty, !displayPath.isEmpty else { throw KeywordAssociationError.emptyName }
        return try writeAssociations(
            pathKey: pathKey, displayPath: displayPath, photoIDs: photoIDs,
            libraryID: libraryID, created: false, at: date
        )
    }

    /// Crée le nom nettoyé s'il n'existe pas, sinon réutilise l'orthographe déjà enregistrée.
    public func createAndAssociateKeyword(
        rawName: String, photoIDs: [Int64], libraryID: Int64, at date: Date = Date()
    ) throws -> KeywordAssociationOutcome {
        let name = NomSaisi(rawName)
        guard !name.cleaned.isEmpty else { throw KeywordAssociationError.emptyName }
        return try pool.write { db in
            let existing = try Self.storedKeyword(pathKey: name.comparisonKey, libraryID: libraryID, db: db)
            let pathKey = existing?.pathKey ?? name.comparisonKey
            let display = existing?.displayPath ?? name.cleaned
            return try Self.insertAssociations(
                pathKey: pathKey, displayPath: display, photoIDs: photoIDs, libraryID: libraryID,
                created: existing == nil, at: date, db: db
            )
        }
    }

    public func assignedFileKeywordKeys(forPhoto photoID: Int64) throws -> [String] {
        try pool.read { db in
            try String.fetchAll(
                db, sql: "SELECT path_key FROM src_tag WHERE asset_id = ? AND assigned = 1",
                arguments: [photoID]
            )
        }
    }

    public func rawKeywordValues(forPhoto photoID: Int64) throws -> [String] {
        try pool.read { db in
            try String.fetchAll(
                db, sql: "SELECT raw_value FROM src_keyword WHERE asset_id = ? ORDER BY ord",
                arguments: [photoID]
            )
        }
    }

    /// Associations encore locales ou en attente, pour la bibliothèque. L'activation les reprend.
    public func keywordsAwaitingFileWrite(inLibrary libraryID: Int64) throws -> [(photoID: Int64, pathKey: String, displayPath: String)] {
        try pool.read { db in
            try Row.fetchAll(db, sql: """
                SELECT k.asset_id, k.path_key, k.display_path
                FROM cull_keyword k
                JOIN src_asset a ON a.id = k.asset_id
                WHERE a.root_id = ? AND k.relation IN ('local', 'pending')
                ORDER BY k.asset_id, k.path_key
                """, arguments: [libraryID]).map { row in
                (photoID: row["asset_id"], pathKey: row["path_key"], displayPath: row["display_path"])
            }
        }
    }

    public func keywordAssociations(forPhoto photoID: Int64) throws -> [(pathKey: String, displayPath: String, relation: String)] {
        try pool.read { db in
            try Row.fetchAll(db, sql: """
                SELECT path_key, display_path, relation FROM cull_keyword
                WHERE asset_id = ? ORDER BY path_key
                """, arguments: [photoID]).map { row in
                (pathKey: row["path_key"], displayPath: row["display_path"], relation: row["relation"])
            }
        }
    }

    public func keywordFileAgreement(forPhoto photoID: Int64) throws -> (pathKeys: [String], writtenKeys: [String]) {
        try pool.read { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT path_keys, written_keys FROM cull_keyword_file WHERE asset_id = ?",
                arguments: [photoID]
            ) else { return ([], []) }
            let paths: String = row["path_keys"]
            let written: String = row["written_keys"]
            return (Self.splitKeys(paths), Self.splitKeys(written))
        }
    }

    public func keywordStoredFailureReason(photoID: Int64, pathKey: String) throws -> String? {
        try pool.read { db in
            try String.fetchOne(
                db,
                sql: "SELECT failure_reason FROM cull_keyword WHERE asset_id = ? AND path_key = ?",
                arguments: [photoID, pathKey]
            )
        }
    }

    public func setKeywordRelation(
        pathKey: String, photoID: Int64, relation: SuiviRelation, failureReason: String?
    ) throws {
        let reason = relation == .failed ? (failureReason ?? "verificationFailed") : nil
        try pool.write { db in
            try db.execute(sql: """
                UPDATE cull_keyword SET relation = ?, failure_reason = ?
                WHERE asset_id = ? AND path_key = ?
                """, arguments: [relation.rawValue, reason, photoID, pathKey])
        }
    }

    public func setKeywordFileAgreement(photoID: Int64, pathKeys: [String], writtenKeys: [String]) throws {
        try pool.write { db in
            try db.execute(sql: """
                INSERT INTO cull_keyword_file (asset_id, path_keys, written_keys)
                VALUES (?, ?, ?)
                ON CONFLICT(asset_id) DO UPDATE SET
                    path_keys = excluded.path_keys,
                    written_keys = excluded.written_keys
                """, arguments: [photoID, Self.joinKeys(pathKeys), Self.joinKeys(writtenKeys)])
        }
    }

    private func writeAssociations(
        pathKey: String, displayPath: String, photoIDs: [Int64], libraryID: Int64, created: Bool, at date: Date
    ) throws -> KeywordAssociationOutcome {
        try pool.write { db in
            try Self.insertAssociations(
                pathKey: pathKey, displayPath: displayPath, photoIDs: photoIDs,
                libraryID: libraryID, created: created, at: date, db: db
            )
        }
    }

    private static func insertAssociations(
        pathKey: String, displayPath: String, photoIDs: [Int64], libraryID: Int64,
        created: Bool, at date: Date, db: Database
    ) throws -> KeywordAssociationOutcome {
        var associated: [Int64] = []
        var inserted: [Int64] = []
        var missing: [Int64] = []
        var seen = Set<Int64>()
        for id in photoIDs where seen.insert(id).inserted {
            guard let root = try Int64.fetchOne(
                db, sql: "SELECT root_id FROM src_asset WHERE id = ?", arguments: [id]
            ) else {
                missing.append(id)
                continue
            }
            guard root == libraryID else { throw KeywordAssociationError.wrongLibrary }
            try db.execute(sql: """
                INSERT OR IGNORE INTO cull_keyword (asset_id, path_key, display_path, added_at, relation, failure_reason)
                VALUES (?, ?, ?, ?, 'local', NULL)
                """, arguments: [id, pathKey, displayPath, date.timeIntervalSince1970])
            if db.changesCount > 0 { inserted.append(id) }
            associated.append(id)
        }
        if !associated.isEmpty {
            try Self.rememberKnownKeyword(pathKey: pathKey, displayPath: displayPath, libraryID: libraryID, db: db)
        }
        return KeywordAssociationOutcome(
            pathKey: pathKey, displayPath: displayPath, associated: associated, inserted: inserted,
            missing: missing, created: created
        )
    }

    private static func storedKeyword(
        pathKey: String, libraryID: Int64, db: Database
    ) throws -> (pathKey: String, displayPath: String)? {
        if let row = try Row.fetchOne(db, sql: """
            SELECT t.path_key AS key, t.display_path AS display
            FROM src_tag t JOIN src_asset a ON a.id = t.asset_id
            WHERE a.root_id = ? AND t.path_key = ?
            ORDER BY t.display_path LIMIT 1
            """, arguments: [libraryID, pathKey]) {
            return (row["key"], row["display"])
        }
        if let row = try Row.fetchOne(db, sql: """
            SELECT k.path_key AS key, k.display_path AS display
            FROM cull_keyword k JOIN src_asset a ON a.id = k.asset_id
            WHERE a.root_id = ? AND k.path_key = ?
            ORDER BY k.added_at LIMIT 1
            """, arguments: [libraryID, pathKey]) {
            return (row["key"], row["display"])
        }
        if let row = try Row.fetchOne(db, sql: """
            SELECT path_key AS key, display_path AS display FROM cull_keyword_known
            WHERE root_id = ? AND path_key = ?
            """, arguments: [libraryID, pathKey]) {
            return (row["key"], row["display"])
        }
        return nil
    }

    static func joinKeys(_ keys: [String]) -> String {
        keys.joined(separator: KeywordNormalization.componentSeparator)
    }

    static func splitKeys(_ stored: String) -> [String] {
        stored.isEmpty ? [] : stored.components(separatedBy: KeywordNormalization.componentSeparator)
    }
}
