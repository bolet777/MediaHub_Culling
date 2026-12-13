import CullingCore
import SwiftUI

// Slice 008 (livraison 2) : propositions, confirmation, refus mémorisé, rattachement à la main.
// Une proposition n'est PAS une preuve d'identité : elle est présentée avec ses raisons, ses limites et ses
// conséquences ; rien n'est appliqué sans un geste explicite, aucun choix n'est préselectionné, le bouton par
// défaut est toujours « Annuler ». Aucun fichier n'est déplacé, renommé ni modifié.
// Contrat : `specs/008-photo-relocation/contracts/rapprochements-interface.md`.

/// La confirmation en cours : ce qui est affiché, le choix éventuel, et le dernier refus.
struct RelocationDraft: Equatable {
    var preview: RelocationAttachPreview
    var choice: RelocationDecisionChoice?
    var ratingChoice: RelocationRatingChoice? = nil
    var refusal: RelocationConfirmRefusal?

    /// Confirmable seulement quand chaque conflit a reçu un choix explicite.
    var canConfirm: Bool {
        (!preview.needsDecisionChoice || choice != nil) && (!preview.needsRatingChoice || ratingChoice != nil)
    }
}

/// La recherche d'une photo pour un rattachement à la main.
struct RelocationSearch: Equatable {
    var departureID: Int64
    var query: String
    var results: [RelocationCandidateInfo]
    /// Total exact des correspondances (`results` n'en montre qu'une page) et taille de la page demandée.
    var total = 0
    var limit = RelocationPaging.search
    /// Chemin de la photo mise à part, relevé à l'ouverture (la ligne peut ne plus être chargée ensuite).
    var departurePath: String?
}

/// Tailles des pages des listes de la feuille (par défaut `RelocationPaging`).
struct RelocationPageSizes: Equatable {
    var entries = RelocationPaging.entries
    var setAside = RelocationPaging.setAside
    var proposalGroups = RelocationPaging.proposalGroups
    var candidates = RelocationPaging.candidates
    var search = RelocationPaging.search
}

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

// MARK: - Avis des propositions

/// « N photos mises à part ont peut-être été déplacées » : visible tant que des propositions existent, jamais bloquant.
struct RelocationProposalBanner: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.relocationProposalTotal > 0, !model.isRelocationSheetPresented {
            let text = RelocationText.proposalNotice(count: model.relocationProposalTotal)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(text)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button(RelocationText.viewHistory) { model.showRelocations() }
                        .buttonStyle(QuietButtonStyle())
                        .focusable(false)
                }
            }
            .padding(10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.copper.opacity(0.2), lineWidth: 1))
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Section « À rapprocher »

struct RelocationProposalGroupView: View {
    @ObservedObject var model: AppModel
    let group: RelocationProposalGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(RelocationText.departureCardTitle.uppercased())
                    .font(.system(size: 10, weight: .semibold)).tracking(0.5).foregroundStyle(Theme.textTertiary)
                Text(group.departure.path)
                    .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Theme.textPrimary)
                    .lineLimit(1).truncationMode(.middle).help(group.departure.path)
                Text(RelocationText.dataLine(
                    decision: group.departureDecision, collections: group.departureCollectionNames,
                    rating: group.departureRating, explicitClear: group.departureExplicitClear
                ))
                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                Text(RelocationText.setAsideExplanation(group.departure))
                    .font(.system(size: 11.5)).foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(group.proposals) { proposal in proposalRow(proposal) }
            if group.hiddenProposals > 0 {
                HStack(spacing: 10) {
                    Text(RelocationText.hiddenProposals(group.hiddenProposals))
                        .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                    Button(RelocationText.showMoreCandidates) {
                        model.showMoreRelocationCandidates(departureID: group.departure.id)
                    }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityLabel(L10n.text("RelocationProposalGroupView.pour", RelocationText.showMoreCandidates, group.departure.path))
                }
            }
            Button(RelocationText.attachManuallyOther) { model.beginRelocationSearch(departureID: group.departure.id) }
                .buttonStyle(QuietButtonStyle())
                .disabled(!model.canRefresh)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
    }

    private func proposalRow(_ proposal: RelocationProposal) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(RelocationText.candidateCardTitle.uppercased())
                .font(.system(size: 10, weight: .semibold)).tracking(0.5).foregroundStyle(Theme.textTertiary)
            Text(proposal.candidate.path)
                .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Theme.textPrimary)
                .lineLimit(1).truncationMode(.middle).help(proposal.candidate.path)
            Text(RelocationText.dataLine(
                decision: proposal.candidate.decision, collections: proposal.candidate.collectionNames,
                rating: proposal.candidate.rating, explicitClear: proposal.candidate.explicitClear
            ))
                .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
            ForEach(Array(proposal.reasons.enumerated()), id: \.offset) { _, reason in
                Text(RelocationText.proposalReason(reason, cause: group.departure.cause))
                    .font(.system(size: 11.5)).foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if proposal.competingDepartures > 0 {
                Text(RelocationText.competing(proposal.competingDepartures))
                    .font(.system(size: 11.5)).foregroundStyle(Theme.peach)
            }
            HStack(spacing: 8) {
                Button(RelocationText.examine) {
                    model.beginRelocationAttach(departureID: group.departure.id, candidatePhotoID: proposal.candidate.photoID)
                }
                .accessibilityLabel(L10n.text("RelocationProposalGroupView.examinerRapprochementAvec", group.departure.path, proposal.candidate.path))
                Button(RelocationText.notTheSame) {
                    model.refuseRelocationProposal(departureID: group.departure.id, candidatePhotoID: proposal.candidate.photoID)
                }
                .accessibilityLabel(L10n.text("RelocationProposalGroupView.nEstPasMeme", proposal.candidate.path))
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(!model.canRefresh)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.separator, lineWidth: 1))
    }
}

