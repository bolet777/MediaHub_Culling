import Foundation
import GRDB

/// Slice 084 : ce que le catalogue sait d'un fichier avant une découverte. Une photo dont le fichier n'a pas changé
/// (même extension, taille et date de modification) n'est ni rouverte ni réécrite.
public struct KnownPhotoFile: Equatable, Sendable {
    public var id: Int64
    public var fileExtension: String
    public var byteSize: Int64
    /// `src_asset.mtime`, tel que la découverte l'enregistre (`Date.timeIntervalSince1970`).
    public var modifiedAt: Double
    public var state: PhotoState
    public var observation: Observation?

    /// Même fichier pour la règle « inchangé » : extension, taille et date exactes, sans tolérance.
    public func describesSameFile(extension ext: String, byteSize: Int64, modifiedAt: Date) -> Bool {
        fileExtension == ext.lowercased() && self.byteSize == byteSize
            && self.modifiedAt == modifiedAt.timeIntervalSince1970
    }

    /// `upsertPhotos` n'aurait rien à écrire pour cette photo : ligne identique, et observation absente ou identique
    /// à celle enregistrée (`Observation.leavesUnchanged`).
    public func needsNoWrite(_ photo: DiscoveredPhoto, observation new: Observation?) -> Bool {
        guard describesSameFile(extension: photo.fileExtension, byteSize: photo.byteSize, modifiedAt: photo.modifiedAt),
              state == photo.state else { return false }
        guard let new else { return true }
        guard let observation else { return false }
        return new.leavesUnchanged(observation)
    }
}

extension Observation {
    /// L'observation enregistrée n'a pas à être réécrite et ne signale aucun changement d'identité : c'est le cas où
    /// `applyObservation` rend `nil` sans rien écrire. Une seule règle pour l'écriture et pour la découverte.
    public func leavesUnchanged(_ old: Observation) -> Bool {
        if old.isUsable, isUsable {
            return old.volumeUUID == volumeUUID && old.fileNo == fileNo && old.size == size && old.mtimeNs == mtimeNs
        }
        return old.fileNo == fileNo && old.volumeUUID == volumeUUID && old.fsKind == fsKind
            && old.linkCount == linkCount && old.size == size && old.mtimeNs == mtimeNs
    }
}

extension Catalog {
    /// Les fichiers connus d'une bibliothèque, par chemin relatif (NFC), avec leur observation. Une lecture.
    public func discoveryBaseline(inLibrary libraryID: Int64) throws -> [String: KnownPhotoFile] {
        try pool.read { db in
            var result: [String: KnownPhotoFile] = [:]
            let rows = try Row.fetchCursor(db, sql: """
                SELECT a.id, a.rel_path, a.ext, a.size, a.mtime, a.state,
                       o.asset_id AS obs_asset, o.file_no, o.volume_uuid, o.fs_kind, o.link_count,
                       o.size AS obs_size, o.mtime_ns, o.observed_at, o.basis
                FROM src_asset a LEFT JOIN src_file_obs o ON o.asset_id = a.id
                WHERE a.root_id = ?
                """, arguments: [libraryID])
            while let row = try rows.next() {
                var observation: Observation?
                if (row["obs_asset"] as Int64?) != nil {
                    let fileNo: Int64? = row["file_no"]
                    observation = Observation(
                        fileNo: fileNo.map { UInt64($0) },
                        volumeUUID: row["volume_uuid"],
                        fsKind: FSKind(rawValue: row["fs_kind"]) ?? .other,
                        linkCount: row["link_count"],
                        size: row["obs_size"],
                        mtimeNs: row["mtime_ns"],
                        observedAt: row["observed_at"],
                        basis: Observation.Basis(rawValue: row["basis"]) ?? .observed
                    )
                }
                let path: String = row["rel_path"]
                result[path] = KnownPhotoFile(
                    id: row["id"],
                    fileExtension: row["ext"],
                    byteSize: row["size"],
                    modifiedAt: row["mtime"],
                    state: PhotoState(rawValue: row["state"]) ?? .unavailable,
                    observation: observation
                )
            }
            return result
        }
    }

    // MARK: - États à revalider (slice 084)

    private static func statesToRevalidateKey(_ libraryID: Int64) -> String { "revalidate_states.\(libraryID)" }

    /// La bibliothèque est revenue en ligne : ses photos « indisponibles » sont passées à « present » sans être
    /// rouvertes. La découverte suivante rouvre donc chaque fichier, comme avant la slice 084.
    static func markStatesToRevalidate(_ libraryID: Int64, db: Database) throws {
        try db.execute(
            sql: "INSERT OR REPLACE INTO cull_catalog_meta (key, value) VALUES (?, '1')",
            arguments: [statesToRevalidateKey(libraryID)]
        )
    }

    public func statesToRevalidate(inLibrary libraryID: Int64) throws -> Bool {
        try pool.read { db in
            try String.fetchOne(
                db, sql: "SELECT value FROM cull_catalog_meta WHERE key = ?",
                arguments: [Self.statesToRevalidateKey(libraryID)]
            ) != nil
        }
    }

    /// Chaque fichier vu a été rouvert par une découverte allée au bout du parcours.
    public func clearStatesToRevalidate(inLibrary libraryID: Int64) throws {
        try pool.write { db in
            try db.execute(
                sql: "DELETE FROM cull_catalog_meta WHERE key = ?", arguments: [Self.statesToRevalidateKey(libraryID)]
            )
        }
    }

    // MARK: - Couples à recalculer (slice 084)

    private static func capturePairsPendingKey(_ libraryID: Int64) -> String { "capture_pairs_pending.\(libraryID)" }

    /// Une découverte a écrit des photos dont les couples n'ont pas encore été recalculés (découverte arrêtée
    /// avant la fin, par exemple). La découverte suivante recalcule alors tous les couples.
    public func capturePairsPending(inLibrary libraryID: Int64) throws -> Bool {
        try pool.read { db in
            try String.fetchOne(
                db, sql: "SELECT value FROM cull_catalog_meta WHERE key = ?",
                arguments: [Self.capturePairsPendingKey(libraryID)]
            ) != nil
        }
    }

    /// Écrit dans la transaction de chaque lot de `upsertPhotos`.
    static func markCapturePairsPending(_ libraryID: Int64, db: Database) throws {
        try db.execute(
            sql: "INSERT OR REPLACE INTO cull_catalog_meta (key, value) VALUES (?, '1')",
            arguments: [capturePairsPendingKey(libraryID)]
        )
    }

    /// Les couples viennent d'être recalculés après une découverte complète.
    public func clearCapturePairsPending(inLibrary libraryID: Int64) throws {
        try pool.write { db in
            try db.execute(
                sql: "DELETE FROM cull_catalog_meta WHERE key = ?", arguments: [Self.capturePairsPendingKey(libraryID)]
            )
        }
    }
}
