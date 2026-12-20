import AppKit
import CullingCore
import CullingMedia
import SwiftUI

/// Champ de recherche à deux modes. Nom : filtre immédiat. Contenu : validation à l'Entrée, aucune requête à la frappe.
/// Slice 096 : il est dans la barre d'outils ; le choix Nom/Contenu est le contrôle segmenté voisin
/// (`LibraryToolbar.swift`). ⌘F lui donne le clavier par `FilterBarModel.searchFocusToken`.
struct FilterSearchField: View {
    @ObservedObject var model: AppModel
    @FocusState private var focused: Bool
    /// Largeur choisie par `ToolbarSearchFieldWidthRelay` selon la place libre de la barre.
    @State private var width = ToolbarSearchFieldWidth.minimum

    private var fieldText: Binding<String> {
        Binding(
            get: {
                model.filterBar.filterSearchMode == .name ? model.filterBar.filterSearchText : model.filterBar.contentSearchDraftText
            },
            set: { new in
                if model.filterBar.filterSearchMode == .name {
                    model.setFilterSearchText(new)
                } else {
                    model.setContentSearchDraftText(new)
                }
            }
        )
    }

    private var showsClear: Bool {
        model.filterBar.filterSearchMode == .name ? !model.filterBar.filterSearchText.isEmpty : !model.filterBar.contentSearchDraftText.isEmpty
    }

    private var placeholder: String {
        model.filterBar.filterSearchMode == .name
            ? ContentSearchText.Mode.namePlaceholder
            : ContentSearchText.Mode.contentPlaceholder
    }

    private var fieldActive: Bool {
        model.filterBar.filterSearchMode == .name ? !model.filterBar.filters.name.isEmpty : model.isContentSearchActive
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            TextField(placeholder, text: fieldText)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                // Une ligne : étroit, le champ ne double pas de hauteur et ne déborde pas de l'en-tête.
                .lineLimit(1)
                .focused($focused)
                .onSubmit { model.submitFilterSearchField() }
                .onExitCommand { model.leaveFilterSearch() }
                .accessibilityLabel(
                    model.filterBar.filterSearchMode == .name
                        ? L10n.text("FilterSearchField.rechercherFichierParSonNom")
                        : L10n.text("FilterSearchField.decrireQueMontrePhotoPourRecherche")
                )
            if model.filterBar.filterSearchMode == .content {
                Button { model.contentSearchState.isContentSearchLimitsPresented = true } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(ContentSearchText.limitsFieldAccessibility)
                .background(LayoutMarker(name: "content-search-limits-field", label: ContentSearchText.limitsTitle))
            }
            if showsClear {
                Button { model.clearActiveSearchFieldDraft() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(L10n.text("FilterSearchField.effacerBrouillon"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(width: width)
        .background(Theme.toolbarControl, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(model.filterBar.isFilterSearchFocused ? Theme.copper : (fieldActive ? Theme.copper.opacity(0.8) : Theme.toolbarControlStroke), lineWidth: 1)
                .allowsHitTesting(false)
        )
        .background(ToolbarSearchFieldWidthRelay { width = $0 })
        .background(LayoutMarker(name: "filter-search-field", value: fieldActive ? L10n.text("FilterSearchField.actif") : ""))
        .onChange(of: model.filterBar.isFilterSearchFocused) { _, new in if focused != new { focused = new } }
        // Dans la barre d'outils, `@FocusState` ne suit pas le premier répondeur AppKit : le relais rend le champ
        // premier répondeur sur ⌘F et rapporte au modèle qui a le clavier. Le modèle reste la source ; le
        // `@FocusState` le suit dans les deux sens.
        .background(
            SearchFieldFocusRelay(token: model.filterBar.searchFocusToken) { model.setFilterSearchFocused($0) }
        )
    }
}

/// Slice 096 : relie le champ AppKit de cet élément de barre au modèle. À chaque nouveau jeton, il le rend premier
/// répondeur. Il rapporte au modèle si un champ de recherche de la barre a le clavier, quelle que soit la façon d'y
/// entrer (clic, Tab, ⌘F) ou d'en sortir. La barre recrée l'élément quand elle se reconstruit (vue agrandie puis
/// retour) : une instance qui part ne retire pas le focus à celle qui l'a. Ne dessine rien et ne reçoit pas les clics.
private struct SearchFieldFocusRelay: NSViewRepresentable {
    let token: Int
    let onFocusChange: @MainActor (Bool) -> Void

    /// Les champs de recherche de la barre, toutes instances confondues (références faibles).
    @MainActor private static let searchFields = NSHashTable<NSTextField>.weakObjects()

    final class RelayView: NSView {
        var lastToken: Int?
        var onFocusChange: (@MainActor (Bool) -> Void)?
        private var responderObservation: NSKeyValueObservation?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            guard newWindow == nil, let window else { return }
            responderObservation = nil
            // Le champ quitte la fenêtre (visionneuse, comparaison, fermeture) : il n'a plus le clavier, sauf si une
            // autre instance du champ l'a déjà.
            let other = Self.searchField(holding: window.firstResponder)
            onFocusChange?(other != nil && other !== nearestField())
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            if let field = nearestField() { SearchFieldFocusRelay.searchFields.add(field) }
            // L'éditeur de champ devient premier répondeur avant d'être relié au champ : lecture au tour suivant.
            responderObservation = window.observe(\.firstResponder, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.reportFocus() }
            }
        }

        private func reportFocus() {
            guard let window else { return }
            onFocusChange?(Self.searchField(holding: window.firstResponder) != nil)
        }

        func focusField() {
            guard let field = nearestField() else { return }
            SearchFieldFocusRelay.searchFields.add(field)
            window?.makeFirstResponder(field)
        }

        /// Le champ de recherche de la barre qui a le clavier : lui-même ou son éditeur de champ.
        private static func searchField(holding responder: NSResponder?) -> NSTextField? {
            if let field = responder as? NSTextField, searchFields.contains(field) { return field }
            guard let editor = responder as? NSTextView else { return nil }
            return searchFields.allObjects.first { editor.delegate === $0 || editor.isDescendant(of: $0) }
        }

        private func nearestField() -> NSTextField? {
            var ancestor = superview
            while let current = ancestor {
                if let field = Self.editableField(in: current) { return field }
                ancestor = current.superview
            }
            return nil
        }

        private static func editableField(in view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            for subview in view.subviews {
                if let field = editableField(in: subview) { return field }
            }
            return nil
        }
    }

    func makeNSView(context: Context) -> RelayView {
        let view = RelayView()
        view.lastToken = token
        view.onFocusChange = onFocusChange
        return view
    }

    func updateNSView(_ view: RelayView, context: Context) {
        view.onFocusChange = onFocusChange
        guard view.lastToken != token else { return }
        view.lastToken = token
        DispatchQueue.main.async { view.focusField() }
    }
}
