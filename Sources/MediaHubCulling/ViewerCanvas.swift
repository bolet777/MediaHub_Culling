import AppKit
import CullingCore
import CullingMedia
import SwiftUI

/// Surface de dessin de la vue agrandie (slice 009). **Une** vue AppKit dessine l'image et porte le clavier
/// pendant que la vue agrandie est ouverte ; la grille n'est alors plus dans la fenêtre : jamais deux vues
/// porteuses du clavier à la fois.
///
/// Pas de `NSScrollView` : un défilement système ajoute ses propres marges, rebonds et agrandissements ; ici le
/// déplacement est **calculé** (`ViewerGeometry`) et l'image n'est dessinée qu'à une origine alignée sur la grille
/// des pixels physiques, à zoom 1 sans interpolation en mode 100 %.
@MainActor
final class ViewerCanvasView: NSView {
    // Actions livrées au modèle. La garde du clavier est déjà satisfaite quand elles sont appelées.
    var onStep: ((Int) -> Void)?
    var onClose: (() -> Void)?
    var onToggleActual: ((ViewerPoint?) -> Void)?
    var onDecision: ((DecisionAction) -> Void)?
    var onRate: ((PhotoRating?) -> Void)?
    var onZoneChange: ((ViewerZone) -> Void)?
    /// Vue agrandie seule (slice 033) : enregistre le zoom après calcul de l'origine dans la vue.
    var onCommitDisplayZoom: ((Double) -> Void)?
    /// Slice 010. `C` (marquer ou comparer) ; Tab et Maj + Tab (autre volet) ; clic sur un volet inactif (activer).
    var onCompare: (() -> Void)?
    var onSwitchPane: (() -> Void)?
    var onActivate: (() -> Void)?
    /// Volet actif de la comparaison. **Un volet inactif ne reçoit pas le clavier** et ne se déplace ni ne zoome :
    /// le premier clic l'active, **sans rien faire d'autre** (ni glisser, ni zoom, même en double-clic). La vue
    /// agrandie seule (009) est toujours « active ».
    var isActivePane = true {
        didSet {
            guard isActivePane != oldValue else { return }
            if isActivePane {
                // Le clavier suit tout de suite : pas de fenêtre où une frappe irait à l'ancien volet actif.
                _ = focusCanvas()
            } else {
                dragStart = nil
            }
        }
    }
    /// Dit si la fenêtre est la fenêtre principale de l'application active (remplacé par les tests).
    var windowIsMainAndActive: (NSWindow) -> Bool = { DecisionShortcut.isMainAndActive($0) }
    /// Une photo est sélectionnée (toujours vrai tant que la vue est ouverte ; la garde le vérifie quand même).
    var hasSelection = true
    /// Remplace le facteur d'échelle de la fenêtre (tests : 1, 1,5, 2, 3).
    var scaleOverride: Double?

    private(set) var plan = ViewerPlan(content: .none, recenterToken: 0, aim: ViewerPoint(x: 0.5, y: 0.5))
    /// Origine (coin haut gauche de l'image dans la vue, en points) en mode 100 %.
    private(set) var origin = ViewerPoint(x: 0, y: 0)
    private var appliedToken: Int?
    private var needsRecenter = false
    private var lastFocusToken: Int?
    private var lastZone: ViewerZone?
    private var dragStart: (point: NSPoint, origin: ViewerPoint)?
    /// Après un ⌘ + défilement, avale l'inertie du trackpad pour éviter un pan résiduel.
    private var suppressScrollPanUntilMomentumEnds = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { isActivePane }
    override var isOpaque: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityRole(.image)
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    // MARK: Géométrie

    var scale: Double { scaleOverride ?? Double(window?.backingScaleFactor ?? 2) }

    var zone: ViewerZone { ViewerZone(width: Double(bounds.width), height: Double(bounds.height), scale: scale) }

    /// La vue dessine l'image à zoom 1 exact (pixels physiques), sans interpolation.
    var isDrawingActual: Bool {
        if case .actual = plan.content, plan.displayZoom >= 1 - 1e-9 { return true }
        return false
    }

