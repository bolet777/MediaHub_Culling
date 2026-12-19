import Foundation
import GRDB

// Slice 008 (livraison 2) : propositions, confirmation, refus mémorisé, rattachement manuel.
//
// AUCUNE migration : une proposition se **calcule** (elle n'est jamais stockée) ; une confirmation écrit une
// ligne `applied` de `cull_relocation` (mode `confirmed`) ; un refus écrit une ligne de
// `cull_relocation_veto`, la même table que « Défaire ». Ce code n'écrit JAMAIS dans un dossier de photos.
//
// Une confirmation ne perd jamais une décision ni une appartenance en silence :
// - deux décisions **différentes** exigent le choix explicite de l'utilisateur (rien n'est préselectionné) ;
// - la décision écartée, et toute ligne en double, sont **enregistrées dans le relevé** (`RelocationCarry`) ;
// - « Défaire » restitue tout, ou refuse (sans rien écrire) si l'utilisateur a modifié ces données depuis.
// Contrats : `specs/008-photo-relocation/contracts/rapprochement-regles.md`, `data-model.md`.

extension Catalog {
    // MARK: - Lecture des données d'une photo

    struct DataSnapshot {
        var decision: (flag: String, updatedAt: Double)?
        var members: [(collectionID: Int64, addedAt: Double)]
        var rating: (stars: Int, updatedAt: Double)?
        var clear: (identity: String, clearedAt: Double)?
    }

    static func dataSnapshot(of photoID: Int64, db: Database) throws -> DataSnapshot {
        let decision = try Row.fetchOne(
            db, sql: "SELECT flag, updated_at FROM cull_decision WHERE asset_id = ?", arguments: [photoID]
        ).map { (flag: $0["flag"] as String, updatedAt: $0["updated_at"] as Double) }
        let members = try Row.fetchAll(db, sql: """
            SELECT collection_id, added_at FROM cull_member WHERE asset_id = ? ORDER BY collection_id
            """, arguments: [photoID]).map { (collectionID: $0["collection_id"] as Int64, addedAt: $0["added_at"] as Double) }
        let rating = try Row.fetchOne(
            db, sql: "SELECT stars, updated_at FROM cull_rating WHERE asset_id = ?", arguments: [photoID]
        ).map { (stars: $0["stars"] as Int, updatedAt: $0["updated_at"] as Double) }
        let clear = try Row.fetchOne(
            db, sql: "SELECT identity, cleared_at FROM cull_rating_clear WHERE asset_id = ?", arguments: [photoID]
        ).map { (identity: $0["identity"] as String, clearedAt: $0["cleared_at"] as Double) }
        return DataSnapshot(decision: decision, members: members, rating: rating, clear: clear)
    }

    static func collectionNames(_ ids: [Int64], db: Database) throws -> [String] {
        var names: [String] = []
        for id in ids {
            if let name = try String.fetchOne(db, sql: "SELECT name FROM cull_collection WHERE id = ?", arguments: [id]) {
                names.append(name)
            }
        }
        return names.sorted { AppLocaleSorting.caseInsensitiveAscending($0, $1) }
    }

    static func candidateInfo(_ photoID: Int64, path: String, db: Database) throws -> RelocationCandidateInfo {
        let snapshot = try dataSnapshot(of: photoID, db: db)
        return RelocationCandidateInfo(
            photoID: photoID, path: path,
            decision: snapshot.decision.flatMap { PhotoDecision(rawValue: $0.flag) },
            collectionNames: try collectionNames(snapshot.members.map(\.collectionID), db: db),
            rating: snapshot.rating?.stars, explicitClear: snapshot.clear != nil
        )
    }

    /// Clé du candidat « tel qu'il est » : chemin, taille, date. L'observation si elle existe, sinon la ligne.
    static func candidateKey(path: String, libraryID: Int64, observation: Observation?, size: Int64, mtime: Double)
        -> RelocationVetoKey {
        RelocationVetoKey(
            libraryID: libraryID, path: path,
            size: observation?.size ?? size,
            mtimeNs: observation?.mtimeNs ?? Int64(mtime * 1_000_000_000)
        )
    }

