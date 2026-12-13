import SwiftUI

/// Pied de l'inspecteur : « Avance automatique » en interrupteur et « Réglages » qui ouvre la feuille des réglages de
/// l'inspecteur (specs/040, contracts/reglages.md). Aucune préférence nouvelle : les deux clés existent déjà.
struct InspectorFooter: View {
    @ObservedObject var model: AppModel
    @State private var settingsOpen = false

    static var settingsLabel: String { L10n.text("InspectorFooter.settingsLabel") }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            DecisionAdvanceToggle(model: model)
                .frame(maxWidth: .infinity, alignment: .leading)
            settingsButton
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LayoutMarker(name: "inspector-footer"))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("inspector-footer")
        .onChange(of: model.inspectorSettingsPresentRequest) { _, _ in
            settingsOpen = true
        }
    }

    private var settingsButton: some View {
        Button {
            settingsOpen.toggle()
        } label: {
            ZStack(alignment: .topTrailing) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        Image(systemName: "gearshape").accessibilityHidden(true)
                        Text(L10n.text("InspectorFooter.settingsButton")).lineLimit(1)
                    }
                    Image(systemName: "gearshape").accessibilityHidden(true)
                }
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 6)
                .frame(minWidth: 32, minHeight: 32)
                if model.contentSearchShowsRedundantModelIndicator {
                    Circle()
                        .fill(Theme.copper)
                        .frame(width: 7, height: 7)
                        .offset(x: 2, y: -2)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .inspectorFocusRing(radius: 6, marker: "inspector-settings")
        .popover(isPresented: $settingsOpen, arrowEdge: .top) { settingsSheet }
        .accessibilityLabel(settingsAccessibilityLabel)
        .accessibilityValue(model.contentSearchShowsRedundantModelIndicator ? L10n.text("InspectorFooter.copieModeleRetirer") : "")
        .help(Self.settingsLabel)
        .background(LayoutMarker(name: "inspector-settings", label: Self.settingsLabel))
        .accessibilityIdentifier("inspector-settings")
    }

    private var settingsAccessibilityLabel: String {
        if model.contentSearchShowsRedundantModelIndicator {
            return L10n.text("InspectorFooter.copieMemeModeleEstEncoreSur", Self.settingsLabel)
        }
        return Self.settingsLabel
    }

    private var settingsSheet: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Self.settingsLabel)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            TechnicalAutomaticToggle(model: model)
            ContentSearchSettingsRow(model: model)
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
        .onExitCommand { settingsOpen = false }
        .accessibilityIdentifier("inspector-settings-sheet")
    }
}
