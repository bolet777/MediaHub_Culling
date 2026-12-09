import SwiftUI

struct ContentSearchSettingsRow: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.contentSearchModelAvailability == .ready {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(ContentSearchText.Settings.lineImported)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.textPrimary)
                    Button(ContentSearchText.Settings.removeModel) {
                        model.requestSemanticModelRemoval()
                    }
                    .buttonStyle(QuietButtonStyle())
                    .font(.system(size: 12.5))
                }
            } else {
                Button(ContentSearchText.Panel.importButton) {
                    model.beginSemanticModelImport()
                }
                .buttonStyle(QuietButtonStyle())
                .font(.system(size: 12.5))
            }
        }
        .background(LayoutMarker(name: "content-search-settings"))
        .confirmationDialog(
            "Retirer le modèle ?",
            isPresented: Binding(
                get: { model.pendingSemanticModelRemoval },
                set: { if !$0 { model.cancelSemanticModelRemoval() } }
            ),
            titleVisibility: .visible
        ) {
            Button("Retirer", role: .destructive) { model.confirmSemanticModelRemoval() }
            Button("Annuler", role: .cancel) { model.cancelSemanticModelRemoval() }
        } message: {
            Text(ContentSearchText.modelRemoveConfirmation)
        }
    }
}