    private static func vetoes(forPhoto photoID: Int64, db: Database) throws -> Set<RelocationVetoKey> {
        Set(try Row.fetchAll(
            db, sql: "SELECT * FROM cull_relocation_veto WHERE photo_id = ?", arguments: [photoID]
        ).map {
            RelocationVetoKey(
                libraryID: $0["cand_library"], path: $0["cand_path"],
                size: $0["cand_size"], mtimeNs: $0["cand_mtime_ns"]
            )
        })
    }

    private static func setAsideEntry(from row: Row, db: Database) throws -> SetAsideEntry {
        let photoID: Int64 = row["photo_id"]
        let decisions = try Int.fetchOne(
            db, sql: "SELECT COUNT(*) FROM cull_decision WHERE asset_id = ?", arguments: [photoID]
        ) ?? 0
        let members = try Int.fetchOne(
            db, sql: "SELECT COUNT(*) FROM cull_member WHERE asset_id = ?", arguments: [photoID]
        ) ?? 0
        let ratings = try Int.fetchOne(db, sql: """
            SELECT
                (SELECT COUNT(*) FROM cull_rating WHERE asset_id = ?)
                + (SELECT COUNT(*) FROM cull_rating_clear WHERE asset_id = ?)
            """, arguments: [photoID, photoID]) ?? 0
        return SetAsideEntry(
            id: row["id"], photoID: photoID, path: row["from_path"],
            cause: RelocationCause(rawValue: row["cause"]) ?? .disappeared,
            departedAt: Date(timeIntervalSince1970: row["departed_at"]),
            hasDecision: decisions > 0, membershipCount: members, hasRating: ratings > 0
        )
    }

    // MARK: - Propositions

    /// Propositions pour les photos mises à part de la bibliothèque. **Calculées à la demande, jamais
    /// écrites** : lire ne change rien. Aucune n'est appliquée ; les refus mémorisés sont respectés.
    public func relocationProposals(
        inLibrary libraryID: Int64, limit: Int = RelocationProposalLimits.groups
    ) throws -> [RelocationProposalGroup] {
        try relocationProposalPage(inLibrary: libraryID, groupLimit: limit).groups
    }

