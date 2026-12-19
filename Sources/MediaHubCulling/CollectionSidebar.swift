import AppKit
import CullingCore
import SwiftUI

/// Textes des collections intelligentes (`specs/004-smart-collections/contracts/collections-barre-laterale.md`).
/// Purs, donc testables sans fenêtre.
enum CollectionText {
    static var sectionTitle: String { L10n.text("CollectionText.sectionTitle") }
    /// Section vide, une fois la liste connue. L'aide à la création est l'infobulle du bouton « + ».
    static var emptyState: String { L10n.text("CollectionText.emptyState") }
    static var createHelp: String { L10n.text("CollectionText.createHelp") }
    static var unrecognizedRule: String { L10n.text("CollectionText.unrecognizedRule") }
    static var save: String { L10n.text("CollectionText.save") }
    static var leave: String { L10n.text("CollectionText.leave") }

    static var createTitle: String { L10n.text("CollectionText.createTitle") }
    static var renameTitle: String { L10n.text("CollectionText.renameTitle") }
    static var createButton: String { L10n.text("CollectionText.createButton") }
    static var renameButton: String { L10n.text("CollectionText.renameButton") }
    static var cancelButton: String { L10n.text("CollectionText.cancelButton") }

    static var emptyName: String { L10n.text("CollectionText.emptyName") }
    static var nameTooLong: String { L10n.text("CollectionText.nameTooLong") }
    static var nameTaken: String { L10n.text("CollectionText.nameTaken") }

    static func message(for error: CollectionError) -> String {
        switch error {
        case .emptyName: return emptyName
        case .nameTooLong: return nameTooLong
        case .nameTaken: return nameTaken
        case .notFound: return L10n.text("CollectionText.cetteCollectionNExistePlus")
        case .emptyRule: return L10n.text("CollectionText.aucunMotCleEnregistrer")
        case .notManual: return L10n.text("CollectionText.cetteCollectionEstIntelligenteOnN")
        case .photoNotFound: return L10n.text("CollectionText.cettePhotoNExistePlusDans")
        case .photoInOtherLibrary: return L10n.text("CollectionText.cettePhotoNEstPasBibliotheque")
        }
    }

    static func deletionTitle(_ name: String) -> String { L10n.text("CollectionText.deletionTitle", name) }
    static var deletionMessage: String { L10n.text("CollectionText.deletionMessage") }
    static var deleteMenu: String { L10n.text("CollectionText.deleteMenu") }
    static var delete: String { L10n.text("CollectionText.delete") }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(AppLocale.formatting))
    }

    /// Nombre à droite de la ligne ; « 8… » tant qu'il peut changer ; rien pour une règle non reconnue.
    static func count(_ count: Int?, provisional: Bool) -> String? {
        guard let count else { return nil }
        return number(count) + (provisional ? "…" : "")
    }

    /// Règle en clair (infobulle au survol, libellé d'accessibilité).
    static func ruleLine(_ rule: CollectionRule) -> String { CoreModelL10n.collectionRuleDisplayText(rule) }

    /// « Collection intelligente Architecture, règle : mot-clé Lieux › Architecture, 8 photos ».
    static func rowLabel(_ summary: CollectionSummary, provisional: Bool) -> String {
        let name = summary.collection.name
        guard let count = summary.photoCount else {
            return L10n.text("CollectionText.rowLabel.unrecognized", name)
        }
        let size = provisional ? L10n.text("CollectionText.provisionalCount") : Format.photoCount(count)
        switch summary.collection.rule {
        case .unrecognized:
            return L10n.text("CollectionText.rowLabel.unrecognized", name)
        case let .keyword(components):
            return L10n.text("CollectionText.rowLabel.keyword", name, components.joined(separator: " › "), size)
        case .combined:
            return L10n.text("CollectionText.rowLabel.combined", name, CoreModelL10n.collectionRuleDisplayText(summary.collection.rule), size)
        }
    }

    /// « Collection : Architecture · 8 photos sur 29 » (+ mention de lecture en cours).
    static func bar(name: String, shown: Int, total: Int, partial: Bool) -> String {
        return partial
            ? L10n.text("CollectionText.bar.partial", name, Format.photoCount(shown), number(total))
            : L10n.text("CollectionText.bar", name, Format.photoCount(shown), number(total))
    }

    static func announcement(name: String, shown: Int, total: Int) -> String {
        L10n.text("CollectionText.collectionSur", name, Format.photoCount(shown), number(total))
    }

    static func leftAnnouncement(total: Int) -> String {
        L10n.text("CollectionText.collectionQuittee", Format.photoCount(total))
    }
}

// MARK: - Barre latérale

