import Foundation
import GRDB

extension Catalog {
    /// Recrée `src_asset` pour accepter `dng`, sans réattribuer d'identifiant,
    /// puis crée `cull_capture_pair`. Les clés étrangères sont vérifiées par le
    /// mode `.deferred` du migrateur, pas dans ce bloc.
    static func migrateCapturePairs(_ db: Database) throws {
        let savedSequence = try Int64.fetchOne(
            db, sql: "SELECT seq FROM sqlite_sequence WHERE name = 'src_asset'"
        )
        try db.execute(sql: """
            CREATE TABLE src_asset_new (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                root_id INTEGER NOT NULL REFERENCES src_root(id) ON DELETE CASCADE,
                rel_path TEXT NOT NULL
                    CHECK (length(rel_path) > 0 AND substr(rel_path, 1, 1) <> '/'),
                ext TEXT NOT NULL
                    CHECK (ext IN ('jpg','jpeg','heic','heif','png','tif','tiff','gif','webp','dng')),
                size INTEGER NOT NULL CHECK (size >= 0),
                mtime REAL NOT NULL,
                state TEXT NOT NULL CHECK (state IN ('present', 'unreadable', 'unavailable')),
                UNIQUE (root_id, rel_path)
            );
            INSERT INTO src_asset_new (id, root_id, rel_path, ext, size, mtime, state)
            SELECT id, root_id, rel_path, ext, size, mtime, state FROM src_asset;
            DROP TABLE src_asset;
            ALTER TABLE src_asset_new RENAME TO src_asset;
            CREATE INDEX src_asset_root_order ON src_asset(root_id, rel_path COLLATE NOCASE);
            """)
        try db.execute(sql: "DELETE FROM sqlite_sequence WHERE name IN ('src_asset', 'src_asset_new')")
        if let savedSequence {
            try db.execute(
                sql: "INSERT INTO sqlite_sequence (name, seq) VALUES ('src_asset', ?)",
                arguments: [savedSequence]
            )
        }
        try db.execute(sql: """
            CREATE TABLE cull_capture_pair (
                library_id INTEGER NOT NULL REFERENCES src_root(id) ON DELETE CASCADE,
                folder_key TEXT NOT NULL,
                stem_key TEXT NOT NULL,
                jpeg_asset_id INTEGER REFERENCES src_asset(id) ON DELETE SET NULL,
                dng_asset_id INTEGER REFERENCES src_asset(id) ON DELETE SET NULL,
                separated INTEGER NOT NULL DEFAULT 0 CHECK (separated IN (0, 1)),
                PRIMARY KEY (library_id, folder_key, stem_key),
                CHECK (
                    jpeg_asset_id IS NULL OR dng_asset_id IS NULL OR jpeg_asset_id <> dng_asset_id
                )
            );
            """)
    }

    public func capturePairs(inLibrary libraryID: Int64) throws -> [StoredCapturePair] {
        try pool.read { db in try Self.fetchCapturePairs(libraryID: libraryID, db: db) }
    }

    /// Recalcule les liens d'une bibliothèque. Ne copie aucune valeur de photo.
    /// `separated` déjà à 1 n'est pas remis à 0. Un candidat inéligible garde la
    /// ligne, avec les deux liens à nul, pour ne pas oublier une séparation.
    ///
    /// Slice 084 : `stable` liste les photos inchangées depuis le dernier calcul complet. Un groupe dont tous les
    /// membres sont stables garde son verdict enregistré (`CapturePairing.keepsStoredVerdict`) : rien n'est réécrit.
    public func syncCapturePairs(
        inLibrary libraryID: Int64, facts: [Int64: CaptureFacts] = [:], stable: Set<Int64> = []
    ) throws {
        try pool.write { db in
            let photos = try Self.fetchPhotos(libraryId: libraryID, db: db)
            let existing = try Self.fetchCapturePairs(libraryID: libraryID, db: db)
            let stored = Dictionary(existing.map { ("\($0.folderKey)\u{1f}\($0.stemKey)", $0) }) { first, _ in first }
            var kept = Set<String>()
            for group in CapturePairing.groups(photos: photos) where group.libraryID == libraryID {
                let token = "\(group.folderKey)\u{1f}\(group.stemKey)"
                kept.insert(token)
                if CapturePairing.keepsStoredVerdict(group, stable: stable, stored: stored[token]) { continue }
                let eligible = group.structurallyEligible && !CaptureFactsRules.contradicts(
                    facts[group.jpegIDs[0]] ?? .absent,
                    facts[group.dngIDs[0]] ?? .absent
                )
                if eligible {
                    try db.execute(sql: """
                        INSERT INTO cull_capture_pair
                            (library_id, folder_key, stem_key, jpeg_asset_id, dng_asset_id, separated)
                        VALUES (?, ?, ?, ?, ?, 0)
                        ON CONFLICT(library_id, folder_key, stem_key) DO UPDATE SET
                            jpeg_asset_id = excluded.jpeg_asset_id,
                            dng_asset_id = excluded.dng_asset_id
                        """, arguments: [
                            libraryID, group.folderKey, group.stemKey, group.jpegIDs[0], group.dngIDs[0],
                        ])
                } else if stored[token] != nil {
                    try Self.clearPairLinks(
                        libraryID: libraryID, folderKey: group.folderKey, stemKey: group.stemKey, db: db
                    )
                }
            }
            for row in existing {
                let token = "\(row.folderKey)\u{1f}\(row.stemKey)"
                if !kept.contains(token), row.jpegAssetID != nil || row.dngAssetID != nil {
                    try Self.clearPairLinks(
                        libraryID: libraryID, folderKey: row.folderKey, stemKey: row.stemKey, db: db
                    )
                }
            }
        }
    }