    /// Comme `relocationProposals`, mais avec le **total exact** et tous les identifiants concernés, une taille
    /// de page pour les groupes et une taille de page **par photo** pour ses candidats (`candidateLimits`, à
    /// défaut `RelocationPaging.candidates`). Rien n'est écrit.
    public func relocationProposalPage(
        inLibrary libraryID: Int64, groupLimit: Int = RelocationPaging.proposalGroups,
        candidateLimits: [Int64: Int] = [:], defaultCandidateLimit: Int = RelocationPaging.candidates
    ) throws -> RelocationProposalPage {
        try pool.read { db in
            let opens = try Row.fetchAll(db, sql: """
                SELECT * FROM cull_relocation WHERE from_library = ? AND state = 'open'
                ORDER BY departed_at DESC, id DESC
                """, arguments: [libraryID])
            if opens.isEmpty { return .empty }

            var departures: [ProposalDeparture] = []
            var wantedPairs = Set<[Int64]>()
            var wantedPaths = Set<String>()
            for row in opens {
                let observation = Self.departureObservation(from: row)
                departures.append(ProposalDeparture(
                    relocationID: row["id"], photoID: row["photo_id"], path: row["from_path"],
                    observation: observation, vetoes: try Self.vetoes(forPhoto: row["photo_id"], db: db)
                ))
                if let observation { wantedPairs.insert([observation.size, observation.mtimeNs]) }
                wantedPaths.insert(row["from_path"])
            }

            // Une seule passe sur les photos présentes ; on ne garde que celles qui peuvent correspondre.
            var present: [ProposalPresent] = []
            let cursor = try Row.fetchCursor(db, sql: """
                SELECT a.id AS id, a.rel_path AS path, a.size AS a_size, a.mtime AS a_mtime,
                       o.file_no AS o_file_no, o.volume_uuid AS o_volume_uuid, o.fs_kind AS o_fs_kind,
                       o.link_count AS o_link_count, o.size AS o_size, o.mtime_ns AS o_mtime_ns,
                       o.observed_at AS o_observed_at, o.basis AS o_basis
                FROM src_asset a LEFT JOIN src_file_obs o ON o.asset_id = a.id
                WHERE a.root_id = ?
                """, arguments: [libraryID])
            while let row = try cursor.next() {
                let path: String = row["path"]
                var observation: Observation?
                if let basis: String = row["o_basis"] {
                    let fileNo: Int64? = row["o_file_no"]
                    observation = Observation(
                        fileNo: fileNo.map { UInt64($0) }, volumeUUID: row["o_volume_uuid"],
                        fsKind: FSKind(rawValue: row["o_fs_kind"]) ?? .other, linkCount: row["o_link_count"],
                        size: row["o_size"], mtimeNs: row["o_mtime_ns"], observedAt: row["o_observed_at"],
                        basis: Observation.Basis(rawValue: basis) ?? .observed
                    )
                }
                let matches = observation.map { wantedPairs.contains([$0.size, $0.mtimeNs]) } ?? false
                guard matches || wantedPaths.contains(path) else { continue }
                present.append(ProposalPresent(
                    photoID: row["id"], path: path, observation: observation,
                    key: Self.candidateKey(
                        path: path, libraryID: libraryID, observation: observation,
                        size: row["a_size"], mtime: row["a_mtime"]
                    )
                ))
            }

            let proposed = RelocationProposalRules.propose(departures: departures, present: present)
            var competing: [Int64: Int] = [:]
            for candidates in proposed.values { for candidate in candidates { competing[candidate.photoID, default: 0] += 1 } }

            let proposedIDs = Set(opens.compactMap { row -> Int64? in
                let id: Int64 = row["id"]
                return proposed[id] == nil ? nil : id
            })
            var groups: [RelocationProposalGroup] = []
            for row in opens {
                let id: Int64 = row["id"]
                guard let candidates = proposed[id] else { continue }
                if groups.count >= max(0, groupLimit) { break }
                let candidateLimit = max(0, candidateLimits[id] ?? defaultCandidateLimit)
                let entry = try Self.setAsideEntry(from: row, db: db)
                let snapshot = try Self.dataSnapshot(of: entry.photoID, db: db)
                var proposals: [RelocationProposal] = []
                for candidate in candidates.prefix(candidateLimit) {
                    proposals.append(RelocationProposal(
                        departureID: id,
                        candidate: try Self.candidateInfo(candidate.photoID, path: candidate.path, db: db),
                        reasons: candidate.reasons,
                        competingDepartures: max(0, (competing[candidate.photoID] ?? 1) - 1)
                    ))
                }
                groups.append(RelocationProposalGroup(
                    departure: entry,
                    departureDecision: snapshot.decision.flatMap { PhotoDecision(rawValue: $0.flag) },
                    departureCollectionNames: try Self.collectionNames(snapshot.members.map(\.collectionID), db: db),
                    proposals: proposals,
                    hiddenProposals: max(0, candidates.count - candidateLimit),
                    departureRating: snapshot.rating?.stars,
                    departureExplicitClear: snapshot.clear != nil
                ))
            }
            return RelocationProposalPage(groups: groups, total: proposedIDs.count, proposedDepartureIDs: proposedIDs)
        }
    }

    /// Photos de la bibliothèque dont le chemin contient `text` (rattachement à la main). Borné.
    public func relocationAttachCandidates(
        inLibrary libraryID: Int64, matching text: String, limit: Int = RelocationProposalLimits.searchResults
    ) throws -> [RelocationCandidateInfo] {
        try relocationAttachSearch(inLibrary: libraryID, matching: text, limit: limit).results
    }

    /// Recherche pour un rattachement à la main : les `limit` premières correspondances **et le total exact**,
    /// pour que l'interface dise qu'il y en a d'autres et laisse les afficher.
    public func relocationAttachSearch(
        inLibrary libraryID: Int64, matching text: String, limit: Int = RelocationPaging.search
    ) throws -> RelocationSearchPage {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return RelocationSearchPage(results: [], total: 0) }
        let escaped = trimmed
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
        return try pool.read { db in
            let total = try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM src_asset WHERE root_id = ? AND rel_path LIKE ? ESCAPE '\\'
                """, arguments: [libraryID, "%\(escaped)%"]) ?? 0
            let results = try Row.fetchAll(db, sql: """
                SELECT id, rel_path FROM src_asset
                WHERE root_id = ? AND rel_path LIKE ? ESCAPE '\\'
                ORDER BY rel_path COLLATE NOCASE, rel_path LIMIT ?
                """, arguments: [libraryID, "%\(escaped)%", max(0, limit)]).map {
                try Self.candidateInfo($0["id"], path: $0["rel_path"], db: db)
            }
            return RelocationSearchPage(results: results, total: total)
        }
    }
}
