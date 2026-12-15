import Foundation
import GRDB

// Slice 060 : attribuer 1 à 5 étoiles peut poser « Conservée » dans le catalogue.
// Le rattrapage explicite ne touche que les photos sans décision.
// Ni l'un ni l'autre n'écrit `digiKam:PickLabel`, un original ou un sidecar.

extension Catalog {
    /// Pose 1 à 5 étoiles et, si la photo est « Sans décision » ou « À revoir », « Conservée ».
    /// Une seule transaction. Une photo absente n'écrit rien.
    @discardableResult
    public func assignStars(
        _ stars: PhotoRating, forPhoto photoID: Int64, at date: Date = Date()
    ) throws -> StarAssignment {
        try pool.write { db in
            let applied = try Self.applyRating(stars, photoID: photoID, at: date, db: db)
            guard applied.result != .photoNotFound else {
                return StarAssignment(rating: .photoNotFound, previousDecision: nil)
            }
            try Self.reconcileRating(photoID: photoID, previousFileCode: nil, at: date, db: db)
            let previous = try Self.keepIfOpen(photoID: photoID, at: date, db: db)
            return StarAssignment(rating: applied.result, previousDecision: previous)
        }
    }

    /// Même règle pour chaque photo du geste groupé. Une erreur annule tout.
    /// Une entrée sans étoiles (retrait) ne pose pas de décision.
    @discardableResult
    public func assignStars(
        _ changes: [RatingChange], at date: Date = Date()
    ) throws -> GroupStarAssignment {
        var seen = Set<Int64>()
        var unique: [RatingChange] = []
        unique.reserveCapacity(changes.count)
        for change in changes where seen.insert(change.photoID).inserted {
            unique.append(change)
        }
        if unique.isEmpty {
            return GroupStarAssignment(
                ratings: GroupRatingResult(changed: [], unchanged: [], missing: [], previous: []),
                decisions: []
            )
        }
        return try pool.write { db in
            var changed: [Int64] = []
            var unchanged: [Int64] = []
            var missing: [Int64] = []
            var previous: [PreviousRating] = []
            var decisions: [PreviousDecision] = []
            for change in unique {
                let mark = try Self.clearMark(change.photoID, db: db)
                let applied = try Self.applyRating(change.stars, photoID: change.photoID, at: date, db: db)
                switch applied.result {
                case .changed:
                    changed.append(change.photoID)
                    previous.append(PreviousRating(photoID: change.photoID, stars: applied.previous, clear: mark))
                    try Self.reconcileRating(photoID: change.photoID, previousFileCode: nil, at: date, db: db)
                    if change.stars != nil, let kept = try Self.keepIfOpen(photoID: change.photoID, at: date, db: db) {
                        decisions.append(kept)
                    }
                case .unchanged:
                    unchanged.append(change.photoID)
                    try Self.reconcileRating(photoID: change.photoID, previousFileCode: nil, at: date, db: db)
                    if change.stars != nil, let kept = try Self.keepIfOpen(photoID: change.photoID, at: date, db: db) {
                        decisions.append(kept)
                    }
                case .photoNotFound:
                    missing.append(change.photoID)
                }
            }
            return GroupStarAssignment(
                ratings: GroupRatingResult(changed: changed, unchanged: unchanged, missing: missing, previous: previous),
                decisions: decisions
            )
        }
    }

