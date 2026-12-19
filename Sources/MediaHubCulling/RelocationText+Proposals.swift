import CullingCore
import SwiftUI

// MARK: - Textes (purs, donc testables sans fenêtre)

extension RelocationText {
    static var proposalsSection: String { L10n.text("RelocationText.proposalsSection") }
    static var proposalsHelp: String { L10n.text("RelocationText.proposalsHelp") }
    static var setAsideNoProposalHelp: String { L10n.text("RelocationText.setAsideNoProposalHelp") }
    static var examine: String { L10n.text("RelocationText.examine") }
    static var notTheSame: String { L10n.text("RelocationText.notTheSame") }
    static var attachManually: String { L10n.text("RelocationText.attachManually") }
    static var attachManuallyOther: String { L10n.text("RelocationText.attachManuallyOther") }
    static var attachButton: String { L10n.text("RelocationText.attachButton") }
    static var cancel: String { L10n.text("RelocationText.cancel") }
    static var attachUnavailable: String { L10n.text("RelocationText.attachUnavailable") }
    static var notProof: String { L10n.text("RelocationText.notProof") }
    static var departureCardTitle: String { L10n.text("RelocationText.departureCardTitle") }
    static var candidateCardTitle: String { L10n.text("RelocationText.candidateCardTitle") }
    static var attachTitle: String { L10n.text("RelocationText.attachTitle") }
    static var relevantFacts: String { L10n.text("RelocationText.relevantFacts") }
    static var chooseDecision: String { L10n.text("RelocationText.chooseDecision") }
    static var chooseRating: String { L10n.text("RelocationText.chooseRating") }
    static var noFactInCommon: String { L10n.text("RelocationText.noFactInCommon") }
    static var searchTitle: String { L10n.text("RelocationText.searchTitle") }
    static var searchPlaceholder: String { L10n.text("RelocationText.searchPlaceholder") }
    static var searchHelp: String { L10n.text("RelocationText.searchHelp") }
    static var searchNothing: String { L10n.text("RelocationText.searchNothing") }
    static var showMore: String { L10n.text("RelocationText.showMore") }
    static var showMoreCandidates: String { L10n.text("RelocationText.showMoreCandidates") }
    enum Page { case entries, proposals, setAside, search }

    /// Dit qu'une liste est tronquée et de combien ; jamais utilisé quand tout est montré.
    static func partialLine(shown: Int, total: Int, page: Page) -> String {
        let shownLabel = L10n.number(shown)
        let totalLabel = L10n.number(total)
        switch page {
        case .entries: return L10n.text("RelocationText.partialLine.entries", shownLabel, totalLabel)
        case .proposals: return L10n.text("RelocationText.partialLine.proposals", shownLabel, totalLabel)
        case .setAside: return L10n.text("RelocationText.partialLine.setAside", shownLabel, totalLabel)
        case .search: return L10n.text("RelocationText.partialLine.search", shownLabel, totalLabel)
        }
    }

    static var choose: String { L10n.text("RelocationText.choose") }

    static func decisionName(_ decision: PhotoDecision?) -> String {
        switch decision {
        case nil: return L10n.text("RelocationText.sansDecision")
        case .keep?: return L10n.text("RelocationText.conserver")
        case .maybe?: return L10n.text("RelocationText.revoir")
        case .reject?: return L10n.text("RelocationText.rejeter")
        }
    }

    /// Avis : des propositions existent. Rien n'a été modifié.
    static func proposalNotice(count: Int) -> String {
        L10n.plural("RelocationText.proposalNotice", count: count, arguments: L10n.number(count))
    }

    static func proposalReason(_ reason: RelocationProposalReason, cause: RelocationCause?) -> String {
        switch reason {
        case let .sameSizeAndDate(comparison):
            switch comparison {
            case .unavailable:
                return L10n.text("RelocationText.proposalReason.identifierUnavailable")
            case .different:
                return L10n.text("RelocationText.proposalReason.identifierDifferent")
            case .equal:
                return L10n.text("RelocationText.proposalReason.identifierEqual")
            }
        case .samePath:
            switch cause {
            case nil:
                return L10n.text("RelocationText.proposalReason.samePath")
            case .disappeared?:
                return L10n.text("RelocationText.proposalReason.returned")
            case .replaced?:
                return L10n.text("RelocationText.proposalReason.pathReused")
            }
        }
    }

    static func competing(_ count: Int) -> String {
        if count == 0 { return L10n.text("RelocationText.competing.zero") }
        return L10n.plural("RelocationText.competing", count: count, arguments: L10n.number(count))
    }

