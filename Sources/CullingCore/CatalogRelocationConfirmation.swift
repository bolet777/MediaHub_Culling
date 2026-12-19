import Foundation
import GRDB

extension Catalog {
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
