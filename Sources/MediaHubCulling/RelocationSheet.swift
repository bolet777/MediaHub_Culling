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
    static let sectionTitle = "Rapprochements"
    static let sheetTitle = "Rapprochements"
    static let foundSection = "Retrouvées"
    static let setAsideSection = "Mises à part"
    static let close = "Fermer"
    static let undo = "Défaire"
    static let removeAnyway = "Retirer quand même"
    static let useThisVolume = "Utiliser ce volume"
    static let viewHistory = "Voir les rapprochements"
    static let nothing = "Aucun rapprochement pour cette bibliothèque."
    static let foundHelp = "Photos dont le fichier a changé d'emplacement et qui ont gardé leurs décisions et leurs collections. Aucun fichier n'a été déplacé ni modifié."
    static let setAsideHelp = "Les décisions et les collections de ces photos sont conservées à part. L'application ne les applique à aucun fichier sans preuve ; vous pouvez les rattacher à la main à un fichier de la bibliothèque, après avoir vu ce qui serait fait."

    static let undoTitle = "Défaire ce rapprochement ?"
    static let undoMessage = "Le fichier à son nouvel emplacement redevient une photo sans décision. Vos décisions et vos collections restent avec la photo d'origine, mise à part. Aucun fichier n'est déplacé ni modifié."

    static let removeAnywayTitle = "Retirer les photos introuvables ?"
    static let removeAnywayMessage = "La bibliothèque est actualisée sans l'avertissement. Les photos dont le fichier n'est plus là sont retirées de la liste ; celles qui ont une décision ou une collection sont conservées à part. Aucun fichier n'est touché."
    static let useThisVolumeTitle = "Utiliser ce volume ?"
    static let useThisVolumeMessage = "Ce disque devient celui de la bibliothèque, puis la bibliothèque est actualisée. Les décisions plus anciennes que ce changement ne seront pas rapprochées toutes seules."

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "fr_FR")))
    }

    /// Texte de l'avis (une ou deux phrases) : ce qui s'est passé, puis ce qui reste possible.
    static func notice(_ notice: RelocationNotice) -> String {
        switch notice {
        case let .summary(summary):
            var parts: [String] = []
            if summary.relocated > 0 {
                let n = summary.relocated
                parts.append(
                    "\(n > 1 ? "\(number(n)) photos retrouvées" : "1 photo retrouvée") à un nouvel emplacement : vos décisions et vos collections les ont suivies."
                )
            }
            if summary.setAside > 0 {
                let n = summary.setAside
                var text = n > 1 ? "\(number(n)) photos" : "1 photo"
                text += n > 1 ? " dont le fichier est introuvable ou remplacé" : " dont le fichier est introuvable ou remplacé"
                if summary.replaced > 0 {
                    text += " (dont \(summary.replaced > 1 ? "\(number(summary.replaced)) remplacées" : "1 remplacée") par un autre fichier)"
                }
                parts.append("\(text) : décisions et collections conservées à part.")
            }
            return parts.joined(separator: " ")
        case let .skipped(skip):
            switch skip {
            case let .suspectFolder(seen, known):
                return "Le dossier semble vide ou très différent (\(Format.photoCount(seen)) trouvée\(seen > 1 ? "s" : "") pour \(number(known)) connues). Rien n'a été retiré ni rapproché. Vérifiez le dossier ou le disque, puis actualisez ; si la bibliothèque est réellement vidée, vous pouvez la retirer quand même."
            case .unreadableFolders:
                return "Certains dossiers n'ont pas pu être lus : la recherche est incomplète. Rien n'a été retiré ni rapproché."
            case .volumeChanged:
                return "Ce n'est pas le même disque que celui enregistré pour cette bibliothèque. Rien n'a été retiré ni rapproché. Si vous avez remplacé le disque, utilisez ce volume."
            }
        }
    }

    /// Explication d'un rapprochement, **calculée** depuis le relevé enregistré.
    static func explanation(of entry: RelocationEntry) -> String {
        switch RelocationEvidence.read(entry.evidenceJSON) {
        case let .evidence(evidence):
            if evidence.kind == "confirmed" { return confirmedExplanation(evidence) }
            var text = "Même fichier sur le disque : même identifiant, même taille et même date de modification qu'avant son déplacement."
            if evidence.basis == Observation.Basis.baseline.rawValue {
                let date = Date(timeIntervalSince1970: evidence.observedAt)
                    .formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "fr_FR")))
                text += " Référence prise le \(date) ; le contenu au moment de votre décision n'est pas vérifiable."
            }
            return text
        case .otherVersion:
            return "Preuve enregistrée par une autre version de l'application."
        case .unreadable:
            return "Preuve enregistrée illisible."
        }
    }

    static func setAsideExplanation(_ entry: SetAsideEntry) -> String {
        switch entry.cause {
        case .disappeared:
            return "Le fichier n'est plus à cet emplacement et aucun fichier ne le remplace avec certitude. Vos décisions et vos collections sont conservées."
        case .replaced:
            return "Un autre fichier occupe maintenant cet emplacement (identifiant différent). Vos décisions et vos collections sont conservées à part et ne lui sont pas appliquées."
        }
    }

    /// Ce que la photo mise à part porte : « 1 décision, 2 collections ».
    static func carries(_ entry: SetAsideEntry) -> String {
        var parts: [String] = []
        if entry.hasDecision { parts.append("1 décision") }
        if entry.membershipCount > 0 {
            parts.append(entry.membershipCount > 1 ? "\(number(entry.membershipCount)) collections" : "1 collection")
        }
        return parts.joined(separator: ", ")
    }

    static func undoRefusal(_ refusal: RelocationUndoRefusal) -> String {
        let tail = " Rien n'a été modifié."
        switch refusal {
        case .notApplied: return "Ce rapprochement est déjà défait." + tail
        case .notLatest: return "Cette photo a été rapprochée plus récemment : défaites d'abord le rapprochement le plus récent." + tail
        case .alreadySetAside: return "Cette photo est déjà mise à part." + tail
        case .photoMovedSince:
            return "La photo n'est plus à cet emplacement dans le catalogue : l'annulation ne peut plus s'appliquer sans conflit." + tail
        case .fileChangedSince:
            return "Le fichier a changé depuis le rapprochement : l'annulation ne peut plus s'appliquer sans conflit." + tail
        case .decisionChangedSince:
            return "Vous avez modifié la décision de cette photo depuis le rapprochement. Pour ne pas écraser votre changement, l'annulation n'est pas appliquée." + tail
        case .membershipAddedSince:
            return "Vous avez ajouté cette photo à une collection depuis le rapprochement. Pour ne pas écraser votre changement, l'annulation n'est pas appliquée." + tail
        case .dataChangedSince:
            return "Les décisions ou les collections que ce rapprochement avait réunies ont changé depuis (retrait, ajout ou modification). Pour ne rien écraser ni ressusciter, l'annulation n'est pas appliquée." + tail
        }
    }

    static func sidebarLabel(_ overview: RelocationOverview) -> String {
        var text = "Rapprochements"
        let applied = overview.appliedCount
        if applied > 0 { text += ", \(applied > 1 ? "\(number(applied)) retrouvées" : "1 retrouvée")" }
        if overview.setAsideTotal > 0 {
            let n = overview.setAsideTotal
            text += ", \(n > 1 ? "\(number(n)) mises à part" : "1 mise à part")"
        }
        return text
    }

    static func sidebarCount(_ overview: RelocationOverview) -> String {
        number(overview.appliedCount + overview.setAsideTotal)
    }

    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(Locale(identifier: "fr_FR")))
    }
}

