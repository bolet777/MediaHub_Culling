import AppKit
import CullingCore
import CullingMedia
import SwiftUI

// Slice 024 : filtres combinables (`specs/024-combinable-filters/spec.md`). Les critères se combinent par ET ;
// ils s'appliquent dans la vue courante et ne la quittent jamais.
//
// Slice 026 : l'en-tête est compact (nom et compteur, puis recherche et « Filtres »). Les contrôles de critères
// (Décision, Étoiles, Mots-clés, Autres filtres) sont dans le panneau « Filtrer les photos », qui travaille sur un
// brouillon et ne change rien tant qu'on n'appuie pas sur « Appliquer »
// (`specs/026-compact-filter-header/contracts/en-tete.md`). Les pastilles et la recherche restent immédiates.
// Slice 034 : « Trier » et « Affichage » suivent « Filtres ». Le sens et le mode sont une préférence d'interface.
// Slice 096 : ces commandes sont dans la barre d'outils native (`LibraryToolbar.swift`) ; Trier et Affichage y sont
// des menus natifs. « Collection intelligente… » est au bout de la rangée des pastilles.

// MARK: - Ancrages

/// Où est l'en-tête, pour poser le panneau et le voile dans la même fenêtre.
struct FilterPanelAnchors {
    var header: Anchor<CGRect>?
}

struct FilterPanelAnchorKey: PreferenceKey {
    static let defaultValue = FilterPanelAnchors()
    static func reduce(value: inout FilterPanelAnchors, nextValue: () -> FilterPanelAnchors) {
        let next = nextValue()
        if let header = next.header { value.header = header }
    }
}

// MARK: - Commandes de la barre d'outils (slice 096)

struct PresentationChoice: Identifiable {
    enum ID: Hashable { case thumbnails, list, relevance, ascending, descending }

    let id: ID
    let title: String
    let selected: Bool
    let action: () -> Void
}

/// Case à cocher d'un menu de la barre (slice 102 : colonnes de la liste).
struct PresentationToggle: Identifiable {
    let id: LibraryListColumn
    let title: String
    let isOn: Bool
    let set: (Bool) -> Void
}

/// « Filtres » : ouvre le panneau, avec un badge qui compte les conditions **appliquées** (les pastilles), masqué à zéro.
struct FiltersButton: View {
    @ObservedObject var model: AppModel
    /// Ouverture et jeton de focus : la session du panneau (slice 065).
    @ObservedObject private var panel: FilterPanelModel
    @FocusState private var focused: Bool

    init(model: AppModel) {
        self.model = model
        _panel = ObservedObject(wrappedValue: model.filterPanelModel)
    }

    var body: some View {
        let count = model.appliedFilterCount
        let open = panel.isOpen
        let active = count > 0 || open
        Button { model.toggleFilterPanel() } label: {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3").accessibilityHidden(true)
                Text(FilterBarText.filtersButton).lineLimit(1)
                if count > 0 {
                    Text(L10n.number(count))
                        .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(Color(hex: 0x2B1810))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Theme.peach, in: Capsule())
                        .background(LayoutMarker(name: "filters-badge", label: "\(count)"))
                        .accessibilityHidden(true)
                }
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(active ? Theme.peach : Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(active ? Theme.copper.opacity(0.18) : Theme.toolbarControl, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Theme.copper : Theme.toolbarControlStroke, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focused)
        .onChange(of: panel.filtersButtonFocusToken) { _, _ in focused = true }
        .background(LayoutMarker(
            name: "filters-button", label: FilterBarText.filtersButton,
            value: count > 0 ? FilterBarText.badgeValue(count) : ""
        ))
        .accessibilityLabel(FilterBarText.filtersButton)
        .accessibilityValue(count > 0 ? FilterBarText.badgeValue(count) : "")
        .accessibilityHint(open ? L10n.text("FiltersButton.fermePanneauSansAppliquer") : L10n.text("FiltersButton.ouvrePanneauPourChoisirCriteres"))
        .help(L10n.text("FiltersButton.choisirCriteresDecisionEtoilesMotsCles"))
    }
}

/// « Collection intelligente… » de la rangée des pastilles : la même demande que celle du panneau.
struct SmartCollectionHeaderButton: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button { model.requestSavingSmartCollection() } label: {
            HStack(spacing: 6) {
                Image(systemName: "folder.badge.plus").accessibilityHidden(true)
                Text(FilterBarText.saveShort).lineLimit(1)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .focusable(false)
        .background(LayoutMarker(name: "save-smart-collection", label: FilterBarText.saveAccessibility))
        .accessibilityLabel(FilterBarText.saveAccessibility)
        .disabled(!model.canSaveCollection)
        .help(model.smartCollectionSaveHelp)
    }
}

/// Une ligne de choix : coche à gauche quand le critère est posé, surlignage au survol.
struct FilterOptionRow: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.copper)
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(hovering ? Theme.selectedRow : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovering = $0 }
        .background(LayoutMarker(name: "filter-option", label: title, value: selected ? L10n.text("FilterOptionRow.choisi") : ""))
        .accessibilityLabel(title)
        .accessibilityValue(selected ? L10n.text("FilterOptionRow.choisi") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
