import Foundation
import GRDB

/// Annule une observation du catalogue quand elle est libérée ou annulée.
public final class CatalogSubscription: @unchecked Sendable {
    private var cancellable: AnyDatabaseCancellable?

    init(_ cancellable: AnyDatabaseCancellable) {
        self.cancellable = cancellable
    }

    public func cancel() {
        cancellable?.cancel()
        cancellable = nil
    }

    deinit { cancel() }
}

public enum CatalogError: Error, Equatable {
    case emptyName
    case emptyBookmark
    case emptyPath
    case unsupportedExtension(String)
    case invalidRelativePath(String)
    case libraryNotFound
    /// Le dossier choisi pour l'écriture n'est pas celui du parcours.
    case writeGrantMismatch
    /// Chemin d'une bibliothèque retirée, mais les deux volumes sont connus et différents.
    /// Rien n'est écrit : la ligne masquée n'est pas une restauration.
    case withdrawnOnDifferentVolume
}

/// Catalogue SQLite privé de Culling (WAL), seul propriétaire de ses données.
/// Il crée `src_root` et `src_asset` (slice 001), `cull_decision` (slice
/// 002), les quatre tables `src_` de lecture des mots-clés (slice 003,
/// `CatalogKeywords.swift`), `cull_collection` (slice 004, `CatalogCollections.swift`) et
/// `cull_member` (slice 005, `CatalogMembers.swift`), les tables de rapprochement
/// (slice 008) et `ai_technical` (slice 013, `CatalogTechnical.swift`). Cette dernière
/// est une lecture recalculable, pas une décision et pas une note. Il n'écrit jamais
/// dans un dossier de photos.
public final class Catalog: @unchecked Sendable {
    public static let databaseFileName = "catalog.sqlite"

    /// Visible dans le module pour `CatalogKeywords.swift` (extension de la slice 003).
    let pool: DatabasePool
    public let databaseURL: URL

    /// Ouvre ou crée `catalog.sqlite` dans `directory` et applique les migrations.
    public init(directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        databaseURL = directory.appendingPathComponent(Self.databaseFileName)
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        pool = try DatabasePool(path: databaseURL.path, configuration: configuration)
        try Self.migrator.migrate(pool)
    }

