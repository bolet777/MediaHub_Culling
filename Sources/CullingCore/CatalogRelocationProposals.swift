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

/// Une photo présente, telle qu'on la montre à l'utilisateur avant qu'il choisisse.
public struct RelocationCandidateInfo: Equatable, Sendable, Identifiable {
    public var photoID: Int64
    public var path: String
    public var decision: PhotoDecision?
    public var collectionNames: [String]
    /// Note personnelle, absente pour « Sans note » ou pour un effacement explicite.
    public var rating: Int?
    /// Effacement volontaire, distinct d'une photo qui n'a jamais eu de note.
    public var explicitClear: Bool
    public var id: Int64 { photoID }

    public init(
        photoID: Int64, path: String, decision: PhotoDecision?, collectionNames: [String],
        rating: Int? = nil, explicitClear: Bool = false
    ) {
        self.photoID = photoID
        self.path = path
        self.decision = decision
        self.collectionNames = collectionNames
        self.rating = rating
        self.explicitClear = explicitClear
    }

    public var carriesData: Bool { decision != nil || rating != nil || explicitClear || !collectionNames.isEmpty }
}

public struct RelocationProposal: Equatable, Sendable, Identifiable {
    /// Identifiant du départ dans `cull_relocation`.
    public var departureID: Int64
    public var candidate: RelocationCandidateInfo
    public var reasons: [RelocationProposalReason]
    /// Nombre d'**autres** départs auxquels ce même fichier est aussi proposé.
    public var competingDepartures: Int
    public var id: String { "\(departureID)-\(candidate.photoID)" }

    public init(
        departureID: Int64, candidate: RelocationCandidateInfo, reasons: [RelocationProposalReason],
        competingDepartures: Int
    ) {
        self.departureID = departureID
        self.candidate = candidate
        self.reasons = reasons
        self.competingDepartures = competingDepartures
    }
}

/// Une photo mise à part et **tous** ses candidats : aucun n'est choisi, aucun n'est préselectionné.
public struct RelocationProposalGroup: Equatable, Sendable, Identifiable {
    public var departure: SetAsideEntry
    public var departureDecision: PhotoDecision?
    public var departureCollectionNames: [String]
    public var departureRating: Int?
    public var departureExplicitClear: Bool
    public var proposals: [RelocationProposal]
    /// Candidats non montrés (au-delà de `RelocationProposalLimits.perDeparture`).
    public var hiddenProposals: Int
    public var id: Int64 { departure.id }

    public init(
        departure: SetAsideEntry, departureDecision: PhotoDecision?, departureCollectionNames: [String],
        proposals: [RelocationProposal], hiddenProposals: Int, departureRating: Int? = nil,
        departureExplicitClear: Bool = false
    ) {
        self.departure = departure
        self.departureDecision = departureDecision
        self.departureCollectionNames = departureCollectionNames
        self.proposals = proposals
        self.hiddenProposals = hiddenProposals
        self.departureRating = departureRating
        self.departureExplicitClear = departureExplicitClear
    }
}

/// Une page de propositions : les premiers groupes (récents d'abord) et le **total exact** des photos mises à
/// part qui ont au moins un candidat, avec leur liste complète d'identifiants (pour que la liste « Mises à
/// part » n'affiche jamais comme « sans proposition » une photo dont la proposition n'est simplement pas
/// encore chargée).
public struct RelocationProposalPage: Equatable, Sendable {
    public var groups: [RelocationProposalGroup]
    public var total: Int
    public var proposedDepartureIDs: Set<Int64>

    public init(groups: [RelocationProposalGroup], total: Int, proposedDepartureIDs: Set<Int64>) {
        self.groups = groups
        self.total = total
        self.proposedDepartureIDs = proposedDepartureIDs
    }

    public static let empty = RelocationProposalPage(groups: [], total: 0, proposedDepartureIDs: [])
    public var hasMore: Bool { groups.count < total }
}

