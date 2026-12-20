import AppKit
import CullingMedia
import SwiftUI

/// Slice 096 : largeur du champ de recherche de la barre d'outils. La barre SwiftUI donne à un élément sa largeur
/// idéale, fixe : elle ne sait ni l'élargir ni le rétrécir. Ce relais mesure la mise en page réelle et choisit la
/// largeur : le champ prend la place libre entre le titre (entier) et lui, de `minimum` à `maximum`. Quand la fenêtre
/// rétrécit, il rétrécit d'abord ; à `minimum`, la barre envoie les boutons dans le menu ».
enum ToolbarSearchFieldWidth {
    static let minimum: CGFloat = 220
    static let maximum: CGFloat = 560
    /// Zone du titre que la barre garde avant d'envoyer des boutons dans » (mesures sous macOS 26) : au moins
    /// 160 pt, ou le texte entier plus 13 pt de marge ; puis 4 pt avant le premier élément.
    static let titleAreaMinimum: CGFloat = 160
    static let titleTrailing: CGFloat = 13
    static let itemSpacing: CGFloat = 4
    /// Réserve : le champ ne pousse jamais la barre à sa limite pendant un redimensionnement.
    static let safety: CGFloat = 6

    /// Bord gauche le plus à gauche que le champ peut prendre sans écourter le titre ni chasser un bouton.
    static func fieldStart(titleAreaStart: CGFloat, titleTextEnd: CGFloat) -> CGFloat {
        let area = max(titleAreaMinimum, titleTextEnd - titleAreaStart + titleTrailing)
        return titleAreaStart + area + itemSpacing + safety
    }

    /// Largeur voulue. Le champ est aligné à droite avec les boutons : il s'élargit vers la gauche jusqu'à
    /// `fieldStart`. `hidden` : largeur des éléments passés dans », qui doivent revenir avant qu'il grandisse.
    static func width(current: CGFloat, fieldMinX: CGFloat, fieldStart: CGFloat, hidden: CGFloat) -> CGFloat {
        min(maximum, max(minimum, current + (fieldMinX - fieldStart) - hidden))
    }
}

/// `minSize` et `maxSize` sont dépréciés depuis macOS 12 (contraintes conseillées), mais restent le seul moyen de tenir
/// la taille d'un élément dont SwiftUI héberge la vue. Passer par ce protocole évite l'avertissement à chaque appel.
private protocol ToolbarItemSizing: AnyObject {
    var minSize: NSSize { get set }
    var maxSize: NSSize { get set }
}

extension NSToolbarItem: ToolbarItemSizing {}

/// Posé en fond du champ : son cadre est celui du champ. Ne dessine rien et ne reçoit pas les clics.
struct ToolbarSearchFieldWidthRelay: NSViewRepresentable {
    let onWidth: @MainActor (CGFloat) -> Void

