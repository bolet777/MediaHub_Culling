import Foundation
import GRDB

/// Une association enregistrée dans Culling, telle qu'elle était avant son retrait. Sa restauration la remet à
/// l'identique : même date d'ajout, même état d'écriture. `specs/098-retrait-mots-cles-inspecteur/spec.md`.
public struct StoredKeywordAssociation: Equatable, Sendable {
    public var photoID: Int64
    public var pathKey: String
    public var displayPath: String
    public var addedAt: Double
    public var relation: SuiviRelation
    public var failureReason: String?

    public init(
        photoID: Int64, pathKey: String, displayPath: String, addedAt: Double,
        relation: SuiviRelation, failureReason: String?
    ) {
        self.photoID = photoID
        self.pathKey = pathKey
        self.displayPath = displayPath
        self.addedAt = addedAt
        self.relation = relation
        self.failureReason = failureReason
    }
}

/// Bilan d'un retrait. Seules les associations posées dans Culling sont retirées ; le fichier n'est jamais modifié.
public struct KeywordRemovalOutcome: Equatable, Sendable {
    /// Associations supprimées du catalogue, pour annuler.
    public var removed: [StoredKeywordAssociation]
    /// Photos dont le fichier porte ce mot-clé : rien n'est retiré, la pastille reste.
    public var keptInFile: [Int64]
    /// Photos ciblées sans association Culling pour ce mot-clé, ou absentes du catalogue.
    public var untouched: [Int64]

    public init(removed: [StoredKeywordAssociation], keptInFile: [Int64], untouched: [Int64]) {
        self.removed = removed
        self.keptInFile = keptInFile
        self.untouched = untouched
    }
}