/// Section « Collections intelligentes » de la bibliothèque affichée. Elle vit dans la
/// zone qui défile avec la liste des bibliothèques. Règle de disposition (régression de la slice 003) : aucun
/// `.fixedSize(horizontal: false, vertical: true)` ; le nom est tronqué sur une ligne,
/// la règle complète dans l'infobulle et le libellé d'accessibilité.
struct CollectionSection: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            SidebarSectionHeader(title: CollectionText.sectionTitle) { EmptyView() }

            if model.collectionLists.collections.isEmpty {
                SidebarEmptyLine(text: CollectionText.emptyState, marker: "sidebar-empty-smart")
            } else {
                ForEach(model.collectionLists.collections) { summary in
                    CollectionRowView(
                        summary: summary,
                        isActive: summary.id == model.viewScope.activeCollectionID,
                        provisional: model.areCollectionCountsProvisional,
                        dropChrome: model.photoDrag.chrome(smartID: summary.id),
                        select: { model.selectCollection(id: summary.id) },
                        rename: { model.beginRenamingCollection(id: summary.id) },
                        delete: { model.requestCollectionDeletion(id: summary.id) }
                    )
                }
            }
        }
    }
}

struct CollectionRowView: View {
    let summary: CollectionSummary
    let isActive: Bool
    let provisional: Bool
    var dropChrome: PhotoDropChrome = .none
    let select: () -> Void
    let rename: () -> Void
    let delete: () -> Void

    private var isRecognized: Bool { summary.photoCount != nil }

    private var content: some View {
        HStack(alignment: .center, spacing: SidebarMetrics.iconGap) {
            SmartCollectionIcon(tint: isRecognized ? Theme.textSecondary : Theme.peach)
            Text(summary.collection.name)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .background(LayoutMarker(name: "sidebar-name", label: summary.collection.name))
            Spacer(minLength: 4)
            if let count = CollectionText.count(summary.photoCount, provisional: provisional) {
                SidebarCount(text: count)
            }
        }
        .sidebarRowSurface(selected: isActive)
        .photoDropChrome(dropChrome)
        .background(LayoutMarker(
            name: "sidebar-smart-row", label: summary.collection.name, value: isActive ? "selected" : ""
        ))
        .background(LayoutMarker(
            name: "sidebar-drop-state", label: summary.collection.name,
            value: dropChrome == .refuse ? "refuse" : ""
        ))
    }

    var body: some View {
        Group {
            if isRecognized {
                Button(action: select) { content }
                    .buttonStyle(.plain)
                    .focusable(false)
            } else {
                // Règle non reconnue : jamais évaluée, donc rien à afficher en un clic.
                content
            }
        }
        .help(CollectionText.ruleLine(summary.collection.rule))
        .contextMenu {
            Button(L10n.text("CollectionRowView.renommer"), action: rename)
            Button(CollectionText.deleteMenu, role: .destructive, action: delete)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CollectionText.rowLabel(summary, provisional: provisional))
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
        .accessibilityAddTraits(isRecognized ? [.isButton] : [])
        .accessibilityAction(named: L10n.text("CollectionRowView.renommer"), rename)
        .accessibilityAction(named: CollectionText.deleteMenu, delete)
    }
}

// MARK: - Feuille de nom et confirmation

/// Feuille de nom, partagée par la création et le renommage. Le champ a le focus à
/// l'ouverture ; Entrée valide, Échap annule. Pendant qu'elle est ouverte, les lettres
/// sont du texte : la grille n'a pas le focus et la garde des raccourcis refuse (une
/// feuille est attachée).
struct CollectionNameSheet: View {
    @ObservedObject var model: AppModel
    @FocusState private var nameFocused: Bool