/// Une page de résultats de la recherche de rattachement et le **total exact** des correspondances.
public struct RelocationSearchPage: Equatable, Sendable {
    public var results: [RelocationCandidateInfo]
    public var total: Int

    public init(results: [RelocationCandidateInfo], total: Int) {
        self.results = results
        self.total = total
    }

    public var hasMore: Bool { results.count < total }
}

public enum RelocationProposalLimits {
    public static let perDeparture = 20
    public static let groups = 200
    public static let searchResults = 40
}

/// Ce que l'utilisateur voit **avant** de confirmer : les deux côtés, leurs données, et ce qui en résulterait.
public struct RelocationAttachPreview: Equatable, Sendable {
    public var departureID: Int64
    public var departurePhotoID: Int64
    public var departurePath: String
    public var departureDecision: PhotoDecision?
    public var departureCollectionNames: [String]
    public var departureRating: Int?
    public var departureExplicitClear: Bool
    public var candidate: RelocationCandidateInfo
    /// Faits relevés maintenant sur les deux côtés ; vide : rien ne relie les deux (rattachement à la main).
    public var reasons: [RelocationProposalReason]
    /// Les deux côtés portent chacun une décision, et elles diffèrent : un choix explicite est exigé.
    public var needsDecisionChoice: Bool
    /// Les deux côtés portent chacun une note, et elles diffèrent.
    public var needsRatingChoice: Bool
    /// Collections de la photo après rapprochement (union, sans doublon).
    public var mergedCollectionNames: [String]
    /// Empreinte de ce qui est affiché ; la confirmation la revérifie dans sa transaction.
    public var fingerprint: String

    public init(
        departureID: Int64, departurePhotoID: Int64, departurePath: String, departureDecision: PhotoDecision?,
        departureCollectionNames: [String], candidate: RelocationCandidateInfo,
        reasons: [RelocationProposalReason], needsDecisionChoice: Bool, mergedCollectionNames: [String],
        fingerprint: String, departureRating: Int? = nil, needsRatingChoice: Bool = false,
        departureExplicitClear: Bool = false
    ) {
        self.departureID = departureID
        self.departurePhotoID = departurePhotoID
        self.departurePath = departurePath
        self.departureDecision = departureDecision
        self.departureCollectionNames = departureCollectionNames
        self.departureRating = departureRating
        self.departureExplicitClear = departureExplicitClear
        self.candidate = candidate
        self.reasons = reasons
        self.needsDecisionChoice = needsDecisionChoice
        self.needsRatingChoice = needsRatingChoice
        self.mergedCollectionNames = mergedCollectionNames
        self.fingerprint = fingerprint
    }
}

public enum RelocationConfirmRefusal: Error, Equatable, Sendable {
    /// Le départ n'est plus ouvert (déjà rapproché, ou plus en attente).
    case departureNotOpen
    /// Le fichier choisi n'est plus une photo de la bibliothèque.
    case candidateNotFound
    /// Le fichier est dans une autre bibliothèque : le rapprochement entre bibliothèques n'existe pas.
    case otherLibrary
    /// Deux décisions différentes : le choix n'a pas été fait.
    case choiceRequired
    /// Deux notes différentes : le choix n'a pas été fait.
    case ratingChoiceRequired
    /// Les données ont changé depuis l'affichage : rien n'a été écrit, l'écran doit être relu.
    case changedSinceShown
    /// L'identifiant d'origine ne peut pas être rendu à la photo (garde I7).
    case identifierInUse
}

public enum RelocationConfirmResult: Equatable, Sendable {
    case applied(relocationID: Int64)
    case refused(RelocationConfirmRefusal)
}

extension Catalog {
    // MARK: - Lecture des données d'une photo

    private struct DataSnapshot {
        var decision: (flag: String, updatedAt: Double)?
        var members: [(collectionID: Int64, addedAt: Double)]
        var rating: (stars: Int, updatedAt: Double)?
        var clear: (identity: String, clearedAt: Double)?
    }

