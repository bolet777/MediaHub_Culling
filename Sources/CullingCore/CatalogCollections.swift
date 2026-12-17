import Foundation
import GRDB

// Slice 004 : collections intelligentes dans le catalogue privé. Une seule table,
// `cull_collection` (famille `cull_` : choix de l'utilisateur, **non recalculable**).
// Ce code n'écrit jamais `cull_decision`, `src_asset` ni les tables de mots-clés, et
// ne touche aucun fichier (`specs/004-smart-collections/data-model.md`).

extension Catalog {
    // MARK: - Migration v4

    static func createCollectionTable(in db: Database) throws {
        // `library_id` désigne `src_root.id` SANS clé étrangère, comme `cull_decision.asset_id`.
        // Retirer une bibliothèque de la liste masque sa ligne : les collections restent.
        // Une cascade les détruirait.
        // `kind = 'manual'` était réservé en 004 (SQLite ne sait pas élargir un `CHECK`
        // sans reconstruire la table) ; la slice 005 l'écrit (`CatalogMembers.swift`).
        try db.execute(sql: """
            CREATE TABLE cull_collection (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                library_id INTEGER NOT NULL CHECK (library_id > 0),
                name TEXT NOT NULL CHECK (length(name) BETWEEN 1 AND 80),
                name_key TEXT NOT NULL CHECK (length(name_key) > 0),
                kind TEXT NOT NULL CHECK (kind IN ('smart', 'manual')),
                rule_version INTEGER,
                rule_json TEXT,
                created_at REAL NOT NULL,
                UNIQUE (library_id, name_key),
                CHECK (kind = 'manual' OR (rule_version IS NOT NULL AND rule_json IS NOT NULL))
            );
            CREATE INDEX cull_collection_library ON cull_collection(library_id);
            """)
    }

    // MARK: - Écriture

    /// Crée une collection intelligente de la bibliothèque, dont la règle est le mot-clé
    /// `components` (descendants compris). Une seule transaction : le nom pris est refusé
    /// **sans rien écrire**, et l'index unique tranche aussi entre deux créations simultanées.
    @discardableResult
    public func createSmartCollection(
        libraryID: Int64, name rawName: String, components: [String], at date: Date = Date()
    ) throws -> PhotoCollection {
        let (name, key) = try CollectionName.validate(rawName)
        guard CollectionRule.isUsable(components) else { throw CollectionError.emptyRule }
        let json = CollectionRule.canonicalJSON(components: components)
        return try insertSmartCollection(
            libraryID: libraryID, name: name, key: key, version: CollectionRule.currentVersion, json: json, date: date
        )
    }

    /// Slice 024 : crée une collection intelligente dont la règle est une combinaison de critères. Un mot-clé
    /// seul s'enregistre comme avant (version 1) ; toute autre combinaison, en version 2. Critères vides ou
    /// inutilisables : refusés, rien n'est écrit.
    @discardableResult
    public func createSmartCollection(
        libraryID: Int64, name rawName: String, criteria: FilterCriteria, at date: Date = Date()
    ) throws -> PhotoCollection {
        let (name, key) = try CollectionName.validate(rawName)
        guard let encoding = CollectionRule.encoding(of: criteria) else { throw CollectionError.emptyRule }
        return try insertSmartCollection(
            libraryID: libraryID, name: name, key: key, version: encoding.version, json: encoding.json, date: date
        )
    }

    /// Une seule transaction : le nom pris est refusé **sans rien écrire**, et l'index unique tranche aussi
    /// entre deux créations simultanées.
    private func insertSmartCollection(
        libraryID: Int64, name: String, key: String, version: Int, json: String, date: Date
    ) throws -> PhotoCollection {
        do {
            return try pool.write { db in
                if try Self.nameKeyExists(key, inLibrary: libraryID, excluding: nil, db: db) {
                    throw CollectionError.nameTaken
                }
                try db.execute(sql: """
                    INSERT INTO cull_collection
                        (library_id, name, name_key, kind, rule_version, rule_json, created_at)
                    VALUES (?, ?, ?, 'smart', ?, ?, ?)
                    """, arguments: [libraryID, name, key, version, json, date.timeIntervalSince1970])
                let id = db.lastInsertedRowID
                return try Self.fetchCollection(id: id, db: db)!
            }
        } catch let error as DatabaseError where error.extendedResultCode == .SQLITE_CONSTRAINT_UNIQUE {
            throw CollectionError.nameTaken
        }
    }

    /// Change **seulement** le nom (`name` et `name_key`). La règle, y compris une règle
    /// non reconnue, n'est pas relue ni réécrite. Garder le même nom, ou ne changer que
    /// la casse du sien, est permis.
    @discardableResult
    public func renameCollection(id: Int64, to rawName: String) throws -> PhotoCollection {
        let (name, key) = try CollectionName.validate(rawName)
        do {
            return try pool.write { db in
                guard let libraryID = try Int64.fetchOne(
                    db, sql: "SELECT library_id FROM cull_collection WHERE id = ?", arguments: [id]
                ) else { throw CollectionError.notFound }
                if try Self.nameKeyExists(key, inLibrary: libraryID, excluding: id, db: db) {
                    throw CollectionError.nameTaken
                }
                try db.execute(
                    sql: "UPDATE cull_collection SET name = ?, name_key = ? WHERE id = ?",
                    arguments: [name, key, id]
                )
                return try Self.fetchCollection(id: id, db: db)!
            }
        } catch let error as DatabaseError where error.extendedResultCode == .SQLITE_CONSTRAINT_UNIQUE {
            throw CollectionError.nameTaken
        }
    }

