import AppKit

@MainActor
enum SemanticModelFolderPicker {
    static func choosePackage() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = "Remplacer"
        panel.message = "Choisissez le dossier du modèle de remplacement (image et texte)."
        return panel.runModal() == .OK ? panel.url : nil
    }
}

@MainActor
enum SemanticModelRemovalAlert {
    static func confirm() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Retirer le modèle ?"
        alert.informativeText = ContentSearchText.modelRemoveConfirmation
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Retirer")
        alert.addButton(withTitle: "Annuler")
        return alert.runModal() == .alertFirstButtonReturn
    }
}