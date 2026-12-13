import AppKit
import CullingCore
import SwiftUI

/// Textes des collections intelligentes (`specs/004-smart-collections/contracts/collections-barre-laterale.md`).
/// Purs, donc testables sans fenêtre.
enum CollectionText {
    static let sectionTitle = "COLLECTIONS INTELLIGENTES"
    /// Section vide, une fois la liste connue. L'aide à la création est l'infobulle du bouton « + ».
    static let emptyState = "Aucune collection intelligente"
    static let createHelp = "Posez un ou plusieurs filtres, puis choisissez « Enregistrer comme collection intelligente… ». La combinaison de filtres est la règle de la collection."
    static let unrecognizedRule = "Règle non reconnue"
    static let save = "Enregistrer comme collection intelligente…"
    static let leave = "Quitter la collection"

    static let createTitle = "Nouvelle collection intelligente"
    static let renameTitle = "Renommer la collection"
    static let createButton = "Créer"
    static let renameButton = "Renommer"
    static let cancelButton = "Annuler"

    static let emptyName = "Le nom ne peut pas être vide."
    static let nameTooLong = "80 caractères au plus."
    static let nameTaken = "Ce nom est déjà utilisé dans cette bibliothèque."

    static func message(for error: CollectionError) -> String {
        switch error {
        case .emptyName: return emptyName
        case .nameTooLong: return nameTooLong
        case .nameTaken: return nameTaken
        case .notFound: return "Cette collection n'existe plus."
        case .emptyRule: return "Aucun mot-clé à enregistrer."
        case .notManual: return "Cette collection est intelligente : on n'y range pas de photo."
        case .photoNotFound: return "Cette photo n'existe plus dans la bibliothèque."
        case .photoInOtherLibrary: return "Cette photo n'est pas de la bibliothèque de la collection."
        }
    }

    static func deletionTitle(_ name: String) -> String { "Supprimer la collection « \(name) » ?" }
    static let deletionMessage = "Les photos, leurs décisions et leurs mots-clés ne sont pas touchés."
    static let deleteMenu = "Supprimer la collection…"
    static let delete = "Supprimer"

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
        guard summary.collection.rule != .unrecognized, let count = summary.photoCount else {
            return "Collection intelligente \(name), règle non reconnue"
        }
        let rule: String
        if case let .keyword(components) = summary.collection.rule {
            rule = "règle : mot-clé " + components.joined(separator: " › ")
        } else {
            rule = "règle : " + CoreModelL10n.collectionRuleDisplayText(summary.collection.rule)
        }
        let size = provisional ? "nombre provisoire" : Format.photoCount(count)
        return "Collection intelligente \(name), \(rule), \(size)"
    }

    /// « Collection : Architecture · 8 photos sur 29 » (+ mention de lecture en cours).
    static func bar(name: String, shown: Int, total: Int, partial: Bool) -> String {
        var text = "Collection : \(name) · \(Format.photoCount(shown)) sur \(number(total))"
        if partial { text += " · résultat partiel, lecture en cours" }
        return text
    }

    static func announcement(name: String, shown: Int, total: Int) -> String {
        "Collection \(name). \(Format.photoCount(shown)) sur \(number(total))."
    }

    static func leftAnnouncement(total: Int) -> String {
        "Collection quittée. \(Format.photoCount(total))."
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

            if model.collections.isEmpty {
                SidebarEmptyLine(text: CollectionText.emptyState, marker: "sidebar-empty-smart")
            } else {
                ForEach(model.collections) { summary in
                    CollectionRowView(
                        summary: summary,
                        isActive: summary.id == model.activeCollectionID,
                        provisional: model.areCollectionCountsProvisional,
                        dropChrome: model.photoDropChrome(smartID: summary.id),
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
            Button("Renommer…", action: rename)
            Button(CollectionText.deleteMenu, role: .destructive, action: delete)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CollectionText.rowLabel(summary, provisional: provisional))
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
        .accessibilityAddTraits(isRecognized ? [.isButton] : [])
        .accessibilityAction(named: "Renommer…", rename)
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
        VStack(alignment: .leading, spacing: 12) {
            Text(isRename ? CollectionText.renameTitle : (isManual ? ManualCollectionText.createTitle : CollectionText.createTitle))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            VStack(alignment: .leading, spacing: 5) {
                Text("Nom")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                TextField(
                    "Nom",
                    text: Binding(
                        get: { model.collectionDraft?.name ?? "" },
                        set: { model.setCollectionDraftName($0) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .focused($nameFocused)
                .onSubmit { model.submitCollectionDraft() }
                .accessibilityLabel("Nom de la collection")
            }
            if let rule = draft?.ruleText, !rule.isEmpty {
                Text("Règle : \(rule)")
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
                .accessibilityLabel("Erreur. \(message)")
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
                     ? ManualCollectionText.deletionMessage : CollectionText.deletionMessage) + model.concernedFilesClause)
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
                    Text(ManualCollectionText.forgetMessage(awaitingRelocation: model.activeManualCollection?.awaitingRelocationCount ?? 0) + model.concernedFilesClause)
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