    /// Dossier du catalogue : Application Support de l'application. Sous la
    /// sandbox, c'est le conteneur propre à Culling.
    public static func defaultDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        )
        return base.appendingPathComponent("MediaHubCulling", isDirectory: true)
    }

    // MARK: - Migrations

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1-src-root-src-asset") { db in
            try db.execute(sql: """
                CREATE TABLE src_root (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    kind TEXT NOT NULL CHECK (kind IN ('folder')),
                    name TEXT NOT NULL CHECK (length(name) > 0),
                    bookmark BLOB NOT NULL CHECK (length(bookmark) > 0),
                    volume_uuid TEXT,
                    last_path TEXT NOT NULL UNIQUE CHECK (length(last_path) > 0),
                    state TEXT NOT NULL CHECK (state IN ('online', 'missing', 'inaccessible'))
                );
                CREATE TABLE src_asset (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    root_id INTEGER NOT NULL REFERENCES src_root(id) ON DELETE CASCADE,
                    rel_path TEXT NOT NULL
                        CHECK (length(rel_path) > 0 AND substr(rel_path, 1, 1) <> '/'),
                    ext TEXT NOT NULL
                        CHECK (ext IN ('jpg','jpeg','heic','heif','png','tif','tiff','gif','webp')),
                    size INTEGER NOT NULL CHECK (size >= 0),
                    mtime REAL NOT NULL,
                    state TEXT NOT NULL CHECK (state IN ('present', 'unreadable', 'unavailable')),
                    UNIQUE (root_id, rel_path)
                );
                CREATE INDEX src_asset_root_order ON src_asset(root_id, rel_path COLLATE NOCASE);
                """)
        }
        migrator.registerMigration("v2-cull-decision") { db in
            // `asset_id` désigne `src_asset.id` SANS clé étrangère : supprimer
            // une photo ne doit ni détruire (CASCADE) ni bloquer (RESTRICT) la
            // décision manuelle de l'utilisateur (`research.md`, section 4).
            // `src_asset.id` est AUTOINCREMENT : un identifiant supprimé n'est
            // jamais réattribué, donc une décision orpheline ne peut pas
            // s'attacher à un autre fichier, même au même chemin.
            //
            // `lib_id` et `rel_path` sont une copie de contexte, écrite en même
            // temps que la décision, d'après la photo référencée. Ils aident à
            // comprendre une décision orpheline et serviront de point de départ
            // à un futur rapprochement. Ils ne sont PAS une identité durable,
            // ne sont jamais lus ni comparés par l'application, et ne
            // rattachent jamais une décision à un fichier.
            try db.execute(sql: """
                CREATE TABLE cull_decision (
                    asset_id INTEGER PRIMARY KEY,
                    flag TEXT NOT NULL CHECK (flag IN ('keep', 'maybe', 'reject')),
                    updated_at REAL NOT NULL,
                    lib_id INTEGER NOT NULL CHECK (lib_id > 0),
                    rel_path TEXT NOT NULL
                        CHECK (length(rel_path) > 0 AND substr(rel_path, 1, 1) <> '/')
                );
                """)
        }
        migrator.registerMigration("v3-src-keywords") { db in
            try Self.createKeywordTables(in: db)
        }
        migrator.registerMigration("v4-cull-collection") { db in
            try Self.createCollectionTable(in: db)
        }
        migrator.registerMigration("v5-cull-member") { db in
            try Self.createMemberTable(in: db)
        }
        migrator.registerMigration("v6-src-person") { db in
            try Self.createPeopleTables(in: db)
        }
        migrator.registerMigration("v7-relocation") { db in
            try Self.createRelocationTables(in: db)
        }
        migrator.registerMigration("v8-technical") { db in
            try Self.createTechnicalTable(in: db)
        }
        // Pas une nouvelle table : une bibliothèque retirée de la liste reste la même ligne.
        migrator.registerMigration("v9-src-root-hidden") { db in
            try db.execute(sql: """
                ALTER TABLE src_root ADD COLUMN hidden INTEGER NOT NULL DEFAULT 0
                    CHECK (hidden IN (0, 1));
                """)
        }
        // v10 : note personnelle. L'ordre lexicographique de `grdb_migrations` garde
        // v9 en dernier ; les tests qui lisent `.last` ne doivent pas attendre v10.
        migrator.registerMigration("v10-cull-rating") { db in
            try Self.createRatingTable(in: db)
        }
        // v11 : effacement explicite et note lue dans le fichier. v9 reste le dernier
        // identifiant au tri alphabétique.
        migrator.registerMigration("v11-file-rating") { db in
            try Self.createRatingClearTable(in: db)
            try Self.createFileRatingTable(in: db)
        }
        // v12 : état d'écriture et signet d'écriture. v9 reste le dernier
        // identifiant au tri alphabétique, comme v10 et v11.
        migrator.registerMigration("v12-cull-file-write") { db in
            try db.execute(sql: "ALTER TABLE src_root ADD COLUMN write_bookmark BLOB")
            try Self.createFileWriteTable(in: db)
        }
        // v13 : copie de synchronisation de digiKam:PickLabel. v9 reste le dernier
        // identifiant au tri alphabétique.
        migrator.registerMigration("v13-cull-pick") { db in
            try Self.createPickTable(in: db)
        }
        migrator.registerMigration("v14-file-write-reason") { db in
            try Self.widenFileWriteReasons(in: db)
        }
        // v15 : préférence d'écriture des notes, à part du signet. v9 reste dernier au tri.
        migrator.registerMigration("v15-notes-write-choice") { db in
            try db.execute(sql: """
                ALTER TABLE src_root ADD COLUMN notes_write_enabled INTEGER
                    CHECK (notes_write_enabled IS NULL OR notes_write_enabled IN (0, 1));
                """)
        }
        migrator.registerMigration("v16-decisions-write-choice") { db in
            try db.execute(sql: """
                ALTER TABLE src_root ADD COLUMN decisions_write_enabled INTEGER
                    CHECK (decisions_write_enabled IS NULL OR decisions_write_enabled IN (0, 1));
                """)
        }
        // v17 : dernier accord d'une note. v17 se trie avant v2, donc v9 reste dernier.
        migrator.registerMigration("v17-rating-sync") { db in
            try Self.createRatingSyncTable(in: db)
        }
        // v18 : associations de mots-clés et accord d'écriture. v18 se trie avant v2,
        // donc v9 reste le dernier identifiant.
        // v19 : `dng` dans `src_asset` et la relation de couple. v19 se trie avant v2,
        // donc v9 reste le dernier identifiant. Les clés sont différées : SQLite
        // les revérifie avant d'enregistrer la recréation de `src_asset`.
        migrator.registerMigration("v19-dng-couple", foreignKeyChecks: .deferred) { db in
            try Self.migrateCapturePairs(db)
        }
        migrator.registerMigration("v20-catalog-instance-id") { db in
            try Self.installCatalogInstanceMeta(in: db)
        }
        // v21 (slice 072) : les accords « conflit » sont rapprochés avec la règle « le dernier
        // changement gagne ». v21 se trie avant v9, qui reste le dernier identifiant.
        migrator.registerMigration("v21-rating-conflicts-adopt") { db in
            try Self.adoptRatingConflicts(db)
        }
        migrator.registerMigration("v18-cull-keyword") { db in
            try db.execute(sql: """
                ALTER TABLE src_root ADD COLUMN keywords_write_enabled INTEGER
                    CHECK (keywords_write_enabled IS NULL OR keywords_write_enabled IN (0, 1));
                CREATE TABLE cull_keyword (
                    asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                    path_key TEXT NOT NULL CHECK (length(path_key) > 0),
                    display_path TEXT NOT NULL CHECK (length(display_path) > 0),
                    added_at REAL NOT NULL,
                    relation TEXT NOT NULL DEFAULT 'local' CHECK (
                        relation IN ('local', 'pending', 'verified', 'failed', 'conflict')
                    ),
                    failure_reason TEXT,
                    PRIMARY KEY (asset_id, path_key),
                    CHECK (
                        (relation = 'failed' AND failure_reason IS NOT NULL)
                        OR (relation != 'failed' AND failure_reason IS NULL)
                    )
                );
                CREATE TABLE cull_keyword_file (
                    asset_id INTEGER PRIMARY KEY REFERENCES src_asset(id) ON DELETE CASCADE,
                    path_keys TEXT NOT NULL,
                    written_keys TEXT NOT NULL
                );
                """)
        }
        // v22 (slice 075) : plus de stockage `.xmp`. Déclarée après v18, qui crée `cull_keyword`. Tables `src_`
        // recréées : clés différées, revérifiées avant l'enregistrement. v22 se trie avant v9, qui reste le
        // dernier identifiant.
        migrator.registerMigration("v22-no-sidecar-storage", foreignKeyChecks: .deferred) { db in
            try Self.removeSidecarStorage(db)
        }
        // v23 (slice 079) : texte de la recherche par contenu qui a rempli une collection manuelle.
        // Provenance seulement, `NULL` partout ailleurs. v23 se trie avant v9, qui reste le dernier identifiant.
        migrator.registerMigration("v23-collection-source-query") { db in
            try db.execute(sql: "ALTER TABLE cull_collection ADD COLUMN source_query TEXT")
        }
        // v24 (slice 080) : jour de prise de vue lu dans l'image. Aucune ligne créée : chaque photo est « à lire ».
        migrator.registerMigration("v24-src-capture") { db in
            try Self.createCaptureTable(in: db)
        }
        // v25 (slice 085) : position GPS lue dans l'image. Aucune ligne créée : chaque photo est « à lire ».
        migrator.registerMigration("v25-src-location") { db in
            try Self.createLocationTable(in: db)
        }
        // v26 (slice 092) : les conflits de décision sont rapprochés avec la règle « le dernier changement
        // gagne ». v26 se trie avant v9, qui reste le dernier identifiant.
        migrator.registerMigration("v26-pick-conflicts-adopt") { db in
            try Self.settlePickConflicts(db)
        }
        return migrator
    }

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

    // MARK: - Décisions

    /// Décision de la photo, `nil` pour « Sans décision ». Une décision dont la
    /// photo n'existe plus dans `src_asset` n'est pas lue.
    public func decision(forPhoto photoId: Int64) throws -> PhotoDecision? {
        try pool.read { db in
            try String.fetchOne(db, sql: """
                SELECT d.flag FROM cull_decision d
                JOIN src_asset a ON a.id = d.asset_id
                WHERE d.asset_id = ?
                """, arguments: [photoId]).flatMap(PhotoDecision.init(rawValue:))
        }
    }

    /// Décisions des photos de la bibliothèque, par identifiant de photo.
    /// Les décisions orphelines (photo disparue de `src_asset`) en sont exclues.
    public func decisions(inLibrary libraryId: Int64) throws -> [Int64: PhotoDecision] {
        try pool.read { db in try Self.fetchDecisions(libraryId: libraryId, db: db) }
    }

    /// Écrit la décision d'une photo (`nil` : « Sans décision », la ligne est
    /// supprimée) en une seule transaction.
    ///
    /// - L'état demandé déjà enregistré ne réécrit rien (`updated_at` intact).
    /// - Une photo absente de `src_asset` n'écrit rien.
    /// - `lib_id` et `rel_path` sont recopiés de la photo, dans la même
    ///   transaction : ils sont donc toujours cohérents avec `asset_id` au
    ///   moment de l'écriture. Voir la migration `v2-cull-decision` pour leur rôle.
    @discardableResult
    public func setDecision(
        _ decision: PhotoDecision?, forPhoto photoId: Int64, at date: Date = Date()
    ) throws -> DecisionWriteResult {
        try pool.write { db in
            try Self.applyDecision(decision, photoID: photoId, at: date, db: db).result
        }
    }

    /// Corps unique d'une écriture de décision, sans transaction propre : `setDecision` l'enveloppe,
    /// `setDecisions` l'appelle dans la sienne. Le résultat et la décision d'avant sont lus avant l'écriture.
    static func applyDecision(
        _ decision: PhotoDecision?, photoID: Int64, at date: Date, db: Database
    ) throws -> (result: DecisionWriteResult, previous: PhotoDecision?) {
        guard let photo = try Row.fetchOne(
            db, sql: "SELECT root_id, rel_path FROM src_asset WHERE id = ?", arguments: [photoID]
        ) else { return (.photoNotFound, nil) }
        let current = try String.fetchOne(
            db, sql: "SELECT flag FROM cull_decision WHERE asset_id = ?", arguments: [photoID]
        )
        let previous = current.flatMap(PhotoDecision.init(rawValue:))
        if current == decision?.rawValue { return (.unchanged, previous) }
        guard let decision else {
            try db.execute(sql: "DELETE FROM cull_decision WHERE asset_id = ?", arguments: [photoID])
            return (.changed, previous)
        }
        try db.execute(sql: """
            INSERT INTO cull_decision (asset_id, flag, updated_at, lib_id, rel_path)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(asset_id) DO UPDATE SET
                flag = excluded.flag,
                updated_at = excluded.updated_at,
                lib_id = excluded.lib_id,
                rel_path = excluded.rel_path
            """, arguments: [
                photoID, decision.rawValue, date.timeIntervalSince1970,
                photo["root_id"] as Int64, photo["rel_path"] as String,
            ])
        return (.changed, previous)
    }

    static func fetchDecisions(libraryId: Int64, db: Database) throws -> [Int64: PhotoDecision] {
        var result: [Int64: PhotoDecision] = [:]
        for row in try Row.fetchAll(db, sql: """
            SELECT d.asset_id AS id, d.flag AS flag FROM cull_decision d
            JOIN src_asset a ON a.id = d.asset_id
            WHERE a.root_id = ?
            """, arguments: [libraryId]) {
            if let value = PhotoDecision(rawValue: row["flag"]) { result[row["id"]] = value }
        }
        return result
    }

    // MARK: - Observation (fournie à l'interface sur le thread principal)

    public func observeLibraries(
        onChange: @escaping @MainActor ([Bibliotheque]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation.tracking { db in
            try Row.fetchAll(
                db, sql: "SELECT * FROM src_root WHERE hidden = 0 ORDER BY name COLLATE NOCASE, id"
            ).map(Self.library(from:))
        }
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { libraries in MainActor.assumeIsolated { onChange(libraries) } }
        )
        return CatalogSubscription(cancellable)
    }

    /// Nombre de photos connues par bibliothèque (barre latérale).
    public func observePhotoCounts(
        onChange: @escaping @MainActor ([Int64: Int]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation.tracking { db -> [Int64: Int] in
            var counts: [Int64: Int] = [:]
            for row in try Row.fetchAll(db, sql: "SELECT root_id, COUNT(*) AS n FROM src_asset GROUP BY root_id") {
                counts[row["root_id"]] = row["n"]
            }
            return counts
        }
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { counts in MainActor.assumeIsolated { onChange(counts) } }
        )
        return CatalogSubscription(cancellable)
    }

    /// Photos de la bibliothèque affichée. Une valeur n'est publiée que si elle **diffère** de la précédente
    /// (`Photo` est `Equatable` sur tous ses champs) : une redécouverte qui ne change rien n'oblige pas la liste
    /// affichée à se recalculer (slice 012). La première valeur est toujours publiée, y compris une liste vide.
    public func observePhotos(
        inLibrary libraryId: Int64,
        onChange: @escaping @MainActor ([Photo]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchPhotos(libraryId: libraryId, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { photos in MainActor.assumeIsolated { onChange(photos) } }
        )
        return CatalogSubscription(cancellable)
    }

    /// Décisions de la bibliothèque affichée. Une valeur n'est publiée que si
    /// elle diffère de la précédente : la découverte, qui écrit des photos par
    /// lots, ne provoque donc aucune mise à jour de l'interface.
    public func observeDecisions(
        inLibrary libraryId: Int64,
        onChange: @escaping @MainActor ([Int64: PhotoDecision]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchDecisions(libraryId: libraryId, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { decisions in MainActor.assumeIsolated { onChange(decisions) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Lignes

    private static func library(from row: Row) -> Bibliotheque {
        let hiddenFlag: Int64 = row["hidden"]
        return Bibliotheque(
            id: row["id"],
            kind: LibraryKind(rawValue: row["kind"]) ?? .folder,
            name: row["name"],
            bookmark: row["bookmark"],
            writeBookmark: row["write_bookmark"],
            notesWriteEnabled: {
                let flag: Int64? = row["notes_write_enabled"]
                return flag.map { $0 != 0 }
            }(),
            decisionsWriteEnabled: {
                let flag: Int64? = row["decisions_write_enabled"]
                return flag.map { $0 != 0 }
            }(),
            keywordsWriteEnabled: {
                let flag: Int64? = row["keywords_write_enabled"]
                return flag.map { $0 != 0 }
            }(),
            volumeUUID: row["volume_uuid"],
            lastPath: row["last_path"],
            state: LibraryState(rawValue: row["state"]) ?? .inaccessible,
            hidden: hiddenFlag != 0
        )
    }

    private static func photo(from row: Row) -> Photo {
        Photo(
            id: row["id"],
            libraryId: row["root_id"],
            relativePath: row["rel_path"],
            fileExtension: row["ext"],
            byteSize: row["size"],
            modifiedAt: Date(timeIntervalSince1970: row["mtime"]),
            state: PhotoState(rawValue: row["state"]) ?? .unavailable
        )
    }
}
