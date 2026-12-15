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

    /// Effacement volontaire. Une photo sans ligne ici et sans `cull_rating` n'a pas été effacée.
    static func createRatingClearTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE cull_rating_clear (
                asset_id INTEGER PRIMARY KEY,
                identity TEXT NOT NULL,
                cleared_at REAL NOT NULL
            );
            """)
    }

    /// Dernier accord entre la note de Culling et celle du fichier. Pas une note.
    static func createRatingSyncTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE cull_rating_sync (
                asset_id INTEGER PRIMARY KEY,
                agreed INTEGER NOT NULL CHECK (agreed IN (0, 1)),
                agreed_code TEXT,
                agreed_stars INTEGER,
                agreed_clear INTEGER NOT NULL CHECK (agreed_clear IN (0, 1)),
                pending_file_code TEXT,
                relation TEXT NOT NULL CHECK (relation IN (
                    'synced','needsWrite','conflict','unreadable','unsupported'
                )),
                observed_code TEXT,
                updated_at REAL NOT NULL
            );
            """)
    }

    /// Note lue, distincte de l'intention. Pas une écriture dans le fichier.
    static func createFileRatingTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE src_file_rating (
                asset_id INTEGER PRIMARY KEY,
                image_token TEXT NOT NULL,
                image_failed INTEGER NOT NULL CHECK (image_failed IN (0, 1)),
                sidecar_token TEXT,
                sidecar_failed INTEGER NOT NULL CHECK (sidecar_failed IN (0, 1)),
                read_at REAL NOT NULL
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
            let result = try Self.applyRating(stars, photoID: photoID, at: date, db: db).result
            if result != .photoNotFound {
                try Self.reconcileRating(photoID: photoID, previousFileCode: nil, at: date, db: db)
            }
            return result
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
                let mark = try Self.clearMark(change.photoID, db: db)
                let applied = try Self.applyRating(change.stars, photoID: change.photoID, at: date, db: db)
                switch applied.result {
                case .changed:
                    changed.append(change.photoID)
                    previous.append(PreviousRating(photoID: change.photoID, stars: applied.previous, clear: mark))
                    try Self.reconcileRating(photoID: change.photoID, previousFileCode: nil, at: date, db: db)
                case .unchanged:
                    unchanged.append(change.photoID)
                    try Self.reconcileRating(photoID: change.photoID, previousFileCode: nil, at: date, db: db)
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
        let clear = try clearMark(photoID, db: db)
        if current == stars?.value {
            if stars != nil, clear != nil {
                try db.execute(sql: "DELETE FROM cull_rating_clear WHERE asset_id = ?", arguments: [photoID])
                return (.changed, previous)
            }
            return (.unchanged, previous)
        }
        guard let stars else {
            try db.execute(sql: "DELETE FROM cull_rating WHERE asset_id = ?", arguments: [photoID])
            return (.changed, previous)
        }
        try db.execute(sql: "DELETE FROM cull_rating_clear WHERE asset_id = ?", arguments: [photoID])
        try db.execute(sql: """
            INSERT INTO cull_rating (asset_id, stars, updated_at) VALUES (?, ?, ?)
            ON CONFLICT(asset_id) DO UPDATE SET
                stars = excluded.stars,
                updated_at = excluded.updated_at
            """, arguments: [photoID, stars.value, date.timeIntervalSince1970])
        return (.changed, previous)
    }

    static func clearMark(_ photoID: Int64, db: Database) throws -> RatingClearMark? {
        try Row.fetchOne(
            db, sql: "SELECT identity, cleared_at FROM cull_rating_clear WHERE asset_id = ?", arguments: [photoID]
        ).map { RatingClearMark(identity: $0["identity"], clearedAt: $0["cleared_at"]) }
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

    /// Effacement explicite. N'écrit aucun fichier. Une photo déjà sans intention
    /// et dont l'appelant ne veut pas d'effacement ne doit pas être passée ici.
    @discardableResult
    public func clearRating(
        forPhoto photoID: Int64, identity: String, at date: Date = Date()
    ) throws -> RatingWriteResult {
        try pool.write { db in
            let result = try Self.applyClear(photoID: photoID, identity: identity, at: date, db: db)
            if result != .photoNotFound {
                try Self.reconcileRating(photoID: photoID, previousFileCode: nil, at: date, db: db)
            }
            return result
        }
    }

    @discardableResult
    public func clearRatings(
        _ requests: [(photoID: Int64, identity: String)], at date: Date = Date()
    ) throws -> GroupRatingResult {
        try pool.write { db in
            var seen = Set<Int64>()
            var changed: [Int64] = []
            var unchanged: [Int64] = []
            var missing: [Int64] = []
            var previous: [PreviousRating] = []
            for request in requests where seen.insert(request.photoID).inserted {
                let stars = try Self.ratingValue(request.photoID, db: db)
                let mark = try Self.clearMark(request.photoID, db: db)
                let applied = try Self.applyClear(
                    photoID: request.photoID, identity: request.identity, at: date, db: db
                )
                switch applied {
                case .changed:
                    changed.append(request.photoID)
                    previous.append(PreviousRating(photoID: request.photoID, stars: stars, clear: mark))
                    try Self.reconcileRating(photoID: request.photoID, previousFileCode: nil, at: date, db: db)
                case .unchanged:
                    unchanged.append(request.photoID)
                    try Self.reconcileRating(photoID: request.photoID, previousFileCode: nil, at: date, db: db)
                case .photoNotFound:
                    missing.append(request.photoID)
                }
            }
            return GroupRatingResult(changed: changed, unchanged: unchanged, missing: missing, previous: previous)
        }
    }

    /// Retire l'intention locale. Le fichier n'est pas modifié. La note affichée redevient celle des métadonnées.
    @discardableResult
    public func releaseRatings(_ photoIDs: [Int64]) throws -> GroupRatingResult {
        try pool.write { db in
            var seen = Set<Int64>()
            var changed: [Int64] = []
            var unchanged: [Int64] = []
            var missing: [Int64] = []
            var previous: [PreviousRating] = []
            for photoID in photoIDs where seen.insert(photoID).inserted {
                guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [photoID]) != nil
                else { missing.append(photoID); continue }
                let stars = try Self.ratingValue(photoID, db: db)
                let mark = try Self.clearMark(photoID, db: db)
                guard stars != nil || mark != nil else { unchanged.append(photoID); continue }
                try db.execute(sql: "DELETE FROM cull_rating WHERE asset_id = ?", arguments: [photoID])
                try db.execute(sql: "DELETE FROM cull_rating_clear WHERE asset_id = ?", arguments: [photoID])
                try Self.reconcileRating(photoID: photoID, previousFileCode: nil, at: Date(), db: db)
                changed.append(photoID)
                previous.append(PreviousRating(photoID: photoID, stars: stars, clear: mark))
            }
            return GroupRatingResult(changed: changed, unchanged: unchanged, missing: missing, previous: previous)
        }
    }

    /// Remet exactement l'intention d'avant un groupe. N'écrit aucun fichier.
    public func restoreRatings(_ previous: [PreviousRating], at date: Date = Date()) throws -> GroupRatingResult {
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
            return GroupRatingResult(changed: changed, unchanged: [], missing: missing, previous: [])
        }
    }

    public func ratingClears(inLibrary libraryID: Int64) throws -> [Int64: String] {
        try pool.read { db in try Self.fetchClears(libraryID: libraryID, db: db) }
    }

    public func observeRatingClears(
        inLibrary libraryID: Int64,
        onChange: @escaping @MainActor ([Int64: String]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchClears(libraryID: libraryID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { clears in MainActor.assumeIsolated { onChange(clears) } }
        )
        return CatalogSubscription(cancellable)
    }

    public func fileRatings(inLibrary libraryID: Int64) throws -> [Int64: FileRatingRead] {
        try pool.read { db in try Self.fetchFileRatings(libraryID: libraryID, db: db) }
    }

    public func observeFileRatings(
        inLibrary libraryID: Int64,
        onChange: @escaping @MainActor ([Int64: FileRatingRead]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchFileRatings(libraryID: libraryID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { ratings in MainActor.assumeIsolated { onChange(ratings) } }
        )
        return CatalogSubscription(cancellable)
    }

    static func storeFileRating(
        _ read: FileRatingRead, photoID: Int64, readAt: Date, db: Database, preserveLocal: Bool = false,
        adopt: Bool = false
    ) throws {
        // Une lecture commencée avant la note déjà rangée ne la remplace pas,
        // et ne rapproche pas non plus la note locale.
        if let existingReadAt = try Double.fetchOne(
            db, sql: "SELECT read_at FROM src_file_rating WHERE asset_id = ?", arguments: [photoID]
        ), existingReadAt > readAt.timeIntervalSince1970 {
            return
        }
        var imageToken = read.imageToken
        let imageFailed = read.imageFailed
        var sidecarToken = read.sidecarToken
        let sidecarFailed = read.sidecarFailed
        let existing = try Row.fetchOne(
            db, sql: "SELECT image_token, sidecar_token FROM src_file_rating WHERE asset_id = ?", arguments: [photoID]
        )
        if let existing {
            if imageFailed, let kept = ExternalRatingToken(code: existing["image_token"]), kept.isRemembered, !imageToken.isRemembered {
                imageToken = kept
            }
            if sidecarFailed, let code: String = existing["sidecar_token"],
               let kept = ExternalRatingToken(code: code), kept.isRemembered,
               sidecarToken?.isRemembered != true {
                sidecarToken = kept
            }
        }
        let previousCode: String? = existing?["image_token"]
        try db.execute(sql: """
            INSERT INTO src_file_rating (asset_id, image_token, image_failed, sidecar_token, sidecar_failed, read_at)
            VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT(asset_id) DO UPDATE SET
                image_token = excluded.image_token,
                image_failed = excluded.image_failed,
                sidecar_token = excluded.sidecar_token,
                sidecar_failed = excluded.sidecar_failed,
                read_at = excluded.read_at
            """, arguments: [
                photoID, imageToken.code, imageFailed ? 1 : 0, sidecarToken?.code, sidecarFailed ? 1 : 0,
                readAt.timeIntervalSince1970,
            ])
        try reconcileRating(
            photoID: photoID, previousFileCode: previousCode, at: readAt, db: db, preserveLocal: preserveLocal,
            adopt: adopt
        )
    }

    /// Range plusieurs notes relues. Chaque photo est rapprochée de son dernier accord.
    public func recordReadRatings(_ reads: [Int64: FileRatingRead], at date: Date = Date()) throws {
        guard !reads.isEmpty else { return }
        try pool.write { db in
            for (photoID, read) in reads {
                guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [photoID]) != nil
                else { continue }
                try Self.storeFileRating(read, photoID: photoID, readAt: date, db: db)
            }
        }
    }

    /// Slice 072 : notes lues au moment d'écrire, plus récentes que la note locale (écriture abandonnée).
    /// Chacune devient la note de Culling si elle est lisible.
    public func adoptFileRatings(_ reads: [Int64: FileRatingRead], at date: Date = Date()) throws {
        guard !reads.isEmpty else { return }
        try pool.write { db in
            for (photoID, read) in reads {
                guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [photoID]) != nil
                else { continue }
                try Self.storeFileRating(read, photoID: photoID, readAt: date, db: db, adopt: true)
            }
        }
    }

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
                SELECT image_token, image_failed, sidecar_token, sidecar_failed
                FROM src_file_rating WHERE asset_id = ?
                """, arguments: [photoID]
        ) else { return }
        let image = ExternalRatingToken(code: row["image_token"]) ?? .invalid
        let sidecarCode: String? = row["sidecar_token"]
        let read = FileRatingRead(
            imageToken: image,
            imageFailed: (row["image_failed"] as Int) == 1,
            sidecarToken: sidecarCode.flatMap(ExternalRatingToken.init(code:)),
            sidecarFailed: (row["sidecar_failed"] as Int) == 1
        )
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

    private static func applyClear(
        photoID: Int64, identity: String, at date: Date, db: Database
    ) throws -> RatingWriteResult {
        guard try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [photoID]) != nil
        else { return .photoNotFound }
        let stars = try ratingValue(photoID, db: db)
        let mark = try clearMark(photoID, db: db)
        if stars == nil, mark?.identity == identity { return .unchanged }
        try db.execute(sql: "DELETE FROM cull_rating WHERE asset_id = ?", arguments: [photoID])
        try db.execute(sql: """
            INSERT INTO cull_rating_clear (asset_id, identity, cleared_at) VALUES (?, ?, ?)
            ON CONFLICT(asset_id) DO UPDATE SET
                identity = excluded.identity,
                cleared_at = excluded.cleared_at
            """, arguments: [photoID, identity, date.timeIntervalSince1970])
        return .changed
    }

    private static func ratingValue(_ photoID: Int64, db: Database) throws -> PhotoRating? {
        try Int.fetchOne(
            db, sql: "SELECT stars FROM cull_rating WHERE asset_id = ?", arguments: [photoID]
        ).flatMap(PhotoRating.init)
    }

    static func fetchClears(libraryID: Int64, db: Database) throws -> [Int64: String] {
        var result: [Int64: String] = [:]
        for row in try Row.fetchAll(db, sql: """
            SELECT c.asset_id AS id, c.identity AS identity FROM cull_rating_clear c
            JOIN src_asset a ON a.id = c.asset_id
            WHERE a.root_id = ?
            """, arguments: [libraryID]) {
            let id: Int64 = row["id"]
            result[id] = row["identity"]
        }
        return result
    }

    static func fetchFileRatings(libraryID: Int64, db: Database) throws -> [Int64: FileRatingRead] {
        var result: [Int64: FileRatingRead] = [:]
        for row in try Row.fetchAll(db, sql: """
            SELECT r.asset_id AS id, r.image_token AS image, r.image_failed AS image_failed,
                   r.sidecar_token AS sidecar, r.sidecar_failed AS sidecar_failed, r.read_at AS read_at
            FROM src_file_rating r
            JOIN src_asset a ON a.id = r.asset_id
            WHERE a.root_id = ?
            """, arguments: [libraryID]) {
            let id: Int64 = row["id"]
            let image = ExternalRatingToken(code: row["image"]) ?? .invalid
            let sidecarCode: String? = row["sidecar"]
            let readStamp: Double? = row["read_at"]
            let readAt = readStamp.map { Date(timeIntervalSince1970: $0) }
            result[id] = FileRatingRead(
                imageToken: image,
                imageFailed: (row["image_failed"] as Int) == 1,
                sidecarToken: sidecarCode.flatMap(ExternalRatingToken.init(code:)),
                sidecarFailed: (row["sidecar_failed"] as Int) == 1,
                readAt: readAt
            )
        }
        return result
    }
}