    private func orientedDimensions() -> (width: Int, height: Int)? {
        switch plan.content {
        case let .fit(_, width, height): return (width, height)
        case let .actual(image): return (image.width, image.height)
        default: return nil
        }
    }

  private func fitZoomForPlan() -> Double? {
        guard let (width, height) = orientedDimensions() else { return nil }
        return ViewerGeometry.fitZoom(imageWidth: width, imageHeight: height, zone: zone)
    }

    /// Taille, en **points**, de ce que la vue dessine. À 100 % : pixels ÷ échelle (6 000 px à `b` = 2 : 3 000 pt).
    var contentSize: ViewerSize? {
        let zone = self.zone
        switch plan.content {
        case .none:
            return nil
        case let .actual(image):
            return ViewerGeometry.displaySizeInPoints(
                imageWidth: image.width, imageHeight: image.height, zoom: plan.displayZoom, scale: zone.scale
            )
        case let .fit(_, width, height):
            return ViewerGeometry.displaySizeInPoints(
                imageWidth: width, imageHeight: height, zoom: plan.displayZoom, scale: zone.scale
            )
        case let .thumbnail(image, _):
            let ratio = min(zone.width / Double(image.width), zone.height / Double(image.height))
            guard ratio.isFinite, ratio > 0 else { return nil }
            return ViewerSize(width: Double(image.width) * ratio, height: Double(image.height) * ratio)
        }
    }

    /// Origine pilotée par l'utilisateur (zoom intermédiaire ou image plus grande que la zone).
    private var tracksInteractiveOrigin: Bool {
        guard let (width, height) = orientedDimensions() else { return false }
        if case .actual = plan.content { return true }
        guard let minZoom = fitZoomForPlan() else { return false }
        return plan.displayZoom > minZoom + 1e-9
            || ViewerGeometry.canPan(imageWidth: width, imageHeight: height, zoom: plan.displayZoom, zone: zone)
    }

    /// Origine **effective** : centrée quand l'image tient, bornée sinon.
    var effectiveOrigin: ViewerPoint {
        guard let size = contentSize else { return ViewerPoint(x: 0, y: 0) }
        let wanted = tracksInteractiveOrigin ? origin : ViewerPoint(x: 0, y: 0)
        return ViewerGeometry.clampedOrigin(
            wanted, imageSize: size, zoneWidth: Double(bounds.width), zoneHeight: Double(bounds.height), scale: scale
        )
    }

    /// L'image affichée dépasse la zone : on peut la déplacer.
    var canPan: Bool {
        guard let (width, height) = orientedDimensions(), let size = contentSize else { return false }
        return ViewerGeometry.canPan(imageWidth: width, imageHeight: height, zoom: plan.displayZoom, zone: zone)
            && (size.width > Double(bounds.width) + 1e-9 || size.height > Double(bounds.height) + 1e-9)
    }

    // MARK: Mise à jour

    func apply(plan newPlan: ViewerPlan, focusToken: Int) {
        let tokenChanged = appliedToken != newPlan.recenterToken
        plan = newPlan
        if tokenChanged {
            appliedToken = newPlan.recenterToken
            needsRecenter = true
        }
        settleOrigin()
        needsDisplay = true
        if lastFocusToken != focusToken {
            lastFocusToken = focusToken
            focusSoon()
        }
    }

    /// Place l'image à 100 % sur le point visé, dès qu'une image à 100 % existe ; sinon la borne.
    private func settleOrigin() {
        guard tracksInteractiveOrigin, let size = contentSize else { return }
        if needsRecenter {
            needsRecenter = false
            origin = ViewerGeometry.origin(
                forAim: plan.aim, imageSize: size, zoneWidth: Double(bounds.width), zoneHeight: Double(bounds.height),
                scale: scale
            )
        } else {
            origin = effectiveOrigin
        }
    }