// MARK: - Avis

/// Avis sous l'en-tête de la bibliothèque : non modal, fermable, jamais une alerte.
struct RelocationBanner: View {
    @ObservedObject var model: AppModel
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
                .accessibilityLabel("Fermer l'avis")
                .help("Fermer")
            }
            .padding(10)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.copper.opacity(isWarning(notice) ? 0.5 : 0.2), lineWidth: 1))
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            .accessibilityElement(children: .contain)
            .confirmationDialog(RelocationText.removeAnywayTitle, isPresented: $confirmsRemoval, titleVisibility: .visible) {
                Button(RelocationText.removeAnyway, role: .destructive) { model.removeAnywayAfterSuspectFolder() }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text(RelocationText.removeAnywayMessage)
            }
            .confirmationDialog(RelocationText.useThisVolumeTitle, isPresented: $confirmsVolume, titleVisibility: .visible) {
                Button(RelocationText.useThisVolume) { model.useCurrentVolume() }
                Button("Annuler", role: .cancel) {}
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
    @ObservedObject var model: AppModel

    var body: some View {
        if !model.relocationOverview.isEmpty || model.relocationProposalTotal > 0 {
            let overview = model.relocationOverview
            Button { model.showRelocations() } label: {
                HStack(spacing: 9) {
                    Image(systemName: "arrow.triangle.swap")
                        .font(.system(size: 13))
                        .frame(width: 18)
                        .foregroundStyle(Theme.textSecondary)
                    Text(RelocationText.sectionTitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(RelocationText.sidebarCount(overview))
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                model.relocationProposalTotal == 0
                    ? RelocationText.sidebarLabel(overview)
                    : "\(RelocationText.sidebarLabel(overview)), \(RelocationText.proposalNotice(count: model.relocationProposalTotal))"
            )
            .help("Historique des rapprochements et photos mises à part")
        }
    }
}

// MARK: - Feuille

struct RelocationSheet: View {
    @ObservedObject var model: AppModel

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
                    .accessibilityLabel("Annulation refusée. \(RelocationText.undoRefusal(refusal))")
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
            Button("Annuler", role: .cancel) { model.cancelUndoRelocation() }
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
                                noun: RelocationText.nounEntries, action: model.showMoreRelocationEntries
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
                                noun: RelocationText.nounProposals, action: model.showMoreRelocationProposals
                            )
                        }
                    }
                    if !others.isEmpty {
                        section(RelocationText.setAsideSection, help: RelocationText.setAsideHelp) {
                            ForEach(others) { entry in setAsideRow(entry) }
                            moreFooter(
                                shown: others.count, total: model.relocationOthersTotal,
                                noun: RelocationText.nounSetAside, action: model.showMoreRelocationSetAside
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
    private func moreFooter(shown: Int, total: Int, noun: String, action: @escaping () -> Void) -> some View {
        if shown < total {
            HStack(spacing: 10) {
                Text(RelocationText.partialLine(shown: shown, total: total, noun: noun))
                    .font(.system(size: 11.5)).foregroundStyle(Theme.textSecondary)
                Button(RelocationText.showMore, action: action)
                    .buttonStyle(QuietButtonStyle())
                    .accessibilityLabel("\(RelocationText.showMore) : \(RelocationText.partialLine(shown: shown, total: total, noun: noun))")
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
                Text("De").font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                pathLine(entry.fromPath)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("à").font(.system(size: 11)).foregroundStyle(Theme.textTertiary)
                pathLine(entry.toPath)
            }
            Text(undone ? "Défait · \(RelocationText.date(entry.resolvedAt))" : RelocationText.date(entry.resolvedAt))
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
                    .accessibilityLabel("Défaire le rapprochement de \(entry.toPath)")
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
            Text(carries.isEmpty ? RelocationText.date(entry.departedAt) : "\(carries) · \(RelocationText.date(entry.departedAt))")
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
                .accessibilityLabel("Rattacher \(entry.path) à une photo")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
    }
}
