import Foundation
import GRDB

extension Catalog {
    // MARK: - Photos

    /// Écrit un lot : insère ou met à jour par (bibliothèque, chemin relatif).
    /// Les identifiants des photos déjà connues sont conservés.
    ///
    /// `observations` (slice 008, clés : chemins relatifs NFC) est écrit **dans la même transaction que
    /// le lot**. Sans observation, rien d'autre ne change. Le résultat liste les photos dont un **autre
    /// fichier** occupe le même chemin (identifiant différent) : leur observation n'est **pas**
    /// réécrite ici, la fin d'une découverte complète les traite (`CatalogRelocation.swift`).
    @discardableResult
    public func upsertPhotos(
        _ photos: [DiscoveredPhoto], inLibrary libraryId: Int64,
        observations: [String: Observation] = [:]
    ) throws -> [IdentityChange] {
        for photo in photos {
            let ext = photo.fileExtension.lowercased()
            guard SupportedFormats.isSupported(extension: ext) else {
                throw CatalogError.unsupportedExtension(photo.fileExtension)
            }
            guard !photo.relativePath.isEmpty, !photo.relativePath.hasPrefix("/") else {
                throw CatalogError.invalidRelativePath(photo.relativePath)
            }
        }
        return try pool.write { db in
            let statement = try db.makeStatement(sql: """
                INSERT INTO src_asset (root_id, rel_path, ext, size, mtime, state)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT(root_id, rel_path) DO UPDATE SET
                    ext = excluded.ext,
                    size = excluded.size,
                    mtime = excluded.mtime,
                    state = excluded.state
                """)
            var changes: [IdentityChange] = []
            // Slice 084 : des photos changent, les couples de la bibliothèque sont à recalculer.
            if !photos.isEmpty { try Self.markCapturePairsPending(libraryId, db: db) }
            for photo in photos {
                let path = PathNormalization.nfc(photo.relativePath)
                let observation = observations[path]
                var existedBefore = false
                if observation != nil {
                    existedBefore = try Int.fetchOne(
                        db, sql: "SELECT 1 FROM src_asset WHERE root_id = ? AND rel_path = ?",
                        arguments: [libraryId, path]
                    ) != nil
                }
                try statement.execute(arguments: [
                    libraryId,
                    path,
                    photo.fileExtension.lowercased(),
                    photo.byteSize,
                    photo.modifiedAt.timeIntervalSince1970,
                    photo.state.rawValue,
                ])
                if let observation,
                   let assetID = try Int64.fetchOne(
                       db, sql: "SELECT id FROM src_asset WHERE root_id = ? AND rel_path = ?",
                       arguments: [libraryId, path]
                   ),
                   let change = try Self.applyObservation(
                       observation, assetID: assetID, path: path, existedBefore: existedBefore, db: db
                   ) {
                    changes.append(change)
                }
            }
            return changes
        }
    }

    /// Supprime les photos de la bibliothèque dont le chemin n'est pas dans
    /// `seen`. À n'appeler qu'après une découverte complète d'une bibliothèque
    /// `online` (`contracts/parcours-bibliotheque.md`). Renvoie le nombre retiré.
    @discardableResult
    public func removePhotos(inLibrary libraryId: Int64, notIn seen: Set<String>) throws -> Int {
        try pool.write { db in
            let known = try String.fetchAll(
                db, sql: "SELECT rel_path FROM src_asset WHERE root_id = ?", arguments: [libraryId]
            )
            let stale = known.filter { !seen.contains($0) }
            for chunk in stride(from: 0, to: stale.count, by: 500) {
                let slice = Array(stale[chunk ..< min(chunk + 500, stale.count)])
                let marks = Array(repeating: "?", count: slice.count).joined(separator: ",")
                try db.execute(
                    sql: "DELETE FROM src_asset WHERE root_id = ? AND rel_path IN (\(marks))",
                    arguments: StatementArguments([libraryId] + slice)
                )
            }
            return stale.count
        }
    }

    public func photos(inLibrary libraryId: Int64) throws -> [Photo] {
        try pool.read { db in try Self.fetchPhotos(libraryId: libraryId, db: db) }
    }

    public func photo(id: Int64) throws -> Photo? {
        try pool.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM src_asset WHERE id = ?", arguments: [id])
                .map(Self.photo(from:))
        }
    }

    public func photoCount(inLibrary libraryId: Int64) throws -> Int {
        try pool.read { db in
            try Int.fetchOne(
                db, sql: "SELECT COUNT(*) FROM src_asset WHERE root_id = ?", arguments: [libraryId]
            ) ?? 0
        }
    }

    static func fetchPhotos(libraryId: Int64, db: Database) throws -> [Photo] {
        try Row.fetchAll(
            db,
            sql: "SELECT * FROM src_asset WHERE root_id = ? ORDER BY rel_path COLLATE NOCASE, rel_path",
            arguments: [libraryId]
        ).map(photo(from:))
    }
}
