import Foundation
import GRDB

extension Catalog {
    // MARK: - Défaire (règle R10)

    /// Défait le rapprochement `id`, **sans toucher aucun fichier**. Refusée, sans rien écrire, si une
    /// décision ou une appartenance a changé depuis, si la photo a bougé ou changé, ou si ce n'est pas le
    /// rapprochement le plus récent de la photo.
    public func undoRelocation(id: Int64, at date: Date = Date()) throws -> RelocationUndoResult {
        try pool.write { db in
            let now = date.timeIntervalSince1970
            guard let row = try Row.fetchOne(db, sql: "SELECT * FROM cull_relocation WHERE id = ?", arguments: [id]),
                  (row["state"] as String) == "applied" else { return .refused(.notApplied) }
            let photoID: Int64 = row["photo_id"]
            let resolvedAt: Double = row["resolved_at"]
            let latest = try Int64.fetchOne(db, sql: """
                SELECT MAX(id) FROM cull_relocation WHERE photo_id = ? AND state = 'applied'
                """, arguments: [photoID])
            guard latest == id else { return .refused(.notLatest) }
            guard try !Self.hasOpenDeparture(photoID, db: db) else { return .refused(.alreadySetAside) }

            let toLibrary: Int64 = row["to_library"]
            let toPath: String = row["to_path"]
            guard let photo = try Row.fetchOne(db, sql: """
                SELECT * FROM src_asset WHERE id = ? AND root_id = ? AND rel_path = ?
                """, arguments: [photoID, toLibrary, toPath]) else { return .refused(.photoMovedSince) }
            let toFileNo: Int64? = row["to_file_no"]
            guard let observation = try Self.fetchObservation(photoID, db: db),
                  observation.fileNo.map({ Int64($0) }) == toFileNo,
                  observation.size == (row["to_size"] as Int64),
                  observation.mtimeNs == (row["to_mtime_ns"] as Int64)
            else { return .refused(.fileChangedSince) }
            if try Int.fetchOne(db, sql: """
                SELECT 1 FROM cull_decision WHERE asset_id = ? AND updated_at > ?
                """, arguments: [photoID, resolvedAt]) != nil { return .refused(.decisionChangedSince) }
            if try Int.fetchOne(db, sql: """
                SELECT 1 FROM cull_member WHERE asset_id = ? AND added_at > ?
                """, arguments: [photoID, resolvedAt]) != nil { return .refused(.membershipAddedSince) }
            if try Int.fetchOne(db, sql: """
                SELECT 1 FROM cull_rating WHERE asset_id = ? AND updated_at > ?
                """, arguments: [photoID, resolvedAt]) != nil { return .refused(.ratingChangedSince) }
            if try Int.fetchOne(db, sql: """
                SELECT 1 FROM cull_rating_clear WHERE asset_id = ? AND cleared_at > ?
                """, arguments: [photoID, resolvedAt]) != nil { return .refused(.ratingChangedSince) }

            // Livraison 2 : une confirmation qui avait fusionné des données du fichier retrouvé ne se défait que
            // si ces données sont **exactement** dans l'état où la confirmation les a laissées. Un retrait, un
            // ajout ou une modification depuis : refus, sans rien écrire (rien n'est écrasé ni ressuscité).
            let carry: RelocationCarry? = {
                guard case let .evidence(evidence) = RelocationEvidence.read(row["evidence"] ?? "") else { return nil }
                return evidence.carry
            }()
            if let carry {
                let decision = try Row.fetchOne(
                    db, sql: "SELECT flag, updated_at FROM cull_decision WHERE asset_id = ?", arguments: [photoID]
                )
                let current = decision.map { RelocationCarry.Decision(flag: $0["flag"], updatedAt: $0["updated_at"]) }
                let members = try Int64.fetchAll(db, sql: """
                    SELECT collection_id FROM cull_member WHERE asset_id = ? ORDER BY collection_id
                    """, arguments: [photoID])
                guard current == carry.finalDecision, members == carry.finalMembers.sorted()
                else { return .refused(.dataChangedSince) }
                let rating = try Row.fetchOne(
                    db, sql: "SELECT stars, updated_at FROM cull_rating WHERE asset_id = ?", arguments: [photoID]
                )
                let currentRating = rating.map {
                    RelocationCarry.Rating(stars: $0["stars"], updatedAt: $0["updated_at"])
                }
                guard currentRating == carry.finalRating else { return .refused(.ratingChangedSince) }
                let clear = try Row.fetchOne(
                    db, sql: "SELECT identity, cleared_at FROM cull_rating_clear WHERE asset_id = ?", arguments: [photoID]
                ).map { RelocationCarry.Clear(identity: $0["identity"], clearedAt: $0["cleared_at"]) }
                guard clear == carry.finalClear else { return .refused(.ratingChangedSince) }
            }

            // Le fichier à son nouvel emplacement redevient une nouvelle photo, sans donnée.
            try db.execute(sql: "DELETE FROM src_asset WHERE id = ?", arguments: [photoID])
            try db.execute(sql: """
                INSERT INTO src_asset (root_id, rel_path, ext, size, mtime, state)
                VALUES (?, ?, ?, ?, ?, ?)
                """, arguments: [
                    toLibrary, toPath, photo["ext"] as String, photo["size"] as Int64,
                    photo["mtime"] as Double, photo["state"] as String,
                ])
            let freshID = db.lastInsertedRowID
            try Self.writeObservation(observation, assetID: freshID, db: db)

            // Ce qui appartenait au fichier retrouvé lui revient ; ce qui avait été écarté par un choix explicite
            // revient à son propriétaire. Rien d'autre ne bouge.
            if let carry {
                let fromLibrary: Int64 = row["from_library"]
                let fromPath: String = row["from_path"]
                if carry.finalDecisionFromCandidate {
                    try db.execute(sql: """
                        UPDATE cull_decision SET asset_id = ?, lib_id = ?, rel_path = ? WHERE asset_id = ?
                        """, arguments: [freshID, toLibrary, toPath, photoID])
                }
                if let displaced = carry.displacedFromDeparture {
                    try db.execute(sql: """
                        INSERT INTO cull_decision (asset_id, flag, updated_at, lib_id, rel_path) VALUES (?, ?, ?, ?, ?)
                        """, arguments: [photoID, displaced.flag, displaced.updatedAt, fromLibrary, fromPath])
                }
                if let displaced = carry.displacedFromCandidate {
                    try db.execute(sql: """
                        INSERT INTO cull_decision (asset_id, flag, updated_at, lib_id, rel_path) VALUES (?, ?, ?, ?, ?)
                        """, arguments: [freshID, displaced.flag, displaced.updatedAt, toLibrary, toPath])
                }
                for member in carry.movedMembers {
                    try db.execute(sql: """
                        UPDATE cull_member SET asset_id = ?, rel_path = ? WHERE asset_id = ? AND collection_id = ?
                        """, arguments: [freshID, toPath, photoID, member.collectionID])
                }
                for member in carry.droppedMembers {
                    try db.execute(sql: """
                        INSERT OR IGNORE INTO cull_member (collection_id, asset_id, added_at, rel_path)
                        VALUES (?, ?, ?, ?)
                        """, arguments: [member.collectionID, freshID, member.addedAt, toPath])
                }
                if carry.finalRatingFromCandidate == true {
                    try db.execute(
                        sql: "UPDATE cull_rating SET asset_id = ? WHERE asset_id = ?",
                        arguments: [freshID, photoID]
                    )
                }
                if let displaced = carry.displacedRatingFromDeparture {
                    try db.execute(sql: """
                        INSERT INTO cull_rating (asset_id, stars, updated_at) VALUES (?, ?, ?)
                        """, arguments: [photoID, displaced.stars, displaced.updatedAt])
                }
                if let displaced = carry.displacedRatingFromCandidate {
                    try db.execute(sql: """
                        INSERT INTO cull_rating (asset_id, stars, updated_at) VALUES (?, ?, ?)
                        """, arguments: [freshID, displaced.stars, displaced.updatedAt])
                }
                if carry.finalClearFromCandidate == true {
                    try db.execute(
                        sql: "UPDATE cull_rating_clear SET asset_id = ? WHERE asset_id = ?",
                        arguments: [freshID, photoID]
                    )
                }
                if let displaced = carry.displacedClearFromDeparture {
                    try db.execute(sql: """
                        INSERT INTO cull_rating_clear (asset_id, identity, cleared_at) VALUES (?, ?, ?)
                        """, arguments: [photoID, displaced.identity, displaced.clearedAt])
                }
                if let displaced = carry.displacedClearFromCandidate {
                    try db.execute(sql: """
                        INSERT INTO cull_rating_clear (asset_id, identity, cleared_at) VALUES (?, ?, ?)
                        """, arguments: [freshID, displaced.identity, displaced.clearedAt])
                }
            }

            // Les décisions et appartenances restent à la photo partie : seules leurs copies de contexte reprennent
            // l'ancien emplacement.
            let fromLibrary: Int64 = row["from_library"]
            let fromPath: String = row["from_path"]
            try db.execute(
                sql: "UPDATE cull_decision SET lib_id = ?, rel_path = ? WHERE asset_id = ?",
                arguments: [fromLibrary, fromPath, photoID]
            )
            try db.execute(
                sql: "UPDATE cull_member SET rel_path = ? WHERE asset_id = ?", arguments: [fromPath, photoID]
            )
            try db.execute(sql: "UPDATE cull_relocation SET state = 'undone' WHERE id = ?", arguments: [id])
            try db.execute(sql: """
                INSERT INTO cull_relocation
                    (photo_id, state, mode, cause, from_library, from_path, from_size, from_mtime,
                     from_mtime_ns, from_file_no, from_volume_uuid, from_fs_kind, from_link_count,
                     from_observed_at, from_basis, departed_at)
                SELECT photo_id, 'open', NULL, cause, from_library, from_path, from_size, from_mtime,
                     from_mtime_ns, from_file_no, from_volume_uuid, from_fs_kind, from_link_count,
                     from_observed_at, from_basis, ?
                FROM cull_relocation WHERE id = ?
                """, arguments: [now, id])
            try db.execute(sql: """
                INSERT OR IGNORE INTO cull_relocation_veto
                    (photo_id, cand_library, cand_path, cand_size, cand_mtime_ns, at)
                VALUES (?, ?, ?, ?, ?, ?)
                """, arguments: [photoID, toLibrary, toPath, observation.size, observation.mtimeNs, now])
            return .undone
        }
    }
}