    /// « Décision : Conserver · Collections : A, B » ou « Aucune décision ni collection ».
    /// Une note s'ajoute seulement quand elle existe. Sans décision, sans note et sans collection, la phrase vide reste.
    static func dataLine(
        decision: PhotoDecision?, collections: [String], rating: Int? = nil, explicitClear: Bool = false
    ) -> String {
        switch (decision, rating.map(starName) ?? (explicitClear ? noteLabel(stars: nil, cleared: true) : nil), collections.isEmpty) {
        case (nil, nil, true): return L10n.text("RelocationText.dataLine.empty")
        case (let decision?, nil, true): return L10n.text("RelocationText.dataLine.decision", decisionName(decision))
        case (nil, let rating?, true): return L10n.text("RelocationText.dataLine.rating", rating)
        case (let decision?, let rating?, true): return L10n.text("RelocationText.dataLine.decisionRating", decisionName(decision), rating)
        case (nil, nil, false): return L10n.text("RelocationText.dataLine.collections", collections.joined(separator: ", "))
        case (let decision?, nil, false): return L10n.text("RelocationText.dataLine.decisionCollections", decisionName(decision), collections.joined(separator: ", "))
        case (nil, let rating?, false): return L10n.text("RelocationText.dataLine.ratingCollections", rating, collections.joined(separator: ", "))
        case (let decision?, let rating?, false): return L10n.text("RelocationText.dataLine.all", decisionName(decision), rating, collections.joined(separator: ", "))
        }
    }

    static func starName(_ stars: Int) -> String {
        CoreModelL10n.ratingLabel(stars)
    }

    static func noteLabel(stars: Int?, cleared: Bool) -> String {
        if let stars, !cleared { return starName(stars) }
        return L10n.text("RelocationText.sansNote")
    }

    static func hiddenProposals(_ count: Int) -> String {
        L10n.plural("RelocationText.hiddenProposals", count: count, arguments: L10n.number(count))
    }

    /// Les faits relevés sur l'aperçu, sans jugement.
    static func facts(of preview: RelocationAttachPreview) -> [String] {
        let lines = preview.reasons.map { proposalReason($0, cause: nil) }
        return lines.isEmpty ? [noFactInCommon] : lines
    }

    /// Ce qui serait fait, dit avant la confirmation. Aucune décision n'est écrasée sans le choix de l'utilisateur.
    static func consequences(
        of preview: RelocationAttachPreview, choice: RelocationDecisionChoice?,
        ratingChoice: RelocationRatingChoice? = nil
    ) -> [String] {
        var lines = [L10n.text("RelocationText.consequences.attachment", preview.departurePath, preview.candidate.path)]
        switch (preview.departureDecision, preview.candidate.decision) {
        case (nil, nil):
            lines.append(L10n.text("RelocationText.consequences.noDecision"))
        case let (kept?, nil):
            lines.append(L10n.text("RelocationText.consequences.keptDepartureDecision", decisionName(kept)))
        case let (nil, kept?):
            lines.append(L10n.text("RelocationText.consequences.keptCandidateDecision", decisionName(kept)))
        case let (a?, b?) where a == b:
            lines.append(L10n.text("RelocationText.consequences.sharedDecision", decisionName(a)))
        case let (a?, b?):
            switch choice {
            case nil:
                lines.append(L10n.text("RelocationText.consequences.chooseDecision", decisionName(a), decisionName(b)))
            case .departure?:
                lines.append(L10n.text("RelocationText.consequences.choseDepartureDecision", decisionName(a), decisionName(b)))
            case .candidate?:
                lines.append(L10n.text("RelocationText.consequences.choseCandidateDecision", decisionName(b), decisionName(a)))
            }
        }
        let departureName = noteLabel(stars: preview.departureRating, cleared: preview.departureExplicitClear)
        let candidateName = noteLabel(stars: preview.candidate.rating, cleared: preview.candidate.explicitClear)
        let departureHasNote = preview.departureRating != nil || preview.departureExplicitClear
        let candidateHasNote = preview.candidate.rating != nil || preview.candidate.explicitClear
        if departureHasNote || candidateHasNote {
            if preview.needsRatingChoice {
                switch ratingChoice {
                case nil:
                    lines.append(L10n.text("RelocationText.consequences.chooseRating", departureName, candidateName))
                case .departure?:
                    lines.append(L10n.text("RelocationText.consequences.choseDepartureRating", departureName, candidateName))
                case .candidate?:
                    lines.append(L10n.text("RelocationText.consequences.choseCandidateRating", candidateName, departureName))
                }
            } else if preview.departureRating != nil, preview.departureRating == preview.candidate.rating {
                lines.append(L10n.text("RelocationText.consequences.sharedRating", departureName))
            } else if departureHasNote, !candidateHasNote {
                lines.append(L10n.text("RelocationText.consequences.keptDepartureRating", departureName))
            } else if !departureHasNote, candidateHasNote {
                lines.append(L10n.text("RelocationText.consequences.keptCandidateRating", candidateName))
            } else if preview.departureExplicitClear, preview.candidate.explicitClear {
                lines.append(L10n.text("RelocationText.consequences.sharedClear"))
            }
        }
        lines.append(
            preview.mergedCollectionNames.isEmpty
                ? L10n.text("RelocationText.consequences.noCollections")
                : L10n.text("RelocationText.consequences.collections", preview.mergedCollectionNames.joined(separator: ", "))
        )
        lines.append(L10n.text("RelocationText.consequences.photoReplaced"))
        if preview.candidate.carriesData {
            lines.append(L10n.text("RelocationText.consequences.undo"))
        }
        lines.append(L10n.text("RelocationText.consequences.noFileChanges"))
        return lines
    }

