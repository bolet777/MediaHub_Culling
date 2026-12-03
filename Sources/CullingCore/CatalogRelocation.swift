import Foundation
import GRDB

// Slice 008 (livraison 1) : observations de fichiers, départs, rapprochements et annulation.
//
// Trois tables (migration `v7-relocation`) :
// - `src_file_obs`          (famille `src_`, RECALCULABLE) : la dernière observation d'un fichier ;
// - `cull_relocation`       (famille `cull_`, données de l'utilisateur) : départs, rapprochements, annulations ;
// - `cull_relocation_veto`  (famille `cull_`) : paires refusées par Défaire.
//
// Ce code n'écrit JAMAIS dans un dossier de photos, ne supprime JAMAIS une décision ni une
// appartenance, et ne modifie d'elles que les copies de contexte (`lib_id`, `rel_path`).
// Contrats : `specs/008-photo-relocation/data-model.md` et `contracts/rapprochement-regles.md`.

public enum RelocationCause: String, Sendable, Equatable {
    /// Le fichier n'est plus à son chemin.
    case disappeared
    /// Un autre fichier (autre identifiant) occupe maintenant son chemin (règle R13).
    case replaced
}

public enum RelocationEntryState: String, Sendable, Equatable {
    case applied
    case undone
}

/// Un rapprochement appliqué ou défait, pour l'historique.
public struct RelocationEntry: Equatable, Sendable, Identifiable {
    public var id: Int64
    public var photoID: Int64
    public var state: RelocationEntryState
    public var fromPath: String
    public var toPath: String
    public var resolvedAt: Date
    public var evidenceJSON: String
    /// Vrai pour le rapprochement appliqué le plus récent de la photo (le seul qui se défait).
    public var isLatestForPhoto: Bool

    public init(
        id: Int64, photoID: Int64, state: RelocationEntryState, fromPath: String, toPath: String,
        resolvedAt: Date, evidenceJSON: String, isLatestForPhoto: Bool
    ) {
        self.id = id
        self.photoID = photoID
        self.state = state
        self.fromPath = fromPath
        self.toPath = toPath
        self.resolvedAt = resolvedAt
        self.evidenceJSON = evidenceJSON
        self.isLatestForPhoto = isLatestForPhoto
    }
}

/// Une photo dont les décisions et appartenances sont conservées **à part** : son fichier est introuvable
/// ou remplacé.
public struct SetAsideEntry: Equatable, Sendable, Identifiable {
    public var id: Int64
    public var photoID: Int64
    public var path: String
    public var cause: RelocationCause
    public var departedAt: Date
    public var hasDecision: Bool
    public var membershipCount: Int
    public var hasRating: Bool

    public init(
        id: Int64, photoID: Int64, path: String, cause: RelocationCause, departedAt: Date,
        hasDecision: Bool, membershipCount: Int, hasRating: Bool = false
    ) {
        self.id = id
        self.photoID = photoID
        self.path = path
        self.cause = cause
        self.departedAt = departedAt
        self.hasDecision = hasDecision
        self.membershipCount = membershipCount
        self.hasRating = hasRating
    }
}

public struct RelocationOverview: Equatable, Sendable {
    /// Historique chargé (récent d'abord) : **peut être plus court que `historyTotal`**.
    public var entries: [RelocationEntry]
    /// Photos mises à part chargées (récentes d'abord) : **peut être plus court que `setAsideTotal`**.
    public var setAside: [SetAsideEntry]
    /// Totaux **exacts**, comptés dans le catalogue, indépendants de ce qui est chargé.
    public var appliedTotal: Int
    public var historyTotal: Int
    public var setAsideTotal: Int

    public init(
        entries: [RelocationEntry], setAside: [SetAsideEntry],
        appliedTotal: Int? = nil, historyTotal: Int? = nil, setAsideTotal: Int? = nil
    ) {
        self.entries = entries
        self.setAside = setAside
        self.appliedTotal = appliedTotal ?? entries.filter { $0.state == .applied }.count
        self.historyTotal = historyTotal ?? entries.count
        self.setAsideTotal = setAsideTotal ?? setAside.count
    }