extension Catalog {
    /// Registre des mots-clés posés dans Culling. Il garde un mot-clé proposé quand sa dernière association est
    /// retirée. Famille `cull_` ; les associations restent dans `cull_keyword`.
    static func createKnownKeywordTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE cull_keyword_known (
                root_id INTEGER NOT NULL REFERENCES src_root(id) ON DELETE CASCADE,
                path_key TEXT NOT NULL CHECK (length(path_key) > 0),
                display_path TEXT NOT NULL CHECK (length(display_path) > 0),
                PRIMARY KEY (root_id, path_key)
            );
            INSERT OR IGNORE INTO cull_keyword_known (root_id, path_key, display_path)
                SELECT a.root_id, k.path_key, k.display_path
                FROM cull_keyword k JOIN src_asset a ON a.id = k.asset_id
                ORDER BY k.added_at;
            """)
    }

    static func rememberKnownKeyword(pathKey: String, displayPath: String, libraryID: Int64, db: Database) throws {
        try db.execute(sql: """
            INSERT OR IGNORE INTO cull_keyword_known (root_id, path_key, display_path) VALUES (?, ?, ?)
            """, arguments: [libraryID, pathKey, displayPath])
    }

    /// Mots-clés proposés à l'ajout : ceux de la bibliothèque, plus ceux posés dans Culling qui n'ont plus de photo
    /// (compte nul). La liste au-dessus de la grille, elle, ne montre que les mots-clés portés.
    public func assignableKeywords(inLibrary libraryID: Int64) throws -> [LibraryKeyword] {
        try pool.read { db in
            var keywords = try Self.fetchLibraryKeywords(libraryId: libraryID, db: db)
            let present = Set(keywords.map(\.pathKey))
            let known = try Row.fetchAll(db, sql: """
                SELECT path_key, display_path FROM cull_keyword_known WHERE root_id = ?
                """, arguments: [libraryID])
            for row in known {
                let key: String = row["path_key"]
                guard !present.contains(key) else { continue }
                let display: String = row["display_path"]
                keywords.append(LibraryKeyword(
                    pathKey: key,
                    components: display.components(separatedBy: KeywordNormalization.componentSeparator),
                    photoCount: 0
                ))
            }
            return keywords.sorted {
                let lhs = $0.pathKey.components(separatedBy: KeywordNormalization.componentSeparator)
                let rhs = $1.pathKey.components(separatedBy: KeywordNormalization.componentSeparator)
                return lhs.lexicographicallyPrecedes(rhs)
            }
        }
    }

    /// Associations Culling de ces photos pour ce mot-clé, dans l'ordre donné.
    public func storedKeywordAssociations(pathKey: String, photoIDs: [Int64]) throws -> [StoredKeywordAssociation] {
        try pool.read { db in
            try photoIDs.compactMap { try Self.storedAssociation(pathKey: pathKey, photoID: $0, db: db) }
        }
    }

    /// Retire l'association Culling de ce mot-clé pour les photos ciblées qui l'ont. Une photo dont le fichier porte
    /// le mot-clé garde tout : retirer la ligne ne retirerait pas la pastille, et le fichier n'est jamais modifié.
    /// Le mot-clé reste proposé dans la bibliothèque.
    public func removeKeywordAssociations(
        pathKey: String, photoIDs: [Int64], libraryID: Int64
    ) throws -> KeywordRemovalOutcome {
        guard !pathKey.isEmpty else { throw KeywordAssociationError.emptyName }
        return try pool.write { db in
            var outcome = KeywordRemovalOutcome(removed: [], keptInFile: [], untouched: [])
            var seen = Set<Int64>()
            for id in photoIDs where seen.insert(id).inserted {
                guard let root = try Int64.fetchOne(
                    db, sql: "SELECT root_id FROM src_asset WHERE id = ?", arguments: [id]
                ) else {
                    outcome.untouched.append(id)
                    continue
                }
                guard root == libraryID else { throw KeywordAssociationError.wrongLibrary }
                guard let stored = try Self.storedAssociation(pathKey: pathKey, photoID: id, db: db) else {
                    outcome.untouched.append(id)
                    continue
                }
                let inFile = try Int.fetchOne(db, sql: """
                    SELECT 1 FROM src_tag WHERE asset_id = ? AND path_key = ? AND assigned = 1
                    """, arguments: [id, pathKey]) != nil
                if inFile {
                    outcome.keptInFile.append(id)
                    continue
                }
                try Self.rememberKnownKeyword(
                    pathKey: pathKey, displayPath: stored.displayPath, libraryID: libraryID, db: db
                )
                try db.execute(
                    sql: "DELETE FROM cull_keyword WHERE asset_id = ? AND path_key = ?", arguments: [id, pathKey]
                )
                outcome.removed.append(stored)
            }
            return outcome
        }
    }

    /// Remet des associations retirées, à l'identique. Une photo sortie du catalogue est ignorée ; une association
    /// déjà revenue n'est pas doublée. Renvoie celles réellement remises.
    @discardableResult
    public func restoreKeywordAssociations(_ rows: [StoredKeywordAssociation]) throws -> [StoredKeywordAssociation] {
        try pool.write { db in
            var restored: [StoredKeywordAssociation] = []
            for row in rows {
                guard let root = try Int64.fetchOne(
                    db, sql: "SELECT root_id FROM src_asset WHERE id = ?", arguments: [row.photoID]
                ) else { continue }
                let reason = row.relation == .failed ? (row.failureReason ?? "verificationFailed") : nil
                try db.execute(sql: """
                    INSERT OR IGNORE INTO cull_keyword (asset_id, path_key, display_path, added_at, relation, failure_reason)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """, arguments: [row.photoID, row.pathKey, row.displayPath, row.addedAt, row.relation.rawValue, reason])
                guard db.changesCount > 0 else { continue }
                try Self.rememberKnownKeyword(
                    pathKey: row.pathKey, displayPath: row.displayPath, libraryID: root, db: db
                )
                restored.append(row)
            }
            return restored
        }
    }

    private static func storedAssociation(pathKey: String, photoID: Int64, db: Database) throws -> StoredKeywordAssociation? {
        guard let row = try Row.fetchOne(db, sql: """
            SELECT display_path, added_at, relation, failure_reason FROM cull_keyword
            WHERE asset_id = ? AND path_key = ?
            """, arguments: [photoID, pathKey]) else { return nil }
        let relation: String = row["relation"]
        return StoredKeywordAssociation(
            photoID: photoID, pathKey: pathKey, displayPath: row["display_path"], addedAt: row["added_at"],
            relation: SuiviRelation(rawValue: relation) ?? .local, failureReason: row["failure_reason"]
        )
    }
}