// MARK: - Confirmation

struct RelocationAttachPanel: View {
    @ObservedObject var model: AppModel
    let draft: RelocationDraft

    var body: some View {
        let preview = draft.preview
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(RelocationText.attachTitle)
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    if let refusal = draft.refusal {
                        Text(RelocationText.confirmRefusal(refusal))
                            .font(.system(size: 12)).foregroundStyle(Theme.textPrimary)
                            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.copper.opacity(0.6), lineWidth: 1))
                            .accessibilityLabel(L10n.text("RelocationAttachPanel.rapprochementRefuse", RelocationText.confirmRefusal(refusal)))
                    }
                    card(
                        RelocationText.departureCardTitle, path: preview.departurePath,
                        data: RelocationText.dataLine(
                            decision: preview.departureDecision, collections: preview.departureCollectionNames,
                            rating: preview.departureRating, explicitClear: preview.departureExplicitClear
                        )
                    )
                    card(
                        RelocationText.candidateCardTitle, path: preview.candidate.path,
                        data: RelocationText.dataLine(
                            decision: preview.candidate.decision, collections: preview.candidate.collectionNames,
                            rating: preview.candidate.rating, explicitClear: preview.candidate.explicitClear
                        )
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        Text(RelocationText.relevantFacts.uppercased())
                            .font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.textTertiary)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(Array(RelocationText.facts(of: preview).enumerated()), id: \.offset) { _, line in
                            Text(line).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Text(RelocationText.notProof)
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                    }
                    if preview.needsDecisionChoice { decisionChoice(preview) }
                    if preview.needsRatingChoice { ratingChoice(preview) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.text("RelocationAttachPanel.consequencesTitle"))
                            .font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundStyle(Theme.textTertiary)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(Array(RelocationText.consequences(of: preview, choice: draft.choice, ratingChoice: draft.ratingChoice).enumerated()), id: \.offset) { _, line in
                            Text(line).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Rectangle().fill(Theme.separator).frame(height: 1)
            HStack {
                Spacer()
                // Le bouton par défaut est « Annuler » (Échap) : jamais « Rattacher ».
                Button(RelocationText.cancel) { model.cancelRelocationDraft() }
                    .keyboardShortcut(.cancelAction)
                Button(RelocationText.attachButton) { model.confirmRelocationDraft() }
                    .disabled(!draft.canConfirm || !model.canRefresh)
                    .accessibilityHint(draft.canConfirm ? "" : confirmHint)
            }
            .buttonStyle(QuietButtonStyle())
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
    }

    private func card(_ title: String, path: String, data: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold)).tracking(0.5).foregroundStyle(Theme.textTertiary)
            Text(path)
                .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Theme.textPrimary)
                .lineLimit(2).truncationMode(.middle).help(path)
            Text(data).font(.system(size: 11.5)).foregroundStyle(Theme.textSecondary)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .combine)
    }

    private var confirmHint: String {
        let decision = draft.preview.needsDecisionChoice && draft.choice == nil
        let rating = draft.preview.needsRatingChoice && draft.ratingChoice == nil
        switch (decision, rating) {
        case (true, true): return L10n.text("RelocationAttachPanel.choisissezAbordDecisionNoteGarder")
        case (true, false): return L10n.text("RelocationAttachPanel.choisissezAbordDecisionGarder")
        case (false, true): return L10n.text("RelocationAttachPanel.choisissezAbordNoteGarder")
        case (false, false): return ""
        }
    }

    private func decisionChoice(_ preview: RelocationAttachPreview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(RelocationText.chooseDecision)
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            choiceRow(
                .departure,
                label: L10n.text("RelocationAttachPanel.garderPhotoMisePart", RelocationText.decisionName(preview.departureDecision))
            )
            choiceRow(
                .candidate,
                label: L10n.text("RelocationAttachPanel.garderFichierRetrouve", RelocationText.decisionName(preview.candidate.decision))
            )
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.copper.opacity(0.5), lineWidth: 1))
    }

    private func ratingChoice(_ preview: RelocationAttachPreview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(RelocationText.chooseRating)
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            ratingChoiceRow(
                .departure,
                label: L10n.text("RelocationAttachPanel.garderPhotoMisePart", RelocationText.noteLabel(stars: preview.departureRating, cleared: preview.departureExplicitClear))
            )
            ratingChoiceRow(
                .candidate,
                label: L10n.text("RelocationAttachPanel.garderFichierRetrouve", RelocationText.noteLabel(stars: preview.candidate.rating, cleared: preview.candidate.explicitClear))
            )
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.copper.opacity(0.5), lineWidth: 1))
    }

    private func ratingChoiceRow(_ choice: RelocationRatingChoice, label: String) -> some View {
        let selected = draft.ratingChoice == choice
        return Button { model.chooseRelocationRating(choice) } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? Theme.copper : Theme.textSecondary)
                Text(label).font(.system(size: 12)).foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel(label)
    }

    private func choiceRow(_ choice: RelocationDecisionChoice, label: String) -> some View {
        let selected = draft.choice == choice
        return Button { model.chooseRelocationDecision(choice) } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? Theme.copper : Theme.textSecondary)
                Text(label).font(.system(size: 12)).foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Rattachement à la main