    // MARK: Focus

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            reportZone()
            focusSoon()
        }
    }

    func focusSoon() {
        DispatchQueue.main.async { [weak self] in _ = self?.focusCanvas() }
    }

    @discardableResult
    func focusCanvas() -> Bool {
        // Un volet inactif n'accepte pas le clavier : lui proposer le focus ferait perdre le focus au volet actif
        // (la fenêtre se prend elle-même quand le nouveau répondeur refuse).
        guard isActivePane, let window else { return false }
        if window.firstResponder === self { return true }
        return window.makeFirstResponder(self)
    }

    var hasFocus: Bool { window?.firstResponder === self }

    // MARK: Disposition

    override func layout() {
        super.layout()
        reportZone()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        reportZone()
        needsDisplay = true
    }

    /// La zone ou l'échelle de l'écran a changé : on garde le point visible au centre (100 %), puis on informe.
    private func reportZone() {
        let newZone = zone
        guard newZone != lastZone else { return }
        if let old = lastZone, tracksInteractiveOrigin, let (width, height) = orientedDimensions(), let size = contentSize {
            // Le point de l'image au centre de l'ancienne zone reste au centre de la nouvelle.
            let oldSize = ViewerGeometry.displaySizeInPoints(
                imageWidth: width, imageHeight: height, zoom: plan.displayZoom, scale: old.scale
            )
            let aim = ViewerGeometry.aimAtCenter(origin: origin, imageSize: oldSize, zoneWidth: old.width, zoneHeight: old.height)
            origin = ViewerGeometry.origin(
                forAim: aim, imageSize: size, zoneWidth: newZone.width, zoneHeight: newZone.height, scale: newZone.scale
            )
        }
        lastZone = newZone
        onZoneChange?(newZone)
        needsDisplay = true
    }

    // MARK: Dessin

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.1, alpha: 1).setFill()
        bounds.fill()
        guard let context = NSGraphicsContext.current?.cgContext, let size = contentSize else { return }
        let origin = effectiveOrigin
        switch plan.content {
        case .none:
            return
        case let .actual(image):
            ViewerDrawing.draw(
                image, in: context, origin: origin, size: size, scale: scale, interpolation: .none, flipped: true,
                canvasHeight: Double(bounds.height)
            )
        case let .fit(image, _, _):
            ViewerDrawing.draw(
                image, in: context, origin: origin, size: size, scale: scale, interpolation: .high, flipped: true,
                canvasHeight: Double(bounds.height)
            )
        case let .thumbnail(image, dimmed):
            ViewerDrawing.draw(
                image, in: context, origin: origin, size: size, scale: scale, interpolation: .high, flipped: true,
                canvasHeight: Double(bounds.height), alpha: dimmed ? 0.4 : 1
            )
        }
    }

    // MARK: Déplacement

    /// Déplace l'image (100 % seulement), bornée aux bords.
    func pan(by dx: Double, _ dy: Double) {
        guard canPan, let size = contentSize else { return }
        origin = ViewerGeometry.clampedOrigin(
            ViewerPoint(x: origin.x + dx, y: origin.y + dy), imageSize: size,
            zoneWidth: Double(bounds.width), zoneHeight: Double(bounds.height), scale: scale
        )
        needsDisplay = true
    }

    override func scrollWheel(with event: NSEvent) {
        guard isActivePane else { return }
        if event.modifierFlags.contains(.command) {
            if onCommitDisplayZoom != nil {
                suppressScrollPanUntilMomentumEnds = true
                performScrollZoom(with: event)
            }
            return
        }
        if suppressScrollPanUntilMomentumEnds {
            if event.momentumPhase == .ended {
                suppressScrollPanUntilMomentumEnds = false
                return
            }
            if event.momentumPhase != [] || event.phase == .changed {
                return
            }
            if event.phase == .began {
                suppressScrollPanUntilMomentumEnds = false
            } else {
                return
            }
        }
        guard canPan else { return }
        let factor = event.hasPreciseScrollingDeltas ? 1.0 : 10.0
        pan(by: Double(event.scrollingDeltaX) * factor, Double(event.scrollingDeltaY) * factor)
    }

    override func magnify(with event: NSEvent) {
        guard isActivePane, onCommitDisplayZoom != nil else { return }
        performMagnification(event.magnification, at: convert(event.locationInWindow, from: nil))
    }

    private func performMagnification(_ magnification: Double, at point: NSPoint) {
        guard let (width, height) = orientedDimensions(), let limits = zoomLimits(width: width, height: height) else { return }
        let anchor = ViewerPoint(x: Double(point.x), y: Double(point.y))
        let previousZoom = plan.displayZoom
        let newZoom = ViewerGeometry.zoomAfterMagnification(
            current: previousZoom, magnification: magnification, limits: limits
        )
        applyZoom(to: newZoom, previousZoom: previousZoom, anchorInZone: anchor, imageWidth: width, imageHeight: height)
    }

    private func performScrollZoom(with event: NSEvent) {
        guard onCommitDisplayZoom != nil, let (width, height) = orientedDimensions(),
              let limits = zoomLimits(width: width, height: height) else { return }
        let point = convert(event.locationInWindow, from: nil)
        let anchor = ViewerPoint(x: Double(point.x), y: Double(point.y))
        let previousZoom = plan.displayZoom
        let factor = event.hasPreciseScrollingDeltas ? 1.0 : 10.0
        let deltaY = Double(event.scrollingDeltaY) * factor
        guard abs(deltaY) > 1e-9 else { return }
        let newZoom = ViewerGeometry.zoomAfterScrollDelta(current: previousZoom, deltaY: deltaY, limits: limits)
        applyZoom(to: newZoom, previousZoom: previousZoom, anchorInZone: anchor, imageWidth: width, imageHeight: height)
    }

    private func zoomLimits(width: Int, height: Int) -> ViewerZoomLimits? {
        guard width > 0, height > 0 else { return nil }
        return ViewerGeometry.zoomLimits(imageWidth: width, imageHeight: height, zone: zone)
    }

    private func applyZoom(
        to newZoom: Double, previousZoom: Double, anchorInZone: ViewerPoint, imageWidth: Int, imageHeight: Int
    ) {
        guard abs(newZoom - previousZoom) > 1e-12 else { return }
        let previousOrigin = effectiveOrigin
        origin = ViewerGeometry.originPreservingAnchor(
            anchorInZone: anchorInZone,
            previousOrigin: previousOrigin,
            previousZoom: previousZoom,
            newZoom: newZoom,
            imageWidth: imageWidth,
            imageHeight: imageHeight,
            zone: zone
        )
        onCommitDisplayZoom?(newZoom)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        // Volet inactif : le clic l'active et ne fait RIEN d'autre (ni glisser, ni zoom, double-clic compris).
        guard isActivePane else {
            dragStart = nil
            onActivate?()
            return
        }
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        if event.clickCount == 2 {
            doubleClick(at: point)
            return
        }
        dragStart = (point, origin)
    }

    override func mouseDragged(with event: NSEvent) {
        guard canPan, let start = dragStart, let size = contentSize else { return }
        let point = convert(event.locationInWindow, from: nil)
        origin = ViewerGeometry.clampedOrigin(
            ViewerPoint(x: start.origin.x + Double(point.x - start.point.x), y: start.origin.y + Double(point.y - start.point.y)),
            imageSize: size, zoneWidth: Double(bounds.width), zoneHeight: Double(bounds.height), scale: scale
        )
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        dragStart = nil
    }

    /// Double-clic : bascule, centrée sur le point cliqué quand une image est dessinée.
    func doubleClick(at point: NSPoint) {
        var aim: ViewerPoint?
        switch plan.content {
        case .actual, .fit:
            if let size = contentSize {
                aim = ViewerGeometry.aim(atZonePoint: ViewerPoint(x: Double(point.x), y: Double(point.y)), origin: effectiveOrigin, imageSize: size)
            }
        default:
            break
        }
        onToggleActual?(aim)
    }

    // MARK: Clavier

    private func environment() -> DecisionShortcut.Environment? {
        guard let window else { return nil }
        return DecisionShortcut.Environment(
            gridIsFirstResponder: window.firstResponder === self,
            windowIsMainAndActive: windowIsMainAndActive(window),
            hasAttachedSheet: window.attachedSheet != nil,
            hasModalPanel: NSApp.modalWindow != nil,
            hasSelection: hasSelection
        )
    }

    override func keyDown(with event: NSEvent) {
        // Un volet inactif n'agit jamais : il ne doit pas non plus laisser passer une frappe encore en route.
        guard isActivePane else { return }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if let move = GridMove(keyCode: event.keyCode), flags.isDisjoint(with: DecisionShortcut.blockingModifiers) {
            if flags.contains(.shift) {
                // Maj + flèche : déplace l'image zoomée de 64 points ; sans effet si elle tient dans la zone.
                let step = ViewerGeometry.keyboardStep
                switch move {
                case .left: pan(by: step, 0)
                case .right: pan(by: -step, 0)
                case .up: pan(by: 0, step)
                case .down: pan(by: 0, -step)
                }
                return
            }
            // ← → : photo précédente ou suivante, répétition permise. ↑ ↓ : sans effet.
            switch move {
            case .left: onStep?(-1)
            case .right: onStep?(1)
            case .up, .down: break
            }
            return
        }
        if let environment = environment() {
            if let key = DecisionShortcut.compareKey(
                keyCode: event.keyCode, characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags,
                isRepeat: event.isARepeat, environment: environment
            ) {
                switch key {
                case .mark:
                    if let onCompare { onCompare(); return }
                case .switchPane:
                    if let onSwitchPane { onSwitchPane(); return }
                }
            }
            if let key = DecisionShortcut.viewerKey(
                keyCode: event.keyCode, characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags,
                isRepeat: event.isARepeat, environment: environment
            ) {
                switch key {
                case .space, .escape: onClose?()
                case .zoom: onToggleActual?(nil)
                }
                return
            }
            if let action = DecisionShortcut.action(
                characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags,
                isRepeat: event.isARepeat, environment: environment
            ) {
                onDecision?(action)
                return
            }
            if let rating = DecisionShortcut.rating(
                characters: event.characters, modifiers: event.modifierFlags,
                isRepeat: event.isARepeat, environment: environment
            ) {
                onRate?(rating.stars)
                return
            }
        }
        super.keyDown(with: event)
    }

    // MARK: Accessibilité

    func setDescription(_ text: String) {
        setAccessibilityLabel(text)
    }
}

