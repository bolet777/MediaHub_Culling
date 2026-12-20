import AppKit
import SwiftUI

/// Slice 098 : champ de recherche du menu d'ajout de mots-clés. Loupe, fond contrasté, contour terracotta au focus.
/// Champ AppKit : ↑ ↓ parcourent les résultats, Entrée ajoute, Échap ferme, ⌘Z et ⇧⌘Z passent à l'historique des
/// mots-clés quand il a une entrée, sinon à l'édition du texte. Il prend le clavier à son apparition.
struct KeywordPickerSearchField: View {
    @Binding var text: String
    let placeholder: String
    let help: String
    var actions: KeywordPickerSearchActions
    @State private var focused = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(focused ? Theme.peach : Theme.textSecondary)
                .accessibilityHidden(true)
            KeywordSearchTextField(
                text: $text, placeholder: placeholder, actions: actions, onFocusChange: { focused = $0 }
            )
            .frame(height: 18)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 7))
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(focused ? Theme.copper : Theme.separator, lineWidth: focused ? 1.5 : 1)
                .allowsHitTesting(false)
        )
        .help(help)
        .background(LayoutMarker(name: "inspector-keyword-search", label: placeholder, enabled: focused))
    }
}

/// Gestes clavier du champ. `undo` et `redo` répondent `true` s'ils ont agi.
struct KeywordPickerSearchActions {
    var move: (Int) -> Void = { _ in }
    var submit: () -> Void = {}
    var cancel: () -> Void = {}
    var undo: () -> Bool = { false }
    var redo: () -> Bool = { false }
}

private struct KeywordSearchTextField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    var actions: KeywordPickerSearchActions
    var onFocusChange: (Bool) -> Void

    final class Field: NSTextField {
        var actions = KeywordPickerSearchActions()
        var onFocusChange: ((Bool) -> Void)?
        private var focusedOnce = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil, !focusedOnce else { return }
            focusedOnce = true
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                window.makeFirstResponder(self)
            }
        }

        override func becomeFirstResponder() -> Bool {
            let accepted = super.becomeFirstResponder()
            if accepted { onFocusChange?(true) }
            return accepted
        }

        override func textDidEndEditing(_ notification: Notification) {
            super.textDidEndEditing(notification)
            onFocusChange?(false)
        }

        /// Le menu Édition passe après la hiérarchie des vues : le champ en cours d'édition prend ⌘Z ici.
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            guard currentEditor() != nil, event.charactersIgnoringModifiers?.lowercased() == "z" else {
                return super.performKeyEquivalent(with: event)
            }
            let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
            if flags == [.command], actions.undo() { return true }
            if flags == [.command, .shift], actions.redo() { return true }
            return super.performKeyEquivalent(with: event)
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: KeywordSearchTextField

        init(_ parent: KeywordSearchTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.moveUp(_:)):
                parent.actions.move(-1)
            case #selector(NSResponder.moveDown(_:)):
                parent.actions.move(1)
            case #selector(NSResponder.insertNewline(_:)):
                parent.actions.submit()
            case #selector(NSResponder.cancelOperation(_:)):
                parent.actions.cancel()
            default:
                return false
            }
            return true
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12.5)
        field.textColor = NSColor(Theme.textPrimary)
        field.lineBreakMode = .byTruncatingTail
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .foregroundColor: NSColor(Theme.textTertiary),
            .font: NSFont.systemFont(ofSize: 12.5),
        ])
        field.setAccessibilityLabel(placeholder)
        field.delegate = context.coordinator
        field.stringValue = text
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        field.actions = actions
        field.onFocusChange = onFocusChange
        if field.stringValue != text { field.stringValue = text }
    }
}
