import Foundation
import GRDB

// Slice 018 : note personnelle, distincte de la décision et d'une étoile de fichier.
//
// `cull_rating` n'a pas de clé étrangère : supprimer une photo ne détruit pas la note
// et ne la bloque pas. L'identifiant n'est jamais réattribué, donc une ligne orpheline
// ne se rattache pas à un autre fichier. Pas de `lib_id` ni de `rel_path` : le
// rapprochement reconnu garde le même identifiant, et une fusion déplace la ligne
// par `asset_id` comme une décision, sans recopier un chemin qui deviendrait faux.
//
// Ce code n'écrit ni `cull_decision`, ni `cull_member`, ni les tables `src_`, ni
// `ai_technical`, ni un fichier.

extension Catalog {
    static func createRatingTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE cull_rating (
                asset_id INTEGER PRIMARY KEY,
                stars INTEGER NOT NULL CHECK (stars BETWEEN 1 AND 5),
                updated_at REAL NOT NULL
            );
            """)
    }

    /// Note de la photo, `nil` pour « Sans note ». Une note dont la photo n'existe
    /// plus dans `src_asset` n'est pas lue.
    public func rating(forPhoto photoID: Int64) throws -> PhotoRating? {
        try pool.read { db in
            try Int.fetchOne(db, sql: """
                SELECT r.stars FROM cull_rating r
                JOIN src_asset a ON a.id = r.asset_id
                WHERE r.asset_id = ?
                """, arguments: [photoID]).flatMap(PhotoRating.init)
        }
    }

    /// Notes des photos de la bibliothèque, par identifiant. Les lignes orphelines en sont exclues.
    public func ratings(inLibrary libraryID: Int64) throws -> [Int64: PhotoRating] {
        try pool.read { db in try Self.fetchRatings(libraryID: libraryID, db: db) }
    }

    /// Écrit la note d'une photo (`nil` : « Sans note ») en une seule transaction.
    /// L'état déjà enregistré ne réécrit rien. Une photo absente n'écrit rien.
    @discardableResult
    public func setRating(
        _ stars: PhotoRating?, forPhoto photoID: Int64, at date: Date = Date()
    ) throws -> RatingWriteResult {
        try pool.write { db in
            try Self.applyRating(stars, photoID: photoID, at: date, db: db).result
        }
    }

    /// Écrit plusieurs notes dans **une** transaction. Une erreur annule tout.
    /// Les doublons sont écartés (le premier gagne). Une entrée vide ne fait rien et ne lève pas.
    /// Une photo absente est ignorée (`missing`) ; les autres sont écrites.
    @discardableResult
    public func setRatings(
        _ changes: [RatingChange], at date: Date = Date()
    ) throws -> GroupRatingResult {
        var seen = Set<Int64>()
        var unique: [RatingChange] = []
        unique.reserveCapacity(changes.count)
        for change in changes where seen.insert(change.photoID).inserted {
            unique.append(change)
        }
        if unique.isEmpty {
            return GroupRatingResult(changed: [], unchanged: [], missing: [], previous: [])
        }
        return try pool.write { db in
            var changed: [Int64] = []
            var unchanged: [Int64] = []
            var missing: [Int64] = []
            var previous: [PreviousRating] = []
            for change in unique {
                let applied = try Self.applyRating(change.stars, photoID: change.photoID, at: date, db: db)
                switch applied.result {
                case .changed:
                    changed.append(change.photoID)
                    previous.append(PreviousRating(photoID: change.photoID, stars: applied.previous))
                case .unchanged:
                    unchanged.append(change.photoID)
                case .photoNotFound:
                    missing.append(change.photoID)
                }
            }
            return GroupRatingResult(changed: changed, unchanged: unchanged, missing: missing, previous: previous)
        }
    }

    static func applyRating(
        _ stars: PhotoRating?, photoID: Int64, at date: Date, db: Database
    ) throws -> (result: RatingWriteResult, previous: PhotoRating?) {
        guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [photoID]) != nil
        else { return (.photoNotFound, nil) }
        let current = try Int.fetchOne(
            db, sql: "SELECT stars FROM cull_rating WHERE asset_id = ?", arguments: [photoID]
        )
        let previous = current.flatMap(PhotoRating.init)
        if current == stars?.value { return (.unchanged, previous) }
        guard let stars else {
            try db.execute(sql: "DELETE FROM cull_rating WHERE asset_id = ?", arguments: [photoID])
            return (.changed, previous)
        }
        try db.execute(sql: """
            INSERT INTO cull_rating (asset_id, stars, updated_at) VALUES (?, ?, ?)
            ON CONFLICT(asset_id) DO UPDATE SET
                stars = excluded.stars,
                updated_at = excluded.updated_at
            """, arguments: [photoID, stars.value, date.timeIntervalSince1970])
        return (.changed, previous)
    }

    static func fetchRatings(libraryID: Int64, db: Database) throws -> [Int64: PhotoRating] {
        var result: [Int64: PhotoRating] = [:]
        for row in try Row.fetchAll(db, sql: """
            SELECT r.asset_id AS id, r.stars AS stars FROM cull_rating r
            JOIN src_asset a ON a.id = r.asset_id
            WHERE a.root_id = ?
            """, arguments: [libraryID]) {
            let id: Int64 = row["id"]
            let stars: Int = row["stars"]
            if let value = PhotoRating(stars) { result[id] = value }
        }
        return result
    }

    /// Notes de la bibliothèque affichée. Une valeur n'est publiée que si elle diffère de la précédente.
    public func observeRatings(
        inLibrary libraryID: Int64,
        onChange: @escaping @MainActor ([Int64: PhotoRating]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchRatings(libraryID: libraryID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { ratings in MainActor.assumeIsolated { onChange(ratings) } }
        )
        return CatalogSubscription(cancellable)
    }
}
