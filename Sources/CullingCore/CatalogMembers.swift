import Foundation
import GRDB

// Slice 005 : collections manuelles. Une seule table, `cull_member` (famille `cull_` : choix de
// l'utilisateur, **non recalculable**), qui lie l'identifiant interne d'une photo
// (`src_asset.id`) à une collection `manual` de `cull_collection`.
//
// Identité (`specs/005-manual-collections/research.md`, section 2) : l'appartenance suit le
// modèle de `cull_decision`. `asset_id` n'a PAS de clé étrangère : supprimer une photo ne détruit
// ni ne bloque l'appartenance, qui devient un membre « introuvable ». `src_asset.id` est
// AUTOINCREMENT : un identifiant supprimé n'est jamais réutilisé, donc une appartenance orpheline
// ne s'attache à aucune photo créée plus tard (aucun rapprochement automatique). Limite assumée : une photo **réécrite sur place**
// (même chemin) garde son identifiant, donc ses appartenances. `rel_path` n'est qu'une copie de
// contexte : il nomme un membre introuvable, il ne rattache jamais rien.
//
// Ce code n'écrit jamais `cull_decision`, `src_*`, ni un fichier ; une découverte, une lecture
// ou une actualisation n'écrivent jamais d'appartenance.

extension Catalog {
    // MARK: - Migration v5

