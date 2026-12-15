import CullingCore
import SwiftUI

// Slice 008 (livraison 1) : l'avis après une actualisation, la ligne « Rapprochements » de la barre
// latérale et la feuille (historique expliqué, photos mises à part, annulation).
// Contrat : `specs/008-photo-relocation/contracts/rapprochements-interface.md`.

/// Avis après une découverte : ce qui a été retrouvé ou mis à part, ou pourquoi rien n'a été retiré.
enum RelocationNotice: Equatable {
    case summary(RelocationSummary)
    case skipped(RelocationSkip)

    /// `nil` quand la découverte n'a rien à dire (aucun avis n'est affiché).
    init?(_ summary: RelocationSummary) {
        if let skipped = summary.skipped {
            self = .skipped(skipped)
        } else if summary.relocated > 0 || summary.setAside > 0 {
            self = .summary(summary)
        } else {
            return nil
        }
    }
}

/// Textes (purs, donc testables sans fenêtre). Vocabulaire : « photo », « emplacement », « retrouvée »,
/// « mise à part ». Jamais « identique » sans le critère, « reconnue », « fusionnée », « même image ».
enum RelocationText {
    static var sectionTitle: String { L10n.text("RelocationText.sectionTitle") }
    static var sheetTitle: String { L10n.text("RelocationText.sheetTitle") }
    static var foundSection: String { L10n.text("RelocationText.foundSection") }
    static var setAsideSection: String { L10n.text("RelocationText.setAsideSection") }
    static var close: String { L10n.text("RelocationText.close") }
    static var undo: String { L10n.text("RelocationText.undo") }
    static var removeAnyway: String { L10n.text("RelocationText.removeAnyway") }
    static var useThisVolume: String { L10n.text("RelocationText.useThisVolume") }
    static var viewHistory: String { L10n.text("RelocationText.viewHistory") }
    static var nothing: String { L10n.text("RelocationText.nothing") }
    static var foundHelp: String { L10n.text("RelocationText.foundHelp") }
    static var setAsideHelp: String { L10n.text("RelocationText.setAsideHelp") }

    static var undoTitle: String { L10n.text("RelocationText.undoTitle") }
    static var undoMessage: String { L10n.text("RelocationText.undoMessage") }

