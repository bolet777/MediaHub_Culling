import AppKit
import CullingCore
import Foundation

/// Panneau système de choix d'un dossier. C'est lui qui accorde l'accès à la
/// sandbox ; l'application ne parcourt aucun disque de sa propre initiative.
@MainActor
enum FolderPicker {
    /// Slice 091 : la case d'écriture, décochée à chaque ouverture, est rendue avec le dossier.
    static func chooseFolder(message: String = AppShellText.chooseFolderMessage) -> FolderChoice? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = AppShellText.chooseFolderPanelPrompt
        panel.message = message
        let accessory = makeAddAccessory()
        panel.accessoryView = accessory.view
        panel.isAccessoryViewDisclosed = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return FolderChoice(url: url, enablesWrites: accessory.checkbox.state == .on)
    }

    /// Bibliothèque pour laquelle le sélecteur d'autorisation va s'ouvrir.
    static var grantContext = (name: AppShellText.grantContextLibrary, directory: URL?.none)

    static func chooseWriteFolder() -> URL? {
        guard let directory = grantContext.directory else { return nil }
        return WriteAuthorizationPanel.choose(
            libraryName: grantContext.name, libraryPath: PathNormalization.canonicalPath(of: directory)
        )
    }
}