struct RelocationSearchPanel: View {
    @ObservedObject var model: AppModel
    let search: RelocationSearch
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(RelocationText.searchTitle)
                        .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    if let path = search.departurePath {
                        Text(path)
                            .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Theme.textPrimary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    Text(RelocationText.searchHelp).font(.system(size: 12)).foregroundStyle(Theme.textSecondary)
                    TextField(RelocationText.searchPlaceholder, text: $query)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: query) { _, new in model.updateRelocationSearch(new) }
                    if !search.query.trimmingCharacters(in: .whitespaces).isEmpty, search.results.isEmpty {
                        Text(RelocationText.searchNothing).font(.system(size: 12)).foregroundStyle(Theme.textTertiary)
                    }
                    ForEach(search.results) { result in
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.path)
                                    .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1).truncationMode(.middle).help(result.path)
                                Text(RelocationText.dataLine(
                                    decision: result.decision, collections: result.collectionNames,
                                    rating: result.rating, explicitClear: result.explicitClear
                                ))
                                    .font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                            }
                            Spacer(minLength: 4)
                            Button(RelocationText.choose) {
                                model.beginRelocationAttach(departureID: search.departureID, candidatePhotoID: result.photoID)
                            }
                            .buttonStyle(QuietButtonStyle())
                            .accessibilityLabel(L10n.text("RelocationSearchPanel.choisir", result.path))
                        }
                        .padding(10)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityElement(children: .contain)
                    }
                    if search.results.count < search.total {
                        HStack(spacing: 10) {
                            Text(RelocationText.partialLine(shown: search.results.count, total: search.total, page: .search))
                                .font(.system(size: 11.5)).foregroundStyle(Theme.textSecondary)
                            Button(RelocationText.showMore) { model.showMoreRelocationSearchResults() }
                                .buttonStyle(QuietButtonStyle())
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Rectangle().fill(Theme.separator).frame(height: 1)
            HStack {
                Spacer()
                Button(RelocationText.cancel) { model.cancelRelocationSearch() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(QuietButtonStyle())
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .onAppear { query = search.query }
    }
}
