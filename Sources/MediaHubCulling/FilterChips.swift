import AppKit
import CullingCore
import CullingMedia
import SwiftUI

// MARK: - Chips

/// Une chip par critère actif, retirable seule, et « Tout effacer ». Tout effacer retire les filtres ; la vue
/// (collection, personne, période) reste affichée.
struct FilterChips: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let statusActions = model.contentSearchStatusLineModel?.actions.filter { $0 != .clearContentSearch } ?? []
        HStack(alignment: .center, spacing: 8) {
            FlowLayout(spacing: 8, rowSpacing: 6) {
                ForEach(model.filterChips, id: \.self) { chip in
                    if chip == .nearby { NearbyFilterChip(model: model) } else { chipView(chip) }
                }
                // Slice 096 (D3) : « Collection intelligente… » quitte la ligne du titre pour la suite des pastilles.
                // Dans la rangée qui passe à la ligne, il n'élargit pas la fenêtre minimale.
                if model.offersSmartCollectionSave {
                    SmartCollectionHeaderButton(model: model)
                }
            }
            .frame(maxWidth: model.isProximitySearchActive ? nil : .infinity, alignment: .leading)
            // Les pastilles passent avant la ligne d'état : sans priorité, le `HStack` leur donne une part égale,
            // trop étroite, et elles s'empilent une par rangée.
            .layoutPriority(1)
            if model.isContentSearchActive {
                ContentSearchStatusLine(
                    model: model, includeOuterBanner: false, includeNominalRow: true, nominalOmitsClear: true
                )
                // Plancher : quand la place manque, les pastilles passent à la ligne plutôt que d'écraser l'état.
                .frame(minWidth: 160, maxWidth: .infinity, alignment: .leading)
                if !statusActions.isEmpty {
                    Rectangle()
                        .fill(Theme.separator)
                        .frame(width: 1, height: 14)
                        .accessibilityHidden(true)
                }
            }
            if model.isSimilarPhotoSearchActive {
                SimilarPhotoSearchStatusLine(model: model)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !model.filterChips.isEmpty {
                Button { model.clearAllFilters() } label: {
                    Text(FilterBarText.clearAll)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .fixedSize()
                .background(LayoutMarker(name: "filters-clear-all", label: FilterBarText.clearAll))
                .accessibilityLabel(L10n.text("FilterChips.toutEffacerRetirerTousFiltres"))
                .help(L10n.text("FilterChips.retireFiltresSansQuitterVue"))
            }
        }
        .background(LayoutMarker(name: "filter-chips"))
    }

    private func chipView(_ chip: AppModel.FilterChip) -> some View {
        let title: String
        let accessibility: String
        switch chip {
        case .content:
            title = model.contentSearchChipText ?? ""
            accessibility = ContentSearchText.Chip.accessibilityLabel(
                fullDescription: model.contentSearchController?.activeQueryText ?? ""
            )
        case .similarPhoto:
            let name = model.similarPhotoReferenceName ?? ""
            title = SimilarPhotoSearchText.chipTitle(fileName: name)
            accessibility = SimilarPhotoSearchText.chipAccessibilityLabel(fileName: name)
        default:
            title = FilterBarText.chipTitle(chip, filters: model.filterBar.filters)
            accessibility = FilterBarText.chipLabel(chip, filters: model.filterBar.filters)
        }
        // Slice 081 : l'aide de la chip de date dit combien de photos sans date sont exclues.
        let help = chip == .captureDays
            ? model.captureDayExclusionText.map { L10n.text("FilterDateText.chipHelp", accessibility, $0) } ?? accessibility
            : accessibility
        return Button { model.removeFilterChip(chip) } label: {
            HStack(spacing: 7) {
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .accessibilityHidden(true)
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Theme.selectedRow, in: Capsule())
            .overlay(Capsule().stroke(Theme.copper.opacity(0.7), lineWidth: 1))
            .frame(maxWidth: 260)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .background(LayoutMarker(name: chip == .content ? "content-search-chip" : chip == .similarPhoto ? "similar-photo-chip" : "filter-chip", label: title))
        .accessibilityLabel(accessibility)
        .help(help)
    }
}