/// Pont SwiftUI de la surface de dessin.
struct ViewerCanvas: NSViewRepresentable {
    let plan: ViewerPlan
    let focusToken: Int
    let description: String
    let onStep: (Int) -> Void
    let onClose: () -> Void
    let onToggleActual: (ViewerPoint?) -> Void
    let onDecision: (DecisionAction) -> Void
    var onRate: (PhotoRating?) -> Void = { _ in }
    let onZoneChange: (ViewerZone) -> Void
    /// Slice 033 : vue agrandie seule ; la comparaison ne le passe pas.
    var onCommitDisplayZoom: ((Double) -> Void)?
    /// Slice 010 : tous facultatifs ; la vue agrandie seule n'en passe aucun (sauf `onCompare`).
    var isActive = true
    var onCompare: (() -> Void)?
    var onSwitchPane: (() -> Void)?
    var onActivate: (() -> Void)?

    func makeNSView(context: Context) -> ViewerCanvasView { ViewerCanvasView() }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ViewerCanvasView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 480, height: 320))
    }

    func updateNSView(_ nsView: ViewerCanvasView, context: Context) {
        nsView.onStep = onStep
        nsView.onClose = onClose
        nsView.onToggleActual = onToggleActual
        nsView.onDecision = onDecision
        nsView.onRate = onRate
        nsView.onZoneChange = onZoneChange
        nsView.onCommitDisplayZoom = onCommitDisplayZoom
        nsView.onCompare = onCompare
        nsView.onSwitchPane = onSwitchPane
        nsView.onActivate = onActivate
        nsView.isActivePane = isActive
        nsView.setDescription(description)
        nsView.apply(plan: plan, focusToken: focusToken)
    }
}
