import Foundation
import GRDB

extension Catalog {
    public func ratingSync(forPhoto photoID: Int64) throws -> RatingSyncState? {
        try pool.read { db in try Self.fetchRatingSync(photoID, db: db) }
    }

    /// Recalcule l'accord à partir des notes déjà enregistrées. Ni le fichier, ni la date de lecture ne changent.
    public func reconcileCurrentRating(forPhoto photoID: Int64, at date: Date = Date()) throws {
        try pool.write { db in
            try Self.reconcileRating(photoID: photoID, previousFileCode: nil, at: date, db: db)
        }
    }

    public func observeRatingSync(
        inLibrary libraryID: Int64,
        onChange: @escaping @MainActor ([Int64: RatingSyncState]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchRatingSync(libraryID: libraryID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { rows in MainActor.assumeIsolated { onChange(rows) } }
        )
        return CatalogSubscription(cancellable)
    }

    static func reconcileRating(
        photoID: Int64, previousFileCode: String?, at date: Date, db: Database, preserveLocal: Bool = false,
        adopt: Bool = false
    ) throws {
        guard let row = try Row.fetchOne(
            db, sql: """
                SELECT image_token, image_failed FROM src_file_rating WHERE asset_id = ?
                """, arguments: [photoID]
        ) else { return }
        let image = ExternalRatingToken(code: row["image_token"]) ?? .invalid
        let read = FileRatingRead(imageToken: image, imageFailed: (row["image_failed"] as Int) == 1)
        let stars = try ratingValue(photoID, db: db)?.value
        let mark = try clearMark(photoID, db: db)
        let clear = stars == nil && mark != nil
        let state = try fetchRatingSync(photoID, db: db)
        let external = ExternalRatingRules.external(from: read)
        var decision = adopt
            ? RatingSyncRules.adopting(localStars: stars, localClear: clear, external: external, state: state)
            : RatingSyncRules.reconcile(
                localStars: stars, localClear: clear, external: external,
                state: state, previousFileCode: state == nil ? previousFileCode : nil
            )
        if preserveLocal {
            decision = RatingSyncRules.keepingLocalNote(
                localStars: stars, localClear: clear, fileCode: external.token.code, proposed: decision
            )
        }
        switch decision.localUpdate {
        case .keep:
            break
        case let .stars(value):
            if let rating = PhotoRating(value) {
                _ = try applyRating(rating, photoID: photoID, at: date, db: db)
            }
        case .drop:
            try db.execute(sql: "DELETE FROM cull_rating WHERE asset_id = ?", arguments: [photoID])
            try db.execute(sql: "DELETE FROM cull_rating_clear WHERE asset_id = ?", arguments: [photoID])
        }
        try db.execute(sql: """
            INSERT INTO cull_rating_sync (
                asset_id, agreed, agreed_code, agreed_stars, agreed_clear, pending_file_code,
                relation, observed_code, updated_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(asset_id) DO UPDATE SET
                agreed = excluded.agreed,
                agreed_code = excluded.agreed_code,
                agreed_stars = excluded.agreed_stars,
                agreed_clear = excluded.agreed_clear,
                pending_file_code = excluded.pending_file_code,
                relation = excluded.relation,
                observed_code = excluded.observed_code,
                updated_at = excluded.updated_at
            """, arguments: [
                photoID, decision.agreed ? 1 : 0, decision.agreedCode, decision.agreedStars,
                decision.agreedClear ? 1 : 0, decision.pendingFileCode, decision.relation.rawValue,
                decision.observedCode, date.timeIntervalSince1970,
            ])
    }

    /// Migration 072 : chaque accord « conflit » est rapproché avec les règles actuelles,
    /// qui adoptent la note de fichier lisible vue en dernier. Aucun fichier n'est lu.
    static func adoptRatingConflicts(_ db: Database) throws {
        let ids = try Int64.fetchAll(db, sql: "SELECT asset_id FROM cull_rating_sync WHERE relation = 'conflict'")
        let now = Date()
        for id in ids {
            try reconcileRating(photoID: id, previousFileCode: nil, at: now, db: db)
        }
    }

    static func fetchRatingSync(_ photoID: Int64, db: Database) throws -> RatingSyncState? {
        guard let row = try Row.fetchOne(
            db, sql: "SELECT * FROM cull_rating_sync WHERE asset_id = ?", arguments: [photoID]
        ) else { return nil }
        return ratingSync(from: row)
    }

    static func fetchRatingSync(libraryID: Int64, db: Database) throws -> [Int64: RatingSyncState] {
        var result: [Int64: RatingSyncState] = [:]
        let rows = try Row.fetchAll(db, sql: """
            SELECT s.* FROM cull_rating_sync s
            JOIN src_asset a ON a.id = s.asset_id
            WHERE a.root_id = ?
            """, arguments: [libraryID])
        for row in rows {
            let id: Int64 = row["asset_id"]
            result[id] = ratingSync(from: row)
        }
        return result
    }

    private static func ratingSync(from row: Row) -> RatingSyncState {
        let relation = RatingRelation(rawValue: row["relation"]) ?? .unreadable
        let stars: Int? = row["agreed_stars"]
        return RatingSyncState(
            agreed: (row["agreed"] as Int) == 1,
            agreedCode: row["agreed_code"],
            agreedStars: stars,
            agreedClear: (row["agreed_clear"] as Int) == 1,
            pendingFileCode: row["pending_file_code"],
            relation: relation,
            observedCode: row["observed_code"]
        )
    }
}