    var body: some View {
        let draft = model.collectionDraft
        let isRename: Bool = {
            if case .rename = draft?.mode { return true }
            return false
        }()
        let isManual: Bool = {
            if case .createManual = draft?.mode { return true }
            return false
        }()
        let fromSearch: (all: Int, selection: Int)? = {
            if case let .createFromContentSearch(_, _, all, selection) = draft?.mode { return (all.count, selection.count) }
            return nil
        }()
        VStack(alignment: .leading, spacing: 12) {
            Text(
                fromSearch != nil ? ContentSearchCollectionText.sheetTitle
                    : isRename ? CollectionText.renameTitle
                    : (isManual ? ManualCollectionText.createTitle : CollectionText.createTitle)
            )
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.text("CollectionNameSheet.nom"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                TextField(
                    L10n.text("CollectionNameSheet.nom"),
                    text: Binding(
                        get: { model.collectionDraft?.name ?? "" },
                        set: { model.setCollectionDraftName($0) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .focused($nameFocused)
                .onSubmit { model.submitCollectionDraft() }
                .accessibilityLabel(L10n.text("CollectionNameSheet.nomCollection"))
            }
            if let fromSearch {
                ContentSearchCollectionChoiceView(model: model, all: fromSearch.all, selection: fromSearch.selection)
            }
            if let rule = draft?.ruleText, !rule.isEmpty {
                Text(L10n.text("CollectionNameSheet.regle", rule))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(3)
                    .truncationMode(.tail)
            }
            if let message = draft?.message {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.peach)
                        .accessibilityHidden(true)
                    Text(message)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.text("CollectionNameSheet.erreur", message))
            }
            HStack {
                Spacer(minLength: 0)
                Button(CollectionText.cancelButton) { model.cancelCollectionDraft() }
                    .keyboardShortcut(.cancelAction)
                Button(isRename ? CollectionText.renameButton : CollectionText.createButton) {
                    model.submitCollectionDraft()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(20)
        .frame(width: 380)
        .background(Theme.panel)
        .preferredColorScheme(.dark)
        .onAppear { DispatchQueue.main.async { nameFocused = true } }
    }
}

/// Slice 079 : choix des photos à enregistrer depuis une recherche par contenu. Deux boutons radio ;
/// « Seulement la sélection » est désactivé sans sélection figée.
private struct ContentSearchCollectionChoiceView: View {
    @ObservedObject var model: AppModel
    let all: Int
    let selection: Int

    var body: some View {
        let current = model.collectionDraft?.contentSearchChoice ?? .allDisplayed
        VStack(alignment: .leading, spacing: 6) {
            Text(ContentSearchCollectionText.choiceLabel)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
            radio(ContentSearchCollectionText.allDisplayed(all), choice: .allDisplayed, current: current, enabled: true)
            radio(ContentSearchCollectionText.selection(selection), choice: .selection, current: current, enabled: selection > 0)
            Text(ContentSearchCollectionText.frozenNote)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ContentSearchCollectionText.choiceLabel)
    }

    private func radio(
        _ title: String, choice: ContentSearchCollectionChoice, current: ContentSearchCollectionChoice, enabled: Bool
    ) -> some View {
        Button {
            model.setContentSearchCollectionChoice(choice)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: current == choice ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(current == choice ? Theme.peach : Theme.textSecondary)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textPrimary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityAddTraits(current == choice ? .isSelected : [])
    }
}

/// Feuille de nom et confirmation de suppression, attachées à la fenêtre.
struct CollectionDialogs: ViewModifier {
    @ObservedObject var model: AppModel

    func body(content: Content) -> some View {
        content
            .sheet(
                isPresented: Binding(
                    get: { model.collectionDraft != nil },
                    set: { if !$0 { model.cancelCollectionDraft() } }
                )
            ) {
                CollectionNameSheet(model: model)
            }
            .confirmationDialog(
                CollectionText.deletionTitle(model.pendingCollectionDeletion?.name ?? ""),
                isPresented: Binding(
                    get: { model.pendingCollectionDeletion != nil },
                    set: { if !$0 { model.cancelCollectionDeletion() } }
                ),
                titleVisibility: .visible
            ) {
                Button(CollectionText.delete, role: .destructive) { model.confirmCollectionDeletion() }
                Button(CollectionText.cancelButton, role: .cancel) { model.cancelCollectionDeletion() }
            } message: {
                Text((model.isDeletionPendingForManualCollection
                     ? ManualCollectionText.deletionMessage : CollectionText.deletionMessage) + model.coupleWriteReport.concernedFilesClause)
            }
            // Deux confirmations sur la même vue : la seconde est attachée à un support distinct,
            // sinon SwiftUI n'en présenterait qu'une.
            .background(
                Color.clear.confirmationDialog(
                    ManualCollectionText.forgetTitle(model.activeManualCollection?.forgettableCount ?? 0),
                    isPresented: Binding(
                        get: { model.pendingMissingForgetID != nil },
                        set: { if !$0 { model.cancelForgetMissingMembers() } }
                    ),
                    titleVisibility: .visible
                ) {
                    Button(ManualCollectionText.forget, role: .destructive) { model.confirmForgetMissingMembers() }
                    Button(CollectionText.cancelButton, role: .cancel) { model.cancelForgetMissingMembers() }
                } message: {
                    Text(ManualCollectionText.forgetMessage(awaitingRelocation: model.activeManualCollection?.awaitingRelocationCount ?? 0) + model.coupleWriteReport.concernedFilesClause)
                }
            )
            // Slice 026 : « Quels critères souhaitez-vous enregistrer ? ». Un support de plus : jamais en même temps que la
            // feuille de nom (`collectionDraft`), que la session tient avant de l'ouvrir. Échap vaut « Annuler ».
            .background(
                Color.clear.confirmationDialog(
                    FilterBarText.savePromptTitle,
                    isPresented: Binding(
                        get: { model.isFilterSavePromptPresented },
                        set: { if !$0, model.isFilterSavePromptPresented { model.resolveFilterSavePrompt(.cancel) } }
                    ),
                    titleVisibility: .visible
                ) {
                    Button(FilterBarText.applyThenSave) { model.resolveFilterSavePrompt(.applyThenSave) }
                    Button(FilterBarText.saveApplied) { model.resolveFilterSavePrompt(.saveApplied) }
                    Button(FilterBarText.cancel, role: .cancel) { model.resolveFilterSavePrompt(.cancel) }
                }
            )
    }
}
