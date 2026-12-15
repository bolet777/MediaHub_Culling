import AppKit
import CullingCore

/// Textes de la commande de rattrapage. Le décompte est lu avant toute écriture.
enum StarKeepText {
    static var menu: String { L10n.text("StarKeepText.menu") }
    static var alertTitle: String { L10n.text("StarKeepText.alertTitle") }
    static var alertBody: String { L10n.text("StarKeepText.alertBody") }
    static var alertEmpty: String { L10n.text("StarKeepText.alertEmpty") }
    static var notSaved: String { L10n.text("StarKeepText.notSaved") }
    static var keepButton: String { L10n.text("DecisionAction.keep.label") }
    static var cancelButton: String { L10n.text("CollectionText.cancelButton") }
    static var okButton: String { L10n.text("LibraryWindow.ok") }

    static func libraryLine(name: String, count: Int) -> String {
        L10n.text("StarKeepText.libraryLine", name, L10n.photoCount(count))
    }

    static func body(counts: [StarKeepLibraryCount]) -> String {
        let total = counts.reduce(0) { $0 + $1.photoCount }
        guard total > 0 else { return alertEmpty }
        let lines = counts.map { libraryLine(name: $0.name, count: $0.photoCount) }
        return ([alertBody] + lines).joined(separator: "\n")
    }
}

enum StarKeepCatchUpAlert {
    static func prepared(counts: [StarKeepLibraryCount]) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = StarKeepText.alertTitle
        alert.informativeText = StarKeepText.body(counts: counts)
        alert.alertStyle = .informational
        let total = counts.reduce(0) { $0 + $1.photoCount }
        if total == 0 {
            alert.addButton(withTitle: StarKeepText.okButton)
        } else {
            alert.addButton(withTitle: StarKeepText.keepButton)
            alert.addButton(withTitle: StarKeepText.cancelButton)
            alert.buttons[0].keyEquivalent = "\r"
            alert.buttons[1].keyEquivalent = "\u{1b}"
        }
        alert.window.setAccessibilityHelp(alert.informativeText)
        return alert
    }
}