    final class RelayView: NSView {
        var onWidth: (@MainActor (CGFloat) -> Void)?
        private var observers: [NSObjectProtocol] = []
        private var titleObservations: [NSKeyValueObservation] = []
        private var observedTitles = NSHashTable<NSTextField>.weakObjects()
        private var scheduled = false

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            if newWindow == nil, window != nil {
                lastToolbar = toolbar()
                lastToolbarView = toolbarView()
            }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            titleObservations = []
            observedTitles.removeAllObjects()
            guard let window else {
                DispatchQueue.main.async { [weak self] in self?.recoverFromOverflow() }
                return
            }
            // Taille de la fenêtre et plein écran (la barre peut vivre dans une fenêtre à part : toutes les fenêtres
            // sont écoutées), titre et sous-titre ; la barre latérale déplace le titre (`observe`).
            let center = NotificationCenter.default
            lastWindowWidth = window.frame.width
            // Sans file : le bloc part pendant le redimensionnement, avant la mise en page de la barre.
            observers.append(center.addObserver(forName: NSWindow.didResizeNotification, object: nil, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.followShrink()
                    self?.schedule()
                }
            })
            observers.append(center.addObserver(forName: NSWindow.didEndLiveResizeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.schedule() }
            })
            titleObservations = [
                window.observe(\.title) { [weak self] _, _ in MainActor.assumeIsolated { self?.schedule() } },
                window.observe(\.subtitle) { [weak self] _, _ in MainActor.assumeIsolated { self?.schedule() } },
            ]
            schedule()
        }

        override func layout() {
            super.layout()
            schedule()
        }

        deinit { observers.forEach(NotificationCenter.default.removeObserver) }

        private var lastWindowWidth: CGFloat = 0

        /// La fenêtre rétrécit : le champ perd la même largeur tout de suite, avant que la barre se remette en page.
        /// Sinon la barre enverrait un bouton dans » pour un instant, et SwiftUI lui donnerait alors sa taille de
        /// menu (icône et libellé, plus large) : la barre ne le ferait plus revenir.
        private func followShrink() {
            guard let window else { return }
            let width = window.frame.width
            defer { lastWindowWidth = width }
            let delta = width - lastWindowWidth
            let current = frame.width
            guard delta < 0, current > ToolbarSearchFieldWidth.minimum else { return }
            apply(max(ToolbarSearchFieldWidth.minimum, current + delta))
            var node = superview
            while let ancestor = node, !String(describing: type(of: ancestor)).contains("ToolbarItemHostingView") {
                node = ancestor.superview
            }
            node?.layoutSubtreeIfNeeded()
        }

        /// Une mesure par tour de boucle, une fois la mise en page de la barre posée.
        private func schedule() {
            guard !scheduled else { return }
            scheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.scheduled = false
                self.measure()
            }
        }

        private func measure() {
            let trace = GalleryTrace.begin(.toolbarRelayMeasure)
            defer { GalleryTrace.end(trace) }
            guard let window, let frameView = window.contentView?.superview ?? window.contentView else { return }
            let field = convert(bounds, to: nil)
            guard field.width > 0 else { return }
            var titleEnd: CGFloat = 0
            var areaStart = CGFloat.greatestFiniteMagnitude
            Self.titles(in: frameView).forEach { title in
                observe(title)
                let frame = title.convert(title.bounds, to: nil)
                let needed = title.cell?.cellSize.width ?? title.intrinsicContentSize.width
                titleEnd = max(titleEnd, frame.minX + needed)
                areaStart = min(areaStart, Self.titleArea(of: title)?.convert(.zero, to: nil).x ?? frame.minX)
            }
            guard titleEnd > 0 else { return }
            let hiddenItems = hiddenToolbarItems()
            let hidden = hiddenItems.reduce(0) { $0 + Self.barWidth($1) + ToolbarSearchFieldWidth.itemSpacing }
            let start = ToolbarSearchFieldWidth.fieldStart(titleAreaStart: areaStart, titleTextEnd: titleEnd)
            let target = ToolbarSearchFieldWidth.width(current: field.width, fieldMinX: field.minX, fieldStart: start, hidden: hidden)
            if abs(target - field.width) > 0.5 {
                apply(target)
            } else if !hiddenItems.isEmpty {
                restore(hiddenItems, key: [window.frame.width, field.width, titleEnd, areaStart])
            }
        }

        private var restoredKey: [CGFloat]?
        private weak var lastToolbar: NSToolbar?
        private weak var lastToolbarView: NSView?

        /// Un bouton passé dans » prend sa taille de menu (icône et libellé), plus large que dans la barre : la
        /// barre ne le ferait plus revenir, même quand la place est revenue. Il reprend sa taille de barre et la barre
        /// est remise en page, une fois par état (largeur de fenêtre, champ, titre) : sans place, il reste dans ».
        private func restore(_ items: [NSToolbarItem], key: [CGFloat]) {
            guard restoredKey != key else { return }
            restoredKey = key
            Self.keepBarSize(items)
            Self.relayout(toolbarView())
        }

        /// Sur un grand saut (sortie du plein écran), la barre se remet en page avec l'ancienne largeur du champ
        /// avant toute notification, et envoie le champ et les boutons dans » : ce relais quitte alors la fenêtre.
        /// Le champ reprend sa largeur minimale, les boutons leur taille de barre, et la barre est remise en page ;
        /// revenu dans la fenêtre, le relais mesure de nouveau. Rien quand l'élément a quitté la barre (visionneuse).
        private func recoverFromOverflow() {
            guard window == nil, let toolbar = lastToolbar,
                  let item = toolbar.items.first(where: { $0.view.map { self.isDescendant(of: $0) } ?? false }) else { return }
            let visible = Set((toolbar.visibleItems ?? []).map(ObjectIdentifier.init))
            guard !visible.contains(ObjectIdentifier(item)) else { return }
            apply(ToolbarSearchFieldWidth.minimum, to: item)
            Self.keepBarSize(toolbar.items.filter { $0 !== item && $0.view != nil && !visible.contains(ObjectIdentifier($0)) })
            Self.relayout(lastToolbarView)
        }

        /// Donne la largeur au champ et à son élément de barre. SwiftUI règle d'ordinaire la taille de l'élément ;
        /// après une reprise (`recoverFromOverflow`), il ne la suit plus : le relais la tient donc lui-même.
        private func apply(_ width: CGFloat, to item: NSToolbarItem? = nil) {
            onWidth?(width)
            guard let item = item ?? toolbarItem(), let view = item.view else { return }
            let size = NSSize(width: width + max(0, view.frame.width - frame.width), height: view.frame.height)
            Self.fix(item, to: size)
        }

        private static func keepBarSize(_ items: [NSToolbarItem]) {
            for item in items {
                guard let size = item.view?.frame.size, size.width > 0 else { continue }
                fix(item, to: size)
            }
        }

        /// Fixe la taille d'un élément de barre (rien si elle l'est déjà).
        private static func fix(_ item: NSToolbarItem, to size: NSSize) {
            let sized: any ToolbarItemSizing = item
            guard sized.minSize != size || sized.maxSize != size else { return }
            sized.minSize = size
            sized.maxSize = size
        }

        private static func relayout(_ toolbarView: NSView?) {
            toolbarView?.needsLayout = true
            toolbarView?.layoutSubtreeIfNeeded()
        }

        /// La vue de la barre (`…ToolbarView`) qui porte le champ.
        private func toolbarView() -> NSView? {
            var node = superview
            while let current = node, !String(describing: type(of: current)).hasSuffix("ToolbarView") { node = current.superview }
            return node
        }

        /// La zone du titre de la barre (`NSToolbarTitleView`), dont la largeur minimale règle la place du champ.
        private static func titleArea(of title: NSView) -> NSView? {
            var node = title.superview
            while let current = node {
                if String(describing: type(of: current)).hasSuffix("TitleView") { return current }
                node = current.superview
            }
            return nil
        }

        /// Le titre se déplace quand la barre latérale s'ouvre ou se ferme, et s'allonge avec le nom.
        private func observe(_ title: NSTextField) {
            guard !observedTitles.contains(title) else { return }
            observedTitles.add(title)
            title.postsFrameChangedNotifications = true
            observers.append(NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification, object: title, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.schedule() }
            })
        }

        /// La barre qui porte le champ (en plein écran, elle vit dans une fenêtre à part).
        private func toolbar() -> NSToolbar? {
            NSApp.windows.compactMap(\.toolbar).first { toolbar in
                toolbar.items.contains { $0.view.map { self.isDescendant(of: $0) } ?? false }
            }
        }

        /// L'élément de la barre qui porte le champ.
        private func toolbarItem() -> NSToolbarItem? {
            toolbar()?.items.first { $0.view.map { self.isDescendant(of: $0) } ?? false }
        }

        /// Les éléments de la barre passés dans ».
        private func hiddenToolbarItems() -> [NSToolbarItem] {
            guard let toolbar = toolbar() else { return [] }
            let visible = Set((toolbar.visibleItems ?? []).map(ObjectIdentifier.init))
            return toolbar.items.filter { $0.view != nil && !visible.contains(ObjectIdentifier($0)) }
        }

        /// Largeur d'un élément dans la barre : celle de sa dernière place, sinon sa taille propre.
        private static func barWidth(_ item: NSToolbarItem) -> CGFloat {
            guard let view = item.view else { return 0 }
            return view.frame.width > 0 ? view.frame.width : view.fittingSize.width
        }

        /// Titre et sous-titre : les textes fixes de la barre qui ne sont pas dans un élément.
        private static func titles(in root: NSView) -> [NSTextField] {
            var found: [NSTextField] = []
            func walk(_ node: NSView) {
                if let field = node as? NSTextField, !field.isEditable, !field.isHidden, !field.stringValue.isEmpty,
                   isTitle(field) {
                    found.append(field)
                }
                node.subviews.forEach(walk)
            }
            walk(root)
            return found
        }

        private static func isTitle(_ view: NSView) -> Bool {
            var inBar = false
            var node: NSView? = view.superview
            while let current = node {
                let name = String(describing: type(of: current))
                if name.contains("ItemViewer") || name.contains("ToolbarItemHostingView") { return false }
                if name.contains("Toolbar") || name.contains("Titlebar") { inBar = true }
                node = current.superview
            }
            return inBar
        }
    }

    func makeNSView(context: Context) -> RelayView {
        let view = RelayView()
        view.onWidth = onWidth
        return view
    }

    func updateNSView(_ view: RelayView, context: Context) {
        view.onWidth = onWidth
    }
}
