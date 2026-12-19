import CullingCore
import SwiftUI

// Slice 008 (livraison 1) : l'avis après une actualisation, la ligne « Rapprochements » de la barre
// latérale et la feuille (historique expliqué, photos mises à part, annulation).
// Contrat : `specs/008-photo-relocation/contracts/rapprochements-interface.md`.


// MARK: - Avis

/// Avis sous l'en-tête de la bibliothèque : non modal, fermable, jamais une alerte.
struct RelocationBanner: View {
    @ObservedObject var model: RelocationModel
    @State private var confirmsRemoval = false
    @State private var confirmsVolume = false

    var body: some View {
        if let notice = model.relocationNotice {
            let text = RelocationText.notice(notice)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: symbol(notice))
                    .font(.system(size: 13))
                    .foregroundStyle(isWarning(notice) ? Theme.peach : Theme.textSecondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(text)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) {
                        switch notice {
                        case .summary:
                            Button(RelocationText.viewHistory) { model.showRelocations() }
                        case .skipped(.suspectFolder):
                            Button(RelocationText.removeAnyway) { confirmsRemoval = true }
                                .disabled(!model.canRefresh)
                        case .skipped(.volumeChanged):
                            Button(RelocationText.useThisVolume) { confirmsVolume = true }
                                .disabled(!model.canRefresh)
                        case .skipped(.unreadableFolders):
                            EmptyView()
                        }
                    }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                }
                Button { model.dismissRelocationNotice() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(L10n.text("RelocationBanner.fermerAvis"))
                .help(L10n.text("RelocationBanner.fermer"))
            }
            .padding(10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.copper.opacity(isWarning(notice) ? 0.5 : 0.2), lineWidth: 1))
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            .accessibilityElement(children: .contain)
            .confirmationDialog(RelocationText.removeAnywayTitle, isPresented: $confirmsRemoval, titleVisibility: .visible) {
                Button(RelocationText.removeAnyway, role: .destructive) { model.removeAnywayAfterSuspectFolder() }
                Button(L10n.text("RelocationBanner.annuler"), role: .cancel) {}
            } message: {
                Text(RelocationText.removeAnywayMessage)
            }
            .confirmationDialog(RelocationText.useThisVolumeTitle, isPresented: $confirmsVolume, titleVisibility: .visible) {
                Button(RelocationText.useThisVolume) { model.useCurrentVolume() }
                Button(L10n.text("RelocationBanner.annuler"), role: .cancel) {}
            } message: {
                Text(RelocationText.useThisVolumeMessage)
            }
            .onAppear { Self.announce(text) }
            .onChange(of: notice) { _, new in Self.announce(RelocationText.notice(new)) }
        }
    }

    private func isWarning(_ notice: RelocationNotice) -> Bool {
        if case .skipped = notice { return true }
        return false
    }

    private func symbol(_ notice: RelocationNotice) -> String {
        isWarning(notice) ? "exclamationmark.triangle" : "arrow.triangle.swap"
    }

    private static func announce(_ message: String) {
        NSAccessibility.post(
            element: NSApp as Any, notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue]
        )
    }
}

// MARK: - Barre latérale

/// Ligne « Rapprochements », **seulement** s'il y a quelque chose à voir pour la bibliothèque affichée.
struct RelocationSidebarRow: View {
    @ObservedObject var model: RelocationModel

    var body: some View {
        if !model.relocationOverview.isEmpty || model.relocationProposalTotal > 0 {
            let overview = model.relocationOverview
            Button { model.showRelocations() } label: {
                HStack(spacing: SidebarMetrics.iconGap) {
                    SidebarIcon(systemName: "arrow.triangle.swap")
                    Text(RelocationText.sectionTitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    SidebarCount(text: RelocationText.sidebarCount(overview))
                }
                .sidebarRowSurface(selected: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                model.relocationProposalTotal == 0
                    ? RelocationText.sidebarLabel(overview)
                    : L10n.text("RelocationSidebarRow.sidebarAccessibilityWithProposals", RelocationText.sidebarLabel(overview), RelocationText.proposalNotice(count: model.relocationProposalTotal))
            )
            .help(L10n.text("RelocationSidebarRow.historiqueRapprochementsPhotosMisesPart"))
        }
    }
}

// MARK: - Feuille

struct RelocationSheet: View {
    @ObservedObject var model: RelocationModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(RelocationText.sheetTitle)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                // Échap annule d'abord la confirmation ou la recherche en cours, puis seulement ensuite ferme.
                if model.relocationDraft != nil || model.relocationSearch != nil {
                    Button(RelocationText.close) { model.closeRelocations() }
                        .buttonStyle(QuietButtonStyle())
                } else {
                    Button(RelocationText.close) { model.closeRelocations() }
                        .buttonStyle(QuietButtonStyle())
                        .keyboardShortcut(.cancelAction)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            Rectangle().fill(Theme.separator).frame(height: 1)

            if let refusal = model.relocationUndoRefusal {
                Text(RelocationText.undoRefusal(refusal))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Theme.card)
                    .overlay(alignment: .bottom) { Rectangle().fill(Theme.copper.opacity(0.6)).frame(height: 1) }
                    .accessibilityLabel(L10n.text("RelocationSheet.annulationRefusee", RelocationText.undoRefusal(refusal)))
            }

            if let draft = model.relocationDraft {
                RelocationAttachPanel(model: model, draft: draft)
            } else if let search = model.relocationSearch {
                RelocationSearchPanel(model: model, search: search)
            } else {
                list
            }
        }
        .frame(minWidth: 520, idealWidth: 600, minHeight: 360, idealHeight: 480)
        .background(Theme.background)
        .confirmationDialog(
            RelocationText.undoTitle,
            isPresented: Binding(
                get: { model.pendingRelocationUndoID != nil },
                set: { if !$0 { model.cancelUndoRelocation() } }
            ),
            titleVisibility: .visible
        ) {
            Button(RelocationText.undo, role: .destructive) { model.confirmUndoRelocation() }
            Button(L10n.text("RelocationSheet.annuler"), role: .cancel) { model.cancelUndoRelocation() }
        } message: {
            Text(RelocationText.undoMessage)
        }
    }

