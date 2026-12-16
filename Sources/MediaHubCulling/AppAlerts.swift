import AppKit
import CullingCore
import Foundation

/// Panneau système de choix d'un dossier. C'est lui qui accorde l'accès à la
/// sandbox ; l'application ne parcourt aucun disque de sa propre initiative.
@MainActor
enum FolderPicker {
    static func chooseFolder(message: String = AppShellText.chooseFolderMessage) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = AppShellText.chooseFolderPanelPrompt
        panel.message = message
        return panel.runModal() == .OK ? panel.url : nil
    }

    static var grantContext = (name: AppShellText.grantContextLibrary, directory: URL?.none)

    static func chooseWriteFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.title = AppShellText.chooseWriteFolderTitle
        panel.prompt = AppShellText.authorizeWritePrompt
        panel.message = FileWriteCopy.grantPanel(libraryName: grantContext.name)
        if let directory = grantContext.directory, FileManager.default.fileExists(atPath: directory.path) {
            panel.directoryURL = directory
        }
        return panel.runModal() == .OK ? panel.url : nil
    }
}

/// Modale de Culling. Elle n'accorde pas l'accès macOS : le signet d'écriture existe déjà.
enum NotesWriteAlert {
    static func prepared(libraryName: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = FileWriteCopy.notesTitle
        alert.informativeText = FileWriteCopy.notesPrompt(libraryName: libraryName)
        alert.alertStyle = .informational
        alert.addButton(withTitle: FileWriteCopy.activateButton)
        alert.addButton(withTitle: AppShellText.notNowButton)
        alert.buttons[0].keyEquivalent = "\r"
        alert.buttons[1].keyEquivalent = "\u{1b}"
        alert.window.setAccessibilityHelp(FileWriteCopy.notesHelp)
        return alert
    }

    static func confirm(libraryName: String) -> Bool {
        prepared(libraryName: libraryName).runModal() == .alertFirstButtonReturn
    }
}

/// Modale des décisions. Distincte de celle des notes : le même signet ne couvre pas les deux accords.
enum KeywordsWriteAlert {
    static func confirm(libraryName: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = AppShellText.keywordsWriteTitle
        alert.informativeText = AppShellText.keywordsWritePrompt(libraryName: libraryName)
        alert.alertStyle = .informational
        alert.addButton(withTitle: AppShellText.activateWriteButton)
        alert.addButton(withTitle: AppShellText.notNowButton)
        alert.buttons[0].keyEquivalent = "\r"
        alert.buttons[1].keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }
}

enum DecisionsWriteAlert {
    static func prepared(libraryName: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = FileWriteCopy.decisionsTitle
        alert.informativeText = FileWriteCopy.decisionsPrompt(libraryName: libraryName)
        alert.alertStyle = .informational
        alert.addButton(withTitle: FileWriteCopy.activateDecisionsButton)
        alert.addButton(withTitle: AppShellText.notNowButton)
        alert.buttons[0].keyEquivalent = "\r"
        alert.buttons[1].keyEquivalent = "\u{1b}"
        alert.window.setAccessibilityHelp(FileWriteCopy.decisionsHelp)
        return alert
    }

    static func confirm(libraryName: String) -> Bool {
        prepared(libraryName: libraryName).runModal() == .alertFirstButtonReturn
    }
}
