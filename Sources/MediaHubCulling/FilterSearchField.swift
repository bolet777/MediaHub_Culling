import AppKit
import CullingCore
import CullingMedia
import SwiftUI

/// Champ de recherche à deux modes. Nom : filtre immédiat. Contenu : validation à l'Entrée, aucune requête à la frappe.
struct FilterSearchField: View {
    @ObservedObject var model: AppModel
    @FocusState private var focused: Bool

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
            modeSelector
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
        .sheet(isPresented: model.contentSearchState.limitsPresentedBinding) {
            ContentSearchLimitsSheet()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minWidth: 170, idealWidth: 220, maxWidth: .infinity)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(focused ? Theme.copper : (fieldActive ? Theme.copper.opacity(0.8) : Theme.separator), lineWidth: 1)
                .allowsHitTesting(false)
        )
        .background(LayoutMarker(name: "filter-search-field", value: fieldActive ? L10n.text("FilterSearchField.actif") : ""))
        .onChange(of: focused) { _, new in model.setFilterSearchFocused(new) }
        .onChange(of: model.filterBar.isFilterSearchFocused) { _, new in if !new, focused { focused = false } }
        .onDisappear { model.setFilterSearchFocused(false) }
    }

    private var modeSelector: some View {
        HStack(spacing: 0) {
            modeButton(
                title: ContentSearchText.Mode.name, mode: .name, marker: "search-mode-name"
            )
            modeButton(
                title: ContentSearchText.Mode.content, mode: .content, marker: "search-mode-content"
            )
        }
        .padding(2)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.separator, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private func modeButton(title: String, mode: ContentSearchFieldMode, marker: String) -> some View {
        let active = model.filterBar.filterSearchMode == mode
        return Button { model.setFilterSearchMode(mode) } label: {
            Text(title)
                .font(.system(size: 11, weight: active ? .bold : .regular))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .overlay(alignment: .bottom) {
                    if active {
                        Rectangle()
                            .fill(Theme.copper)
                            .frame(height: 2)
                            .padding(.horizontal, 4)
                    }
                }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .background(LayoutMarker(name: marker, label: ContentSearchText.Mode.accessibilityLabel(mode: title), value: active ? L10n.text("FilterSearchField.selectionne") : ""))
        .accessibilityLabel(ContentSearchText.Mode.accessibilityLabel(mode: title))
        .accessibilityValue(active ? L10n.text("FilterSearchField.selectionne") : "")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}
