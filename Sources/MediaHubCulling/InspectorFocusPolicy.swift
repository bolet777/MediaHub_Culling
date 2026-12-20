import AppKit

/// Règle de focus de l'inspecteur (specs/040, contracts/focus.md ; chantier A4, extrait d'`AppModel`). Non observée :
/// aucune vue n'affiche cet état, il ne vaut que pendant un geste.
///
/// Un clic de souris sur une commande de l'inspecteur rend ensuite le clavier à la grille ; Espace, Retour ou
/// VoiceOver laissent le focus sur la commande. `AppModel` lit `keepsFocus` pour décider s'il rend le clavier.
@MainActor
final class InspectorFocusPolicy {
    /// Vrai pendant un geste de l'inspecteur fait au clavier ou par VoiceOver : la commande garde alors le focus.
    private(set) var keepsFocus = false
    /// Un clic de souris rend le clavier à la grille ; Espace, Retour ou VoiceOver laissent le focus sur la commande.
    /// Remplaçable par les tests, qui ne peuvent pas poser `NSApp.currentEvent`.
    var activationIsPointer: @MainActor () -> Bool = { InspectorFocusPolicy.currentEventIsPointer() }

    /// Vrai quand l'événement en cours vient de la souris ou du trackpad (clic), faux au clavier ou par VoiceOver.
    static func currentEventIsPointer() -> Bool {
        switch NSApp.currentEvent?.type {
        case .leftMouseDown?, .leftMouseUp?, .rightMouseDown?, .rightMouseUp?, .otherMouseDown?, .otherMouseUp?:
            return true
        default:
            return false
        }
    }

    /// Enrobe l'action d'une commande de l'inspecteur (décision, gomme, étoile, menu, réglage).
    func perform(_ body: () -> Void) {
        let before = keepsFocus
        keepsFocus = !activationIsPointer()
        defer { keepsFocus = before }
        body()
    }

    /// Réglage de l'inspecteur : un clic de souris rend ensuite le clavier à la grille, une activation au clavier non.
    /// Les réglages rendent le clavier à la grille eux-mêmes, sauf pendant une activation au clavier.
    func performSetting(_ body: () -> Void) {
        perform(body)
    }
}
