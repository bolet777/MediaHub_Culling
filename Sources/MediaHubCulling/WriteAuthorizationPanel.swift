import AppKit
import CullingCore
import Foundation

/// Slice 091. Sélecteur d'autorisation : ouvert sur le dossier parent, pour que la bibliothèque y soit
/// visible. Seule la bibliothèque est acceptée ; ses parents restent ouverts pour la navigation.
@MainActor
enum WriteAuthorizationPanel {
    /// Dossier parent de la bibliothèque, s'il existe encore.
    static func startDirectory(libraryPath: String) -> URL? {
        let parent = URL(fileURLWithPath: libraryPath).deletingLastPathComponent()
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: parent.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else { return nil }
        return parent
    }

    /// La bibliothèque, ou l'un de ses parents. Un dossier voisin ou intérieur est grisé.
    static func enables(candidatePath: String, libraryPath: String) -> Bool {
        let candidate = PathNormalization.nfc(candidatePath)
        let library = PathNormalization.nfc(libraryPath)
        if candidate == library { return true }
        let prefix = candidate.hasSuffix("/") ? candidate : candidate + "/"
        return library.hasPrefix(prefix)
    }

    /// Seule la bibliothèque valide le panneau. Valider sans sélection rend le parent : refusé.
    static func accepts(candidatePath: String, libraryPath: String) -> Bool {
        PathNormalization.nfc(candidatePath) == PathNormalization.nfc(libraryPath)
    }

    static func choose(libraryName: String, libraryPath: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.title = WriteAuthorizationText.panelTitle(libraryName: libraryName)
        panel.message = WriteAuthorizationText.panelMessage(libraryName: libraryName)
        panel.prompt = AppShellText.authorizeWritePrompt
        if let start = startDirectory(libraryPath: libraryPath) {
            panel.directoryURL = start
        }
        let delegate = WriteAuthorizationPanelDelegate(libraryName: libraryName, libraryPath: libraryPath)
        panel.delegate = delegate
        let result = panel.runModal()
        panel.delegate = nil
        return result == .OK ? panel.url : nil
    }
}

/// Le panneau ne retient pas son délégué : `choose` le garde en vie pendant `runModal`.
private final class WriteAuthorizationPanelDelegate: NSObject, NSOpenSavePanelDelegate {
    let libraryName: String
    let libraryPath: String

    init(libraryName: String, libraryPath: String) {
        self.libraryName = libraryName
        self.libraryPath = libraryPath
    }

    func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
        MainActor.assumeIsolated {
            WriteAuthorizationPanel.enables(
                candidatePath: PathNormalization.canonicalPath(of: url), libraryPath: libraryPath
            )
        }
    }

    func panel(_ sender: Any, validate url: URL) throws {
        let accepted = MainActor.assumeIsolated {
            WriteAuthorizationPanel.accepts(
                candidatePath: PathNormalization.canonicalPath(of: url), libraryPath: libraryPath
            )
        }
        guard !accepted else { return }
        let message = MainActor.assumeIsolated { WriteAuthorizationText.panelMessage(libraryName: libraryName) }
        throw NSError(domain: "MediaHubCulling.WriteAuthorization", code: 1, userInfo: [
            NSLocalizedDescriptionKey: message
        ])
    }
}

/// Vue sous la liste du sélecteur d'ajout : la case, décochée, et son explication.
struct AddFolderAccessory {
    let view: NSView
    let checkbox: NSButton
    let explanation: NSTextField
}

extension FolderPicker {
    static func makeAddAccessory() -> AddFolderAccessory {
        let checkbox = NSButton(checkboxWithTitle: WriteAuthorizationText.addCheckbox, target: nil, action: nil)
        checkbox.state = .off
        let explanation = NSTextField(wrappingLabelWithString: WriteAuthorizationText.addExplanation)
        explanation.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        explanation.textColor = .secondaryLabelColor
        explanation.preferredMaxLayoutWidth = 440
        let stack = NSStackView(views: [checkbox, explanation])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 20, bottom: 10, right: 20)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            explanation.widthAnchor.constraint(equalToConstant: 440),
        ])
        container.setFrameSize(stack.fittingSize)
        return AddFolderAccessory(view: container, checkbox: checkbox, explanation: explanation)
    }
}

/// Message préalable : ce que macOS va demander, avant le sélecteur. Comme les anciennes alertes, sans isolement.
enum WriteAuthorizationAlert {
    static func prepared(libraryName: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = WriteAuthorizationText.alertTitle(libraryName: libraryName)
        alert.informativeText = WriteAuthorizationText.alertText(libraryName: libraryName)
        alert.alertStyle = .informational
        alert.addButton(withTitle: WriteAuthorizationText.continueButton)
        alert.addButton(withTitle: AppShellText.notNowButton)
        alert.buttons[0].keyEquivalent = "\r"
        alert.buttons[1].keyEquivalent = "\u{1b}"
        return alert
    }

    static func confirm(libraryName: String) -> Bool {
        prepared(libraryName: libraryName).runModal() == .alertFirstButtonReturn
    }
}
