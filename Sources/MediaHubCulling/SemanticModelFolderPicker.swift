import AppKit

@MainActor
enum SemanticModelFolderPicker {
    static func choosePackage() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = L10n.text("SemanticModelFolderPicker.replace")
        panel.message = L10n.text("SemanticModelFolderPicker.choisissezDossierModeleRemplacementImageTexte")
        return panel.runModal() == .OK ? panel.url : nil
    }
}

@MainActor
enum SemanticModelRemovalAlert {
    static func confirm() -> Bool {
        let alert = NSAlert()
        alert.messageText = L10n.text("SemanticModelRemovalAlert.retirerModele")
        alert.informativeText = ContentSearchText.modelRemoveConfirmation
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.text("SemanticModelRemovalAlert.retirer"))
        alert.addButton(withTitle: L10n.text("SemanticModelRemovalAlert.annuler"))
        return alert.runModal() == .alertFirstButtonReturn
    }
}