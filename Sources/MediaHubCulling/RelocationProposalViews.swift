import CullingCore
import SwiftUI

// Slice 008 (livraison 2) : propositions, confirmation, refus mémorisé, rattachement à la main.
// Une proposition n'est PAS une preuve d'identité : elle est présentée avec ses raisons, ses limites et ses
// conséquences ; rien n'est appliqué sans un geste explicite, aucun choix n'est préselectionné, le bouton par
// défaut est toujours « Annuler ». Aucun fichier n'est déplacé, renommé ni modifié.
// Contrat : `specs/008-photo-relocation/contracts/rapprochements-interface.md`.

// MARK: - Avis des propositions

/// « N photos mises à part ont peut-être été déplacées » : visible tant que des propositions existent, jamais bloquant.
struct RelocationProposalBanner: View {
    @ObservedObject var model: RelocationModel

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
    @ObservedObject var model: RelocationModel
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
    @ObservedObject var model: RelocationModel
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
    @ObservedObject var model: RelocationModel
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