    static func createMemberTable(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE cull_member (
                collection_id INTEGER NOT NULL REFERENCES cull_collection(id) ON DELETE CASCADE,
                asset_id INTEGER NOT NULL CHECK (asset_id > 0),
                added_at REAL NOT NULL,
                rel_path TEXT NOT NULL
                    CHECK (length(rel_path) > 0 AND substr(rel_path, 1, 1) <> '/'),
                PRIMARY KEY (collection_id, asset_id)
            );
            CREATE INDEX cull_member_asset ON cull_member(asset_id);
            """)
    }

    // MARK: - Écriture

    /// Crée une collection manuelle vide ; si `addingPhotoID` est donné, y ajoute la photo **dans la
    /// même transaction** : tout ou rien. Une photo introuvable ou d'une autre bibliothèque
    /// n'écrit rien (aucune collection vide n'est laissée).
    @discardableResult
    public func createManualCollection(
        libraryID: Int64, name rawName: String, addingPhotoID: Int64? = nil, at date: Date = Date()
    ) throws -> PhotoCollection {
        let (name, key) = try CollectionName.validate(rawName)
        do {
            return try pool.write { db in
                if try Self.nameKeyExists(key, inLibrary: libraryID, excluding: nil, db: db) {
                    throw CollectionError.nameTaken
                }
                try db.execute(sql: """
                    INSERT INTO cull_collection
                        (library_id, name, name_key, kind, rule_version, rule_json, created_at)
                    VALUES (?, ?, ?, 'manual', NULL, NULL, ?)
                    """, arguments: [libraryID, name, key, date.timeIntervalSince1970])
                let id = db.lastInsertedRowID
                if let photoID = addingPhotoID {
                    _ = try Self.insertMember(photoID, collectionID: id, libraryID: libraryID, at: date, db: db)
                }
                return try Self.fetchCollection(id: id, db: db)!
            }
        } catch let error as DatabaseError where error.extendedResultCode == .SQLITE_CONSTRAINT_UNIQUE {
            throw CollectionError.nameTaken
        }
    }

    /// Ajoute **une** photo à une collection manuelle. Garde, dans la même transaction que
    /// l'écriture : la collection existe et est manuelle ; la photo existe ; elle est de la bibliothèque
    /// de la collection. `INSERT OR IGNORE` : une photo déjà membre ne change ni la date ni le chemin
    /// copié et ne provoque pas d'erreur.
    @discardableResult
    public func addPhoto(
        _ photoID: Int64, toCollection collectionID: Int64, at date: Date = Date()
    ) throws -> MemberAddResult {
        try pool.write { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT library_id, kind FROM cull_collection WHERE id = ?", arguments: [collectionID]
            ) else { throw CollectionError.notFound }
            guard (row["kind"] as String) == CollectionKind.manual.rawValue else { throw CollectionError.notManual }
            return try Self.insertMember(
                photoID, collectionID: collectionID, libraryID: row["library_id"], at: date, db: db
            )
        }
    }

    /// Ajoute plusieurs photos à une collection manuelle dans **une** transaction.
    /// Les gardes de collection sont évaluées une fois. Une photo absente est `missing` ;
    /// une photo d'une autre bibliothèque annule **tout**. Les doublons sont écartés (le premier gagne).
    /// Une entrée vide ne fait rien et ne lève pas. `INSERT OR IGNORE` : un membre existant ne change ni de date ni de chemin.
    @discardableResult
    public func addPhotos(
        _ ids: [Int64], toCollection collectionID: Int64, at date: Date = Date()
    ) throws -> GroupMemberAddResult {
        var seen = Set<Int64>()
        var unique: [Int64] = []
        unique.reserveCapacity(ids.count)
        for id in ids where seen.insert(id).inserted { unique.append(id) }
        if unique.isEmpty {
            return GroupMemberAddResult(added: [], alreadyMember: [], missing: [])
        }
        return try pool.write { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT library_id, kind FROM cull_collection WHERE id = ?", arguments: [collectionID]
            ) else { throw CollectionError.notFound }
            guard (row["kind"] as String) == CollectionKind.manual.rawValue else { throw CollectionError.notManual }
            return try Self.insertMembers(
                unique, collectionID: collectionID, libraryID: row["library_id"], at: date, db: db
            )
        }
    }

    /// Slice 079 : crée une collection manuelle **et** y ajoute `ids` dans **une seule** transaction, avec le
    /// texte de la recherche par contenu qui l'a remplie (`sourceQuery`, provenance seulement). Mêmes règles
    /// que `addPhotos` : doublons écartés, photo absente comptée `missing`, photo d'une autre bibliothèque :
    /// **rien** n'est écrit, pas même la collection. Nom refusé : rien n'est écrit.
    @discardableResult
    public func createManualCollection(
        libraryID: Int64, name rawName: String, addingPhotoIDs ids: [Int64], sourceQuery: String?,
        at date: Date = Date()
    ) throws -> (collection: PhotoCollection, result: GroupMemberAddResult) {
        let (name, key) = try CollectionName.validate(rawName)
        var seen = Set<Int64>()
        let unique = ids.filter { seen.insert($0).inserted }
        do {
            return try pool.write { db in
                if try Self.nameKeyExists(key, inLibrary: libraryID, excluding: nil, db: db) {
                    throw CollectionError.nameTaken
                }
                try db.execute(sql: """
                    INSERT INTO cull_collection
                        (library_id, name, name_key, kind, rule_version, rule_json, created_at, source_query)
                    VALUES (?, ?, ?, 'manual', NULL, NULL, ?, ?)
                    """, arguments: [libraryID, name, key, date.timeIntervalSince1970, sourceQuery])
                let id = db.lastInsertedRowID
                let result = try Self.insertMembers(unique, collectionID: id, libraryID: libraryID, at: date, db: db)
                return (try Self.fetchCollection(id: id, db: db)!, result)
            }
        } catch let error as DatabaseError where error.extendedResultCode == .SQLITE_CONSTRAINT_UNIQUE {
            throw CollectionError.nameTaken
        }
    }

    /// Boucle commune à `addPhotos` et à la création remplie : `ids` sans doublons, dans la transaction appelante.
    private static func insertMembers(
        _ ids: [Int64], collectionID: Int64, libraryID: Int64, at date: Date, db: Database
    ) throws -> GroupMemberAddResult {
        var added: [Int64] = []
        var already: [Int64] = []
        var missing: [Int64] = []
        for id in ids {
            guard try Row.fetchOne(
                db, sql: "SELECT id FROM src_asset WHERE id = ?", arguments: [id]
            ) != nil else {
                missing.append(id)
                continue
            }
            switch try insertMember(id, collectionID: collectionID, libraryID: libraryID, at: date, db: db) {
            case .added: added.append(id)
            case .alreadyMember: already.append(id)
            }
        }
        return GroupMemberAddResult(added: added, alreadyMember: already, missing: missing)
    }

    private static func insertMember(
        _ photoID: Int64, collectionID: Int64, libraryID: Int64, at date: Date, db: Database
    ) throws -> MemberAddResult {
        guard let photo = try Row.fetchOne(
            db, sql: "SELECT root_id, rel_path FROM src_asset WHERE id = ?", arguments: [photoID]
        ) else { throw CollectionError.photoNotFound }
        guard (photo["root_id"] as Int64) == libraryID else { throw CollectionError.photoInOtherLibrary }
        try db.execute(sql: """
            INSERT OR IGNORE INTO cull_member (collection_id, asset_id, added_at, rel_path)
            VALUES (?, ?, ?, ?)
            """, arguments: [collectionID, photoID, date.timeIntervalSince1970, photo["rel_path"] as String])
        return db.changesCount == 1 ? .added : .alreadyMember
    }

    /// Retire l'appartenance, et elle seule : ni photo, ni décision, ni mot-clé, ni fichier, ni
    /// autre appartenance.
    @discardableResult
    public func removePhoto(_ photoID: Int64, fromCollection collectionID: Int64) throws -> MemberRemoveResult {
        try pool.write { db in
            guard try Self.collectionExists(collectionID, db: db) else { throw CollectionError.notFound }
            try db.execute(
                sql: "DELETE FROM cull_member WHERE collection_id = ? AND asset_id = ?",
                arguments: [collectionID, photoID]
            )
            return db.changesCount == 0 ? .notAMember : .removed
        }
    }

    /// Oublie les membres **introuvables** de cette collection (photo absente de `src_asset` de la
    /// bibliothèque), et eux seuls. Renvoie leur nombre.
    ///
    /// Slice 008 : l'appartenance d'une photo **mise à part et en attente de rapprochement**
    /// (`cull_relocation.state = 'open'`) n'est **jamais** retirée ici, même si l'appel est direct : c'est la
    /// donnée qu'un rattachement doit restituer. Le garde est dans la requête elle-même, donc aussi pour une
    /// confirmation ouverte avant que le départ n'existe.
    @discardableResult
    public func forgetMissingMembers(inCollection collectionID: Int64) throws -> Int {
        try pool.write { db in
            guard try Self.collectionExists(collectionID, db: db) else { throw CollectionError.notFound }
            try db.execute(sql: """
                DELETE FROM cull_member WHERE collection_id = ?
                AND asset_id NOT IN (
                    SELECT a.id FROM src_asset a
                    WHERE a.root_id = (SELECT library_id FROM cull_collection WHERE id = ?)
                )
                AND asset_id NOT IN (SELECT photo_id FROM cull_relocation WHERE state = 'open')
                """, arguments: [collectionID, collectionID])
            return db.changesCount
        }
    }

    // MARK: - Lecture

    /// **Une seule requête** de contenu : la grille d'une collection et son nombre (`COUNT` de celle-ci)
    /// sont le même ensemble. Seuls les membres dont la photo est dans `src_asset` de la bibliothèque
    /// de la collection y figurent, dans l'ordre de la bibliothèque.
    static let memberPhotoIDsSQL = """
        SELECT a.id FROM cull_member m
        JOIN cull_collection c ON c.id = m.collection_id
        JOIN src_asset a ON a.id = m.asset_id AND a.root_id = c.library_id
        WHERE m.collection_id = ?
        ORDER BY a.rel_path COLLATE NOCASE, a.rel_path
        """

    /// Identifiants des photos présentes de la collection, dans l'ordre de la bibliothèque.
    public func photoIDs(inCollection collectionID: Int64) throws -> [Int64] {
        try pool.read { db in
            guard try Self.collectionExists(collectionID, db: db) else { throw CollectionError.notFound }
            return try Self.fetchMemberPhotoIDs(collectionID: collectionID, db: db)
        }
    }

    /// Membres introuvables de la collection, par ancien chemin.
    public func missingMembers(inCollection collectionID: Int64) throws -> [MissingMember] {
        try pool.read { db in
            guard try Self.collectionExists(collectionID, db: db) else { throw CollectionError.notFound }
            return try Self.fetchMissingMembers(collectionID: collectionID, db: db)
        }
    }

    /// Collections manuelles de la bibliothèque, avec leur nombre de photos présentes et leurs
    /// membres introuvables, lus ensemble. Jamais celles d'une autre bibliothèque.
    public func manualCollectionSummaries(inLibrary libraryID: Int64) throws -> [ManualCollectionSummary] {
        try pool.read { db in try Self.fetchManualSummaries(libraryID: libraryID, db: db) }
    }

    /// Identifiants des collections manuelles de la bibliothèque qui contiennent la photo.
    public func collectionIDs(containingPhoto photoID: Int64, inLibrary libraryID: Int64) throws -> [Int64] {
        try pool.read { db in try Self.fetchCollectionIDs(containing: photoID, libraryID: libraryID, db: db) }
    }

    // MARK: - Observations (thread principal)

    /// Liste, nombres et introuvables de la section « COLLECTIONS » : **une seule** observation,
    /// publiée seulement quand l'un d'eux change.
    public func observeManualCollections(
        inLibrary libraryID: Int64,
        onChange: @escaping @MainActor ([ManualCollectionSummary]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchManualSummaries(libraryID: libraryID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { summaries in MainActor.assumeIsolated { onChange(summaries) } }
        )
        return CatalogSubscription(cancellable)
    }

    /// Photos présentes de la collection affichée, publiées seulement quand elles changent.
    public func observeMemberPhotoIDs(
        inCollection collectionID: Int64, onChange: @escaping @MainActor ([Int64]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchMemberPhotoIDs(collectionID: collectionID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { ids in MainActor.assumeIsolated { onChange(ids) } }
        )
        return CatalogSubscription(cancellable)
    }

    /// Collections manuelles qui contiennent la photo (bloc « Collections » de la photo).
    public func observeCollectionIDs(
        containingPhoto photoID: Int64, inLibrary libraryID: Int64,
        onChange: @escaping @MainActor ([Int64]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchCollectionIDs(containing: photoID, libraryID: libraryID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { ids in MainActor.assumeIsolated { onChange(ids) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Interne

    private static func collectionExists(_ id: Int64, db: Database) throws -> Bool {
        try Int.fetchOne(db, sql: "SELECT 1 FROM cull_collection WHERE id = ?", arguments: [id]) != nil
    }

    static func fetchMemberPhotoIDs(collectionID: Int64, db: Database) throws -> [Int64] {
        try Int64.fetchAll(db, sql: memberPhotoIDsSQL, arguments: [collectionID])
    }

    static func fetchMissingMembers(collectionID: Int64, db: Database) throws -> [MissingMember] {
        try Row.fetchAll(db, sql: """
            SELECT m.asset_id, m.rel_path,
                EXISTS (SELECT 1 FROM cull_relocation r WHERE r.photo_id = m.asset_id AND r.state = 'open') AS awaits
            FROM cull_member m
            JOIN cull_collection c ON c.id = m.collection_id
            WHERE m.collection_id = ? AND NOT EXISTS (
                SELECT 1 FROM src_asset a WHERE a.id = m.asset_id AND a.root_id = c.library_id
            )
            ORDER BY m.rel_path COLLATE NOCASE, m.rel_path, m.asset_id
            """, arguments: [collectionID]).map {
            MissingMember(assetID: $0["asset_id"], relativePath: $0["rel_path"], awaitsRelocation: ($0["awaits"] as Int) != 0)
        }
    }

    static func fetchCollectionIDs(containing photoID: Int64, libraryID: Int64, db: Database) throws -> [Int64] {
        try Int64.fetchAll(db, sql: """
            SELECT c.id FROM cull_member m JOIN cull_collection c ON c.id = m.collection_id
            WHERE m.asset_id = ? AND c.library_id = ? AND c.kind = 'manual'
            ORDER BY c.id
            """, arguments: [photoID, libraryID])
    }

    static func fetchManualSummaries(libraryID: Int64, db: Database) throws -> [ManualCollectionSummary] {
        let items = try Row.fetchAll(db, sql: """
            SELECT * FROM cull_collection WHERE library_id = ? AND kind = 'manual'
            """, arguments: [libraryID]).compactMap(collection(from:))
        let locale = AppLocale.formatting
        let sorted = items.sorted { lhs, rhs in
            let order = lhs.name.compare(rhs.name, options: [.caseInsensitive], range: nil, locale: locale)
            if order != .orderedSame { return order == .orderedAscending }
            return lhs.id < rhs.id
        }
        return try sorted.map { collection in
            let present = try Int.fetchOne(
                db, sql: "SELECT COUNT(*) FROM (\(memberPhotoIDsSQL))", arguments: [collection.id]
            ) ?? 0
            return ManualCollectionSummary(
                collection: collection, presentCount: present,
                missing: try fetchMissingMembers(collectionID: collection.id, db: db)
            )
        }
    }
}
