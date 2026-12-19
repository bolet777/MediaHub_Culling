import Foundation
import GRDB

extension Catalog {
    // MARK: - Bibliothèques

    /// Bibliothèques encore dans la liste. Une bibliothèque retirée (`hidden`) n'y est pas.
    public func libraries() throws -> [Bibliotheque] {
        try pool.read { db in
            try Row.fetchAll(
                db, sql: "SELECT * FROM src_root WHERE hidden = 0 ORDER BY name COLLATE NOCASE, id"
            ).map(Self.library(from:))
        }
    }

    public func library(id: Int64) throws -> Bibliotheque? {
        try pool.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM src_root WHERE id = ?", arguments: [id])
                .map(Self.library(from:))
        }
    }

    public func library(atPath path: String) throws -> Bibliotheque? {
        let normalized = PathNormalization.nfc(path)
        return try pool.read { db in
            try Row.fetchOne(db, sql: "SELECT * FROM src_root WHERE last_path = ?", arguments: [normalized])
                .map(Self.library(from:))
        }
    }

    /// Ajoute une bibliothèque, ou retrouve la ligne du même chemin canonique.
    ///
    /// Une ligne visible est mise à jour (nom, signet, volume), remise `online`,
    /// et garde son identifiant et ses photos. Une ligne retirée de la liste est
    /// démasquée dans le même cas, sauf si les deux volumes sont connus et
    /// différents : alors rien n'est écrit (`withdrawnOnDifferentVolume`).
    @discardableResult
    public func addOrUpdateLibrary(
        path: String, name: String, bookmark: Data, volumeUUID: String?,
        writeBookmark: Data? = nil
    ) throws -> Bibliotheque {
        let lastPath = PathNormalization.nfc(path)
        guard !lastPath.isEmpty else { throw CatalogError.emptyPath }
        guard !name.isEmpty else { throw CatalogError.emptyName }
        guard !bookmark.isEmpty else { throw CatalogError.emptyBookmark }
        return try pool.write { db in
            let existing = try Row.fetchOne(
                db, sql: "SELECT hidden, volume_uuid FROM src_root WHERE last_path = ?", arguments: [lastPath]
            )
            let storedHidden: Bool? = existing.map { row in
                let flag: Int64 = row["hidden"]
                return flag != 0
            }
            let storedVolume: String? = existing?["volume_uuid"]
            let decision = LibraryAdditionRules.decide(
                storedHidden: storedHidden, storedVolume: storedVolume, incomingVolume: volumeUUID
            )
            let volumeToStore: String?
            switch decision {
            case .refuseDifferentVolume:
                throw CatalogError.withdrawnOnDifferentVolume
            case let .insert(volume), let .update(volume), let .unhide(volume):
                volumeToStore = volume
            }
            try db.execute(sql: """
                INSERT INTO src_root (kind, name, bookmark, write_bookmark, volume_uuid, last_path, state, hidden)
                VALUES ('folder', ?, ?, ?, ?, ?, 'online', 0)
                ON CONFLICT(last_path) DO UPDATE SET
                    name = excluded.name,
                    bookmark = excluded.bookmark,
                    write_bookmark = COALESCE(excluded.write_bookmark, src_root.write_bookmark),
                    volume_uuid = excluded.volume_uuid,
                    hidden = 0
                """, arguments: [PathNormalization.nfc(name), bookmark, writeBookmark, volumeToStore, lastPath])
            let row = try Row.fetchOne(
                db, sql: "SELECT * FROM src_root WHERE last_path = ?", arguments: [lastPath]
            )!
            let library = Self.library(from: row)
            try Self.apply(state: .online, to: library.id, in: db)
            return try Row.fetchOne(
                db, sql: "SELECT * FROM src_root WHERE id = ?", arguments: [library.id]
            ).map(Self.library(from:))!
        }
    }

    /// Retire la bibliothèque de la liste. Aucune photo, décision, collection ni
    /// fichier n'est supprimé. La même ligne peut réapparaître si un ajout
    /// ultérieur la retrouve (`LibraryAdditionRules`).
    public func withdrawLibrary(id: Int64) throws {
        try pool.write { db in
            guard try Int.fetchOne(
                db, sql: "SELECT 1 FROM src_root WHERE id = ?", arguments: [id]
            ) != nil else { throw CatalogError.libraryNotFound }
            try db.execute(sql: "UPDATE src_root SET hidden = 1 WHERE id = ?", arguments: [id])
        }
    }

    public func updateBookmark(_ bookmark: Data, forLibrary id: Int64) throws {
        guard !bookmark.isEmpty else { throw CatalogError.emptyBookmark }
        try pool.write { db in
            try db.execute(sql: "UPDATE src_root SET bookmark = ? WHERE id = ?", arguments: [bookmark, id])
        }
    }

    /// Change l'état d'une bibliothèque (`data-model.md`, transitions).
    /// `missing` et `inaccessible` rendent ses photos `unavailable` sans les
    /// supprimer. `online` rend `present` les photos `unavailable` ; la
    /// découverte réconcilie ensuite.
    public func setState(_ state: LibraryState, forLibrary id: Int64) throws {
        try pool.write { db in try Self.apply(state: state, to: id, in: db) }
    }

    private static func apply(state: LibraryState, to id: Int64, in db: Database) throws {
        try db.execute(sql: "UPDATE src_root SET state = ? WHERE id = ?", arguments: [state.rawValue, id])
        switch state {
        case .online:
            try db.execute(
                sql: "UPDATE src_asset SET state = 'present' WHERE root_id = ? AND state = 'unavailable'",
                arguments: [id]
            )
            // Slice 084 : « present » est provisoire ; la découverte suivante rouvre chaque fichier.
            if db.changesCount > 0 { try Self.markStatesToRevalidate(id, db: db) }
        case .missing, .inaccessible:
            try db.execute(
                sql: "UPDATE src_asset SET state = 'unavailable' WHERE root_id = ?",
                arguments: [id]
            )
        }
    }
}