    /// Remet les notes du geste et les décisions qu'il avait modifiées.
    /// Une décision qui n'est plus « Conservée » n'est pas écrasée.
    public func restoreStarGesture(
        ratings previous: [PreviousRating], decisions: [PreviousDecision], at date: Date = Date()
    ) throws -> StarGestureRestore {
        try pool.write { db in
            var changed: [Int64] = []
            var missing: [Int64] = []
            for item in previous {
                guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [item.photoID]) != nil
                else { missing.append(item.photoID); continue }
                try db.execute(sql: "DELETE FROM cull_rating WHERE asset_id = ?", arguments: [item.photoID])
                try db.execute(sql: "DELETE FROM cull_rating_clear WHERE asset_id = ?", arguments: [item.photoID])
                if let stars = item.stars {
                    try db.execute(sql: """
                        INSERT INTO cull_rating (asset_id, stars, updated_at) VALUES (?, ?, ?)
                        """, arguments: [item.photoID, stars.value, date.timeIntervalSince1970])
                } else if let clear = item.clear {
                    try db.execute(sql: """
                        INSERT INTO cull_rating_clear (asset_id, identity, cleared_at) VALUES (?, ?, ?)
                        """, arguments: [item.photoID, clear.identity, clear.clearedAt])
                }
                try Self.reconcileRating(photoID: item.photoID, previousFileCode: nil, at: date, db: db)
                changed.append(item.photoID)
            }
            var restored: [Int64] = []
            for item in decisions {
                guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [item.photoID]) != nil
                else { missing.append(item.photoID); continue }
                let current = try String.fetchOne(
                    db, sql: "SELECT flag FROM cull_decision WHERE asset_id = ?", arguments: [item.photoID]
                ).flatMap(PhotoDecision.init(rawValue:))
                guard current == .keep else { continue }
                let applied = try Self.applyDecision(item.decision, photoID: item.photoID, at: date, db: db)
                if applied.result == .changed { restored.append(item.photoID) }
            }
            return StarGestureRestore(
                ratings: GroupRatingResult(changed: changed, unchanged: [], missing: missing, previous: []),
                decisionsRestored: restored
            )
        }
    }

    /// Nombre de photos admissibles, par bibliothèque visible. N'écrit rien.
    public func starKeepCatchUpCounts() throws -> [StarKeepLibraryCount] {
        try pool.read { db in try Self.starKeepCatchUpCounts(db: db) }
    }

    /// Pose « Conservée » sur les photos encore admissibles. Ne modifie aucune note.
    @discardableResult
    public func applyStarKeepCatchUp(at date: Date = Date()) throws -> Int {
        try pool.write { db in
            let ids = try Self.eligibleStarKeepPhotoIDs(db: db)
            var changed = 0
            for id in ids {
                let applied = try Self.applyDecision(.keep, photoID: id, at: date, db: db)
                if applied.result == .changed { changed += 1 }
            }
            return changed
        }
    }

    static func keepIfOpen(photoID: Int64, at date: Date, db: Database) throws -> PreviousDecision? {
        let current = try String.fetchOne(
            db, sql: "SELECT flag FROM cull_decision WHERE asset_id = ?", arguments: [photoID]
        ).flatMap(PhotoDecision.init(rawValue:))
        guard StarKeepRule.keeps(current) else { return nil }
        let applied = try Self.applyDecision(.keep, photoID: photoID, at: date, db: db)
        guard applied.result == .changed else { return nil }
        return PreviousDecision(photoID: photoID, decision: applied.previous)
    }

    static func starKeepCatchUpCounts(db: Database) throws -> [StarKeepLibraryCount] {
        let libraries = try Row.fetchAll(db, sql: """
            SELECT id, name FROM src_root WHERE hidden = 0 ORDER BY name COLLATE NOCASE, id
            """)
        var counts: [Int64: Int] = [:]
        for photo in try eligibleStarKeepPhotos(db: db) {
            counts[photo.libraryID, default: 0] += 1
        }
        return libraries.map { row in
            let id: Int64 = row["id"]
            let name: String = row["name"]
            return StarKeepLibraryCount(libraryID: id, name: name, photoCount: counts[id] ?? 0)
        }
    }

    static func eligibleStarKeepPhotoIDs(db: Database) throws -> [Int64] {
        try eligibleStarKeepPhotos(db: db).map(\.photoID)
    }

    private struct EligibleStarKeepPhoto {
        var photoID: Int64
        var libraryID: Int64
    }

    private static func eligibleStarKeepPhotos(db: Database) throws -> [EligibleStarKeepPhoto] {
        var photos: [EligibleStarKeepPhoto] = []
        let rows = try Row.fetchAll(db, sql: """
            SELECT a.id AS photo_id,
                   a.root_id AS library_id,
                   rating.stars AS stars,
                   clear.identity AS clear_identity,
                   file.image_token AS image_token,
                   file.image_failed AS image_failed,
                   file.sidecar_token AS sidecar_token,
                   file.sidecar_failed AS sidecar_failed
            FROM src_asset a
            JOIN src_root root ON root.id = a.root_id AND root.hidden = 0
            LEFT JOIN cull_decision d ON d.asset_id = a.id
            LEFT JOIN cull_rating rating ON rating.asset_id = a.id
            LEFT JOIN cull_rating_clear clear ON clear.asset_id = a.id
            LEFT JOIN src_file_rating file ON file.asset_id = a.id
            WHERE d.asset_id IS NULL
            ORDER BY a.id
            """)
        for row in rows {
            let photoID: Int64 = row["photo_id"]
            let libraryID: Int64 = row["library_id"]
            let stars: Int? = row["stars"]
            let clearIdentity: String? = row["clear_identity"]
            let external = externalNote(from: row)
            let local = stars.flatMap(PhotoRating.init)
            guard StarKeepRule.knownStars(local: local, clearIdentity: clearIdentity, external: external) != nil
            else { continue }
            photos.append(EligibleStarKeepPhoto(photoID: photoID, libraryID: libraryID))
        }
        return photos
    }

    private static func externalNote(from row: Row) -> ExternalNote {
        guard let code: String = row["image_token"], let image = ExternalRatingToken(code: code) else {
            return .none
        }
        let sidecarCode: String? = row["sidecar_token"]
        let read = FileRatingRead(
            imageToken: image,
            imageFailed: (row["image_failed"] as Int?) == 1,
            sidecarToken: sidecarCode.flatMap(ExternalRatingToken.init(code:)),
            sidecarFailed: (row["sidecar_failed"] as Int?) == 1
        )
        return ExternalRatingRules.external(from: read)
    }
}