    private var list: some View {
        let others = model.relocationOthers
        let overview = model.relocationOverview
        return ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if overview.isEmpty, model.relocationProposalTotal == 0 {
                        Text(RelocationText.nothing)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    if !overview.entries.isEmpty {
                        section(RelocationText.foundSection, help: RelocationText.foundHelp) {
                            ForEach(overview.entries) { entry in entryRow(entry) }
                            moreFooter(
                                shown: overview.entries.count, total: overview.historyTotal,
                                noun: .entries, action: model.showMoreRelocationEntries
                            )
                        }
                    }
                    if !model.relocationProposals.isEmpty {
                        section(RelocationText.proposalsSection, help: RelocationText.proposalsHelp) {
                            ForEach(model.relocationProposals) { group in
                                RelocationProposalGroupView(model: model, group: group)
                            }
                            moreFooter(
                                shown: model.relocationProposals.count, total: model.relocationProposalTotal,
                                noun: .proposals, action: model.showMoreRelocationProposals
                            )
                        }
                    }
                    if !others.isEmpty {
                        section(RelocationText.setAsideSection, help: RelocationText.setAsideHelp) {
                            ForEach(others) { entry in setAsideRow(entry) }
                            moreFooter(
                                shown: others.count, total: model.relocationOthersTotal,
                                noun: .setAside, action: model.showMoreRelocationSetAside
                            )
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
    }

    private func section<Content: View>(
        _ title: String, help: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Theme.textTertiary)
                .accessibilityAddTraits(.isHeader)
            Text(help)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            content()
        }
    }

    /// Quand une liste est plus longue que sa page : combien sont montrées sur combien, et le geste pour la suite.
    @ViewBuilder
    private func moreFooter(shown: Int, total: Int, noun: RelocationText.Page, action: @escaping () -> Void) -> some View {
        if shown < total {
            HStack(spacing: 10) {
                Text(RelocationText.partialLine(shown: shown, total: total, page: noun))
                    .font(.system(size: 11.5)).foregroundStyle(Theme.textSecondary)
                Button(RelocationText.showMore, action: action)
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityLabel(L10n.text("RelocationSheet.morePageAccessibility", RelocationText.showMore, RelocationText.partialLine(shown: shown, total: total, page: noun)))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
        }
    }

    private func pathLine(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .truncationMode(.middle)
            .help(text)
    }

    private func entryRow(_ entry: RelocationEntry) -> some View {
        let undone = entry.state == .undone
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(L10n.text("RelocationSheet.from")).font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                pathLine(entry.fromPath)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(L10n.text("RelocationSheet.to")).font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                pathLine(entry.toPath)
            }
            Text(undone ? L10n.text("RelocationSheet.defait", RelocationText.date(entry.resolvedAt)) : RelocationText.date(entry.resolvedAt))
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
            if !undone {
                Text(RelocationText.explanation(of: entry))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !undone, entry.isLatestForPhoto {
                Button(RelocationText.undo) { model.requestUndoRelocation(entry.id) }
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityLabel(L10n.text("RelocationSheet.defaireRapprochement", entry.toPath))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .opacity(undone ? 0.7 : 1)
        .accessibilityElement(children: .contain)
    }

    private func setAsideRow(_ entry: SetAsideEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            pathLine(entry.path)
            let carries = RelocationText.carries(entry)
            Text(carries.isEmpty ? RelocationText.date(entry.departedAt) : L10n.text("RelocationSheet.carriedDataAndDate", carries, RelocationText.date(entry.departedAt)))
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
            Text(RelocationText.setAsideExplanation(entry))
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(RelocationText.setAsideNoProposalHelp)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(RelocationText.attachManually) { model.beginRelocationSearch(departureID: entry.id) }
                .buttonStyle(QuietButtonStyle())
                .disabled(!model.canRefresh)
                .accessibilityLabel(L10n.text("RelocationSheet.rattacherPhoto", entry.path))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
    }
}
