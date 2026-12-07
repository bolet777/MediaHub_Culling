import Foundation
import GRDB

// Slice 003 : lecture des mots-clés dans le catalogue privé. Quatre tables de la
// famille `src_` (`src_meta`, `src_sidecar`, `src_keyword`, `src_tag`), toutes
// dérivées des fichiers et recalculables. Aucune n'écrit `src_asset` ni
// `cull_decision` (`specs/003-photo-keywords/data-model.md`).

public enum KeywordCatalogError: Error, Equatable {
    /// Une lecture incohérente : des valeurs d'une source qui n'est pas utilisable.
    case invalidRead(String)
}

public enum KeywordWriteResult: Sendable, Equatable {
    case written
    /// La photo a disparu entre la lecture et l'écriture : rien n'est écrit.
    case photoNotFound
    /// Le catalogue contient déjà une lecture **plus récente** de cette photo
    /// (`read_at` plus grand) : cette lecture-ci est ancienne, elle n'écrase rien.
    /// Arrive quand une lecture arrêtée termine après la lecture qui l'a remplacée.
    case stale
}

/// Issue d'un lot de lectures rangé par `Catalog.writeKeywordReads` (`contracts/ecritures-par-lots.md`, § 2).
/// Une photo n'est comptée que si elle apparaît dans les résultats d'une issue **validée**.
public enum KeywordBatchOutcome: Sendable {
    /// Toutes les photos ont été traitées et la transaction est validée. `results[i]` correspond à `reads[i]`.
    case validated(results: [KeywordWriteResult])
    /// L'écriture de la photo `photoID` a échoué ; son point de sauvegarde est annulé. Les photos qui la précèdent
    /// (`validated`) sont validées avec le lot, les suivantes ne sont pas traitées.
    case photoFailed(validated: [KeywordWriteResult], photoID: Int64, error: Error)
    /// Le moteur a annulé toute la transaction : aucune photo du lot n'est écrite ni comptée.
    case batchFailed(Error)
    /// Toutes les photos ont été écrites dans la transaction, mais la validation a échoué : aucune photo du lot
    /// n'est écrite ni comptée, les résultats calculés sont jetés.
    case commitFailed(Error)
}

extension Catalog {
    // MARK: - Migration v3

