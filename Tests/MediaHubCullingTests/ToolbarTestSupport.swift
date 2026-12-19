import AppKit
@testable import MediaHubCulling
import XCTest

/// Slice 096 : aides partagées des tests de fenêtre depuis que les commandes de la bibliothèque sont dans la barre
/// d'outils native. Reprises de la sonde `ToolbarBridgingChromeTests` (verification.md, phase 1).
///
/// - La barre est hors de `contentView` : on cherche les marqueurs depuis le cadre de la fenêtre.
/// - Un `Menu` natif de la barre est un `NSPopUpButton` que SwiftUI remplit à l'ouverture : on l'ouvre vraiment,
///   on lit ses options pendant le suivi, on choisit éventuellement, puis on referme.
@MainActor
enum WindowChrome {
    /// La racine la plus haute de la fenêtre (barre de titre et barre d'outils comprises). Sans fenêtre : `view`.
    static func root(of view: NSView) -> NSView {
        view.window?.contentView?.superview ?? view
    }

    /// Tous les marqueurs de ce nom dans la fenêtre de `view`, barre d'outils comprise.
    static func markers(_ name: String, around view: NSView) -> [LayoutMarker.MarkerView] {
        var found: [LayoutMarker.MarkerView] = []
        func walk(_ node: NSView) {
            if let marker = node as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name { found.append(marker) }
            node.subviews.forEach(walk)
        }
        walk(root(of: view))
        return found
    }

    static func marker(_ name: String, around view: NSView) -> LayoutMarker.MarkerView? {
        markers(name, around: view).first
    }

    /// Cadre en coordonnées de la fenêtre (origine en bas).
    static func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    /// La bande de la barre d'outils, en coordonnées de la fenêtre : au-dessus de la zone du contenu.
    static func toolbarBand(of window: NSWindow) -> CGRect {
        let layout = window.contentLayoutRect
        let total = root(of: window.contentView ?? NSView()).bounds
        return CGRect(x: total.minX, y: layout.maxY, width: total.width, height: max(0, total.maxY - layout.maxY))
    }

    /// Vrai si le repère est dans la bande de la barre d'outils (à 1 pt près).
    static func isInToolbar(_ view: NSView) -> Bool {
        guard let window = view.window else { return false }
        return toolbarBand(of: window).insetBy(dx: -1, dy: -1).contains(frame(view))
    }

    /// Vrai si le repère est entièrement dans la fenêtre, barre comprise (à 1 pt près).
    static func isInsideWindow(_ view: NSView) -> Bool {
        guard let window = view.window else { return false }
        let bounds = root(of: window.contentView ?? view).bounds
        return bounds.insetBy(dx: -1, dy: -1).contains(frame(view))
    }

    /// Vrai clic (`NSEvent` remis à la fenêtre) au centre du repère, ou au point donné.
    static func click(_ target: NSView, at point: CGPoint? = nil) {
        guard let window = target.window else { return }
        let rect = frame(target)
        let location = point ?? CGPoint(x: rect.midX, y: rect.midY)
        func event(_ type: NSEvent.EventType) -> NSEvent? {
            NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
            )
        }
        guard let down = event(.leftMouseDown), let up = event(.leftMouseUp) else { return }
        // Un contrôle AppKit natif (segmenté de la barre) suit la souris dans une boucle qui lit le relâchement dans la
        // file d'événements : il y est déposé avant l'appui. Une vue SwiftUI ne le lit pas : il lui est remis ensuite.
        NSApp.postEvent(up, atStart: false)
        window.sendEvent(down)
        if let pending = NSApp.nextEvent(matching: .leftMouseUp, until: Date(), inMode: .default, dequeue: true) {
            window.sendEvent(pending)
        }
    }

    // MARK: - Menus natifs de la barre

    struct MenuOption: Equatable {
        var title: String
        var checked: Bool
    }

    /// Le bouton AppKit du `Menu` SwiftUI dont le libellé accessible est `label`.
    static func toolbarPopUp(labeled label: String, in window: NSWindow) -> NSPopUpButton? {
        var all: [NSPopUpButton] = []
        func walk(_ node: NSView) {
            if let popUp = node as? NSPopUpButton { all.append(popUp) }
            node.subviews.forEach(walk)
        }
        window.toolbar?.items.compactMap(\.view).forEach(walk)
        return all.first { popUp in
            [popUp.title, popUp.accessibilityLabel() ?? "", popUp.accessibilityTitle() ?? "", popUp.toolTip ?? ""]
                .contains(label)
        }
    }

    /// Le bouton de menu d'un élément de barre. Le `NSPopUpButton` d'un `Menu` SwiftUI n'a ni titre ni libellé
    /// propres : l'élément porte le libellé (`NSToolbarItem.label`).
    static func toolbarPopUp(in item: NSToolbarItem) -> NSPopUpButton? {
        func walk(_ node: NSView) -> NSPopUpButton? {
            if let popUp = node as? NSPopUpButton { return popUp }
            for subview in node.subviews { if let found = walk(subview) { return found } }
            return nil
        }
        return item.view.flatMap(walk)
    }

    /// Les boutons de menu de la barre, pour un message d'échec lisible.
    static func describeToolbar(of window: NSWindow) -> String {
        var lines: [String] = []
        for item in window.toolbar?.items ?? [] {
            var popUps: [String] = []
            func walk(_ node: NSView) {
                if let popUp = node as? NSPopUpButton {
                    popUps.append("popUp(title: \(popUp.title), ax: \(popUp.accessibilityLabel() ?? "-"), tip: \(popUp.toolTip ?? "-"))")
                }
                node.subviews.forEach(walk)
            }
            if let view = item.view { walk(view) }
            lines.append("\(item.itemIdentifier.rawValue) [label: \(item.label)] \(popUps.joined(separator: " "))")
        }
        return lines.joined(separator: " | ")
    }

    /// Ouvre vraiment le menu, lit ses options (coche du système comprise), choisit éventuellement l'option rendue
    /// par `choose`, puis referme. Une minuterie en mode `eventTracking` agit pendant la boucle modale du menu.
    @discardableResult
    static func openMenu(_ popUp: NSPopUpButton, choose: @escaping ([MenuOption]) -> Int? = { _ in nil }) -> [MenuOption] {
        var seen: [MenuOption] = []
        let timer = Timer(timeInterval: 0.2, repeats: false) { _ in
            MainActor.assumeIsolated {
                guard let menu = popUp.menu else { return }
                let items = menu.items.filter { !$0.isSeparatorItem && !$0.isHidden && !$0.title.isEmpty && $0.title != popUp.title }
                seen = items.map { MenuOption(title: $0.title, checked: $0.state == .on) }
                if let index = choose(seen), let target = menu.items.firstIndex(of: items[index]) {
                    menu.performActionForItem(at: target)
                }
                menu.cancelTracking()
            }
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        RunLoop.main.add(timer, forMode: .default)
        popUp.performClick(nil)
        timer.invalidate()
        return seen
    }

    /// Ouvre, choisit l'option de ce titre, referme. Rend les options vues.
    @discardableResult
    static func choose(_ title: String, in popUp: NSPopUpButton) -> [MenuOption] {
        openMenu(popUp) { options in options.firstIndex { $0.title == title } }
    }
}
