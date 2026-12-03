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
    static let proposalsSection = "À rapprocher"
    static let proposalsHelp = "Ces photos mises à part ont peut-être leur fichier ailleurs. Une proposition n'est pas une preuve : rien n'est appliqué sans votre confirmation, et aucun fichier n'est déplacé ni modifié. « Ce n'est pas la même » est mémorisé pour ce fichier tel qu'il est ; vous pouvez toujours rattacher à la main."
    static let setAsideNoProposalHelp = "Aucun fichier ne correspond pour l'instant. Vous pouvez rattacher la photo à un fichier de votre choix, à la main."
    static let examine = "Examiner…"
    static let notTheSame = "Ce n'est pas la même"
    static let attachManually = "Rattacher à une photo…"
    static let attachManuallyOther = "Rattacher à une autre photo…"
    static let attachButton = "Rattacher"
    static let cancel = "Annuler"
    static let attachUnavailable = "Ce rapprochement n'est plus possible : la photo n'est plus en attente ou le fichier n'est plus dans la bibliothèque. Rien n'a été modifié."
    static let notProof = "Ce n'est pas une preuve que ce soit le même fichier."
    static let departureCardTitle = "Photo mise à part"
    static let candidateCardTitle = "Fichier retrouvé"
    static let attachTitle = "Rattacher cette photo à ce fichier ?"
    static let relevantFacts = "Ce qui a été relevé"
    static let chooseDecision = "Les deux ont une décision différente. Choisissez celle à garder ; l'autre est mise de côté et Défaire la restitue."
    static let chooseRating = "Les deux ont une note différente. Choisissez celle à garder ; l'autre est mise de côté et Défaire la restitue."
    static let noFactInCommon = "Aucun signal commun n'a été relevé : ce rattachement repose uniquement sur votre choix."
    static let searchTitle = "Rattacher à une photo"
    static let searchPlaceholder = "Nom ou dossier du fichier"
    static let searchHelp = "Tapez une partie du chemin du fichier. Vous verrez ensuite ce qui serait fait, avant de confirmer."
    static let searchNothing = "Aucune photo ne correspond."
    static let showMore = "Afficher davantage"
    static let showMoreCandidates = "Afficher davantage de candidats"
    static let nounEntries = "rapprochements affichés"
    static let nounProposals = "photos à rapprocher affichées"
    static let nounSetAside = "photos mises à part sans proposition affichées"
    static let nounSearch = "photos affichées"

    /// « 50 rapprochements affichés sur 237. » : dit qu'une liste est tronquée et de combien ; jamais utilisé
    /// quand tout est montré.
    static func partialLine(shown: Int, total: Int, noun: String) -> String {
        let french = Locale(identifier: "fr_FR")
        return "\(shown.formatted(.number.locale(french))) \(noun) sur \(total.formatted(.number.locale(french)))."
    }
    static let choose = "Choisir"

    static func decisionName(_ decision: PhotoDecision?) -> String {
        switch decision {
        case nil: return "Sans décision"
        case .keep?: return "Conserver"
        case .maybe?: return "À revoir"
        case .reject?: return "Rejeter"
        }
    }

    private static func plural(_ n: Int, _ one: String, _ many: String) -> String {
        n > 1 ? "\(n.formatted(.number.locale(Locale(identifier: "fr_FR")))) \(many)" : "\(n) \(one)"
    }

    /// Avis : des propositions existent. Rien n'a été modifié.
    static func proposalNotice(count: Int) -> String {
        "\(plural(count, "photo mise à part a peut-être été déplacée", "photos mises à part ont peut-être été déplacées")). Aucune n'a été modifiée : vous confirmez ou refusez chaque proposition."
    }

    static func proposalReason(_ reason: RelocationProposalReason, cause: RelocationCause?) -> String {
        switch reason {
        case let .sameSizeAndDate(comparison):
            switch comparison {
            case .unavailable:
                return "Taille et date de modification identiques. L'identifiant de fichier n'est pas disponible sur ce disque. Rien ne prouve que ce soit le même fichier."
            case .different:
                return "Taille et date de modification identiques, mais l'identifiant de fichier est différent : ce peut être une copie. Rien ne prouve que ce soit le même fichier."
            case .equal:
                return "Même identifiant de fichier, même taille et même date de modification. L'application ne l'a pas appliqué toute seule (plusieurs candidats, fichier déjà décidé ou déjà noté, ou décision ou note plus ancienne que la référence)."
            }
        case .samePath:
            switch cause {
            case nil:
                return "Un fichier occupe le même emplacement que la photo mise à part. Son contenu n'a pas été vérifié."
            case .disappeared?:
                return "Un fichier est revenu à cet emplacement après avoir disparu. Son contenu n'a pas été vérifié."
            case .replaced?:
                return "Un autre fichier occupe cet emplacement (identifiant de fichier différent), par exemple après un enregistrement par un éditeur. Son contenu n'a pas été vérifié."
            }
        }
    }

    static func competing(_ count: Int) -> String {
        count == 1
            ? "Ce fichier est aussi proposé pour 1 autre photo mise à part."
            : "Ce fichier est aussi proposé pour \(count) autres photos mises à part."
    }

    /// « Décision : Conserver · Collections : A, B » ou « Aucune décision ni collection ».
    /// Une note s'ajoute seulement quand elle existe. Sans décision, sans note et sans collection, la phrase vide reste.
    static func dataLine(
        decision: PhotoDecision?, collections: [String], rating: Int? = nil, explicitClear: Bool = false
    ) -> String {
        var parts: [String] = []
        if let decision { parts.append("Décision : \(decisionName(decision))") }
        if let rating { parts.append("Note : \(starName(rating))") }
        if rating == nil, explicitClear { parts.append("Note : Sans note") }
        if !collections.isEmpty { parts.append("Collections : \(collections.joined(separator: ", "))") }
        return parts.isEmpty ? "Aucune décision ni collection" : parts.joined(separator: " · ")
    }

    static func starName(_ stars: Int) -> String {
        stars == 1 ? "1 étoile" : "\(stars) étoiles"
    }

    static func noteLabel(stars: Int?, cleared: Bool) -> String {
        if let stars, !cleared { return starName(stars) }
        return "Sans note"
    }

    static func hiddenProposals(_ count: Int) -> String {
        "\(plural(count, "autre candidat n'est pas montré", "autres candidats ne sont pas montrés")). Affinez avec « \(attachManuallyOther) »."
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
        var lines = ["La photo mise à part « \(preview.departurePath) » est rattachée au fichier « \(preview.candidate.path) » et garde son identité."]
        switch (preview.departureDecision, preview.candidate.decision) {
        case (nil, nil):
            lines.append("Aucune décision à conserver.")
        case let (kept?, nil):
            lines.append("Décision conservée : \(decisionName(kept)).")
        case let (nil, kept?):
            lines.append("Le fichier a déjà la décision « \(decisionName(kept)) » : elle est conservée.")
        case let (a?, b?) where a == b:
            lines.append("Les deux ont la même décision (« \(decisionName(a)) ») : elle est conservée.")
        case let (a?, b?):
            switch choice {
            case nil:
                lines.append("Décision : à choisir ci-dessus (« \(decisionName(a)) » ou « \(decisionName(b)) »).")
            case .departure?:
                lines.append("Décision gardée : « \(decisionName(a)) ». La décision « \(decisionName(b)) » du fichier est mise de côté ; Défaire la restitue.")
            case .candidate?:
                lines.append("Décision gardée : « \(decisionName(b)) ». La décision « \(decisionName(a)) » de la photo mise à part est mise de côté ; Défaire la restitue.")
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
                    lines.append("Note : à choisir ci-dessus (« \(departureName) » ou « \(candidateName) »).")
                case .departure?:
                    lines.append("Note gardée : « \(departureName) ». La note « \(candidateName) » du fichier est mise de côté ; Défaire la restitue.")
                case .candidate?:
                    lines.append("Note gardée : « \(candidateName) ». La note « \(departureName) » de la photo mise à part est mise de côté ; Défaire la restitue.")
                }
            } else if preview.departureRating != nil, preview.departureRating == preview.candidate.rating {
                lines.append("Les deux ont la même note (« \(departureName) ») : celle de la photo mise à part est conservée ; Défaire restitue celle du fichier.")
            } else if departureHasNote, !candidateHasNote {
                lines.append("Note conservée : \(departureName).")
            } else if !departureHasNote, candidateHasNote {
                lines.append("Le fichier a déjà la note « \(candidateName) » : elle est conservée.")
            } else if preview.departureExplicitClear, preview.candidate.explicitClear {
                lines.append("Les deux ont un effacement : celui de la photo mise à part est conservé ; Défaire restitue celui du fichier.")
            }
        }
        lines.append(
            preview.mergedCollectionNames.isEmpty
                ? "Aucune collection."
                : "Collections après rattachement : \(preview.mergedCollectionNames.joined(separator: ", "))."
        )
        lines.append("La photo actuelle de ce fichier est remplacée par la photo mise à part ; ses mots-clés seront relus à la prochaine actualisation.")
        if preview.candidate.carriesData {
            lines.append("Défaire restitue ces données au fichier, ou refuse si vous les avez modifiées entre-temps.")
        }
        lines.append("Aucun fichier n'est déplacé, renommé ni modifié.")
        return lines
    }

    static func confirmRefusal(_ refusal: RelocationConfirmRefusal) -> String {
        let tail = " Rien n'a été modifié."
        switch refusal {
        case .departureNotOpen: return "Cette photo n'est plus en attente de rapprochement." + tail
        case .candidateNotFound: return "Ce fichier n'est plus une photo de la bibliothèque." + tail
        case .otherLibrary: return "Ce fichier est dans une autre bibliothèque : le rapprochement entre bibliothèques n'existe pas." + tail
        case .choiceRequired: return "Choisissez d'abord la décision à garder." + tail
        case .ratingChoiceRequired: return "Choisissez d'abord la note à garder." + tail
        case .changedSinceShown:
            return "Les décisions, les notes, les collections ou le fichier ont changé depuis l'affichage. Relisez ce qui est affiché, puis choisissez de nouveau." + tail
        case .identifierInUse: return "Cette photo ne peut pas reprendre son identité d'origine." + tail
        }
    }

    /// Explication d'un rapprochement **confirmé** : les faits relevés au moment de la confirmation.
    static func confirmedExplanation(_ evidence: RelocationEvidence) -> String {
        var text = evidence.rule == "manual" ? "Rattaché à la main par vous." : "Confirmé par vous."
        let size = evidence.signals.size ? "taille identique" : "taille différente ou inconnue"
        let date = evidence.signals.mtime ? "date de modification identique" : "date de modification différente ou inconnue"
        let identifier = evidence.signals.fileID ? "même identifiant de fichier" : "identifiant de fichier absent ou différent"
        var facts = "\(size), \(date), \(identifier)"
        if evidence.rule.contains("R5b") { facts += ", même chemin" }
        text += " Relevé au moment de la confirmation : \(facts). Cela ne prouve pas que ce soit le même fichier."
        if let carry = evidence.carry {
            var extra: [String] = []
            if carry.displacedFromDeparture != nil || carry.displacedFromCandidate != nil {
                extra.append("une décision a été mise de côté (Défaire la restitue)")
            }
            if carry.displacedRatingFromDeparture != nil || carry.displacedRatingFromCandidate != nil {
                extra.append("une note a été mise de côté (Défaire la restitue)")
            }
            let merged = carry.movedMembers.count + carry.droppedMembers.count
            if merged > 0 { extra.append(merged > 1 ? "\(merged) collections ont été réunies" : "1 collection a été réunie") }
            if !extra.isEmpty { text += " Le fichier portait déjà des données : \(extra.joined(separator: " ; "))." }
        }
        return text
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
                    .accessibilityLabel("\(RelocationText.showMoreCandidates) pour \(group.departure.path)")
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
                .accessibilityLabel("Examiner le rapprochement de \(group.departure.path) avec \(proposal.candidate.path)")
                Button(RelocationText.notTheSame) {
                    model.refuseRelocationProposal(departureID: group.departure.id, candidatePhotoID: proposal.candidate.photoID)
                }
                .accessibilityLabel("Ce n'est pas la même : \(proposal.candidate.path)")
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
                            .accessibilityLabel("Rapprochement refusé. \(RelocationText.confirmRefusal(refusal))")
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
                        Text("Après le rattachement".uppercased())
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
        case (true, true): return "Choisissez d'abord la décision et la note à garder"
        case (true, false): return "Choisissez d'abord la décision à garder"
        case (false, true): return "Choisissez d'abord la note à garder"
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
                label: "Garder « \(RelocationText.decisionName(preview.departureDecision)) » (photo mise à part)"
            )
            choiceRow(
                .candidate,
                label: "Garder « \(RelocationText.decisionName(preview.candidate.decision)) » (fichier retrouvé)"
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
                label: "Garder « \(RelocationText.noteLabel(stars: preview.departureRating, cleared: preview.departureExplicitClear)) » (photo mise à part)"
            )
            ratingChoiceRow(
                .candidate,
                label: "Garder « \(RelocationText.noteLabel(stars: preview.candidate.rating, cleared: preview.candidate.explicitClear)) » (fichier retrouvé)"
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
                            .accessibilityLabel("Choisir \(result.path)")
                        }
                        .padding(10)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
                        .accessibilityElement(children: .contain)
                    }
                    if search.results.count < search.total {
                        HStack(spacing: 10) {
                            Text(RelocationText.partialLine(shown: search.results.count, total: search.total, noun: RelocationText.nounSearch))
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