    static var removeAnywayTitle: String { L10n.text("RelocationText.removeAnywayTitle") }
    static var removeAnywayMessage: String { L10n.text("RelocationText.removeAnywayMessage") }
    static var useThisVolumeTitle: String { L10n.text("RelocationText.useThisVolumeTitle") }
    static var useThisVolumeMessage: String { L10n.text("RelocationText.useThisVolumeMessage") }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(AppLocale.formatting))
    }

    /// Texte de l'avis (une ou deux phrases) : ce qui s'est passé, puis ce qui reste possible.
    static func notice(_ notice: RelocationNotice) -> String {
        switch notice {
        case let .summary(summary):
            return summaryNotice(summary)
        case let .skipped(skip):
            switch skip {
            case let .suspectFolder(seen, known):
                return L10n.plural("RelocationText.notice.suspectFolder", count: seen, arguments: L10n.number(seen), number(known))
            case .unreadableFolders:
                return L10n.text("RelocationText.notice.unreadableFolders")
            case .volumeChanged:
                return L10n.text("RelocationText.notice.volumeChanged")
            }
        }
    }

    private enum NoticeCount {
        case none, one, many

        init(_ value: Int) { self = value <= 0 ? .none : (value == 1 ? .one : .many) }
    }

    private static func summaryNotice(_ summary: RelocationSummary) -> String {
        let relocated = number(summary.relocated)
        let aside = number(summary.setAside)
        let replaced = number(summary.replaced)
        switch (NoticeCount(summary.relocated), NoticeCount(summary.setAside), NoticeCount(summary.replaced)) {
        case (.none, .none, _): return ""
        case (.none, .one, .none): return L10n.text("RelocationText.summary.noRelocated.oneAside.noReplacement", aside)
        case (.none, .one, .one): return L10n.text("RelocationText.summary.noRelocated.oneAside.oneReplacement", aside, replaced)
        case (.none, .one, .many): return L10n.text("RelocationText.summary.noRelocated.oneAside.manyReplacements", aside, replaced)
        case (.none, .many, .none): return L10n.text("RelocationText.summary.noRelocated.manyAside.noReplacement", aside)
        case (.none, .many, .one): return L10n.text("RelocationText.summary.noRelocated.manyAside.oneReplacement", aside, replaced)
        case (.none, .many, .many): return L10n.text("RelocationText.summary.noRelocated.manyAside.manyReplacements", aside, replaced)
        case (.one, .none, _): return L10n.text("RelocationText.summary.oneRelocated.noAside.noReplacement", relocated)
        case (.one, .one, .none): return L10n.text("RelocationText.summary.oneRelocated.oneAside.noReplacement", relocated, aside)
        case (.one, .one, .one): return L10n.text("RelocationText.summary.oneRelocated.oneAside.oneReplacement", relocated, aside, replaced)
        case (.one, .one, .many): return L10n.text("RelocationText.summary.oneRelocated.oneAside.manyReplacements", relocated, aside, replaced)
        case (.one, .many, .none): return L10n.text("RelocationText.summary.oneRelocated.manyAside.noReplacement", relocated, aside)
        case (.one, .many, .one): return L10n.text("RelocationText.summary.oneRelocated.manyAside.oneReplacement", relocated, aside, replaced)
        case (.one, .many, .many): return L10n.text("RelocationText.summary.oneRelocated.manyAside.manyReplacements", relocated, aside, replaced)
        case (.many, .none, _): return L10n.text("RelocationText.summary.manyRelocated.noAside.noReplacement", relocated)
        case (.many, .one, .none): return L10n.text("RelocationText.summary.manyRelocated.oneAside.noReplacement", relocated, aside)
        case (.many, .one, .one): return L10n.text("RelocationText.summary.manyRelocated.oneAside.oneReplacement", relocated, aside, replaced)
        case (.many, .one, .many): return L10n.text("RelocationText.summary.manyRelocated.oneAside.manyReplacements", relocated, aside, replaced)
        case (.many, .many, .none): return L10n.text("RelocationText.summary.manyRelocated.manyAside.noReplacement", relocated, aside)
        case (.many, .many, .one): return L10n.text("RelocationText.summary.manyRelocated.manyAside.oneReplacement", relocated, aside, replaced)
        case (.many, .many, .many): return L10n.text("RelocationText.summary.manyRelocated.manyAside.manyReplacements", relocated, aside, replaced)
        }
    }

    /// Explication d'un rapprochement, **calculée** depuis le relevé enregistré.
    static func explanation(of entry: RelocationEntry) -> String {
        switch RelocationEvidence.read(entry.evidenceJSON) {
        case let .evidence(evidence):
            if evidence.kind == "confirmed" { return confirmedExplanation(evidence) }
            if evidence.basis == Observation.Basis.baseline.rawValue {
                let date = Date(timeIntervalSince1970: evidence.observedAt)
                    .formatted(.dateTime.day().month(.wide).year().locale(AppLocale.formatting))
                return L10n.text("RelocationText.explanation.baseline", date)
            }
            return L10n.text("RelocationText.explanation.apfs")
        case .otherVersion:
            return L10n.text("RelocationText.explanation.otherVersion")
        case .unreadable:
            return L10n.text("RelocationText.explanation.unreadable")
        }
    }

    static func setAsideExplanation(_ entry: SetAsideEntry) -> String {
        switch entry.cause {
        case .disappeared:
            return L10n.text("RelocationText.setAside.disappeared")
        case .replaced:
            return L10n.text("RelocationText.setAside.replaced")
        }
    }

    /// Ce que la photo mise à part porte : « 1 décision, 2 collections ».
    static func carries(_ entry: SetAsideEntry) -> String {
        let count = entry.membershipCount
        switch (entry.hasDecision, entry.hasRating, count > 0) {
        case (false, false, false): return ""
        case (true, false, false): return L10n.text("RelocationText.carries.decision")
        case (false, true, false): return L10n.text("RelocationText.carries.rating")
        case (true, true, false): return L10n.text("RelocationText.carries.decisionRating")
        case (false, false, true): return L10n.plural("RelocationText.carries.collections", count: count, arguments: L10n.number(count))
        case (true, false, true): return L10n.plural("RelocationText.carries.decisionCollections", count: count, arguments: L10n.number(count))
        case (false, true, true): return L10n.plural("RelocationText.carries.ratingCollections", count: count, arguments: L10n.number(count))
        case (true, true, true): return L10n.plural("RelocationText.carries.decisionRatingCollections", count: count, arguments: L10n.number(count))
        }
    }

    static func undoRefusal(_ refusal: RelocationUndoRefusal) -> String {
        switch refusal {
        case .notApplied: return L10n.text("RelocationText.undoRefusal.notApplied")
        case .notLatest: return L10n.text("RelocationText.undoRefusal.notLatest")
        case .alreadySetAside: return L10n.text("RelocationText.undoRefusal.alreadySetAside")
        case .photoMovedSince:
            return L10n.text("RelocationText.undoRefusal.photoMovedSince")
        case .fileChangedSince:
            return L10n.text("RelocationText.undoRefusal.fileChangedSince")
        case .decisionChangedSince:
            return L10n.text("RelocationText.undoRefusal.decisionChangedSince")
        case .membershipAddedSince:
            return L10n.text("RelocationText.undoRefusal.membershipAddedSince")
        case .ratingChangedSince:
            return L10n.text("RelocationText.undoRefusal.ratingChangedSince")
        case .dataChangedSince:
            return L10n.text("RelocationText.undoRefusal.dataChangedSince")
        }
    }

    static func sidebarLabel(_ overview: RelocationOverview) -> String {
        let applied = overview.appliedCount
        let aside = overview.setAsideTotal
        switch (NoticeCount(applied), NoticeCount(aside)) {
        case (.none, .none): return sectionTitle
        case (.none, .one): return L10n.text("RelocationText.sidebarLabel.noneApplied.oneAside", number(aside))
        case (.none, .many): return L10n.text("RelocationText.sidebarLabel.noneApplied.manyAside", number(aside))
        case (.one, .none): return L10n.text("RelocationText.sidebarLabel.oneApplied.noneAside", number(applied))
        case (.one, .one): return L10n.text("RelocationText.sidebarLabel.oneApplied.oneAside", number(applied), number(aside))
        case (.one, .many): return L10n.text("RelocationText.sidebarLabel.oneApplied.manyAside", number(applied), number(aside))
        case (.many, .none): return L10n.text("RelocationText.sidebarLabel.manyApplied.noneAside", number(applied))
        case (.many, .one): return L10n.text("RelocationText.sidebarLabel.manyApplied.oneAside", number(applied), number(aside))
        case (.many, .many): return L10n.text("RelocationText.sidebarLabel.manyApplied.manyAside", number(applied), number(aside))
        }
    }

    static func sidebarCount(_ overview: RelocationOverview) -> String {
        number(overview.appliedCount + overview.setAsideTotal)
    }

    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(AppLocale.formatting))
    }
}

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