    /// `false` ne revient au regroupement que si les deux fichiers sont encore liés.
    @discardableResult
    public func setCapturePairSeparated(
        _ separated: Bool, libraryID: Int64, folderKey: String, stemKey: String
    ) throws -> Bool {
        try pool.write { db in
            if separated {
                try db.execute(sql: """
                    UPDATE cull_capture_pair SET separated = 1
                    WHERE library_id = ? AND folder_key = ? AND stem_key = ?
                    """, arguments: [libraryID, folderKey, stemKey])
            } else {
                try db.execute(sql: """
                    UPDATE cull_capture_pair SET separated = 0
                    WHERE library_id = ? AND folder_key = ? AND stem_key = ?
                      AND jpeg_asset_id IS NOT NULL AND dng_asset_id IS NOT NULL
                    """, arguments: [libraryID, folderKey, stemKey])
            }
            return db.changesCount > 0
        }
    }

    private static func clearPairLinks(
        libraryID: Int64, folderKey: String, stemKey: String, db: Database
    ) throws {
        try db.execute(sql: """
            UPDATE cull_capture_pair
            SET jpeg_asset_id = NULL, dng_asset_id = NULL
            WHERE library_id = ? AND folder_key = ? AND stem_key = ?
            """, arguments: [libraryID, folderKey, stemKey])
    }

    private static func fetchCapturePairs(libraryID: Int64, db: Database) throws -> [StoredCapturePair] {
        try Row.fetchAll(
            db,
            sql: """
                SELECT library_id, folder_key, stem_key, jpeg_asset_id, dng_asset_id, separated
                FROM cull_capture_pair WHERE library_id = ?
                ORDER BY folder_key, stem_key
                """,
            arguments: [libraryID]
        ).map { row in
            StoredCapturePair(
                libraryID: row["library_id"],
                folderKey: row["folder_key"],
                stemKey: row["stem_key"],
                jpegAssetID: row["jpeg_asset_id"],
                dngAssetID: row["dng_asset_id"],
                separated: (row["separated"] as Int64) != 0
            )
        }
    }
}

extension CapturePairing {
    /// Slice 084 : un groupe dont tous les membres sont inchangés depuis le dernier calcul complet garde le verdict
    /// enregistré, sans relire les fichiers : couple formé sur les mêmes photos, liens à nul, ou aucune ligne
    /// (jamais formé). Toute autre combinaison (membre nouveau, modifié ou disparu) est recalculée.
    public static func keepsStoredVerdict(
        _ group: CaptureStemGroup, stable: Set<Int64>, stored: StoredCapturePair?
    ) -> Bool {
        let members = group.jpegIDs + group.dngIDs
        guard !members.isEmpty, members.allSatisfy(stable.contains) else { return false }
        guard let stored else { return true }
        if stored.jpegAssetID == nil, stored.dngAssetID == nil { return true }
        return group.structurallyEligible
            && stored.jpegAssetID == group.jpegIDs[0] && stored.dngAssetID == group.dngIDs[0]
    }
}
