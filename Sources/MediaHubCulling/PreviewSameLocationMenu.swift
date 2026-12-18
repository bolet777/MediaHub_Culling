import CullingCore
import SwiftUI

// Slice 087 : « Photos du même lieu » sur la ligne de coordonnées de l'inspecteur (`specs/087-photos-a-proximite/
// spec.md`, FR-003). Le bouton qui ouvre Plans (085) reste à sa place ; ce menu vient à côté.

/// Menu compact : le rayon en sous-menu (1, 10, 50 km). N'existe que si la ligne de coordonnées existe.
struct PreviewSameLocationMenu: View {
    let choose: (NearbyRadius) -> Void

    var body: some View {
        Menu {
            ForEach(NearbyRadius.allCases, id: \.self) { radius in
                Button(NearbyFilterText.radius(radius)) { choose(radius) }
            }
        } label: {
            Image(systemName: "scope")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 22, height: 18)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(NearbyFilterText.menuTitle)
        .help(NearbyFilterText.menuHelp)
        .background(LayoutMarker(name: "preview-same-location", label: NearbyFilterText.menuTitle))
        .accessibilityIdentifier("preview-same-location")
    }
}
