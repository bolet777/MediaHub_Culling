import CullingCore
import SwiftUI

// Slice 087 : chip et textes du filtre « Photos du même lieu » (`specs/087-photos-a-proximite/spec.md`, FR-005,
// FR-006, Q1, Q2, Q5). `FilterBar.swift` ne reçoit que l'appel.

enum NearbyFilterText {
    /// « 10 km », en fr comme en en (pas de miles).
    static func radius(_ radius: NearbyRadius) -> String {
        L10n.text("NearbyFilterText.radius", L10n.number(radius.kilometers))
    }

    /// « À 10 km de IMG_4821.jpg » (Q1).
    static func chipTitle(_ area: NearbyArea) -> String {
        L10n.text("NearbyFilterText.chipTitle", radius(area.radius), area.referenceName)
    }

    /// Centre au format de la ligne de coordonnées (085).
    static func center(_ area: NearbyArea) -> String {
        PreviewLocationLine(.located(area.center))?.text ?? ""
    }

    /// « 312 photos sans position GPS, exclues (dont 58 pas encore lues) » ; `nil` sans photo exclue.
    static func exclusion(unlocated: Int, unread: Int) -> String? {
        guard unlocated > 0 else { return nil }
        let excluded = L10n.plural("NearbyFilterText.excluded", count: unlocated, arguments: L10n.number(unlocated))
        guard unread > 0 else { return excluded }
        let pending = L10n.plural("NearbyFilterText.unread", count: unread, arguments: L10n.number(unread))
        return L10n.text("NearbyFilterText.excludedWithUnread", excluded, pending)
    }

    /// Aide de la chip : le critère, le centre, et les photos exclues s'il y en a.
    static func chipHelp(_ area: NearbyArea, exclusion: String?) -> String {
        let base = L10n.text("NearbyFilterText.chipHelp", chipTitle(area), center(area))
        guard let exclusion else { return base }
        return L10n.text("FilterDateText.chipHelp", base, exclusion)
    }

    static var menuTitle: String { L10n.text("NearbyFilterText.menuTitle") }
    static var menuHelp: String { L10n.text("NearbyFilterText.menuHelp") }
    static var remove: String { L10n.text("NearbyFilterText.remove") }
    static var smartCollectionBlocked: String { L10n.text("NearbyFilterText.smartCollectionBlocked") }
}

/// Chip du lieu : son titre ouvre un menu (rayons, « Retirer ») ; la croix retire le critère (Q2).
struct NearbyFilterChip: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let area = model.filterBar.filters.nearby {
            let title = NearbyFilterText.chipTitle(area)
            HStack(spacing: 7) {
                Menu {
                    ForEach(NearbyRadius.allCases, id: \.self) { radius in
                        Toggle(NearbyFilterText.radius(radius), isOn: Binding(
                            get: { area.radius == radius },
                            set: { if $0 { model.setNearbyRadius(radius) } }
                        ))
                    }
                    Divider()
                    Button(NearbyFilterText.remove) { model.removeFilterChip(.nearby) }
                } label: {
                    Text(title)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(L10n.text("NearbyFilterText.chipMenuAccessibility", title))
                .background(LayoutMarker(name: "nearby-chip-menu", label: title))

                Button { model.removeFilterChip(.nearby) } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(L10n.text("FilterBarText.retirerFiltre", title))
                .background(LayoutMarker(name: "nearby-chip-remove", label: title))
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Theme.selectedRow, in: Capsule())
            .overlay(Capsule().stroke(Theme.copper.opacity(0.7), lineWidth: 1))
            .frame(maxWidth: 260)
            .background(LayoutMarker(name: "filter-chip", label: title))
            .help(NearbyFilterText.chipHelp(area, exclusion: model.nearbyExclusionText))
        }
    }
}