    static func createKeywordTables(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE src_meta (
                asset_id INTEGER PRIMARY KEY REFERENCES src_asset(id) ON DELETE CASCADE,
                image_size INTEGER NOT NULL CHECK (image_size >= 0),
                image_mtime REAL NOT NULL,
                image_status TEXT NOT NULL CHECK (image_status IN ('read', 'unsupported', 'unreadable')),
                source TEXT NOT NULL CHECK (source IN ('image', 'sidecar', 'both', 'none')),
                anomalies INTEGER NOT NULL CHECK (anomalies >= 0),
                iptc_unread INTEGER NOT NULL DEFAULT 0 CHECK (iptc_unread IN (0, 1)),
                read_at REAL NOT NULL
            );
            CREATE TABLE src_sidecar (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                rel_path TEXT NOT NULL
                    CHECK (length(rel_path) > 0 AND substr(rel_path, 1, 1) <> '/'),
                naming TEXT NOT NULL CHECK (naming IN ('full', 'basename')),
                size INTEGER NOT NULL CHECK (size >= 0),
                mtime REAL NOT NULL,
                state TEXT NOT NULL CHECK (state IN ('ok', 'unreadable', 'ambiguous', 'superseded')),
                PRIMARY KEY (asset_id, rel_path)
            );
            CREATE TABLE src_keyword (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                container TEXT NOT NULL CHECK (container IN ('image', 'sidecar')),
                field TEXT NOT NULL CHECK (field IN (
                    'dc:subject', 'lr:hierarchicalSubject', 'digiKam:TagsList',
                    'MicrosoftPhoto:LastKeywordXMP', 'iptc:Keywords')),
                ord INTEGER NOT NULL CHECK (ord >= 0),
                raw_value TEXT NOT NULL,
                PRIMARY KEY (asset_id, container, field, ord)
            );
            CREATE TABLE src_tag (
                asset_id INTEGER NOT NULL REFERENCES src_asset(id) ON DELETE CASCADE,
                path_key TEXT NOT NULL CHECK (length(path_key) > 0),
                display_path TEXT NOT NULL CHECK (length(display_path) > 0),
                depth INTEGER NOT NULL CHECK (depth >= 1),
                assigned INTEGER NOT NULL CHECK (assigned IN (0, 1)),
                in_image INTEGER NOT NULL CHECK (in_image IN (0, 1)),
                in_sidecar INTEGER NOT NULL CHECK (in_sidecar IN (0, 1)),
                CHECK (in_image + in_sidecar >= 1),
                PRIMARY KEY (asset_id, path_key)
            );
            CREATE INDEX src_tag_by_key ON src_tag(path_key, asset_id);
            """)
    }

    // MARK: - Écriture d'une photo lue

    /// Range la lecture d'une photo en **une seule transaction** : `src_meta`,
    /// `src_sidecar`, `src_keyword` et `src_tag` sont remplacées ensemble. Une
    /// interruption laisse la photo avec son état précédent, jamais à moitié lue.
    /// N'écrit ni `src_asset` ni `cull_decision`.
    ///
    /// **Une lecture ancienne n'écrase jamais une lecture plus récente** : si
    /// `src_meta.read_at` de la photo est postérieur à `read.readAt` (l'instant où
    /// la lecture de la photo a commencé), rien n'est écrit et le résultat est
    /// `.stale`. La comparaison et l'écriture sont dans la même transaction.
    ///
    /// L'indexeur range plusieurs photos par transaction avec `writeKeywordReads` :
    /// une photo y garde son point de sauvegarde, donc la même garantie « entière
    /// ou pas du tout » (`specs/012-large-library-performance/contracts/ecritures-par-lots.md`, § 6).
    @discardableResult
    public func writeKeywordRead(_ read: PhotoKeywordRead, forPhoto photoID: Int64) throws -> KeywordWriteResult {
        try pool.write { db in try Self.storeKeywordRead(read, photoID: photoID, db: db) }
    }

    /// Range plusieurs lectures dans **une seule transaction**, chaque photo dans **son propre point de sauvegarde** :
    /// une photo est écrite entièrement ou pas du tout, et une photo en échec n'emporte pas celles qui la précèdent.
    /// Voir `KeywordBatchOutcome` pour les quatre issues. Un lot vide n'ouvre aucune transaction.
    ///
    /// Les lectures sont traitées **dans l'ordre** ; au premier échec d'une photo le lot s'arrête (les suivantes
    /// ne sont pas traitées). N'écrit jamais `cull_decision` ni `cull_member`.
    public func writeKeywordReads(_ reads: [(read: PhotoKeywordRead, photoID: Int64)]) -> KeywordBatchOutcome {
        guard !reads.isEmpty else { return .validated(results: []) }
        let progress = BatchProgress()
        do {
            try pool.write { db in
                for item in reads {
                    // Une annulation d'office du moteur (`RAISE(ROLLBACK)`, disque plein) a fermé la transaction.
                    guard db.isInsideTransaction else { throw TransactionEnded(underlying: nil) }
                    var written: KeywordWriteResult?
                    do {
                        try db.inSavepoint {
                            written = try Self.storeKeywordRead(item.read, photoID: item.photoID, db: db)
                            return .commit
                        }
                    } catch {
                        // Transaction annulée en entier : la photo en échec n'est pas la seule perdante.
                        if !db.isInsideTransaction { throw TransactionEnded(underlying: error) }
                        progress.failure = (item.photoID, error)
                        break
                    }
                    if let written { progress.results.append(written) }
                }
                progress.closureCompleted = true
            }
        } catch {
            if progress.closureCompleted { return .commitFailed(error) }
            if let ended = error as? TransactionEnded { return .batchFailed(ended.underlying ?? error) }
            return .batchFailed(error)
        }
        if let failure = progress.failure {
            return .photoFailed(validated: progress.results, photoID: failure.photoID, error: failure.error)
        }
        return .validated(results: progress.results)
    }

    /// État du lot en cours (seul le fil du `write` y touche, avant le retour de `pool.write`).
    private final class BatchProgress: @unchecked Sendable {
        var results: [KeywordWriteResult] = []
        var failure: (photoID: Int64, error: Error)?
        var closureCompleted = false
    }

    /// La transaction du lot n'existe plus (annulation d'office du moteur).
    private struct TransactionEnded: Error {
        var underlying: Error?
    }

    /// Corps de l'écriture d'**une** photo, à exécuter dans une transaction (ou un point de sauvegarde) ouverte :
    /// validation de la lecture, consolidation, comparaison avec la lecture existante, remplacement des lignes.
    /// Une lecture incohérente lève avant toute écriture de cette photo.
    static func storeKeywordRead(_ read: PhotoKeywordRead, photoID: Int64, db: Database) throws -> KeywordWriteResult {
        if read.keywords.contains(where: { $0.container == .image }), read.imageStatus != .read {
            throw KeywordCatalogError.invalidRead("valeurs d'une image non lue")
        }
        if read.keywords.contains(where: { $0.container == .sidecar }),
           !read.sidecars.contains(where: { $0.state == .ok }) {
            throw KeywordCatalogError.invalidRead("valeurs d'un sidecar qui n'est pas retenu")
        }
        try Self.validatePeople(read)
        let consolidation = KeywordConsolidator.consolidate(read.keywords)
        let assigned = consolidation.assigned
        let source: String
        switch (assigned.contains { $0.sources.contains(.image) }, assigned.contains { $0.sources.contains(.sidecar) }) {
        case (true, true): source = "both"
        case (true, false): source = "image"
        case (false, true): source = "sidecar"
        case (false, false): source = "none"
        }

        guard try Int.fetchOne(
            db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [photoID]
        ) != nil else { return .photoNotFound }

        if let existing = try Double.fetchOne(
            db, sql: "SELECT read_at FROM src_meta WHERE asset_id = ?", arguments: [photoID]
        ), existing > read.readAt.timeIntervalSince1970 {
            return .stale
        }

        for table in ["src_meta", "src_sidecar", "src_keyword", "src_tag"] {
            try db.execute(sql: "DELETE FROM \(table) WHERE asset_id = ?", arguments: [photoID])
        }
        try db.execute(sql: """
            INSERT INTO src_meta (asset_id, image_size, image_mtime, image_status, source, anomalies, iptc_unread, read_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [
                photoID, read.imageSize, read.imageMTime, read.imageStatus.rawValue,
                source, consolidation.anomalies, (read.imageStatus == .read && read.iptcNotRead) ? 1 : 0,
                read.readAt.timeIntervalSince1970,
            ])
        for sidecar in read.sidecars {
            try db.execute(sql: """
                INSERT INTO src_sidecar (asset_id, rel_path, naming, size, mtime, state)
                VALUES (?, ?, ?, ?, ?, ?)
                """, arguments: [
                    photoID, PathNormalization.nfc(sidecar.relativePath), sidecar.naming.rawValue,
                    sidecar.size, sidecar.mtime, sidecar.state.rawValue,
                ])
        }
        for keyword in read.keywords
        where !keyword.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            try db.execute(sql: """
                INSERT OR REPLACE INTO src_keyword (asset_id, container, field, ord, raw_value)
                VALUES (?, ?, ?, ?, ?)
                """, arguments: [
                    photoID, keyword.container.rawValue, keyword.field.rawValue, keyword.ord, keyword.value,
                ])
        }
        for tag in consolidation.tags {
            try db.execute(sql: """
                INSERT INTO src_tag (asset_id, path_key, display_path, depth, assigned, in_image, in_sidecar)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """, arguments: [
                    photoID, tag.pathKey,
                    tag.components.joined(separator: KeywordNormalization.componentSeparator),
                    tag.depth, tag.assigned ? 1 : 0,
                    tag.sources.contains(.image) ? 1 : 0, tag.sources.contains(.sidecar) ? 1 : 0,
                ])
        }
        // Les personnes sont rangées dans la même transaction (slice 006, FR-017).
        try Self.writePeople(read, photoID: photoID, db: db)
        if let rating = read.fileRating {
            try Self.storeFileRating(rating, photoID: photoID, readAt: read.readAt, db: db)
        }
        return .written
    }

    /// Efface l'index des mots-clés d'une bibliothèque (reconstruction, FR-029).
    /// Les photos, les décisions et le reste du catalogue ne sont pas touchés.
    public func clearKeywordIndex(inLibrary libraryId: Int64) throws {
        try pool.write { db in
            for table in ["src_meta", "src_sidecar", "src_keyword", "src_tag", "src_person", "src_person_read", "src_file_rating"] {
                try db.execute(sql: """
                    DELETE FROM \(table) WHERE asset_id IN (SELECT id FROM src_asset WHERE root_id = ?)
                    """, arguments: [libraryId])
            }
        }
    }

    // MARK: - Lecture d'une photo

    /// Ce que le catalogue sait des mots-clés d'une photo. Sans ligne `src_meta`,
    /// la lecture est à venir : jamais « Aucun mot-clé ».
    public func keywordInfo(forPhoto photoID: Int64) throws -> PhotoKeywordInfo {
        try pool.read { db in try Self.fetchKeywordInfo(photoID: photoID, db: db) }
    }

    static func fetchKeywordInfo(photoID: Int64, db: Database) throws -> PhotoKeywordInfo {
        let meta = try Row.fetchOne(
            db, sql: "SELECT image_status, anomalies, iptc_unread FROM src_meta WHERE asset_id = ?", arguments: [photoID]
        )
        let sidecars = try Row.fetchAll(
            db, sql: "SELECT * FROM src_sidecar WHERE asset_id = ? ORDER BY rel_path", arguments: [photoID]
        ).compactMap { row -> SidecarRecord? in
            guard let naming = SidecarNaming(rawValue: row["naming"]),
                  let state = SidecarState(rawValue: row["state"]) else { return nil }
            return SidecarRecord(
                relativePath: row["rel_path"], naming: naming,
                size: row["size"], mtime: row["mtime"], state: state
            )
        }
        let fileKeywords = try Row.fetchAll(db, sql: """
            SELECT path_key, display_path, in_image, in_sidecar FROM src_tag
            WHERE asset_id = ? AND assigned = 1
            """, arguments: [photoID]).map { row -> PhotoKeyword in
            var sources: KeywordSources = []
            if (row["in_image"] as Int) == 1 { sources.insert(.image) }
            if (row["in_sidecar"] as Int) == 1 { sources.insert(.sidecar) }
            let path: String = row["display_path"]
            return PhotoKeyword(
                pathKey: row["path_key"],
                components: path.components(separatedBy: KeywordNormalization.componentSeparator),
                sources: sources
            )
        }
        let local = try Row.fetchAll(db, sql: """
            SELECT path_key, display_path, relation FROM cull_keyword WHERE asset_id = ?
            """, arguments: [photoID])
        var byKey = Dictionary(uniqueKeysWithValues: fileKeywords.map { ($0.pathKey, $0) })
        for row in local {
            let key: String = row["path_key"]
            let path: String = row["display_path"]
            let relation = SuiviRelation(rawValue: row["relation"])
            if var existing = byKey[key] {
                existing.addedInCulling = true
                existing.writeRelation = relation
                byKey[key] = existing
            } else {
                byKey[key] = PhotoKeyword(
                    pathKey: key,
                    components: path.components(separatedBy: KeywordNormalization.componentSeparator),
                    sources: [],
                    addedInCulling: true,
                    writeRelation: relation
                )
            }
        }
        let keywords = byKey.values.sorted { $0.pathKey < $1.pathKey }
        guard let meta else {
            if keywords.isEmpty { return .pending }
            return PhotoKeywordInfo(state: .pending, keywords: keywords, notices: [], anomalies: 0)
        }
        return PhotoKeywordInfo.resolve(
            imageStatus: ImageMetadataStatus(rawValue: meta["image_status"]) ?? .unreadable,
            sidecars: sidecars, keywords: keywords, anomalies: meta["anomalies"],
            iptcNotRead: (meta["iptc_unread"] as Int) == 1
        )
    }

    /// Mots-clés d'une photo, publiés seulement quand ils changent.
    public func observeKeywordInfo(
        forPhoto photoID: Int64,
        onChange: @escaping @MainActor (PhotoKeywordInfo) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchKeywordInfo(photoID: photoID, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { info in MainActor.assumeIsolated { onChange(info) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Liste et filtre

    /// Mots-clés de la bibliothèque : un par chemin (ancêtres compris), avec le
    /// nombre de photos descendants compris, l'orthographe la plus fréquente, et
    /// l'ordre alphabétique casse ignorée, parents avant enfants.
    public func keywords(inLibrary libraryId: Int64) throws -> [LibraryKeyword] {
        try pool.read { db in try Self.fetchLibraryKeywords(libraryId: libraryId, db: db) }
    }

    static func fetchLibraryKeywords(libraryId: Int64, db: Database) throws -> [LibraryKeyword] {
        var counts: [String: Int] = [:]
        var variants: [String: [[String]: Int]] = [:]
        for row in try Row.fetchAll(db, sql: """
            SELECT key, display, COUNT(*) AS n FROM (
                SELECT t.path_key AS key, t.display_path AS display, t.asset_id AS asset
                FROM src_tag t JOIN src_asset a ON a.id = t.asset_id
                WHERE a.root_id = ?
                UNION
                SELECT k.path_key, k.display_path, k.asset_id
                FROM cull_keyword k JOIN src_asset a ON a.id = k.asset_id
                WHERE a.root_id = ?
            )
            GROUP BY key, display
            """, arguments: [libraryId, libraryId]) {
            let key: String = row["key"]
            let display: String = row["display"]
            let n: Int = row["n"]
            counts[key, default: 0] += n
            variants[key, default: [:]][display.components(separatedBy: KeywordNormalization.componentSeparator)] = n
        }
        return counts.map { key, count in
            LibraryKeyword(pathKey: key, components: KeywordConsolidator.preferred(variants[key] ?? [:]), photoCount: count)
        }.sorted {
            let lhs = $0.pathKey.components(separatedBy: KeywordNormalization.componentSeparator)
            let rhs = $1.pathKey.components(separatedBy: KeywordNormalization.componentSeparator)
            return lhs.lexicographicallyPrecedes(rhs)
        }
    }

    /// Mots-clés de la bibliothèque, publiés seulement quand ils changent.
    public func observeKeywords(
        inLibrary libraryId: Int64,
        onChange: @escaping @MainActor ([LibraryKeyword]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchLibraryKeywords(libraryId: libraryId, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { keywords in MainActor.assumeIsolated { onChange(keywords) } }
        )
        return CatalogSubscription(cancellable)
    }

    /// Identifiants des photos de la bibliothèque qui portent ce chemin ou l'un
    /// de ses descendants, dans l'ordre de la grille.
    public func photoIDs(inLibrary libraryId: Int64, withKeyword pathKey: String) throws -> [Int64] {
        try pool.read { db in try Self.fetchPhotoIDs(libraryId: libraryId, pathKey: pathKey, db: db) }
    }

    /// La requête du filtre. Une collection intelligente (slice 004) en tire son
    /// contenu **et** son nombre (`COUNT` de celle-ci) : une seule source de vérité.
    static let photoIDsSQL = """
        SELECT a.id FROM src_asset a
        WHERE a.root_id = ?
        AND (
            EXISTS (SELECT 1 FROM src_tag t WHERE t.asset_id = a.id AND t.path_key = ?)
            OR EXISTS (
                SELECT 1 FROM cull_keyword k
                WHERE k.asset_id = a.id
                AND (k.path_key = ? OR substr(k.path_key, 1, length(?)) = ?)
            )
        )
        ORDER BY a.rel_path COLLATE NOCASE, a.rel_path
        """

    static func photoIDArguments(libraryId: Int64, pathKey: String) -> StatementArguments {
        let prefix = pathKey + KeywordNormalization.componentSeparator
        return [libraryId, pathKey, pathKey, prefix, prefix]
    }

    static func fetchPhotoIDs(libraryId: Int64, pathKey: String, db: Database) throws -> [Int64] {
        try Int64.fetchAll(db, sql: photoIDsSQL, arguments: photoIDArguments(libraryId: libraryId, pathKey: pathKey))
    }

    /// Photos qui portent ce chemin ou l'un de ses descendants, publiées seulement
    /// quand elles changent (la lecture des mots-clés, une découverte ou une
    /// actualisation peuvent les faire varier pendant que le filtre est actif).
    public func observePhotoIDs(
        inLibrary libraryId: Int64, withKeyword pathKey: String,
        onChange: @escaping @MainActor ([Int64]) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchPhotoIDs(libraryId: libraryId, pathKey: pathKey, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { ids in MainActor.assumeIsolated { onChange(ids) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Limites connues de la lecture

    /// Limites de lecture connues dans la bibliothèque. Lues par le filtre (story 2) : quand `isPotentiallyIncomplete`, ses résultats peuvent omettre
    /// des photos dont les mots-clés IPTC ne sont pas lus.
    public func keywordReadLimits(inLibrary libraryId: Int64) throws -> KeywordReadLimits {
        try pool.read { db in try Self.fetchKeywordReadLimits(libraryId: libraryId, db: db) }
    }

    static func fetchKeywordReadLimits(libraryId: Int64, db: Database) throws -> KeywordReadLimits {
        let count = try Int.fetchOne(db, sql: """
            SELECT COUNT(*) FROM src_meta m JOIN src_asset a ON a.id = m.asset_id
            WHERE a.root_id = ? AND m.iptc_unread = 1
            """, arguments: [libraryId]) ?? 0
        return KeywordReadLimits(photosWithIPTCNotRead: count)
    }

    /// Limites de lecture de la bibliothèque, publiées seulement quand elles changent.
    public func observeKeywordReadLimits(
        inLibrary libraryId: Int64,
        onChange: @escaping @MainActor (KeywordReadLimits) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in try Self.fetchKeywordReadLimits(libraryId: libraryId, db: db) }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { limits in MainActor.assumeIsolated { onChange(limits) } }
        )
        return CatalogSubscription(cancellable)
    }

    // MARK: - Photos à lire

    /// Photos de la bibliothèque dont les mots-clés sont à lire : jamais lues, ou
    /// dont la taille ou la date de l'image, ou le sidecar (présence, nom, taille,
    /// date, rôle), diffèrent de ce qui a été **lu**. Un fichier non lu mais
    /// inchangé n'est relu que si `retryUnreadable` (« Actualiser »).
    public func photosNeedingKeywordRead(
        inLibrary libraryId: Int64,
        sidecars observed: [Int64: [SidecarObservation]],
        retryUnreadable: Bool = false
    ) throws -> [Photo] {
        try pool.read { db in
            let photos = try Self.fetchPhotos(libraryId: libraryId, db: db)
            var meta: [Int64: Row] = [:]
            for row in try Row.fetchAll(db, sql: """
                SELECT m.* FROM src_meta m JOIN src_asset a ON a.id = m.asset_id WHERE a.root_id = ?
                """, arguments: [libraryId]) {
                meta[row["asset_id"]] = row
            }
            var stored: [Int64: [SidecarRecord]] = [:]
            for row in try Row.fetchAll(db, sql: """
                SELECT s.* FROM src_sidecar s JOIN src_asset a ON a.id = s.asset_id WHERE a.root_id = ?
                """, arguments: [libraryId]) {
                guard let naming = SidecarNaming(rawValue: row["naming"]),
                      let state = SidecarState(rawValue: row["state"]) else { continue }
                stored[row["asset_id"], default: []].append(SidecarRecord(
                    relativePath: row["rel_path"], naming: naming,
                    size: row["size"], mtime: row["mtime"], state: state
                ))
            }

            func signature(_ path: String, _ naming: SidecarNaming, _ size: Int64, _ mtime: Double, _ role: SidecarRole) -> String {
                "\(path)|\(naming.rawValue)|\(size)|\(mtime)|\(role.rawValue)"
            }
            // Slice 006 : une photo dont les personnes n'ont jamais été lues est à relire, une fois.
            let withoutPeople = try Self.fetchPhotoIDsWithoutPeopleRead(libraryId: libraryId, db: db)
            return photos.filter { photo in
                guard let row = meta[photo.id] else { return true }
                if withoutPeople.contains(photo.id) { return true }
                let size: Int64 = row["image_size"]
                let mtime: Double = row["image_mtime"]
                if size != photo.byteSize || mtime != photo.modifiedAt.timeIntervalSince1970 { return true }

                let before = Set((stored[photo.id] ?? []).map { record -> String in
                    let role: SidecarRole
                    switch record.state {
                    case .ok, .unreadable: role = .retained
                    case .ambiguous: role = .ambiguous
                    case .superseded: role = .superseded
                    }
                    return signature(record.relativePath, record.naming, record.size, record.mtime, role)
                })
                let now = Set((observed[photo.id] ?? []).map {
                    signature($0.relativePath, $0.naming, $0.size, $0.mtime, $0.role)
                })
                if before != now { return true }

                if retryUnreadable {
                    let imageStatus: String = row["image_status"]
                    if imageStatus == ImageMetadataStatus.unreadable.rawValue { return true }
                    if (stored[photo.id] ?? []).contains(where: { $0.state == .unreadable }) { return true }
                }
                return false
            }
        }
    }
}