    /// Supprime la collection, et elle seule : ni photo, ni décision, ni mot-clé.
    public func deleteCollection(id: Int64) throws {
        try pool.write { db in
            try db.execute(sql: "DELETE FROM cull_collection WHERE id = ?", arguments: [id])
            if db.changesCount == 0 { throw CollectionError.notFound }
        }
    }

    // MARK: - Lecture

    /// Collections intelligentes de la bibliothèque, par nom (casse ignorée, ordre français).
    /// Jamais celles d'une autre bibliothèque.
    public func collections(inLibrary libraryId: Int64) throws -> [PhotoCollection] {
        try pool.read { db in try Self.fetchCollections(libraryId: libraryId, db: db) }
    }

    /// Les collections et leur nombre, lus **ensemble** dans une même transaction de lecture :
    /// le nombre est le `COUNT` de la requête du filtre (`photoIDsSQL`).
    public func collectionSummaries(inLibrary libraryId: Int64) throws -> [CollectionSummary] {
        try pool.read { db in try Self.fetchSummaries(libraryId: libraryId, db: db) }
    }

    /// Liste et nombres de la bibliothèque, publiés seulement quand l'un d'eux change : la
    /// lecture des mots-clés, qui écrit photo après photo, ne provoque aucune mise à jour
    /// de l'interface tant que les nombres ne bougent pas. **Une seule** observation pour
    /// toute la section.
    public func observeCollections(
        inLibrary libraryId: Int64,
        onChange: @escaping @MainActor ([CollectionSummary]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchSummaries(libraryId: libraryId, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { summaries in MainActor.assumeIsolated { onChange(summaries) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Interne

    static func nameKeyExists(
        _ key: String, inLibrary libraryID: Int64, excluding id: Int64?, db: Database
    ) throws -> Bool {
        try Int.fetchOne(db, sql: """
            SELECT 1 FROM cull_collection WHERE library_id = ? AND name_key = ? AND id IS NOT ?
            """, arguments: [libraryID, key, id]) != nil
    }

    static func fetchCollection(id: Int64, db: Database) throws -> PhotoCollection? {
        try Row.fetchOne(db, sql: "SELECT * FROM cull_collection WHERE id = ?", arguments: [id])
            .flatMap(collection(from:))
    }

    static func fetchCollections(libraryId: Int64, db: Database) throws -> [PhotoCollection] {
        let items = try Row.fetchAll(db, sql: """
            SELECT * FROM cull_collection WHERE library_id = ? AND kind = 'smart'
            """, arguments: [libraryId]).compactMap(collection(from:))
        let locale = AppLocale.formatting
        return items.sorted { lhs, rhs in
            let order = lhs.name.compare(rhs.name, options: [.caseInsensitive], range: nil, locale: locale)
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.id < rhs.id
        }
    }

    static func fetchSummaries(libraryId: Int64, db: Database) throws -> [CollectionSummary] {
        // Les données d'une combinaison (photos, décisions, notes) ne sont lues qu'une fois, et seulement
        // s'il existe une règle de la version 2 : sans elle, la lecture est celle d'avant. Les jours de prise
        // de vue (slice 081) ne sont lus que pour une règle qui porte une date.
        var context: FilterContext?
        var daysLoaded = false
        return try fetchCollections(libraryId: libraryId, db: db).map { collection in
            if case let .combined(criteria) = collection.rule {
                var loaded = try context ?? fetchFilterContext(libraryId: libraryId, db: db)
                if criteria.captureDays != nil, !daysLoaded {
                    loaded.captureDays = try fetchCaptureDaySnapshot(libraryId: libraryId, db: db).days
                    daysLoaded = true
                }
                context = loaded
                let keywordIDs = try criteria.keywordPathKey.map {
                    Set(try fetchPhotoIDs(libraryId: libraryId, pathKey: $0, db: db))
                } ?? []
                return CollectionSummary(
                    collection: collection, photoCount: loaded.matching(criteria, keywordIDs: keywordIDs).count
                )
            }
            // Une règle non reconnue n'est jamais évaluée : pas de nombre.
            guard let pathKey = collection.rule.pathKey else {
                return CollectionSummary(collection: collection, photoCount: nil)
            }
            let count = try Int.fetchOne(
                db, sql: "SELECT COUNT(*) FROM (\(photoIDsSQL))",
                arguments: photoIDArguments(libraryId: libraryId, pathKey: pathKey)
            ) ?? 0
            return CollectionSummary(collection: collection, photoCount: count)
        }
    }

    /// Les sources de l'affichage d'une combinaison : les mêmes lectures que les observations de l'interface.
    static func fetchFilterContext(libraryId: Int64, db: Database) throws -> FilterContext {
        FilterContext(
            photos: try fetchPhotos(libraryId: libraryId, db: db),
            decisions: try fetchDecisions(libraryId: libraryId, db: db),
            ratings: try fetchRatings(libraryID: libraryId, db: db),
            ratingClears: try fetchClears(libraryID: libraryId, db: db),
            fileRatings: try fetchFileRatings(libraryID: libraryId, db: db)
        )
    }

    static func collection(from row: Row) -> PhotoCollection? {
        guard let kind = CollectionKind(rawValue: row["kind"]) else { return nil }
        let rule: CollectionRule
        if let version: Int = row["rule_version"], let json: String = row["rule_json"] {
            rule = CollectionRule.parse(version: version, json: json)
        } else {
            rule = .unrecognized
        }
        return PhotoCollection(
            id: row["id"], libraryID: row["library_id"], name: row["name"], kind: kind,
            rule: rule, createdAt: Date(timeIntervalSince1970: row["created_at"]),
            sourceQuery: row["source_query"]
        )
    }
}