    public static let empty = RelocationOverview(entries: [], setAside: [])
    public var isEmpty: Bool { historyTotal == 0 && setAsideTotal == 0 }
    /// Rapprochements appliqués : **le total exact**, pas le nombre de lignes chargées.
    public var appliedCount: Int { appliedTotal }
    public var hasMoreEntries: Bool { entries.count < historyTotal }
    public var hasMoreSetAside: Bool { setAside.count < setAsideTotal }
}

/// Pages d'affichage (slice 008) : combien de lignes sont chargées d'abord, et combien de plus à chaque
/// « Afficher davantage ». Aucune liste n'est plafonnée sans que le reste soit atteignable.
public enum RelocationPaging {
    public static let entries = 50
    public static let setAside = 50
    public static let proposalGroups = 20
    public static let candidates = 20
    public static let search = 40
}

public enum RelocationUndoRefusal: Equatable, Sendable {
    case notApplied
    case notLatest
    case alreadySetAside
    case photoMovedSince
    case fileChangedSince
    case decisionChangedSince
    case membershipAddedSince
    /// La note a changé depuis le rapprochement : la restituer écraserait ce changement.
    case ratingChangedSince
    /// Livraison 2 : les décisions ou collections que la confirmation avait réunies ont changé depuis
    /// (retrait, ajout, modification) : les restituer pourrait écraser ou ressusciter un choix de l'utilisateur.
    case dataChangedSince
}

public enum RelocationUndoResult: Equatable, Sendable {
    case undone
    case refused(RelocationUndoRefusal)
}

public struct RelocationReconciliation: Equatable, Sendable {
    public var summary: RelocationSummary
    /// Lignes de photos retirées de la liste (comme `removePhotos`), hors celles qui ont été retrouvées.
    public var removed: Int
}

extension Catalog {
    // MARK: - Migration v7