    static func confirmRefusal(_ refusal: RelocationConfirmRefusal) -> String {
        switch refusal {
        case .departureNotOpen: return L10n.text("RelocationText.confirmRefusal.departureNotOpen")
        case .candidateNotFound: return L10n.text("RelocationText.confirmRefusal.candidateNotFound")
        case .otherLibrary: return L10n.text("RelocationText.confirmRefusal.otherLibrary")
        case .choiceRequired: return L10n.text("RelocationText.confirmRefusal.choiceRequired")
        case .ratingChoiceRequired: return L10n.text("RelocationText.confirmRefusal.ratingChoiceRequired")
        case .changedSinceShown:
            return L10n.text("RelocationText.confirmRefusal.changedSinceShown")
        case .identifierInUse: return L10n.text("RelocationText.confirmRefusal.identifierInUse")
        }
    }

    /// Explication d'un rapprochement **confirmé** : les faits relevés au moment de la confirmation.
    static func confirmedExplanation(_ evidence: RelocationEvidence) -> String {
        let size = evidence.signals.size ? L10n.text("RelocationText.confirmedEvidence.sameSize") : L10n.text("RelocationText.confirmedEvidence.sizeUnknown")
        let date = evidence.signals.mtime ? L10n.text("RelocationText.confirmedEvidence.sameDate") : L10n.text("RelocationText.confirmedEvidence.dateUnknown")
        let identifier = evidence.signals.fileID ? L10n.text("RelocationText.confirmedEvidence.sameID") : L10n.text("RelocationText.confirmedEvidence.idUnknown")
        let extra = carryExplanation(evidence)
        let samePath = evidence.rule.contains("R5b")
        let manual = evidence.rule == "manual"
        switch (manual, samePath, extra) {
        case (true, false, nil): return L10n.text("RelocationText.confirmedExplanation.manual", size, date, identifier)
        case (true, false, let extra?): return L10n.text("RelocationText.confirmedExplanation.manual.withCarry", size, date, identifier, extra)
        case (true, true, nil): return L10n.text("RelocationText.confirmedExplanation.manualSamePath", size, date, identifier)
        case (true, true, let extra?): return L10n.text("RelocationText.confirmedExplanation.manualSamePath.withCarry", size, date, identifier, extra)
        case (false, false, nil): return L10n.text("RelocationText.confirmedExplanation.confirmed", size, date, identifier)
        case (false, false, let extra?): return L10n.text("RelocationText.confirmedExplanation.confirmed.withCarry", size, date, identifier, extra)
        case (false, true, nil): return L10n.text("RelocationText.confirmedExplanation.confirmedSamePath", size, date, identifier)
        case (false, true, let extra?): return L10n.text("RelocationText.confirmedExplanation.confirmedSamePath.withCarry", size, date, identifier, extra)
        }
    }

    private static func carryExplanation(_ evidence: RelocationEvidence) -> String? {
        guard let carry = evidence.carry else { return nil }
        let hasDecision = carry.displacedFromDeparture != nil || carry.displacedFromCandidate != nil
        let hasNote = carry.displacedRatingFromDeparture != nil || carry.displacedRatingFromCandidate != nil
        let merged = carry.movedMembers.count + carry.droppedMembers.count
        switch (hasDecision, hasNote, merged > 0) {
        case (false, false, false): return nil
        case (true, false, false): return L10n.text("RelocationText.confirmedCarry.decision")
        case (false, true, false): return L10n.text("RelocationText.confirmedCarry.rating")
        case (true, true, false): return L10n.text("RelocationText.confirmedCarry.decisionRating")
        case (false, false, true): return L10n.plural("RelocationText.confirmedCarry.collections", count: merged, arguments: L10n.number(merged))
        case (true, false, true): return L10n.plural("RelocationText.confirmedCarry.decisionCollections", count: merged, arguments: L10n.number(merged))
        case (false, true, true): return L10n.plural("RelocationText.confirmedCarry.ratingCollections", count: merged, arguments: L10n.number(merged))
        case (true, true, true): return L10n.plural("RelocationText.confirmedCarry.all", count: merged, arguments: L10n.number(merged))
        }
    }
}