    private static func dataSnapshot(of photoID: Int64, db: Database) throws -> DataSnapshot {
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

    private static func collectionNames(_ ids: [Int64], db: Database) throws -> [String] {
        var names: [String] = []
        for id in ids {
            if let name = try String.fetchOne(db, sql: "SELECT name FROM cull_collection WHERE id = ?", arguments: [id]) {
                names.append(name)
            }
        }
        return names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private static func candidateInfo(_ photoID: Int64, path: String, db: Database) throws -> RelocationCandidateInfo {
        let snapshot = try dataSnapshot(of: photoID, db: db)
        return RelocationCandidateInfo(
            photoID: photoID, path: path,
            decision: snapshot.decision.flatMap { PhotoDecision(rawValue: $0.flag) },
            collectionNames: try collectionNames(snapshot.members.map(\.collectionID), db: db),
            rating: snapshot.rating?.stars, explicitClear: snapshot.clear != nil
        )
    }

    /// Clé du candidat « tel qu'il est » : chemin, taille, date. L'observation si elle existe, sinon la ligne.
    private static func candidateKey(path: String, libraryID: Int64, observation: Observation?, size: Int64, mtime: Double)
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

    // MARK: - Aperçu et confirmation

    private struct AttachContext {
        var open: Row
        var candidate: Row
        var candidateObservation: Observation?
        var departure: DataSnapshot
        var candidateData: DataSnapshot
        var needsChoice: Bool
        var needsRatingChoice: Bool
        var reasons: [RelocationProposalReason]
        var fingerprint: String
    }

    private static func attachContext(departureID: Int64, candidateID: Int64, db: Database)
        throws -> Result<AttachContext, RelocationConfirmRefusal> {
        guard let open = try Row.fetchOne(
            db, sql: "SELECT * FROM cull_relocation WHERE id = ? AND state = 'open'", arguments: [departureID]
        ) else { return .failure(.departureNotOpen) }
        guard let candidate = try Row.fetchOne(
            db, sql: "SELECT * FROM src_asset WHERE id = ?", arguments: [candidateID]
        ) else { return .failure(.candidateNotFound) }
        guard (candidate["root_id"] as Int64) == (open["from_library"] as Int64) else { return .failure(.otherLibrary) }

        let photoID: Int64 = open["photo_id"]
        let departure = try dataSnapshot(of: photoID, db: db)
        let candidateData = try dataSnapshot(of: candidateID, db: db)
        let observation = try fetchObservation(candidateID, db: db)
        let needsChoice: Bool = {
            guard let a = departure.decision, let b = candidateData.decision else { return false }
            return a.flag != b.flag
        }()
        let needsRatingChoice: Bool = {
            switch (departure.rating, departure.clear, candidateData.rating, candidateData.clear) {
            case let (a?, _, b?, _) where a.stars != b.stars: return true
            case (_?, nil, nil, .some), (nil, .some, _?, nil): return true
            default: return false
            }
        }()

        var reasons: [RelocationProposalReason] = []
        if let compared = RelocationProposalRules.compare(departureObservation(from: open), observation),
           compared.size, compared.mtime {
            reasons.append(.sameSizeAndDate(compared.fileID))
        }
        if (candidate["rel_path"] as String) == (open["from_path"] as String) { reasons.append(.samePath) }

        func describe(_ data: DataSnapshot) -> String {
            let decision = data.decision.map { "\($0.flag)@\($0.updatedAt)" } ?? "-"
            let members = data.members.map { "\($0.collectionID)@\($0.addedAt)" }.joined(separator: ",")
            let rating = data.rating.map { "\($0.stars)@\($0.updatedAt)" } ?? "-"
            let clear = data.clear.map { "\($0.identity)@\($0.clearedAt)" } ?? "-"
            return "\(decision)|\(members)|\(rating)|\(clear)"
        }
        let fingerprint = [
            "d\(photoID)", describe(departure), "c\(candidateID)", candidate["rel_path"] as String,
            "\(candidate["size"] as Int64)", "\(observation?.mtimeNs ?? Int64((candidate["mtime"] as Double) * 1e9))",
            describe(candidateData),
        ].joined(separator: "#")
        return .success(AttachContext(
            open: open, candidate: candidate, candidateObservation: observation, departure: departure,
            candidateData: candidateData, needsChoice: needsChoice, needsRatingChoice: needsRatingChoice,
            reasons: reasons, fingerprint: fingerprint
        ))
    }

    /// Ce que l'utilisateur doit voir avant de confirmer. Lecture seule. `nil` si le départ n'est plus ouvert,
    /// si le fichier n'existe plus ou n'est pas de la même bibliothèque.
    public func relocationAttachPreview(departureID: Int64, candidatePhotoID: Int64) throws -> RelocationAttachPreview? {
        try pool.read { db in
            guard case let .success(context) = try Self.attachContext(
                departureID: departureID, candidateID: candidatePhotoID, db: db
            ) else { return nil }
            let departureIDs = context.departure.members.map(\.collectionID)
            let union = Set(departureIDs).union(context.candidateData.members.map(\.collectionID))
            return RelocationAttachPreview(
                departureID: departureID, departurePhotoID: context.open["photo_id"],
                departurePath: context.open["from_path"],
                departureDecision: context.departure.decision.flatMap { PhotoDecision(rawValue: $0.flag) },
                departureCollectionNames: try Self.collectionNames(departureIDs, db: db),
                candidate: try Self.candidateInfo(candidatePhotoID, path: context.candidate["rel_path"], db: db),
                reasons: context.reasons, needsDecisionChoice: context.needsChoice,
                mergedCollectionNames: try Self.collectionNames(Array(union), db: db),
                fingerprint: context.fingerprint, departureRating: context.departure.rating?.stars,
                needsRatingChoice: context.needsRatingChoice,
                departureExplicitClear: context.departure.clear != nil
            )
        }
    }

    /// Confirme le rapprochement choisi **par l'utilisateur** (proposition confirmée ou rattachement à la
    /// main). Une seule transaction. Refusée, sans rien écrire, si ce qui a été affiché a changé depuis
    /// (`fingerprint`), si deux décisions différentes n'ont pas reçu de choix, ou si le départ n'est plus ouvert.
    ///
    /// La photo mise à part garde son identifiant ; le fichier retrouvé cesse d'être une photo distincte.
    /// Aucune décision ni appartenance n'est écrasée en silence : ce qui est écarté est enregistré dans le
    /// relevé, et « Défaire » le restitue.
    public func confirmRelocation(
        departureID: Int64, candidatePhotoID: Int64, keeping choice: RelocationDecisionChoice?,
        keepingRating ratingChoice: RelocationRatingChoice? = nil,
        expecting fingerprint: String, at date: Date = Date()
    ) throws -> RelocationConfirmResult {
        try pool.write { db in
            let now = date.timeIntervalSince1970
            let context: AttachContext
            switch try Self.attachContext(departureID: departureID, candidateID: candidatePhotoID, db: db) {
            case let .failure(refusal): return .refused(refusal)
            case let .success(value): context = value
            }
            guard context.fingerprint == fingerprint else { return .refused(.changedSinceShown) }
            if context.needsChoice, choice == nil { return .refused(.choiceRequired) }
            if context.needsRatingChoice, ratingChoice == nil { return .refused(.ratingChoiceRequired) }

            let open = context.open
            let candidate = context.candidate
            let photoID: Int64 = open["photo_id"]
            let candidateID = candidatePhotoID
            // I7 : l'identifiant d'origine ne désigne aucune ligne actuelle et a déjà été attribué.
            let taken = try Int.fetchOne(db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [photoID]) != nil
            let issued = try Int64.fetchOne(db, sql: "SELECT seq FROM sqlite_sequence WHERE name = 'src_asset'") ?? 0
            guard !taken, photoID <= issued else { return .refused(.identifierInUse) }

            let libraryID: Int64 = candidate["root_id"]
            let path: String = candidate["rel_path"]
            let fromObservation = Self.departureObservation(from: open)

            // Décision : ce qui reste, ce qui est écarté (jamais sans choix quand elles diffèrent).
            func carryDecision(_ value: (flag: String, updatedAt: Double)?) -> RelocationCarry.Decision? {
                value.map { RelocationCarry.Decision(flag: $0.flag, updatedAt: $0.updatedAt) }
            }
            var finalDecision: (flag: String, updatedAt: Double)?
            var finalFromCandidate = false
            var displacedFromDeparture: (flag: String, updatedAt: Double)?
            var displacedFromCandidate: (flag: String, updatedAt: Double)?
            switch (context.departure.decision, context.candidateData.decision) {
            case (nil, nil): break
            case let (kept?, nil): finalDecision = kept
            case let (nil, kept?): finalDecision = kept; finalFromCandidate = true
            case let (kept?, other?):
                if kept.flag != other.flag, choice == .candidate {
                    finalDecision = other; finalFromCandidate = true; displacedFromDeparture = kept
                } else {
                    finalDecision = kept; displacedFromCandidate = other
                }
            }

            func carryRating(_ value: (stars: Int, updatedAt: Double)?) -> RelocationCarry.Rating? {
                value.map { RelocationCarry.Rating(stars: $0.stars, updatedAt: $0.updatedAt) }
            }
            func carryClear(_ value: (identity: String, clearedAt: Double)?) -> RelocationCarry.Clear? {
                value.map { RelocationCarry.Clear(identity: $0.identity, clearedAt: $0.clearedAt) }
            }
            var finalRating: (stars: Int, updatedAt: Double)?
            var finalRatingFromCandidate = false
            var displacedRatingFromDeparture: (stars: Int, updatedAt: Double)?
            var displacedRatingFromCandidate: (stars: Int, updatedAt: Double)?
            var finalClear: (identity: String, clearedAt: Double)?
            var finalClearFromCandidate = false
            var displacedClearFromDeparture: (identity: String, clearedAt: Double)?
            var displacedClearFromCandidate: (identity: String, clearedAt: Double)?
            let keepCandidate = ratingChoice == .candidate
            switch (
                context.departure.rating, context.departure.clear,
                context.candidateData.rating, context.candidateData.clear
            ) {
            case (nil, nil, nil, nil):
                break
            case let (kept?, nil, nil, nil):
                finalRating = kept
            case let (nil, nil, kept?, nil):
                finalRating = kept
                finalRatingFromCandidate = true
            case let (nil, kept?, nil, nil):
                finalClear = kept
            case let (nil, nil, nil, kept?):
                finalClear = kept
                finalClearFromCandidate = true
            case let (kept?, nil, other?, nil):
                if kept.stars != other.stars, keepCandidate {
                    finalRating = other
                    finalRatingFromCandidate = true
                    displacedRatingFromDeparture = kept
                } else {
                    finalRating = kept
                    displacedRatingFromCandidate = other
                }
            case let (nil, kept?, nil, other?):
                finalClear = kept
                displacedClearFromCandidate = other
            case let (kept?, nil, nil, other?):
                if keepCandidate {
                    finalClear = other
                    finalClearFromCandidate = true
                    displacedRatingFromDeparture = kept
                } else {
                    finalRating = kept
                    displacedClearFromCandidate = other
                }
            case let (nil, kept?, other?, nil):
                if keepCandidate {
                    finalRating = other
                    finalRatingFromCandidate = true
                    displacedClearFromDeparture = kept
                } else {
                    finalClear = kept
                    displacedRatingFromCandidate = other
                }
            default:
                break
            }

            // Appartenances : union sans doublon ; une ligne en double du fichier est écartée (et journalisée).
            let departureCollections = Set(context.departure.members.map(\.collectionID))
            var moved: [RelocationCarry.Member] = []
            var dropped: [RelocationCarry.Member] = []
            for member in context.candidateData.members {
                let entry = RelocationCarry.Member(collectionID: member.collectionID, addedAt: member.addedAt)
                if departureCollections.contains(member.collectionID) { dropped.append(entry) } else { moved.append(entry) }
            }
            let finalMembers = Array(departureCollections.union(moved.map(\.collectionID))).sorted()

            // L'ancienne photo du fichier disparaît ; la photo mise à part reprend l'emplacement avec son identifiant.
            let candidateObservation = context.candidateObservation
            try db.execute(sql: "DELETE FROM src_asset WHERE id = ?", arguments: [candidateID])
            try db.execute(sql: """
                INSERT INTO src_asset (id, root_id, rel_path, ext, size, mtime, state)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """, arguments: [
                    photoID, libraryID, path, candidate["ext"] as String, candidate["size"] as Int64,
                    candidate["mtime"] as Double, candidate["state"] as String,
                ])
            if let candidateObservation { try Self.writeObservation(candidateObservation, assetID: photoID, db: db) }

            if displacedFromDeparture != nil {
                try db.execute(sql: "DELETE FROM cull_decision WHERE asset_id = ?", arguments: [photoID])
            }
            if finalFromCandidate {
                try db.execute(
                    sql: "UPDATE cull_decision SET asset_id = ? WHERE asset_id = ?", arguments: [photoID, candidateID]
                )
            } else {
                try db.execute(sql: "DELETE FROM cull_decision WHERE asset_id = ?", arguments: [candidateID])
            }
            for member in dropped {
                try db.execute(
                    sql: "DELETE FROM cull_member WHERE collection_id = ? AND asset_id = ?",
                    arguments: [member.collectionID, candidateID]
                )
            }
            try db.execute(
                sql: "UPDATE cull_member SET asset_id = ? WHERE asset_id = ?", arguments: [photoID, candidateID]
            )
            // Copies de contexte seulement (I2) : ni `flag`, ni `updated_at`, ni `added_at`.
            try db.execute(
                sql: "UPDATE cull_decision SET lib_id = ?, rel_path = ? WHERE asset_id = ?",
                arguments: [libraryID, path, photoID]
            )
            try db.execute(sql: "UPDATE cull_member SET rel_path = ? WHERE asset_id = ?", arguments: [path, photoID])

            if displacedRatingFromDeparture != nil {
                try db.execute(sql: "DELETE FROM cull_rating WHERE asset_id = ?", arguments: [photoID])
            }
            if displacedClearFromDeparture != nil {
                try db.execute(sql: "DELETE FROM cull_rating_clear WHERE asset_id = ?", arguments: [photoID])
            }
            if finalRatingFromCandidate {
                try db.execute(
                    sql: "UPDATE cull_rating SET asset_id = ? WHERE asset_id = ?", arguments: [photoID, candidateID]
                )
            } else {
                try db.execute(sql: "DELETE FROM cull_rating WHERE asset_id = ?", arguments: [candidateID])
            }
            if finalClearFromCandidate {
                try db.execute(
                    sql: "UPDATE cull_rating_clear SET asset_id = ? WHERE asset_id = ?", arguments: [photoID, candidateID]
                )
            } else {
                try db.execute(sql: "DELETE FROM cull_rating_clear WHERE asset_id = ?", arguments: [candidateID])
            }

            // Relevé : les faits comparés maintenant, jamais un jugement. Le mode est « confirmé ».
            let compared = RelocationProposalRules.compare(fromObservation, candidateObservation)
            let samePath = context.reasons.contains(.samePath)
            let sameSizeAndDate = context.reasons.contains { if case .sameSizeAndDate = $0 { return true } else { return false } }
            let rule = sameSizeAndDate ? (samePath ? "R5a+R5b" : "R5a") : (samePath ? "R5b" : "manual")
            let candidateHadUserData = context.candidateData.decision != nil
                || context.candidateData.rating != nil
                || context.candidateData.clear != nil
                || !context.candidateData.members.isEmpty
            let carry: RelocationCarry? = candidateHadUserData
                ? RelocationCarry(
                    candidateID: candidateID, choice: context.needsChoice ? choice?.rawValue : nil,
                    finalDecision: carryDecision(finalDecision), finalDecisionFromCandidate: finalFromCandidate,
                    displacedFromDeparture: carryDecision(displacedFromDeparture),
                    displacedFromCandidate: carryDecision(displacedFromCandidate),
                    movedMembers: moved, droppedMembers: dropped, finalMembers: finalMembers,
                    ratingChoice: context.needsRatingChoice ? ratingChoice?.rawValue : nil,
                    finalRating: carryRating(finalRating),
                    finalRatingFromCandidate: finalRatingFromCandidate,
                    displacedRatingFromDeparture: carryRating(displacedRatingFromDeparture),
                    displacedRatingFromCandidate: carryRating(displacedRatingFromCandidate),
                    finalClear: carryClear(finalClear),
                    finalClearFromCandidate: finalClearFromCandidate,
                    displacedClearFromDeparture: carryClear(displacedClearFromDeparture),
                    displacedClearFromCandidate: carryClear(displacedClearFromCandidate)
                )
                : nil
            let sizeValue = candidateObservation?.size ?? (candidate["size"] as Int64)
            let mtimeValue = candidateObservation?.mtimeNs ?? Int64((candidate["mtime"] as Double) * 1e9)
            let evidence = RelocationEvidence(
                v: RelocationEvidence.currentVersion, rule: rule, mode: "confirmed",
                signals: .init(
                    fileID: compared?.fileID == .equal, size: compared?.size ?? false, mtime: compared?.mtime ?? false
                ),
                values: .init(
                    fileNo: candidateObservation?.fileNo ?? 0, volumeUUID: candidateObservation?.volumeUUID ?? "",
                    fsKind: (candidateObservation?.fsKind ?? .other).rawValue,
                    linkCount: candidateObservation?.linkCount ?? 0, size: sizeValue, mtimeNs: mtimeValue
                ),
                basis: (candidateObservation?.basis ?? .observed).rawValue,
                observedAt: candidateObservation?.observedAt ?? now, candidates: 1,
                kind: "confirmed", carry: carry
            )
            try db.execute(sql: """
                UPDATE cull_relocation SET
                    state = 'applied', mode = 'confirmed', to_library = ?, to_path = ?, to_size = ?,
                    to_mtime_ns = ?, to_file_no = ?, resolved_at = ?, evidence = ?
                WHERE id = ?
                """, arguments: [
                    libraryID, path, sizeValue, mtimeValue, candidateObservation?.fileNo.map { Int64($0) },
                    now, evidence.encoded(), departureID,
                ])
            return .applied(relocationID: departureID)
        }
    }

    // MARK: - Refus mémorisé

    /// « Ce n'est pas la même » : la paire (photo mise à part, fichier **tel qu'il est**) n'est plus proposée.
    /// Le refus est mémorisé dans `cull_relocation_veto`, comme celui de « Défaire ». Si le fichier change
    /// (autre taille ou autre date), le refus ne vaut plus. Le rattachement à la main reste possible.
    /// `false` si le départ n'est plus ouvert ou si le fichier n'existe plus : rien n'est écrit.
    @discardableResult
    public func refuseRelocationProposal(departureID: Int64, candidatePhotoID: Int64, at date: Date = Date()) throws -> Bool {
        try pool.write { db in
            guard case let .success(context) = try Self.attachContext(
                departureID: departureID, candidateID: candidatePhotoID, db: db
            ) else { return false }
            let path: String = context.candidate["rel_path"]
            let key = Self.candidateKey(
                path: path, libraryID: context.candidate["root_id"], observation: context.candidateObservation,
                size: context.candidate["size"], mtime: context.candidate["mtime"]
            )
            try db.execute(sql: """
                INSERT OR IGNORE INTO cull_relocation_veto
                    (photo_id, cand_library, cand_path, cand_size, cand_mtime_ns, at)
                VALUES (?, ?, ?, ?, ?, ?)
                """, arguments: [
                    context.open["photo_id"] as Int64, key.libraryID, key.path, key.size, key.mtimeNs,
                    date.timeIntervalSince1970,
                ])
            return true
        }
    }
}