    static func createRelocationTables(in db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE src_file_obs (
                asset_id INTEGER PRIMARY KEY REFERENCES src_asset(id) ON DELETE CASCADE,
                file_no INTEGER,
                volume_uuid TEXT,
                fs_kind TEXT NOT NULL CHECK (fs_kind IN ('apfs', 'other')),
                link_count INTEGER NOT NULL CHECK (link_count >= 0),
                size INTEGER NOT NULL CHECK (size >= 0),
                mtime_ns INTEGER NOT NULL,
                observed_at REAL NOT NULL,
                basis TEXT NOT NULL CHECK (basis IN ('observed', 'baseline')),
                CHECK (file_no IS NULL OR (volume_uuid IS NOT NULL AND fs_kind = 'apfs' AND link_count = 1))
            );
            CREATE INDEX src_file_obs_by_file ON src_file_obs(volume_uuid, file_no) WHERE file_no IS NOT NULL;

            CREATE TABLE cull_relocation (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                photo_id INTEGER NOT NULL CHECK (photo_id > 0),
                state TEXT NOT NULL CHECK (state IN ('open', 'applied', 'undone', 'forgotten')),
                mode TEXT CHECK (mode IS NULL OR mode IN ('auto', 'confirmed')),
                cause TEXT NOT NULL CHECK (cause IN ('disappeared', 'replaced')),
                from_library INTEGER NOT NULL CHECK (from_library > 0),
                from_path TEXT NOT NULL CHECK (length(from_path) > 0 AND substr(from_path, 1, 1) <> '/'),
                from_size INTEGER NOT NULL CHECK (from_size >= 0),
                from_mtime REAL NOT NULL,
                from_mtime_ns INTEGER,
                from_file_no INTEGER,
                from_volume_uuid TEXT,
                from_fs_kind TEXT,
                from_link_count INTEGER,
                from_observed_at REAL,
                from_basis TEXT,
                departed_at REAL NOT NULL,
                to_library INTEGER,
                to_path TEXT,
                to_size INTEGER,
                to_mtime_ns INTEGER,
                to_file_no INTEGER,
                resolved_at REAL,
                evidence TEXT,
                CHECK (state NOT IN ('applied', 'undone')
                       OR (mode IS NOT NULL AND to_path IS NOT NULL AND resolved_at IS NOT NULL AND evidence IS NOT NULL))
            );
            CREATE UNIQUE INDEX cull_relocation_one_open ON cull_relocation(photo_id) WHERE state = 'open';
            CREATE INDEX cull_relocation_by_library ON cull_relocation(from_library, state);

            CREATE TABLE cull_relocation_veto (
                photo_id INTEGER NOT NULL CHECK (photo_id > 0),
                cand_library INTEGER NOT NULL,
                cand_path TEXT NOT NULL,
                cand_size INTEGER NOT NULL,
                cand_mtime_ns INTEGER NOT NULL,
                at REAL NOT NULL,
                PRIMARY KEY (photo_id, cand_library, cand_path, cand_size, cand_mtime_ns)
            );
            """)
    }

    // MARK: - Observations

    /// Observation enregistrée de la photo, `nil` si elle n'en a pas.
    public func observation(forPhoto photoID: Int64) throws -> Observation? {
        try pool.read { db in try Self.fetchObservation(photoID, db: db) }
    }

    /// Identité de volume enregistrée pour la bibliothèque, remplacée par un geste explicite de
    /// l'utilisateur (« Utiliser ce volume »).
    public func updateVolumeUUID(_ uuid: String?, forLibrary id: Int64) throws {
        try pool.write { db in
            try db.execute(sql: "UPDATE src_root SET volume_uuid = ? WHERE id = ?", arguments: [uuid, id])
        }
    }

    static func fetchObservation(_ assetID: Int64, db: Database) throws -> Observation? {
        try Row.fetchOne(db, sql: "SELECT * FROM src_file_obs WHERE asset_id = ?", arguments: [assetID])
            .map(observation(from:))
    }

    private static func observation(from row: Row) -> Observation {
        let fileNo: Int64? = row["file_no"]
        return Observation(
            fileNo: fileNo.map { UInt64($0) },
            volumeUUID: row["volume_uuid"],
            fsKind: FSKind(rawValue: row["fs_kind"]) ?? .other,
            linkCount: row["link_count"],
            size: row["size"],
            mtimeNs: row["mtime_ns"],
            observedAt: row["observed_at"],
            basis: Observation.Basis(rawValue: row["basis"]) ?? .observed
        )
    }

    static func writeObservation(_ o: Observation, assetID: Int64, db: Database) throws {
        try db.execute(sql: """
            INSERT OR REPLACE INTO src_file_obs
                (asset_id, file_no, volume_uuid, fs_kind, link_count, size, mtime_ns, observed_at, basis)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [
                assetID, o.fileNo.map { Int64($0) }, o.volumeUUID, o.fsKind.rawValue, o.linkCount,
                o.size, o.mtimeNs, o.observedAt, o.basis.rawValue,
            ])
    }

    /// Écrit (ou non) l'observation d'une photo d'un lot ; rend un changement d'identité à traiter à la
    /// fin d'une découverte **complète** (règle R13), sans rien écrire dans ce cas.
    static func applyObservation(
        _ new: Observation, assetID: Int64, path: String, existedBefore: Bool, db: Database
    ) throws -> IdentityChange? {
        guard let old = try fetchObservation(assetID, db: db) else {
            var first = new
            first.basis = existedBefore ? .baseline : .observed
            try writeObservation(first, assetID: assetID, db: db)
            return nil
        }
        if old.isUsable, new.isUsable {
            // Un autre volume (identité différente) : les numéros ne se comparent pas. Rien n'est dit sur
            // l'identité ; l'observation est remplacée et `observed_at` repart (R12).
            if old.volumeUUID == new.volumeUUID {
                if old.fileNo != new.fileNo {
                    return IdentityChange(assetID: assetID, path: path, observation: new)
                }
                if old.size == new.size, old.mtimeNs == new.mtimeNs { return nil }
            }
        } else if old.fileNo == new.fileNo, old.volumeUUID == new.volumeUUID, old.fsKind == new.fsKind,
                  old.linkCount == new.linkCount, old.size == new.size, old.mtimeNs == new.mtimeNs {
            return nil
        }
        var changed = new
        changed.basis = .observed
        try writeObservation(changed, assetID: assetID, db: db)
        return nil
    }

    // MARK: - Rapprochement (une seule transaction)

    /// Fin d'une découverte **complète** (non annulée, sans erreur de lecture, volume non contradictoire,
    /// dossier non suspect) : retire les photos disparues comme `removePhotos`, mais conserve **à part**
    /// celles qui portent des données de l'utilisateur, rapproche celles dont la preuve est forte
    /// (règles R1, R2, R12), traite les remplacements au même chemin (R13). **Tout ou rien** (R7).
    public func reconcileAfterCompleteDiscovery(
        libraryID: Int64, seen: Set<String>, identityChanges: [IdentityChange], at date: Date = Date()
    ) throws -> RelocationReconciliation {
        try pool.write { db in
            let now = date.timeIntervalSince1970
            var dataIDs = Set(try Int64.fetchAll(db, sql: """
                SELECT asset_id FROM cull_decision
                UNION SELECT asset_id FROM cull_member
                UNION SELECT asset_id FROM cull_rating
                UNION SELECT asset_id FROM cull_rating_clear
                """))

            // 1. Lignes connues, non revues.
            let known = try Row.fetchAll(
                db, sql: "SELECT id, rel_path FROM src_asset WHERE root_id = ?", arguments: [libraryID]
            )
            let stale: [(id: Int64, path: String)] = known.compactMap { row in
                let path: String = row["rel_path"]
                return seen.contains(path) ? nil : (id: row["id"] as Int64, path: path)
            }
            var createdThisPass: [Int64: RelocationCause] = [:]
            var staleDepartureIDs = Set<Int64>()

            // 2. Remplacement au même chemin (R13).
            for change in identityChanges {
                guard let row = try Row.fetchOne(db, sql: """
                    SELECT * FROM src_asset WHERE id = ? AND root_id = ? AND rel_path = ?
                    """, arguments: [change.assetID, libraryID, change.path]),
                      let old = try Self.fetchObservation(change.assetID, db: db),
                      old.isUsable, !old.sameFile(as: change.observation)
                else { continue }
                guard dataIDs.contains(change.assetID) else {
                    var replaced = change.observation
                    replaced.basis = .observed
                    try Self.writeObservation(replaced, assetID: change.assetID, db: db)
                    continue
                }
                try Self.insertOpenDeparture(
                    photoID: change.assetID, libraryID: libraryID, path: change.path,
                    cause: .replaced, fallbackSize: row["size"], fallbackMtime: row["mtime"],
                    observation: old, at: now, db: db
                )
                createdThisPass[change.assetID] = .replaced
                try db.execute(sql: "DELETE FROM src_asset WHERE id = ?", arguments: [change.assetID])
                try db.execute(sql: """
                    INSERT INTO src_asset (root_id, rel_path, ext, size, mtime, state)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """, arguments: [
                        libraryID, change.path, row["ext"] as String, row["size"] as Int64,
                        row["mtime"] as Double, row["state"] as String,
                    ])
                var fresh = change.observation
                fresh.basis = .observed
                try Self.writeObservation(fresh, assetID: db.lastInsertedRowID, db: db)
            }

            // 3. Départs : les lignes disparues qui portent des données.
            for item in stale where dataIDs.contains(item.id) {
                if try Self.hasOpenDeparture(item.id, db: db) { continue }
                let row = try Row.fetchOne(db, sql: "SELECT size, mtime FROM src_asset WHERE id = ?", arguments: [item.id])
                let observation = try Self.fetchObservation(item.id, db: db)
                let rowSize: Int64 = row?["size"] ?? 0
                let rowMtime: Double = row?["mtime"] ?? 0
                try Self.insertOpenDeparture(
                    photoID: item.id, libraryID: libraryID, path: item.path, cause: .disappeared,
                    fallbackSize: rowSize, fallbackMtime: rowMtime,
                    observation: observation, at: now, db: db
                )
                createdThisPass[item.id] = .disappeared
                staleDepartureIDs.insert(item.id)
            }

            // 4. Suppression des lignes disparues (comme `removePhotos`).
            for chunk in stride(from: 0, to: stale.count, by: 500) {
                let slice = stale[chunk ..< min(chunk + 500, stale.count)].map(\.path)
                let marks = Array(repeating: "?", count: slice.count).joined(separator: ",")
                try db.execute(
                    sql: "DELETE FROM src_asset WHERE root_id = ? AND rel_path IN (\(marks))",
                    arguments: StatementArguments([libraryID] + slice)
                )
            }

            // 5. Départs (anciens et nouveaux) et photos présentes qui partagent leur identité.
            let openRows = try Row.fetchAll(db, sql: """
                SELECT * FROM cull_relocation WHERE from_library = ? AND state = 'open' ORDER BY id
                """, arguments: [libraryID])
            var departures: [RelocationDeparture] = []
            var present: [RelocationPresent] = []
            var presentSeen = Set<Int64>()
            var openByPhoto: [Int64: Row] = [:]
            for row in openRows {
                let photoID: Int64 = row["photo_id"]
                openByPhoto[photoID] = row
                let earliest = try Double.fetchOne(db, sql: """
                    SELECT MIN(t) FROM (
                        SELECT updated_at AS t FROM cull_decision WHERE asset_id = ?
                        UNION ALL SELECT added_at AS t FROM cull_member WHERE asset_id = ?
                        UNION ALL SELECT updated_at AS t FROM cull_rating WHERE asset_id = ?
                        UNION ALL SELECT cleared_at AS t FROM cull_rating_clear WHERE asset_id = ?)
                    """, arguments: [photoID, photoID, photoID, photoID])
                let vetoes = try Row.fetchAll(
                    db, sql: "SELECT * FROM cull_relocation_veto WHERE photo_id = ?", arguments: [photoID]
                ).map {
                    RelocationVetoKey(
                        libraryID: $0["cand_library"], path: $0["cand_path"],
                        size: $0["cand_size"], mtimeNs: $0["cand_mtime_ns"]
                    )
                }
                let observation = Self.departureObservation(from: row)
                departures.append(RelocationDeparture(
                    photoID: photoID, libraryID: libraryID, observation: observation,
                    earliestDataAt: earliest, vetoes: Set(vetoes)
                ))
                if let observation, let fileNo = observation.fileNo {
                    for found in try Row.fetchAll(db, sql: """
                        SELECT a.id AS id, a.root_id AS root_id, a.rel_path AS rel_path, o.*
                        FROM src_file_obs o JOIN src_asset a ON a.id = o.asset_id
                        WHERE o.volume_uuid = ? AND o.file_no = ?
                        """, arguments: [observation.volumeUUID, Int64(fileNo)]) {
                        let id: Int64 = found["id"]
                        guard presentSeen.insert(id).inserted else { continue }
                        present.append(RelocationPresent(
                            photoID: id, libraryID: found["root_id"], path: found["rel_path"],
                            observation: Self.observation(from: found), hasUserData: dataIDs.contains(id)
                        ))
                    }
                }
            }

            // 6-7. Verdicts et rapprochements automatiques.
            let verdicts = RelocationRules.match(departures: departures, present: present)
            var relocatedIDs = Set<Int64>()
            for departure in departures {
                guard case let .automatic(candidateID, evidence) = verdicts[departure.photoID],
                      let open = openByPhoto[departure.photoID],
                      try Self.applyRelocation(
                          open: open, departure: departure, candidateID: candidateID,
                          evidence: evidence, at: now, db: db
                      )
                else { continue }
                relocatedIDs.insert(departure.photoID)
                dataIDs.insert(departure.photoID)
            }

            let stillSetAside = createdThisPass.filter { !relocatedIDs.contains($0.key) }
            let summary = RelocationSummary(
                relocated: relocatedIDs.count,
                setAside: stillSetAside.count,
                replaced: stillSetAside.values.filter { $0 == .replaced }.count
            )
            let removed = stale.count - relocatedIDs.filter { staleDepartureIDs.contains($0) }.count
            return RelocationReconciliation(summary: summary, removed: removed)
        }
    }

    static func departureObservation(from row: Row) -> Observation? {
        guard let observedAt: Double = row["from_observed_at"],
              let mtimeNs: Int64 = row["from_mtime_ns"] else { return nil }
        let fileNo: Int64? = row["from_file_no"]
        return Observation(
            fileNo: fileNo.map { UInt64($0) },
            volumeUUID: row["from_volume_uuid"],
            fsKind: FSKind(rawValue: row["from_fs_kind"] ?? "other") ?? .other,
            linkCount: row["from_link_count"] ?? 0,
            size: row["from_size"], mtimeNs: mtimeNs, observedAt: observedAt,
            basis: Observation.Basis(rawValue: row["from_basis"] ?? "observed") ?? .observed
        )
    }

    private static func hasOpenDeparture(_ photoID: Int64, db: Database) throws -> Bool {
        try Int.fetchOne(
            db, sql: "SELECT 1 FROM cull_relocation WHERE photo_id = ? AND state = 'open'", arguments: [photoID]
        ) != nil
    }

    private static func insertOpenDeparture(
        photoID: Int64, libraryID: Int64, path: String, cause: RelocationCause,
        fallbackSize: Int64, fallbackMtime: Double, observation: Observation?, at now: Double, db: Database
    ) throws {
        try db.execute(sql: """
            INSERT INTO cull_relocation
                (photo_id, state, mode, cause, from_library, from_path, from_size, from_mtime,
                 from_mtime_ns, from_file_no, from_volume_uuid, from_fs_kind, from_link_count,
                 from_observed_at, from_basis, departed_at)
            VALUES (?, 'open', NULL, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, arguments: [
                photoID, cause.rawValue, libraryID, path,
                observation?.size ?? fallbackSize,
                observation.map { Double($0.mtimeNs) / 1_000_000_000 } ?? fallbackMtime,
                observation?.mtimeNs, observation?.fileNo.map { Int64($0) }, observation?.volumeUUID,
                observation?.fsKind.rawValue, observation?.linkCount, observation?.observedAt,
                observation?.basis.rawValue, now,
            ])
    }

    /// Applique un rapprochement automatique. `false` si une garde (I7) l'interdit : rien n'est écrit.
    private static func applyRelocation(
        open: Row, departure: RelocationDeparture, candidateID: Int64, evidence: RelocationEvidence,
        at now: Double, db: Database
    ) throws -> Bool {
        let photoID = departure.photoID
        guard let candidate = try Row.fetchOne(db, sql: "SELECT * FROM src_asset WHERE id = ?", arguments: [candidateID]),
              var candidateObservation = try fetchObservation(candidateID, db: db),
              let origin = departure.observation
        else { return false }
        // I7 : l'identifiant d'origine ne doit désigner AUCUNE ligne actuelle et doit avoir déjà été attribué.
        let taken = try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [photoID]) != nil
        let issued = try Int64.fetchOne(
            db, sql: "SELECT seq FROM sqlite_sequence WHERE name = 'src_asset'"
        ) ?? 0
        guard !taken, photoID <= issued else { return false }

        let libraryID: Int64 = candidate["root_id"]
        let path: String = candidate["rel_path"]
        try db.execute(sql: "DELETE FROM src_asset WHERE id = ?", arguments: [candidateID])
        try db.execute(sql: """
            INSERT INTO src_asset (id, root_id, rel_path, ext, size, mtime, state)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            """, arguments: [
                photoID, libraryID, path, candidate["ext"] as String, candidate["size"] as Int64,
                candidate["mtime"] as Double, candidate["state"] as String,
            ])
        // L'objet fichier est le même : son observation d'origine (date de première observation,
        // base) est conservée ; seuls les signaux du nouvel emplacement la remplacent.
        candidateObservation.observedAt = origin.observedAt
        candidateObservation.basis = origin.basis
        try writeObservation(candidateObservation, assetID: photoID, db: db)

        // Copies de contexte seulement : ni `flag`, ni `updated_at`, ni `added_at`, ni `collection_id` (I2).
        try db.execute(
            sql: "UPDATE cull_decision SET lib_id = ?, rel_path = ? WHERE asset_id = ?",
            arguments: [libraryID, path, photoID]
        )
        try db.execute(
            sql: "UPDATE cull_member SET rel_path = ? WHERE asset_id = ?", arguments: [path, photoID]
        )
        var recorded = evidence
        recorded.mode = "auto"
        try db.execute(sql: """
            UPDATE cull_relocation SET
                state = 'applied', mode = 'auto', to_library = ?, to_path = ?, to_size = ?,
                to_mtime_ns = ?, to_file_no = ?, resolved_at = ?, evidence = ?
            WHERE id = ?
            """, arguments: [
                libraryID, path, candidateObservation.size, candidateObservation.mtimeNs,
                candidateObservation.fileNo.map { Int64($0) }, now, recorded.encoded(), open["id"] as Int64,
            ])
        return true
    }

    // MARK: - Lecture

    /// Historique des rapprochements (récents d'abord, borné) et photos mises à part.
    public func relocationOverview(inLibrary libraryID: Int64, limit: Int = 200) throws -> RelocationOverview {
        try relocationOverview(inLibrary: libraryID, entryLimit: limit, setAsideLimit: limit)
    }

    /// Les deux listes ont chacune leur taille de page ; les **totaux** de l'aperçu sont exacts quelle qu'elle soit.
    public func relocationOverview(inLibrary libraryID: Int64, entryLimit: Int, setAsideLimit: Int) throws -> RelocationOverview {
        try pool.read { db in
            try Self.fetchRelocationOverview(libraryID: libraryID, entryLimit: entryLimit, setAsideLimit: setAsideLimit, db: db)
        }
    }

    static func fetchRelocationOverview(
        libraryID: Int64, entryLimit: Int, setAsideLimit: Int, db: Database
    ) throws -> RelocationOverview {
        let latest = Set(try Int64.fetchAll(db, sql: """
            SELECT MAX(id) FROM cull_relocation
            WHERE from_library = ? AND state = 'applied' GROUP BY photo_id
            """, arguments: [libraryID]))
        let entries = try Row.fetchAll(db, sql: """
            SELECT * FROM cull_relocation
            WHERE from_library = ? AND state IN ('applied', 'undone')
            ORDER BY resolved_at DESC, id DESC LIMIT ?
            """, arguments: [libraryID, max(0, entryLimit)]).map { row -> RelocationEntry in
            let id: Int64 = row["id"]
            return RelocationEntry(
                id: id, photoID: row["photo_id"],
                state: RelocationEntryState(rawValue: row["state"]) ?? .applied,
                fromPath: row["from_path"], toPath: row["to_path"] ?? "",
                resolvedAt: Date(timeIntervalSince1970: row["resolved_at"] ?? 0),
                evidenceJSON: row["evidence"] ?? "", isLatestForPhoto: latest.contains(id)
            )
        }
        let setAside = try Row.fetchAll(db, sql: """
            SELECT r.*,
                (SELECT COUNT(*) FROM cull_decision d WHERE d.asset_id = r.photo_id) AS decisions,
                (SELECT COUNT(*) FROM cull_member m WHERE m.asset_id = r.photo_id) AS members,
                (SELECT COUNT(*) FROM cull_rating n WHERE n.asset_id = r.photo_id)
                    + (SELECT COUNT(*) FROM cull_rating_clear c WHERE c.asset_id = r.photo_id) AS ratings
            FROM cull_relocation r
            WHERE r.from_library = ? AND r.state = 'open'
            ORDER BY r.departed_at DESC, r.id DESC LIMIT ?
            """, arguments: [libraryID, max(0, setAsideLimit)]).map { row -> SetAsideEntry in
            SetAsideEntry(
                id: row["id"], photoID: row["photo_id"], path: row["from_path"],
                cause: RelocationCause(rawValue: row["cause"]) ?? .disappeared,
                departedAt: Date(timeIntervalSince1970: row["departed_at"]),
                hasDecision: (row["decisions"] as Int) > 0, membershipCount: row["members"],
                hasRating: (row["ratings"] as Int) > 0
            )
        }
        let appliedTotal = try Int.fetchOne(db, sql: """
            SELECT COUNT(*) FROM cull_relocation WHERE from_library = ? AND state = 'applied'
            """, arguments: [libraryID]) ?? 0
        let historyTotal = try Int.fetchOne(db, sql: """
            SELECT COUNT(*) FROM cull_relocation WHERE from_library = ? AND state IN ('applied', 'undone')
            """, arguments: [libraryID]) ?? 0
        let setAsideTotal = try Int.fetchOne(db, sql: """
            SELECT COUNT(*) FROM cull_relocation WHERE from_library = ? AND state = 'open'
            """, arguments: [libraryID]) ?? 0
        return RelocationOverview(
            entries: entries, setAside: setAside,
            appliedTotal: appliedTotal, historyTotal: historyTotal, setAsideTotal: setAsideTotal
        )
    }

    /// Nombre de rapprochements appliqués et de photos mises à part, publié pour la ligne de la barre latérale.
    public func observeRelocationOverview(
        inLibrary libraryID: Int64, entryLimit: Int = 200, setAsideLimit: Int = 200,
        onChange: @escaping @MainActor (RelocationOverview) -> Void
    ) -> CatalogSubscription {
        let observation = ValueObservation
            .tracking { db in
                try Self.fetchRelocationOverview(
                    libraryID: libraryID, entryLimit: entryLimit, setAsideLimit: setAsideLimit, db: db
                )
            }
            .removeDuplicates()
        let cancellable = observation.start(
            in: pool, scheduling: .async(onQueue: .main),
            onError: { _ in },
            onChange: { overview in MainActor.assumeIsolated { onChange(overview) } }
        )
        return CatalogSubscription(cancellable)
    }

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
