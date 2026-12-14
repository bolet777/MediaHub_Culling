import AppKit
import CullingCore
import CullingMedia
import SwiftUI

/// Grille `NSCollectionView` (docs/02-architecture.md, section 5) : mémoire
/// stable, sélection et clavier. Les vignettes sont demandées pour les
/// cellules affichées seulement, et annulées quand la cellule disparaît.
///
/// Le comportement (focus, flèches, sélection) vit dans `PhotoGridView`, sans
/// SwiftUI, pour pouvoir être testé hors de la fenêtre.
struct PhotoGrid: NSViewRepresentable {
    let photos: [Photo]
    let libraryID: Int64
    let rootURL: URL?
    let thumbnails: ThumbnailLoader
    /// Change chaque fois que la grille doit reprendre le focus clavier.
    let focusToken: Int
    /// Décisions de la bibliothèque affichée ; une photo absente est « Sans décision ».
    let decisions: [Int64: PhotoDecision]
    /// Clé déjà calculée pour chaque photo : -1 à vérifier, 0 sans note, 1 à 5 étoiles.
    /// La cellule ne la recalcule pas.
    var noteKeys: [Int64: Int] = [:]
    /// Sélection complète (ordre d'ajout, principale = dernier). La liaison ne porte que la principale.
    var selection: SelectionState = .empty
    /// Vignettes ou liste. La liste reste cette collection, en une colonne.
    var displayMode: LibraryDisplayMode = .thumbnails
    /// Noms sous l'image en mode vignettes. La liste ignore ce réglage.
    var showThumbnailFileNames: Bool = true
    /// Change quand le sens ou le mode change, pour ramener la photo principale à l'écran.
    var revealToken: Int = 0
    @Binding var selectedID: Int64?
    /// Livre une action de décision au modèle ; la photo concernée est celle
    /// qui est sélectionnée au moment de la frappe.
    let onDecision: (DecisionAction) -> Void
    /// `nil` éteint la note. La cible (une photo ou le groupe) est décidée par le modèle.
    var onRate: (PhotoRating?) -> Void = { _ in }
    /// Espace ou double-clic sur une vignette : ouvrir la vue agrandie (slice 009).
    var onOpenViewer: () -> Void = {}
    /// `C` (slice 010) : marquer la photo sélectionnée ou ouvrir la comparaison, sous la garde des décisions.
    var onCompare: () -> Void = {}
    /// Échap : retirer la marque « à comparer » ; répond `true` s'il y en avait une (sinon Échap ne fait rien ici).
    var onCancelMark: () -> Bool = { false }
    var onSelectionGesture: (SelectionGesture) -> SelectionState = { _ in .empty }
    var onSelectAll: () -> SelectionState = { .empty }
    var onReduceSelection: () -> SelectionState = { .empty }
    var onPhotoDragBegan: (PhotoDrag.Payload) -> Void = { _ in }
    var onPhotoDragFinished: () -> Void = {}
    var undoManager: UndoManager? = nil
    /// Entrées groupées : le badge « DNG + JPG » suit l'identité JPEG, pas une vignette du DNG.
    var coupleIdentities: Set<Int64> = []
    /// Photos actuellement à l'écran, pour lire d'abord leur décision de fichier.
    var onVisiblePhotos: ([Int64]) -> Void = { _ in }
    /// Le libellé visible vient du bridge afin que l'appelant le fournisse via son point d'accès L10n.
    var findSimilarPhotosMenuTitle: () -> String? = { nil }
    /// Menu contextuel : l'identité est celle de la cellule sous le clic droit.
    var onFindSimilarPhotos: (Int64) -> Void = { _ in }

    func makeNSView(context: Context) -> PhotoGridView {
        PhotoGridView()
    }

    /// La grille prend la place proposée ; sa hauteur de contenu ne compte pas.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PhotoGridView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 480, height: 320))
    }

    func updateNSView(_ nsView: PhotoGridView, context: Context) {
        let binding = $selectedID
        nsView.onSelectionChange = { binding.wrappedValue = $0 }
        nsView.onDecision = onDecision
        nsView.onRate = onRate
        nsView.onOpenViewer = onOpenViewer
        nsView.onCompare = onCompare
        nsView.onCancelMark = onCancelMark
        nsView.onSelectionGesture = onSelectionGesture
        nsView.onSelectAll = onSelectAll
        nsView.onReduceSelection = onReduceSelection
        nsView.onPhotoDragBegan = onPhotoDragBegan
        nsView.onPhotoDragFinished = onPhotoDragFinished
        nsView.onVisiblePhotos = onVisiblePhotos
        nsView.findSimilarPhotosMenuTitle = findSimilarPhotosMenuTitle
        nsView.onFindSimilarPhotos = onFindSimilarPhotos
        nsView.collectionView.groupUndoManager = undoManager
        nsView.apply(
            photos: photos, libraryID: libraryID, rootURL: rootURL,
            thumbnails: thumbnails, selectedID: selectedID, selection: selection, focusToken: focusToken,
            decisions: decisions, noteKeys: noteKeys, displayMode: displayMode,
            showThumbnailFileNames: showThumbnailFileNames, revealToken: revealToken,
            coupleIdentities: coupleIdentities
        )
    }
}

// MARK: - Ancre de défilement (slice 055)

enum GridScrollAnchor: Equatable {
    case primaryCentered(itemIndex: Int)
    case topRow(itemIndex: Int, offsetInRow: CGFloat)
}

enum GridScrollRestoration {
    static func capture(
        primaryIndex: Int?,
        photosCount: Int,
        visibleRect: NSRect,
        layout: NSCollectionViewLayout?,
        visibleIndexPaths: [IndexPath]
    ) -> GridScrollAnchor? {
        guard let layout, photosCount > 0 else { return nil }
        if let primaryIndex, primaryIndex < photosCount {
            if let frame = layout.layoutAttributesForItem(at: IndexPath(item: primaryIndex, section: 0))?.frame,
               visibleRect.intersects(frame) {
                return .primaryCentered(itemIndex: primaryIndex)
            }
        }
        let visible = visibleIndexPaths.filter { $0.item < photosCount }
        guard let top = visible.min(by: { lhs, rhs in
            let lf = layout.layoutAttributesForItem(at: lhs)?.frame ?? .zero
            let rf = layout.layoutAttributesForItem(at: rhs)?.frame ?? .zero
            if lf.minY != rf.minY { return lf.minY < rf.minY }
            return lhs.item < rhs.item
        }),
              let frame = layout.layoutAttributesForItem(at: top)?.frame
        else { return nil }
        return .topRow(itemIndex: top.item, offsetInRow: visibleRect.minY - frame.minY)
    }

    static func targetOriginY(
        anchor: GridScrollAnchor,
        layout: NSCollectionViewLayout?,
        visibleHeight: CGFloat,
        contentHeight: CGFloat,
        itemFrame: (Int) -> NSRect?
    ) -> CGFloat? {
        guard layout != nil else { return nil }
        let maxY = max(0, contentHeight - visibleHeight)
        func clamp(_ raw: CGFloat) -> CGFloat { min(max(0, raw), maxY) }
        func frame(at index: Int) -> NSRect? { itemFrame(index) }
        switch anchor {
        case let .primaryCentered(itemIndex):
            guard let rect = frame(at: itemIndex) else { return nil }
            return clamp(rect.midY - visibleHeight / 2)
        case let .topRow(itemIndex, offsetInRow):
            guard let rect = frame(at: itemIndex) else { return nil }
            return clamp(rect.minY + offsetInRow)
        }
    }
}

enum GridMove {
    case left, right, up, down

    init?(keyCode: UInt16) {
        switch keyCode {
        case 123: self = .left
        case 124: self = .right
        case 125: self = .down
        case 126: self = .up
        default: return nil
        }
    }
}

enum GridMetrics {
    static let spacing: CGFloat = 14
    static let inset: CGFloat = 24
    static let targetWidth: CGFloat = 190
    /// Nom de fichier sous l'image, serré contre la bande de note. Même hauteur
    /// de bande pour les étoiles et pour « À vérifier ».
    static let fileNameHeight: CGFloat = 14
    static let fileNameGap: CGFloat = 0
    static let noteBandHeight: CGFloat = 18
    static let noteBandGap: CGFloat = 4

    static func columns(forWidth width: CGFloat) -> Int {
        let available = max(width - 2 * inset, targetWidth)
        return max(1, Int(floor((available + spacing) / (targetWidth + spacing))))
    }

    /// Effet réel du réglage « noms sous les vignettes » sur la disposition courante.
    static func layoutShowsFileNames(mode: LibraryDisplayMode, preference: Bool) -> Bool {
        mode == .thumbnails && preference
    }

    static func itemSize(forWidth width: CGFloat, showsFileNames: Bool = true) -> NSSize {
        let available = max(width - 2 * inset, targetWidth)
        let columns = CGFloat(self.columns(forWidth: width))
        let side = floor((available - (columns - 1) * spacing) / columns)
        let image = floor(side * 0.75)
        let nameBlock = showsFileNames ? fileNameHeight + fileNameGap : 0
        return NSSize(
            width: side,
            height: image + noteBandGap + nameBlock + noteBandHeight
        )
    }

    /// Hauteur d'une rangée (cellule + espacement vertical) pour les tolérances d'ancrage.
    static func rowStride(
        forWidth width: CGFloat, displayMode: LibraryDisplayMode, showsFileNames: Bool = true
    ) -> CGFloat {
        let cell = displayMode == .list
            ? PhotoListItem.rowHeight
            : itemSize(forWidth: width, showsFileNames: showsFileNames).height
        return cell + spacing
    }

    static func estimatedItemFrame(
        itemIndex: Int, width: CGFloat, displayMode: LibraryDisplayMode, columns: Int,
        showsFileNames: Bool = true
    ) -> NSRect {
        let topInset: CGFloat = 4
        if displayMode == .list {
            let line = PhotoListItem.rowHeight
            return NSRect(
                x: inset, y: topInset + CGFloat(itemIndex) * line,
                width: max(120, width - inset * 2), height: line
            )
        }
        let cols = max(1, columns)
        let size = itemSize(forWidth: width, showsFileNames: showsFileNames)
        let row = itemIndex / cols
        let col = itemIndex % cols
        let x = inset + CGFloat(col) * (size.width + spacing)
        let y = topInset + CGFloat(row) * (size.height + spacing)
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// Indice de la cellule atteinte par une flèche. Sans sélection, toute
    /// flèche choisit la première photo.
    static func target(from current: Int?, move: GridMove, count: Int, columns: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let current, current >= 0, current < count else { return 0 }
        switch move {
        case .left: return max(0, current - 1)
        case .right: return min(count - 1, current + 1)
        case .up: return current - columns >= 0 ? current - columns : current
        case .down:
            if current + columns <= count - 1 { return current + columns }
            // Dernière ligne partielle : on descend sur la dernière photo.
            return current / columns < (count - 1) / columns ? count - 1 : current
        }
    }
}

/// `NSCollectionView` qui traite les flèches elle-même : le comportement ne
/// dépend ni d'une sélection préalable, ni de la version de macOS. Elle traite
/// aussi les raccourcis de décision, mais seulement quand elle est le premier
/// répondeur : une zone de saisie reçoit donc sa frappe, jamais la grille
/// (`contracts/decisions-photo.md`).
final class GridCollectionView: NSCollectionView, NSUserInterfaceValidations {
    var onMove: ((GridMove) -> Void)?
    var onDecision: ((DecisionAction) -> Void)?
    var onRate: ((PhotoRating?) -> Void)?
    /// Clic sur une étoile de vignette : l'identifiant est celui de la cellule, le rang va de 1 à 5.
    var onThumbnailStar: ((Int64, Int) -> Void)?
    /// Espace ou double-clic sur une vignette, **sous la garde des décisions** (slice 009).
    var onOpenViewer: (() -> Void)?
    /// Slice 010 : `C` et Échap (avec une marque), sous la même garde que les décisions. Tab n'est **jamais** pris
    /// par la grille : la navigation normale dans les contrôles reste intacte.
    var onCompare: (() -> Void)?
    var onCancelMark: (() -> Bool)?
    var onSelectionGesture: ((SelectionGesture) -> Void)?
    var makeDragOffer: ((Int64) -> PhotoDrag.Payload?)?
    var onPhotoDragBegan: ((PhotoDrag.Payload) -> Void)?
    var onPhotoDragFinished: (() -> Void)?
    var onSelectAll: (() -> Void)?
    var onReduceSelection: (() -> Void)?
    var findSimilarPhotosMenuTitle: () -> String? = { nil }
    var onFindSimilarPhotos: ((Int64) -> Void)?
    var usesModelSelection = false
    var currentSelection: () -> SelectionState = { .empty }
    var photoIDAt: (IndexPath) -> Int64? = { _ in nil }
    /// Annulation du modèle. `nil` : le gestionnaire de la fenêtre (tests sans groupe).
    var groupUndoManager: UndoManager?
    /// Dit si la fenêtre est la fenêtre principale de l'application active.
    /// Les tests le remplacent : ils ne rendent pas l'application active.
    var windowIsMainAndActive: (NSWindow) -> Bool = { DecisionShortcut.isMainAndActive($0) }

    override var acceptsFirstResponder: Bool { true }

    /// Le menu Édition interroge le premier répondeur, pas `NSWindow.undoManager`.
    /// Un champ de saisie a son propre gestionnaire : ⌘Z n'annule pas le groupe.
    override var undoManager: UndoManager? { groupUndoManager ?? super.undoManager }

    /// Construit le menu depuis la cellule atteinte et enferme son identité dans
    /// l'élément de menu. La sélection peut changer ensuite sans changer la cible.
    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        guard let path = indexPathForItem(at: point),
              let photoID = photoIDAt(path),
              let title = findSimilarPhotosMenuTitle(),
              !title.isEmpty
        else { return nil }
        let menu = NSMenu()
        let item = NSMenuItem(
            title: title, action: #selector(findSimilarPhotosFromContextMenu(_:)), keyEquivalent: ""
        )
        item.target = self
        item.representedObject = NSNumber(value: photoID)
        menu.addItem(item)
        return menu
    }

    @objc private func findSimilarPhotosFromContextMenu(_ sender: NSMenuItem) {
        guard let photoID = (sender.representedObject as? NSNumber)?.int64Value else { return }
        onFindSimilarPhotos?(photoID)
    }

    /// ⌘A arrive ici avant le menu quand la grille est le premier répondeur.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard selectsAll(event) else { return super.performKeyEquivalent(with: event) }
        onSelectAll?()
        return true
    }

    /// Édition › Tout sélectionner, et le même sélecteur quand le menu livre l'action.
    /// Un champ de texte n'est pas concerné : il reçoit l'action lui-même.
    override func selectAll(_ sender: Any?) {
        guard menuSelectAllIsAllowed else { return }
        onSelectAll?()
    }

    func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(NSResponder.selectAll(_:)) { return menuSelectAllIsAllowed }
        return true
    }

    override func keyDown(with event: NSEvent) {
        if let move = GridMove(keyCode: event.keyCode),
           event.modifierFlags.isDisjoint(with: DecisionShortcut.blockingModifiers) {
            onMove?(move)
        } else if let action = decisionAction(for: event) {
            onDecision?(action)
        } else if let rating = ratingAction(for: event) {
            onRate?(rating.stars)
        } else if opensViewer(event) {
            onOpenViewer?()
        } else if handleCompareKey(event) {
            // prise : marque posée, retirée ou comparaison ouverte
        } else if reducesSelection(event) {
            onReduceSelection?()
        } else if selectsAll(event) {
            onSelectAll?()
        } else {
            super.keyDown(with: event)
        }
    }

    /// La commande du menu est adressée à la grille. Pendant que le menu est ouvert, le premier
    /// répondeur peut être la fenêtre : la commande reste valable. Un champ de texte la refuse.
    private var menuSelectAllIsAllowed: Bool {
        guard let window else { return false }
        if let responder = window.firstResponder {
            if isTextInput(responder) { return false }
            if responder !== self, responder !== window { return false }
        }
        let environment = DecisionShortcut.Environment(
            gridIsFirstResponder: true,
            windowIsMainAndActive: windowIsMainAndActive(window),
            hasAttachedSheet: window.attachedSheet != nil,
            hasModalPanel: NSApp.modalWindow != nil,
            hasSelection: !selectionIndexPaths.isEmpty
        )
        return DecisionShortcut.selectAllKey(
            keyCode: 0, characters: "a", modifiers: .command, isRepeat: false, environment: environment
        )
    }

    private func isTextInput(_ responder: NSResponder) -> Bool {
        responder is NSText || responder is NSTextField
    }

    private func selectsAll(_ event: NSEvent) -> Bool {
        guard let environment = guardEnvironment(gridIsFirstResponder: window?.firstResponder === self) else { return false }
        return DecisionShortcut.selectAllKey(
            keyCode: event.keyCode, characters: event.charactersIgnoringModifiers,
            modifiers: event.modifierFlags, isRepeat: event.isARepeat, environment: environment
        )
    }

    /// Échap sans marque, et seulement s'il reste plusieurs photos. Sinon la touche n'est pas prise.
    private func reducesSelection(_ event: NSEvent) -> Bool {
        guard currentSelection().count >= 2,
              let environment = guardEnvironment(gridIsFirstResponder: window?.firstResponder === self),
              DecisionShortcut.viewerKey(
                keyCode: event.keyCode, characters: event.charactersIgnoringModifiers,
                modifiers: event.modifierFlags, isRepeat: event.isARepeat, environment: environment
              ) == .escape
        else { return false }
        return true
    }

    private func guardEnvironment(gridIsFirstResponder: Bool) -> DecisionShortcut.Environment? {
        guard let window else { return nil }
        return DecisionShortcut.Environment(
            gridIsFirstResponder: gridIsFirstResponder,
            windowIsMainAndActive: windowIsMainAndActive(window),
            hasAttachedSheet: window.attachedSheet != nil,
            hasModalPanel: NSApp.modalWindow != nil,
            hasSelection: !selectionIndexPaths.isEmpty
        )
    }

    /// `C` (marquer ou comparer) ou Échap avec une marque (l'annuler), sous la garde des décisions. Répond `true`
    /// si la frappe a été prise ; Échap sans marque n'est pas prise (il garde son comportement habituel).
    private func handleCompareKey(_ event: NSEvent) -> Bool {
        guard let window,
              let environment = guardEnvironment(gridIsFirstResponder: window.firstResponder === self) else { return false }
        if let key = DecisionShortcut.compareKey(
            keyCode: event.keyCode, characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags,
            isRepeat: event.isARepeat, environment: environment
        ), key == .mark, let onCompare {
            onCompare()
            return true
        }
        if let onCancelMark,
           DecisionShortcut.viewerKey(
               keyCode: event.keyCode, characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags,
               isRepeat: event.isARepeat, environment: environment
           ) == .escape {
            // Lu à la frappe, jamais d'une copie : une marque posée à l'instant est annulée par Échap tout de suite.
            return onCancelMark()
        }
        return false
    }

    /// Espace ouvre la vue agrandie, sous la même garde que les décisions. Échap et Z ne font rien ici.
    private func opensViewer(_ event: NSEvent) -> Bool {
        guard let window, let environment = guardEnvironment(gridIsFirstResponder: window.firstResponder === self) else {
            return false
        }
        return DecisionShortcut.viewerKey(
            keyCode: event.keyCode, characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags,
            isRepeat: event.isARepeat, environment: environment
        ) == .space
    }

    /// Double-clic : le premier clic a déjà sélectionné la vignette (et le clic donne le focus à la grille, donc
    /// « premier répondeur » vaut vrai). Même garde que les décisions pour le reste.
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if event.clickCount == 1,
           let path = indexPathForItem(at: point),
           let id = photoIDAt(path),
           let item = item(at: path) as? PhotoItem,
           let rank = item.starRank(at: convert(point, to: item.view)) {
            onThumbnailStar?(id, rank)
            return
        }
        guard usesModelSelection else {
            super.mouseDown(with: event)
            guard event.clickCount == 2 else { return }
            openViewerAfterDoubleClick(at: convert(event.locationInWindow, from: nil))
            return
        }
        window?.makeFirstResponder(self)
        let command = event.modifierFlags.contains(.command)
        let shift = event.modifierFlags.contains(.shift)
        if let path = indexPathForItem(at: point), let id = photoIDAt(path) {
            // ⌘ et ⇧ restent des gestes de sélection : ils ne démarrent pas un glissement.
            // Un clic sans déplacement non plus : la sélection change comme avant.
            if event.clickCount == 1, !command, !shift, trackPhotoDrag(from: event, photoID: id) {
                return
            }
            let gesture: SelectionGesture
            if command, shift { gesture = .commandShift(id) }
            else if command { gesture = .command(id) }
            else if shift { gesture = .shift(id) }
            else { gesture = .click(id) }
            onSelectionGesture?(gesture)
            if event.clickCount >= 2, !command, !shift {
                openViewerAfterDoubleClick(at: point)
            }
        } else {
            onSelectionGesture?(.emptyArea(commandOrShiftHeld: command || shift))
        }
    }

    /// `true` si un glissement a commencé. Le clic simple n'est alors pas rejoué :
    /// la sélection a déjà été ajustée par l'offre de glissement.
    private func trackPhotoDrag(from event: NSEvent, photoID: Int64) -> Bool {
        guard let window, shouldTrackDrag(in: window) else { return false }
        let origin = event.locationInWindow
        let mask: NSEvent.EventTypeMask = [.leftMouseDragged, .leftMouseUp]
        // Bouton réellement enfoncé : on attend le mouvement. Sinon (essai qui a déjà posté
        // le glissement) on ne bloque pas au-delà d'un court délai.
        let until: Date = NSEvent.pressedMouseButtons != 0
            ? .distantFuture
            : Date().addingTimeInterval(0.2)
        while let next = window.nextEvent(matching: mask, until: until, inMode: .eventTracking, dequeue: true)
            ?? window.nextEvent(matching: mask, until: until, inMode: .default, dequeue: true) {
            switch next.type {
            case .leftMouseUp:
                return false
            case .leftMouseDragged:
                let dx = next.locationInWindow.x - origin.x
                let dy = next.locationInWindow.y - origin.y
                if hypot(dx, dy) >= PhotoDrag.movementThreshold {
                    return startPhotoDrag(photoID: photoID, event: event, window: window)
                }
            default:
                break
            }
        }
        return false
    }

    private func shouldTrackDrag(in window: NSWindow) -> Bool {
        if NSEvent.pressedMouseButtons != 0 { return true }
        let dragged: NSEvent.EventTypeMask = [.leftMouseDragged]
        if window.nextEvent(matching: dragged, until: Date(), inMode: .eventTracking, dequeue: false) != nil {
            return true
        }
        return window.nextEvent(matching: dragged, until: Date(), inMode: .default, dequeue: false) != nil
    }

    private func startPhotoDrag(photoID: Int64, event: NSEvent, window: NSWindow) -> Bool {
        guard let payload = makeDragOffer?(photoID) else { return false }
        onPhotoDragBegan?(payload)
        guard NSEvent.pressedMouseButtons != 0 else {
            // Essai sans bouton physique : la session AppKit ne démarre pas. On retire les événements
            // déjà postés pour qu'ils ne deviennent pas un second clic.
            drainQueuedMouse(in: window)
            return true
        }
        let image = PhotoDragImage.make(count: payload.count)
        let writer = PhotoDragWriter(count: payload.count)
        let item = NSDraggingItem(pasteboardWriter: writer)
        var origin = convert(event.locationInWindow, from: nil)
        origin.x -= image.size.width / 2
        origin.y -= image.size.height / 2
        item.setDraggingFrame(NSRect(origin: origin, size: image.size), contents: image)
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.draggingFormation = .none
        return true
    }

    private func drainQueuedMouse(in window: NSWindow) {
        let mask: NSEvent.EventTypeMask = [.leftMouseUp, .leftMouseDragged]
        while true {
            let next = window.nextEvent(matching: mask, until: Date(), inMode: .eventTracking, dequeue: true)
                ?? window.nextEvent(matching: mask, until: Date(), inMode: .default, dequeue: true)
            if next == nil { return }
        }
    }

    func openViewerAfterDoubleClick(at point: NSPoint) {
        guard indexPathForItem(at: point) != nil,
              let environment = guardEnvironment(gridIsFirstResponder: true),
              DecisionShortcut.isAllowed(modifiers: [], isRepeat: false, environment: environment)
        else { return }
        onOpenViewer?()
    }

    /// L'action de décision que cette frappe déclenche, ou `nil` si elle n'en
    /// déclenche aucune (touche étrangère, ou garde du contrat non satisfaite).
    private func decisionAction(for event: NSEvent) -> DecisionAction? {
        guard let window else { return nil }
        let environment = DecisionShortcut.Environment(
            gridIsFirstResponder: window.firstResponder === self,
            windowIsMainAndActive: windowIsMainAndActive(window),
            hasAttachedSheet: window.attachedSheet != nil,
            hasModalPanel: NSApp.modalWindow != nil,
            hasSelection: !selectionIndexPaths.isEmpty
        )
        return DecisionShortcut.action(
            characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags,
            isRepeat: event.isARepeat, environment: environment
        )
    }

    /// Note à partir du caractère produit (`event.characters`), pas de la touche
    /// physique. `&` ou `é` ne notent pas. La garde est celle des décisions.
    /// Le modèle choisit ensuite une photo ou le groupe.
    private func ratingAction(for event: NSEvent) -> RatingKey? {
        guard let window else { return nil }
        let environment = DecisionShortcut.Environment(
            gridIsFirstResponder: window.firstResponder === self,
            windowIsMainAndActive: windowIsMainAndActive(window),
            hasAttachedSheet: window.attachedSheet != nil,
            hasModalPanel: NSApp.modalWindow != nil,
            hasSelection: !selectionIndexPaths.isEmpty
        )
        return DecisionShortcut.rating(
            characters: event.characters, modifiers: event.modifierFlags,
            isRepeat: event.isARepeat, environment: environment
        )
    }
}

extension GridCollectionView {
    override func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        // Ajout d'appartenances, seulement dans cette application. Aucun fichier ne sort.
        context == .withinApplication ? .copy : []
    }

    override func draggingSession(
        _ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation
    ) {
        // L'écriture, s'il y en a une, a déjà eu lieu au dépôt. Ici on retire seulement l'état de glissement.
        onPhotoDragFinished?()
    }
}

@MainActor
final class PhotoGridView: NSScrollView, NSCollectionViewDataSource, NSCollectionViewDelegateFlowLayout {
    let collectionView = GridCollectionView()
    /// Appelé de façon synchrone à chaque changement de sélection voulu par la
    /// personne (clic ou flèche), jamais pour un changement appliqué par le modèle.
    var onSelectionChange: ((Int64?) -> Void)?
    /// Raccourci de décision reçu par la grille (la garde est déjà satisfaite).
    var onDecision: ((DecisionAction) -> Void)?
    var onRate: ((PhotoRating?) -> Void)?
    /// Espace ou double-clic : le modèle ouvre la vue agrandie sur la sélection.
    var onOpenViewer: (() -> Void)? {
        get { collectionView.onOpenViewer }
        set { collectionView.onOpenViewer = newValue }
    }
    var onCompare: (() -> Void)? {
        get { collectionView.onCompare }
        set { collectionView.onCompare = newValue }
    }
    var onCancelMark: (() -> Bool)? {
        get { collectionView.onCancelMark }
        set { collectionView.onCancelMark = newValue }
    }
    var onSelectionGesture: ((SelectionGesture) -> SelectionState)? {
        didSet { collectionView.usesModelSelection = onSelectionGesture != nil }
    }
    var onSelectAll: (() -> SelectionState)?
    var onReduceSelection: (() -> SelectionState)?
    var onPhotoDragBegan: ((PhotoDrag.Payload) -> Void)?
    var onPhotoDragFinished: (() -> Void)?
    var onVisiblePhotos: (([Int64]) -> Void)?
    var findSimilarPhotosMenuTitle: () -> String? {
        get { collectionView.findSimilarPhotosMenuTitle }
        set { collectionView.findSimilarPhotosMenuTitle = newValue }
    }
    var onFindSimilarPhotos: ((Int64) -> Void)? {
        get { collectionView.onFindSimilarPhotos }
        set { collectionView.onFindSimilarPhotos = newValue }
    }
    private var appliedState = SelectionState.empty
    private var primaryID: Int64?

    private(set) var photos: [Photo] = []
    private var libraryID: Int64?
    private var rootURL: URL?
    private var thumbnails: ThumbnailLoader?
    private var lastFocusToken: Int?
    private var isApplying = false
    /// Décisions affichées, par identifiant de photo (absent : « Sans décision »).
    private(set) var decisions: [Int64: PhotoDecision] = [:]
    /// Clés de note déjà calculées. Absente : « Sans note », comme la clé 0.
    private(set) var noteKeys: [Int64: Int] = [:]
    private(set) var coupleIdentities: Set<Int64> = []
    private var displayMode: LibraryDisplayMode = .thumbnails
    private var showThumbnailFileNames = true
    private var lastRevealToken = 0
    private var scrollAnchor: GridScrollAnchor?
    private var lastLayoutWidth: CGFloat?
    private var lastLayoutColumns: Int?
    private var lastLayoutShowsFileNames: Bool?
    private var isRestoringWidthAnchor = false
    private var needsWidthAnchorRestore = false
    /// Évite d'écraser l'ancre quand AppKit reclamp le scroll pendant un changement de largeur.
    private var suppressScrollAnchorCapture = false
    /// Ancre figée au début d'un changement de largeur (avant le reclamp AppKit).
    private var widthRestoreAnchor: GridScrollAnchor?
    /// Dernière ancre capturée hors transition de largeur (source de restauration).
    private var lastStableScrollAnchor: GridScrollAnchor?
    /// Vrai si le dernier `reflect` a fait défiler une nouvelle photo principale.
    private var lastReflectRevealedPrimary = false

    /// Une grille n'impose aucune taille à SwiftUI : elle remplit la place donnée.
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let layout = GridFlowLayout()
        layout.minimumInteritemSpacing = GridMetrics.spacing
        layout.minimumLineSpacing = GridMetrics.spacing
        layout.sectionInset = NSEdgeInsets(
            top: 4, left: GridMetrics.inset, bottom: 24, right: GridMetrics.inset
        )
        collectionView.collectionViewLayout = layout
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = true
        collectionView.allowsEmptySelection = true
        collectionView.backgroundColors = [.clear]
        collectionView.register(PhotoItem.self, forItemWithIdentifier: PhotoItem.identifier)
        collectionView.register(PhotoListItem.self, forItemWithIdentifier: PhotoListItem.identifier)
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.onMove = { [weak self] in self?.moveSelection($0) }
        collectionView.onDecision = { [weak self] in self?.onDecision?($0) }
        collectionView.onRate = { [weak self] in self?.onRate?($0) }
        collectionView.onThumbnailStar = { [weak self] id, rank in self?.applyStarClick(photoID: id, rank: rank) }
        collectionView.currentSelection = { [weak self] in self?.appliedState ?? .empty }
        collectionView.photoIDAt = { [weak self] path in
            guard let self, path.item < self.photos.count else { return nil }
            return self.photos[path.item].id
        }
        collectionView.onSelectAll = { [weak self] in
            guard let self, let state = self.onSelectAll?() else { return }
            self.reflect(state, reveal: false)
        }
        collectionView.onReduceSelection = { [weak self] in
            guard let self, let state = self.onReduceSelection?() else { return }
            self.reflect(state, reveal: false)
        }
        collectionView.onSelectionGesture = { [weak self] gesture in
            guard let self, let state = self.onSelectionGesture?(gesture) else { return }
            self.reflect(state, reveal: false)
        }
        collectionView.makeDragOffer = { [weak self] id in self?.makeDragOffer(for: id) }
        collectionView.onPhotoDragBegan = { [weak self] payload in self?.onPhotoDragBegan?(payload) }
        collectionView.onPhotoDragFinished = { [weak self] in self?.onPhotoDragFinished?() }
        documentView = collectionView
        hasVerticalScroller = true
        drawsBackground = false
        borderType = .noBorder
        scrollerStyle = .overlay
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    // MARK: Focus

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // À l'ouverture, ou quand la grille apparaît (premières photos trouvées).
        if window != nil { focusSoon() }
    }

    /// Reprend le focus clavier au prochain tour de boucle, une fois la mise à
    /// jour de vue en cours terminée.
    func focusSoon() {
        DispatchQueue.main.async { [weak self] in self?.focusGrid() }
    }

    @discardableResult
    func focusGrid() -> Bool {
        guard let window else { return false }
        if window.firstResponder === collectionView { return true }
        return window.makeFirstResponder(collectionView)
    }

    var hasFocus: Bool { window?.firstResponder === collectionView }

    // MARK: Données

    func apply(
        photos newPhotos: [Photo], libraryID newLibraryID: Int64, rootURL newRoot: URL?,
        thumbnails newThumbnails: ThumbnailLoader, selectedID: Int64?,
        selection: SelectionState? = nil, focusToken: Int,
        decisions newDecisions: [Int64: PhotoDecision] = [:],
        noteKeys newNoteKeys: [Int64: Int] = [:],
        displayMode newMode: LibraryDisplayMode = .thumbnails,
        showThumbnailFileNames newShowsNames: Bool = true,
        revealToken: Int = 0,
        coupleIdentities newCouples: Set<Int64> = []
    ) {
        isApplying = true
        defer { isApplying = false }
        thumbnails = newThumbnails
        let rootChanged = rootURL != newRoot
        rootURL = newRoot
        let oldMode = displayMode
        let oldShowsNames = showThumbnailFileNames
        let modeChanged = oldMode != newMode
        displayMode = newMode
        showThumbnailFileNames = newShowsNames
        let namesLayoutEffectChanged = GridMetrics.layoutShowsFileNames(mode: oldMode, preference: oldShowsNames)
            != GridMetrics.layoutShowsFileNames(mode: newMode, preference: newShowsNames)
        if namesLayoutEffectChanged, !needsWidthAnchorRestore {
            widthRestoreAnchor = currentScrollAnchor() ?? scrollAnchor ?? lastStableScrollAnchor
            needsWidthAnchorRestore = true
            suppressScrollAnchorCapture = true
        }
        // Avant tout rechargement : une cellule configurée ici lit déjà les
        // décisions et la bande à jour.
        let previousDecisions = decisions
        let previousNotes = noteKeys
        decisions = newDecisions
        noteKeys = newNoteKeys
        coupleIdentities = newCouples

        if libraryID != newLibraryID || modeChanged {
            libraryID = newLibraryID
            photos = newPhotos
            collectionView.reloadData()
        } else {
            let reloaded = photos != newPhotos && update(to: newPhotos)
            // L'accès au dossier vient de s'ouvrir ou de se fermer : les
            // cellules doivent refaire leur demande de vignette.
            if rootChanged, !reloaded { collectionView.reloadData() }
            if namesLayoutEffectChanged, !reloaded {
                collectionView.collectionViewLayout?.invalidateLayout()
                refreshVisibleThumbnailNameVisibility()
            }
            refreshDecisionBadges(from: previousDecisions)
            refreshNoteBands(from: previousNotes)
        }
        reflect(selection ?? SelectionState.single(selectedID), reveal: true)
        if lastRevealToken != revealToken {
            lastRevealToken = revealToken
            revealCurrentPrimary()
        }

        if lastFocusToken != focusToken {
            lastFocusToken = focusToken
            focusSoon()
        }
        reportVisiblePhotos()
        let pendingWidthRestore = needsWidthAnchorRestore || widthLayoutDiffersFromLastStabilized
        if lastReflectRevealedPrimary, let idx = primaryItemIndex {
            let centered = GridScrollAnchor.primaryCentered(itemIndex: idx)
            scrollAnchor = centered
            lastStableScrollAnchor = centered
            // La largeur a déjà changé dans ce même passage : la photo qui vient d'être choisie prime.
            if pendingWidthRestore { widthRestoreAnchor = centered }
            lastReflectRevealedPrimary = false
        } else if !pendingWidthRestore {
            // Ne pas écraser l'ancre pendant un recalcul de largeur : les cadres
            // sont déjà à la nouvelle colonne mais le défilement est encore l'ancien.
            captureScrollAnchor()
        }
        if pendingWidthRestore, widthRestoreAnchor != nil || scrollAnchor != nil {
            finishWidthRestore()
        } else {
            abandonWidthTransitionIfNothingToRestore()
        }
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        reportVisiblePhotos()
        captureScrollAnchor()
    }

    private func reportVisiblePhotos() {
        let ids = collectionView.indexPathsForVisibleItems()
            .sorted { $0.item < $1.item }
            .prefix(400)
            .compactMap { index -> Int64? in
                guard photos.indices.contains(index.item) else { return nil }
                return photos[index.item].id
            }
        onVisiblePhotos?(Array(ids))
    }

    /// Met à jour la pastille des seules cellules affichées dont la décision a
    /// changé. Aucune cellule n'est rechargée : ni vignette ni sélection ne
    /// bougent. Les cellules hors écran liront la décision quand elles seront
    /// configurées.
    private func refreshDecisionBadges(from previous: [Int64: PhotoDecision]) {
        guard previous != decisions else { return }
        var changedIDs = Set(decisions.keys).union(previous.keys)
        changedIDs = changedIDs.filter { previous[$0] != decisions[$0] }
        for id in changedIDs {
            guard let index = photos.firstIndex(where: { $0.id == id }),
                  let item = collectionView.item(at: IndexPath(item: index, section: 0)) as? GridPhotoCell
            else { continue }
            item.updateDecision(decisions[id])
        }
    }

    /// Même principe que la pastille : seules les cellules visibles dont la clé
    /// a changé sont repeintes. Aucune vignette n'est rechargée.
    private func refreshNoteBands(from previous: [Int64: Int]) {
        guard previous != noteKeys else { return }
        let ids = Set(noteKeys.keys).union(previous.keys)
        for id in ids where (previous[id] ?? 0) != (noteKeys[id] ?? 0) {
            guard let index = photos.firstIndex(where: { $0.id == id }),
                  let item = collectionView.item(at: IndexPath(item: index, section: 0)) as? GridPhotoCell
            else { continue }
            item.updateNote(noteKeys[id] ?? 0)
        }
    }

    /// Au-delà de ce nombre de cellules à retirer ou à insérer, on recharge toute la grille plutôt que de les
    /// traiter une à une (slice 012 ; point de départ, à régler par la mesure M-A).
    static let maximumIndividualCellChanges = 2_000

    /// Met la grille à jour d'après `GridUpdatePlan` : les cellules conservées ne clignotent pas pendant que la
    /// découverte ajoute des photos ; un changement d'ordre ou trop important recharge tout. Renvoie `true` si la
    /// grille a été **entièrement rechargée** (ce qui efface la sélection d'`NSCollectionView` ; `apply` la repose).
    @discardableResult
    private func update(to newPhotos: [Photo]) -> Bool {
        let plan = GridUpdatePlan.make(old: photos, new: newPhotos, maximumIndividual: Self.maximumIndividualCellChanges)
        switch plan {
        case .unchanged:
            photos = newPhotos
            return false
        case .reload:
            photos = newPhotos
            collectionView.reloadData()
            return true
        case let .cells(removals, insertions, reloads):
            if !removals.isEmpty || !insertions.isEmpty {
                let removedPaths = Set(removals.map { IndexPath(item: $0, section: 0) })
                let insertedPaths = Set(insertions.map { IndexPath(item: $0, section: 0) })
                collectionView.performBatchUpdates {
                    photos = newPhotos
                    collectionView.deleteItems(at: removedPaths)
                    collectionView.insertItems(at: insertedPaths)
                }
            } else {
                photos = newPhotos
            }
            // Même identifiant, état différent (illisible, indisponible, revenue).
            if !reloads.isEmpty { collectionView.reloadItems(at: Set(reloads.map { IndexPath(item: $0, section: 0) })) }
            return false
        }
    }

    // MARK: Sélection

    /// Photos emportées si l'on glisse celle d'identifiant `photoID`. Une photo non sélectionnée
    /// devient la seule sélection. Une photo déjà sélectionnée laisse la sélection en place.
    func makeDragOffer(for photoID: Int64) -> PhotoDrag.Payload? {
        guard let libraryID else { return nil }
        let displayed = photos.map(\.id)
        guard let payload = PhotoDrag.payload(
            dragging: photoID, libraryID: libraryID, selection: appliedState, displayed: displayed
        ) else { return nil }
        let next = PhotoDrag.selectionAfterStart(dragging: photoID, selection: appliedState, displayed: displayed)
        if next != appliedState, let state = onSelectionGesture?(.click(photoID)) {
            reflect(state, reveal: false)
        }
        return payload
    }

    var selectedID: Int64? {
        if collectionView.usesModelSelection { return primaryID }
        let path = collectionView.selectionIndexPaths.min { $0.item < $1.item }
        return path.flatMap { $0.item < photos.count ? photos[$0.item].id : nil }
    }

    /// Dernière photo principale reçue : seul un changement de photo, pas un
    /// décalage d'indice dû à l'arrivée de photos, fait défiler la grille.
    private var appliedSelectionID: Int64?

    /// Reflète l'état du modèle. `reveal` ne défile que si la principale a changé.
    private func reflect(_ state: SelectionState, reveal: Bool) {
        isApplying = true
        defer { isApplying = false }
        appliedState = state
        primaryID = state.primary
        let ids = Set(state.order)
        var target = Set<IndexPath>()
        for (index, photo) in photos.enumerated() where ids.contains(photo.id) {
            target.insert(IndexPath(item: index, section: 0))
        }
        let primaryChanged = state.primary != appliedSelectionID
        appliedSelectionID = state.primary
        if collectionView.selectionIndexPaths != target {
            collectionView.selectionIndexPaths = target
        }
        refreshSelectionChrome()
        guard reveal, primaryChanged, let id = state.primary,
              let index = photos.firstIndex(where: { $0.id == id }) else {
            lastReflectRevealedPrimary = false
            return
        }
        let path = IndexPath(item: index, section: 0)
        if isLaidOut {
            scrollIntoView(path)
            lastReflectRevealedPrimary = true
        } else {
            pendingReveal = path
            lastReflectRevealedPrimary = true
        }
    }

    /// Cellule à rendre visible dès que la grille a une largeur (slice 009 : retour de la vue agrandie).
    private var pendingReveal: IndexPath?

    /// La grille a une taille (largeur de la collection et hauteur de la zone visible) : défiler a un effet.
    private var isLaidOut: Bool { collectionView.bounds.width > 0 && contentView.bounds.height > 0 }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        // La première mise à la taille (largeur nulle, aucune disposition stabilisée) n'est pas une transition :
        // rien à ancrer, et le gel de la capture ne se lèverait jamais.
        let widthChanging = abs(oldSize.width - bounds.width) > 0.5 && oldSize.width > 0 && lastLayoutWidth != nil
        if widthChanging {
            // Une transition déjà en cours garde son ancre. Sinon, on la lit maintenant, sur la disposition
            // d'avant le changement : l'ancre mémorisée peut être périmée (un clic pose la photo principale
            // par `reflect(reveal: false)` avant que SwiftUI ne rappelle `apply()` ni ne change la largeur).
            if !needsWidthAnchorRestore {
                widthRestoreAnchor = currentScrollAnchor() ?? scrollAnchor ?? lastStableScrollAnchor
            }
            needsWidthAnchorRestore = true
            suppressScrollAnchorCapture = true
        }
        super.resizeSubviews(withOldSize: oldSize)
    }

    override func layout() {
        super.layout()
        if let path = pendingReveal, isLaidOut {
            pendingReveal = nil
            prepareCollectionContentHeight()
            collectionView.layoutSubtreeIfNeeded()
            scrollIntoView(path)
            captureScrollAnchor()
            recordStabilizedLayout()
            return
        }
        if isLaidOut, !isRestoringWidthAnchor,
           (widthRestoreAnchor != nil || scrollAnchor != nil), widthLayoutDiffersFromLastStabilized {
            finishWidthRestore()
            return
        }
        if lastLayoutWidth == nil {
            recordStabilizedLayout()
            if scrollAnchor == nil { captureScrollAnchor() }
        }
        abandonWidthTransitionIfNothingToRestore()
    }

    /// Une transition de largeur sans ancre exploitable ne doit jamais laisser la capture gelée.
    private func abandonWidthTransitionIfNothingToRestore() {
        guard needsWidthAnchorRestore || suppressScrollAnchorCapture,
              widthRestoreAnchor == nil, scrollAnchor == nil, !isRestoringWidthAnchor, isLaidOut
        else { return }
        needsWidthAnchorRestore = false
        suppressScrollAnchorCapture = false
        recordStabilizedLayout()
        captureScrollAnchor()
    }

    private var widthLayoutDiffersFromLastStabilized: Bool {
        guard let lastLayoutWidth else { return false }
        let namesChanged = lastLayoutShowsFileNames.map { $0 != layoutShowsFileNames } ?? false
        return abs(lastLayoutWidth - layoutWidth) > 0.5
            || lastLayoutColumns != layoutColumnCount
            || namesChanged
    }

    private var layoutWidth: CGFloat {
        let width = bounds.width
        return width > 0 ? width : collectionView.bounds.width
    }

    private var layoutColumnCount: Int {
        displayMode == .list ? 1 : GridMetrics.columns(forWidth: layoutWidth)
    }

    private var layoutShowsFileNames: Bool {
        GridMetrics.layoutShowsFileNames(mode: displayMode, preference: showThumbnailFileNames)
    }

    /// Exposé pour les tests (slice 055).
    var scrollAnchorForTests: GridScrollAnchor? { scrollAnchor }

    /// Un seul épilogue, que la restauration parte de `layout()` ou de `apply()`.
    private func finishWidthRestore() {
        guard !isRestoringWidthAnchor else { return }
        performWidthAnchorRestore()
        recordStabilizedLayout()
        widthRestoreAnchor = nil
        suppressScrollAnchorCapture = false
        needsWidthAnchorRestore = false
        captureScrollAnchor()
    }

    private func performWidthAnchorRestore() {
        isRestoringWidthAnchor = true
        defer { isRestoringWidthAnchor = false }
        syncCollectionWidthToClip()
        collectionView.collectionViewLayout?.invalidateLayout()
        collectionView.layoutSubtreeIfNeeded()
        prepareCollectionContentHeight()
        collectionView.layoutSubtreeIfNeeded()
        applyScrollAnchorRestoration()
    }

    private func syncCollectionWidthToClip() {
        let clipWidth = contentView.bounds.width
        guard clipWidth > 0 else { return }
        if abs(collectionView.frame.width - clipWidth) > 0.5 {
            collectionView.setFrameSize(NSSize(width: clipWidth, height: collectionView.frame.height))
        }
    }

    private func prepareCollectionContentHeight() {
        guard let layout = collectionView.collectionViewLayout else { return }
        let contentHeight = documentContentHeight(layout: layout)
        let width = max(contentView.bounds.width, collectionView.frame.width)
        let height = max(collectionView.frame.height, contentHeight)
        if abs(collectionView.frame.width - width) > 0.5 || collectionView.frame.height < contentHeight {
            collectionView.setFrameSize(NSSize(width: width, height: height))
        }
    }

    private func recordStabilizedLayout() {
        lastLayoutWidth = layoutWidth
        lastLayoutShowsFileNames = layoutShowsFileNames
        lastLayoutColumns = layoutColumnCount
    }

    private var primaryItemIndex: Int? {
        primaryID.flatMap { id in photos.firstIndex { $0.id == id } }
    }

    /// Ancre lue sur la disposition et le défilement actuels (nil si la grille n'a pas encore de taille).
    private func currentScrollAnchor() -> GridScrollAnchor? {
        guard isLaidOut else { return nil }
        return GridScrollRestoration.capture(
            primaryIndex: primaryItemIndex,
            photosCount: photos.count,
            visibleRect: collectionView.visibleRect,
            layout: collectionView.collectionViewLayout,
            visibleIndexPaths: visibleIndexPathsFromLayout()
        )
    }

    /// Cellules dont le cadre touche la zone visible, d'après la disposition : `indexPathsForVisibleItems`
    /// peut retarder d'un passage de mise en page juste après un défilement ou un changement de largeur.
    private func visibleIndexPathsFromLayout() -> [IndexPath] {
        let rect = collectionView.visibleRect
        guard let layout = collectionView.collectionViewLayout else { return [] }
        return layout.layoutAttributesForElements(in: rect).compactMap { $0.indexPath }
    }

    private func captureScrollAnchor() {
        guard !isRestoringWidthAnchor, !suppressScrollAnchorCapture, isLaidOut else { return }
        let captured = currentScrollAnchor()
        scrollAnchor = captured
        if let captured { lastStableScrollAnchor = captured }
    }

    /// Hauteur du document : taille rapportée par la disposition, estimation par rangées,
    /// et bas de la dernière cellule quand elle est déjà matérialisée.
    private func documentContentHeight(layout: NSCollectionViewLayout) -> CGFloat {
        let reported = layout.collectionViewContentSize.height
        guard !photos.isEmpty else { return reported }
        let columns = max(1, layoutColumnCount)
        let rows = (photos.count + columns - 1) / columns
        let rowStride = GridMetrics.rowStride(
            forWidth: layoutWidth, displayMode: displayMode, showsFileNames: layoutShowsFileNames
        )
        let estimate = CGFloat(rows) * rowStride + 28
        guard let last = photos.indices.last,
              let frame = layout.layoutAttributesForItem(at: IndexPath(item: last, section: 0))?.frame
        else { return max(reported, estimate) }
        return max(reported, max(estimate, frame.maxY + 24))
    }

    private func itemFrameForAnchor(at index: Int) -> NSRect? {
        guard photos.indices.contains(index) else { return nil }
        let path = IndexPath(item: index, section: 0)
        if let layout = collectionView.collectionViewLayout,
           let frame = layout.layoutAttributesForItem(at: path)?.frame,
           frame.height > 0 {
            if displayMode == .list { return frame }
            let estimated = GridMetrics.estimatedItemFrame(
                itemIndex: index, width: layoutWidth, displayMode: displayMode, columns: layoutColumnCount,
                showsFileNames: layoutShowsFileNames
            )
            if abs(frame.minY - estimated.minY) <= GridMetrics.rowStride(
                forWidth: layoutWidth, displayMode: displayMode, showsFileNames: layoutShowsFileNames
            ) {
                return frame
            }
        }
        return GridMetrics.estimatedItemFrame(
            itemIndex: index, width: layoutWidth, displayMode: displayMode, columns: layoutColumnCount,
            showsFileNames: layoutShowsFileNames
        )
    }

    private func applyScrollAnchorRestoration() {
        guard let anchor = widthRestoreAnchor ?? scrollAnchor,
              let layout = collectionView.collectionViewLayout
        else { return }
        prepareCollectionContentHeight()
        collectionView.layoutSubtreeIfNeeded()
        let visibleHeight = collectionView.visibleRect.height
        var contentHeight = documentContentHeight(layout: layout)
        let frameAt: (Int) -> NSRect? = { [unowned self] index in self.itemFrameForAnchor(at: index) }
        switch anchor {
        case .primaryCentered(let idx), .topRow(let idx, _):
            if let frame = frameAt(idx) {
                contentHeight = max(contentHeight, frame.maxY + 24)
            }
        }
        if collectionView.frame.height < contentHeight {
            collectionView.setFrameSize(NSSize(width: collectionView.frame.width, height: contentHeight))
        }
        let maxOriginY = max(0, contentHeight - visibleHeight)
        func clampOrigin(_ y: CGFloat) -> CGFloat { min(max(0, y), maxOriginY) }
        guard let targetY = GridScrollRestoration.targetOriginY(
            anchor: anchor,
            layout: layout,
            visibleHeight: visibleHeight,
            contentHeight: contentHeight,
            itemFrame: frameAt
        ) else { return }
        let clampedY = clampOrigin(targetY)
        if case .primaryCentered(let itemIndex) = anchor, let frame = frameAt(itemIndex) {
            collectionView.scrollToVisible(frame)
        }
        var origin = contentView.bounds.origin
        origin.y = clampedY
        contentView.bounds.origin = origin
        reflectScrolledClipView(contentView)
    }

    /// Fait défiler le minimum nécessaire pour que la cellule soit entièrement
    /// visible, avec un peu d'air. Sert aux flèches comme à la sélection posée
    /// par le modèle. `scrollToItems(.nearestVerticalEdge)` ne faisait défiler
    /// la grille ni aux flèches ni vers une cellule éloignée dans la fenêtre
    /// d'essai (`GridScrollTests`) ; le défilement de la vue agit à coup sûr.
    private func scrollIntoView(_ path: IndexPath) {
        guard let frame = collectionView.collectionViewLayout?.layoutAttributesForItem(at: path)?.frame else { return }
        collectionView.scrollToVisible(frame.insetBy(dx: 0, dy: -GridMetrics.spacing))
    }

    private func revealCurrentPrimary() {
        guard let id = primaryID, let index = photos.firstIndex(where: { $0.id == id }) else { return }
        let path = IndexPath(item: index, section: 0)
        if isLaidOut {
            collectionView.layoutSubtreeIfNeeded()
            scrollIntoView(path)
        } else {
            pendingReveal = path
        }
    }

    private var columns: Int {
        displayMode == .list ? 1 : GridMetrics.columns(forWidth: collectionView.bounds.width)
    }

    func moveSelection(_ move: GridMove) {
        let current = primaryID.flatMap { id in photos.firstIndex { $0.id == id } }
            ?? collectionView.selectionIndexPaths.min { $0.item < $1.item }?.item
        guard let index = GridMetrics.target(
            from: current, move: move, count: photos.count, columns: columns
        ) else { return }
        let path = IndexPath(item: index, section: 0)
        if collectionView.usesModelSelection {
            _ = collectionView.onSelectionGesture?(.click(photos[index].id))
        } else if current != index || collectionView.selectionIndexPaths.isEmpty {
            collectionView.selectionIndexPaths = [path]
            publishSelection()
        }
        scrollIntoView(path)
    }

    private func selectionRole(for id: Int64) -> SelectionRole {
        if id == appliedState.primary { return .primary }
        if appliedState.order.contains(id) { return .selected }
        return .none
    }

    private func refreshSelectionChrome() {
        let grouped = appliedState.count >= 2
        for (index, photo) in photos.enumerated() {
            guard let item = collectionView.item(at: IndexPath(item: index, section: 0)) as? GridPhotoCell else { continue }
            item.setSelectionRole(selectionRole(for: photo.id), grouped: grouped)
        }
    }

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        publishSelection()
    }

    func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) {
        publishSelection()
    }

    /// Une étoile de la cellule. La photo cliquée hors sélection devient la sélection, puis
    /// `onRate` note cette sélection : une photo, ou tout le groupe s'il y en a plusieurs.
    /// Recliquer l'étoile 1 n'éteint la note que si la cible affiche déjà 1.
    private func applyStarClick(photoID: Int64, rank: Int) {
        if !selectionContains(photoID) {
            if collectionView.usesModelSelection {
                collectionView.onSelectionGesture?(.click(photoID))
            } else if let index = photos.firstIndex(where: { $0.id == photoID }) {
                let path = IndexPath(item: index, section: 0)
                collectionView.selectionIndexPaths = [path]
                publishSelection()
            }
        }
        onRate?(ThumbnailStarClick.value(clicked: rank, current: sharedStarNote()))
    }

    private func selectionContains(_ photoID: Int64) -> Bool {
        if collectionView.usesModelSelection { return appliedState.ids.contains(photoID) }
        return collectionView.selectionIndexPaths.contains { path in
            path.item < photos.count && photos[path.item].id == photoID
        }
    }

    /// Note commune des photos sélectionnées encore affichées. Nil si elles ne portent pas toutes la même.
    private func sharedStarNote() -> Int? {
        let ids: [Int64]
        if collectionView.usesModelSelection {
            ids = SelectionRules.target(appliedState, displayed: photos.map(\.id))
        } else {
            ids = collectionView.selectionIndexPaths.map(\.item).sorted().compactMap { item in
                item < photos.count ? photos[item].id : nil
            }
        }
        guard let first = ids.first else { return nil }
        let key = noteKeys[first] ?? 0
        guard (0 ... 5).contains(key), ids.allSatisfy({ (noteKeys[$0] ?? 0) == key }) else { return nil }
        return key
    }

    /// Synchrone : le modèle reflète toujours la sélection la plus récente.
    /// Une publication différée laissait une mise à jour de vue ancienne
    /// annuler une flèche pressée entre-temps.
    private func publishSelection() {
        guard !isApplying, !collectionView.usesModelSelection else { return }
        onSelectionChange?(selectedID)
    }

    // MARK: Source de données

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        photos.count
    }

    func collectionView(
        _ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath
    ) -> NSCollectionViewItem {
        let identifier = displayMode == .list ? PhotoListItem.identifier : PhotoItem.identifier
        let item = collectionView.makeItem(withIdentifier: identifier, for: indexPath)
        guard let cell = item as? GridPhotoCell, indexPath.item < photos.count, let libraryID else { return item }
        let photo = photos[indexPath.item]
        cell.configure(
            photo: photo, libraryID: libraryID, rootURL: rootURL, thumbnails: thumbnails,
            decision: decisions[photo.id], noteKey: noteKeys[photo.id] ?? 0,
            role: selectionRole(for: photo.id), grouped: appliedState.count >= 2
        )
        cell.setCoupleBadge(coupleIdentities.contains(photo.id))
        (cell as? PhotoItem)?.syncFileNameVisibility(showThumbnailFileNames)
        cell.onStarClick = { [weak self] rank in
            self?.applyStarClick(photoID: photo.id, rank: rank)
        }
        return item
    }

    func collectionView(
        _ collectionView: NSCollectionView, willDisplay item: NSCollectionViewItem,
        forRepresentedObjectAt indexPath: IndexPath
    ) {
        if let cell = item as? GridPhotoCell {
            cell.startLoading()
            if indexPath.item < photos.count {
                cell.setSelectionRole(selectionRole(for: photos[indexPath.item].id), grouped: appliedState.count >= 2)
            }
        }
    }

    func collectionView(
        _ collectionView: NSCollectionView, didEndDisplaying item: NSCollectionViewItem,
        forRepresentedObjectAt indexPath: IndexPath
    ) {
        (item as? GridPhotoCell)?.cancelLoading()
    }

    func collectionView(
        _ collectionView: NSCollectionView, layout collectionViewLayout: NSCollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> NSSize {
        if displayMode == .list {
            let width = max(120, collectionView.bounds.width - GridMetrics.inset * 2)
            return NSSize(width: width, height: PhotoListItem.rowHeight)
        }
        return GridMetrics.itemSize(
            forWidth: collectionView.bounds.width, showsFileNames: layoutShowsFileNames
        )
    }

    private func refreshVisibleThumbnailNameVisibility() {
        for path in collectionView.indexPathsForVisibleItems() {
            (collectionView.item(at: path) as? PhotoItem)?.syncFileNameVisibility(showThumbnailFileNames)
        }
    }

    func collectionView(
        _ collectionView: NSCollectionView, pasteboardWriterForItemAt indexPath: IndexPath
    ) -> (any NSPasteboardWriting)? {
        nil
    }
}

enum SelectionRole {
    case none, primary, selected
}

/// Recalcule la taille des cellules quand la fenêtre change de largeur.
final class GridFlowLayout: NSCollectionViewFlowLayout {
    override func shouldInvalidateLayout(forBoundsChange newBounds: NSRect) -> Bool {
        newBounds.width != collectionView?.bounds.width || super.shouldInvalidateLayout(forBoundsChange: newBounds)
    }
}

// MARK: - Cellule

/// Vignette et ligne de liste : même demande de miniature, même sélection, même annulation hors écran.
protocol GridPhotoCell: NSCollectionViewItem {
    var onStarClick: ((Int) -> Void)? { get set }
    var thumbnailRequest: ThumbnailRequest? { get }
    func configure(
        photo: Photo, libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader?,
        decision: PhotoDecision?, noteKey: Int, role: SelectionRole, grouped: Bool
    )
    func setSelectionRole(_ role: SelectionRole, grouped: Bool)
    func updateDecision(_ decision: PhotoDecision?)
    func updateNote(_ key: Int)
    func setCoupleBadge(_ visible: Bool)
    func startLoading()
    func cancelLoading()
}

final class PhotoItem: NSCollectionViewItem, GridPhotoCell {
    static let identifier = NSUserInterfaceItemIdentifier("PhotoItem")

    private let tile = TileView()
    private let caption = FileNameLabel()
    private let band = NoteBandView()
    private let mark = DecisionMarkView()
    private var photo: Photo?
    private var canDecode = false
    private var request: ThumbnailRequest?
    private var thumbnails: ThumbnailLoader?
    private var loadTask: Task<Void, Never>?
    private var role: SelectionRole = .none
    private var grouped = false
    private var coupleBadge = false

    override func loadView() {
        view = NoteCellView(tile: tile, caption: caption, band: band, mark: mark)
    }

    override var isSelected: Bool {
        didSet { applyChrome() }
    }

    /// Nombre de fois où la cellule a été configurée (rechargée) et où sa
    /// pastille a changé. Lus par les tests : changer une décision ne doit
    /// toucher que la pastille de sa propre cellule.
    private(set) var configurationCount = 0
    private(set) var decisionUpdateCount = 0
    private(set) var noteUpdateCount = 0

    /// Pastille actuellement montrée par la cellule, ou `nil` si elle n'en montre pas.
    var decisionIndicator: DecisionIndicator? { mark.indicator }
    var noteBand: NoteBand { band.shown }
    var onStarClick: ((Int) -> Void)? {
        get { band.onStar }
        set { band.onStar = newValue }
    }
    var fileNameText: String { caption.stringValue }
    var thumbnailRequest: ThumbnailRequest? { request }
    /// Cadre de l'image dans la cellule. Le nom puis la bande sont en dessous, sans intersection.
    var imageFrame: NSRect { tile.frame }
    var fileNameFrame: NSRect { caption.frame }
    var noteFrame: NSRect { band.frame }

    /// Rang 1 à 5 si `point` (coordonnées de la cellule) tombe sur une étoile affichée.
    func starRank(at point: NSPoint) -> Int? {
        band.starRank(at: band.convert(point, from: view))
    }

    func starFrameInCell(rank: Int) -> NSRect? {
        guard let frame = band.starFrame(rank: rank) else { return nil }
        return view.convert(frame, from: band)
    }

    func syncFileNameVisibility(_ visible: Bool) {
        (view as? NoteCellView)?.showsFileNames = visible
    }

    func decisionBadgeFrameInCell() -> NSRect? {
        mark.isHidden ? nil : mark.frame
    }

    func configure(
        photo: Photo, libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader?,
        decision: PhotoDecision? = nil, noteKey: Int = 0,
        role: SelectionRole = .none, grouped: Bool = false
    ) {
        cancelLoading()
        configurationCount += 1
        self.photo = photo
        self.thumbnails = thumbnails
        canDecode = rootURL != nil && photo.state == .present
        let file = (rootURL ?? URL(fileURLWithPath: "/")).appendingPathComponent(photo.relativePath)
        request = ThumbnailRequest(
            libraryId: libraryID, relativePath: photo.relativePath, byteSize: photo.byteSize,
            modifiedAt: photo.modifiedAt, fileURL: file
        )
        tile.configure(state: photo.state, toolTip: photo.relativePath)
        caption.stringValue = photo.fileName
        view.toolTip = photo.relativePath
        view.alphaValue = photo.state == .unavailable ? 0.55 : 1
        mark.setDecision(decision)
        band.show(NoteBand(key: noteKey))
        self.role = role
        self.grouped = grouped
        applyChrome()
        if let request, let cached = thumbnails?.memoryImage(for: request) {
            tile.setImage(cached.cgImage)
        } else {
            tile.setImage(nil)
        }
        applyDecisionPresentation()
        announce()
    }

    func setSelectionRole(_ role: SelectionRole, grouped: Bool) {
        self.role = role
        self.grouped = grouped
        applyChrome()
        announce()
    }

    func setCoupleBadge(_ visible: Bool) {
        coupleBadge = visible
        tile.setCoupleBadge(visible: visible)
        announce()
    }

    private func applyChrome() {
        tile.applyChrome(
            selected: isSelected, role: role, grouped: grouped, fileName: photo?.fileName ?? ""
        )
    }

    /// Change l'icône de décision, sans toucher à la vignette ni à la sélection.
    func updateDecision(_ decision: PhotoDecision?) {
        guard mark.decision != decision else { return }
        decisionUpdateCount += 1
        mark.setDecision(decision)
        applyDecisionPresentation()
        announce()
    }

    /// Change la bande, sans recharger la vignette ni la sélection.
    func updateNote(_ key: Int) {
        let next = NoteBand(key: key)
        guard band.shown != next else { return }
        noteUpdateCount += 1
        band.show(next)
    }

    func startLoading() {
        guard loadTask == nil, let photo, let request, let thumbnails, !tile.hasImage else { return }
        switch photo.state {
        case .unreadable:
            return
        case .present, .unavailable:
            let allowDecoding = canDecode
            let photoID = photo.id
            loadTask = Task { [weak self] in
                let image = await thumbnails.load(request, allowDecoding: allowDecoding)
                guard !Task.isCancelled, let self, self.photo?.id == photoID else { return }
                if let image {
                    self.tile.setImage(image.cgImage)
                } else if photo.state == .present {
                    self.tile.markUndecodable()
                }
                self.applyDecisionPresentation()
                self.loadTask = nil
            }
        }
    }

    func cancelLoading() {
        loadTask?.cancel()
        loadTask = nil
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        cancelLoading()
        photo = nil
        request = nil
        role = .none
        grouped = false
        tile.resetPresentationChrome()
        tile.setImage(nil)
        caption.stringValue = ""
        onStarClick = nil
        band.show(.stars(0))
        mark.setDecision(nil)
        view.alphaValue = 1
        view.toolTip = nil
        view.setAccessibilityLabel(nil)
    }

    private func applyDecisionPresentation() {
        let state = photo?.state ?? .present
        tile.setPhotoVeil(
            opacity: DecisionMarkStyle.photoVeilOpacity(
                decision: mark.decision, state: state, hasImage: tile.hasImage
            )
        )
        tile.setRejectCross(visible: DecisionMarkStyle.showsRejectCross(decision: mark.decision))
    }

    private func announce() {
        guard let photo else { return }
        let note = band.shown.accessibilityLabel
        var parts = [photo.fileName]
        if coupleBadge { parts.append(CoreModelL10n.capturePair(.badge)) }
        parts.append(contentsOf: [
            note,
            DecisionMarkStyle.decisionText(mark.decision),
            DecisionMarkStyle.selectionText(isSelected: isSelected, role: role, grouped: grouped),
        ])
        view.setAccessibilityElement(true)
        view.setAccessibilityLabel(parts.joined(separator: ", "))
        caption.setAccessibilityElement(false)
        band.setAccessibilityElement(false)
        mark.setAccessibilityElement(false)
    }

    /// Lecture des tests (voile, cadre).
    var photoVeilOpacityForTesting: CGFloat { tile.photoVeilOpacityForTesting }
    var selectionBorderWidthForTesting: CGFloat { tile.selectionBorderWidthForTesting }

    func applyThumbnailForTesting(_ image: CGImage?) {
        tile.setImage(image)
        applyDecisionPresentation()
    }
}

/// Ce que dit la pastille d'une vignette : son symbole et son libellé
/// d'accessibilité (la couleur n'est qu'un renfort).
struct DecisionIndicator: Equatable {
    var symbol: String
    var accessibilityLabel: String
}

/// Image au-dessus, nom de fichier, puis bande de note. Ni le nom ni la bande ne couvrent la photo.
/// Le nom et les étoiles partent du bord gauche de la photo. L'icône de décision reste au bord droit.
final class NoteCellView: NSView {
    let tile: TileView
    let caption: FileNameLabel
    let band: NoteBandView
    let mark: DecisionMarkView
    /// Présentation seule : le nom reste dans le libellé accessible de la vignette.
    var showsFileNames = true {
        didSet { guard oldValue != showsFileNames else { return }; needsLayout = true }
    }

    init(tile: TileView, caption: FileNameLabel, band: NoteBandView, mark: DecisionMarkView) {
        self.tile = tile
        self.caption = caption
        self.band = band
        self.mark = mark
        super.init(frame: .zero)
        addSubview(tile)
        addSubview(caption)
        addSubview(band)
        addSubview(mark)
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func layout() {
        super.layout()
        let bandHeight = GridMetrics.noteBandHeight
        let nameHeight = showsFileNames ? GridMetrics.fileNameHeight : 0
        let nameGap = showsFileNames ? GridMetrics.fileNameGap : 0
        let imageGap = GridMetrics.noteBandGap
        let belowImage = bandHeight + nameGap + nameHeight + imageGap
        let imageHeight = max(0, bounds.height - belowImage)
        band.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bandHeight)
        caption.isHidden = !showsFileNames
        if showsFileNames {
            caption.frame = NSRect(
                x: 0, y: bandHeight + nameGap, width: bounds.width, height: nameHeight
            )
        } else {
            caption.frame = .zero
        }
        tile.frame = NSRect(x: 0, y: belowImage, width: bounds.width, height: imageHeight)
        // Collé au bord droit de la photo, centré verticalement dans la bande.
        let side = DecisionMarkView.side
        mark.frame = NSRect(
            x: bounds.width - side, y: (bandHeight - side) / 2, width: side, height: side
        )
    }
}

/// Nom de fichier, une ligne alignée sur le bord gauche de la photo.
/// Tronqué au milieu pour garder l'extension. Les clics traversent : la cellule sélectionne.
final class FileNameLabel: NSTextField {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        cell = FlushLabelCell(textCell: "")
        isEditable = false
        isSelectable = false
        isBezeled = false
        drawsBackground = false
        font = .systemFont(ofSize: 11, weight: .regular)
        textColor = Theme.nsTextSecondary
        alignment = .left
        maximumNumberOfLines = 1
        lineBreakMode = .byTruncatingMiddle
        if let cell = cell as? NSTextFieldCell {
            cell.wraps = false
            cell.lineBreakMode = .byTruncatingMiddle
            cell.truncatesLastVisibleLine = true
        }
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Champ sans le retrait interne d'AppKit, pour que le glyphe parte du bord gauche du cadre.
final class FlushLabelCell: NSTextFieldCell {
    override func titleRect(forBounds rect: NSRect) -> NSRect { rect }
    override func drawingRect(forBounds rect: NSRect) -> NSRect { rect }
}

/// Coche, horloge ou croix de la décision, dans un disque plein, à droite de la bande, au bord de la photo.
/// Cadre carré de taille fixe, symbole centré à son échelle naturelle : aucune déformation.
/// Sans décision, la vue est cachée et l'emplacement reste vide. Les clics traversent.
final class DecisionMarkView: NSImageView {
    static let side: CGFloat = GridMetrics.noteBandHeight
    private(set) var decision: PhotoDecision?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        imageScaling = .scaleNone
        imageAlignment = .alignCenter
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override var intrinsicContentSize: NSSize { NSSize(width: Self.side, height: Self.side) }

    func setDecision(_ value: PhotoDecision?) {
        decision = value
        guard let value else {
            isHidden = true
            image = nil
            setAccessibilityLabel(nil)
            return
        }
        image = Self.disc(
            symbol: value.action.symbol,
            discFill: DecisionMarkStyle.nsDisc(value),
            glyphFill: DecisionMarkStyle.nsGlyph(value)
        )
        contentTintColor = nil
        setAccessibilityLabel(DecisionMarkStyle.decisionText(value))
        isHidden = false
    }

    /// Disque 16 pt centré dans le cadre 18 pt ; glyphe teinté, pas de symbole blanc.
    static let discDiameter: CGFloat = 16

    private static func disc(symbol: String, discFill: NSColor, glyphFill: NSColor) -> NSImage {
        let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .heavy))?
            .withSymbolConfiguration(.init(paletteColors: [glyphFill]))
        let canvas = NSSize(width: side, height: side)
        return NSImage(size: canvas, flipped: false) { rect in
            let d = discDiameter
            let circle = NSRect(x: (rect.width - d) / 2, y: (rect.height - d) / 2, width: d, height: d)
            discFill.setFill()
            NSBezierPath(ovalIn: circle).fill()
            if let glyph {
                let g = glyph.size
                glyph.draw(
                    in: NSRect(x: circle.midX - g.width / 2, y: circle.midY - g.height / 2,
                               width: g.width, height: g.height),
                    from: .zero, operation: .sourceOver, fraction: 1
                )
            }
            return true
        }
    }

    var indicator: DecisionIndicator? {
        guard !isHidden, let decision else { return nil }
        return DecisionIndicator(
            symbol: decision.action.symbol, accessibilityLabel: accessibilityLabel() ?? ""
        )
    }
}

/// Cinq étoiles, ou le texte « À vérifier », alignés sur le bord gauche de la photo.
/// Un clic sur une étoile note. Le reste de la bande laisse passer le clic : la cellule sélectionne.
final class NoteBandView: NSView {
    private(set) var shown = NoteBand.stars(0)
    var onStar: ((Int) -> Void)?
    private let stars = (0..<5).map { _ in NSImageView() }
    private let review = NSTextField(labelWithString: PhotoGridChrome.reviewBandLabel)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        for view in stars {
            view.imageScaling = .scaleProportionallyUpOrDown
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        review.cell = FlushLabelCell(textCell: PhotoGridChrome.reviewBandLabel)
        review.font = .systemFont(ofSize: 11, weight: .medium)
        review.textColor = Theme.nsTextSecondary
        review.alignment = .left
        review.isEditable = false
        review.isSelectable = false
        review.isBezeled = false
        review.drawsBackground = false
        review.setAccessibilityElement(false)
        addSubview(review)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        show(.stars(0))
    }

    private static let starSide: CGFloat = 12
    private static let starGap: CGFloat = 3

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        starRank(at: convert(point, from: superview)) == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {
        guard event.clickCount == 1 else { return }
        guard let rank = starRank(at: convert(event.locationInWindow, from: nil)) else { return }
        onStar?(rank)
    }

    /// Rang 1 à 5, ou rien si le point n'est pas sur une étoile affichée.
    func starRank(at point: NSPoint) -> Int? {
        guard case .stars = shown, bounds.contains(point) else { return nil }
        let pitch = Self.starSide + Self.starGap
        let width = 5 * Self.starSide + 4 * Self.starGap
        guard point.x >= 0, point.x < width else { return nil }
        return min(4, Int(point.x / pitch)) + 1
    }

    func starFrame(rank: Int) -> NSRect? {
        guard (1 ... 5).contains(rank), case .stars = shown else { return nil }
        return stars[rank - 1].frame
    }

    override func layout() {
        super.layout()
        let side = Self.starSide
        let gap = Self.starGap
        var x: CGFloat = 0
        let y = (bounds.height - side) / 2
        for view in stars {
            view.frame = NSRect(x: x, y: y, width: side, height: side)
            x += side + gap
        }
        review.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
    }

    func show(_ band: NoteBand) {
        shown = band
        setAccessibilityLabel(band.accessibilityLabel)
        switch band {
        case .review:
            stars.forEach { $0.isHidden = true }
            review.isHidden = false
        case let .stars(count):
            review.isHidden = true
            for (index, view) in stars.enumerated() {
                let filled = index < count
                view.isHidden = false
                view.image = NSImage(
                    systemSymbolName: filled ? "star.fill" : "star", accessibilityDescription: nil
                )
                view.contentTintColor = filled ? Theme.nsPeach : Theme.nsCopper
                view.symbolConfiguration = .init(pointSize: 11, weight: .semibold)
            }
        }
        needsLayout = true
    }
}

/// Vignette arrondie, cadre cuivre à la sélection, marque pour une photo
/// illisible ou indisponible. La petite icône de décision est dans la bande.
/// Le grand X de rejet est une couche sur l'image : il ne reçoit aucun clic.
final class TileView: NSView {
    private let imageLayer = CALayer()
    private let rejectInlay = CALayer()
    private var inlayKey = ""
    private let badge = NSImageView()
    private let checkBadge = NSImageView()
    private let coupleBadgeLabel = NSTextField(labelWithString: "")
    private var state: PhotoState = .present
    private var selected = false
    var hasImage: Bool { imageLayer.contents != nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = Theme.nsCard.cgColor
        layer?.borderColor = DecisionMarkStyle.nsSelectionBorder.cgColor
        imageLayer.contentsGravity = .resizeAspectFill
        imageLayer.masksToBounds = true
        imageLayer.zPosition = 0
        layer?.addSublayer(imageLayer)
        installRejectInlay()
        badge.imageScaling = .scaleProportionallyUpOrDown
        badge.contentTintColor = Theme.nsPeach
        badge.translatesAutoresizingMaskIntoConstraints = false
        addSubview(badge)
        NSLayoutConstraint.activate([
            badge.centerXAnchor.constraint(equalTo: centerXAnchor),
            badge.centerYAnchor.constraint(equalTo: centerYAnchor),
            badge.widthAnchor.constraint(equalToConstant: 30),
            badge.heightAnchor.constraint(equalToConstant: 30),
        ])
        badge.isHidden = true

        checkBadge.imageScaling = .scaleNone
        checkBadge.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))
        checkBadge.contentTintColor = Theme.nsPeach
        checkBadge.translatesAutoresizingMaskIntoConstraints = false
        checkBadge.isHidden = true
        addSubview(checkBadge)
        coupleBadgeLabel.stringValue = CoreModelL10n.capturePair(.badge)
        coupleBadgeLabel.font = .systemFont(ofSize: 9, weight: .semibold)
        coupleBadgeLabel.textColor = Theme.nsPeach
        coupleBadgeLabel.isHidden = true
        coupleBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(coupleBadgeLabel)
        NSLayoutConstraint.activate([
            checkBadge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            checkBadge.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            checkBadge.widthAnchor.constraint(equalToConstant: 16),
            checkBadge.heightAnchor.constraint(equalToConstant: 16),
            coupleBadgeLabel.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            coupleBadgeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
        ])
    }

    func setCoupleBadge(visible: Bool) {
        coupleBadgeLabel.isHidden = !visible
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.frame = bounds
        if !rejectInlay.isHidden { updateRejectInlay() }
        raiseBadgesAboveRejectCross()
        CATransaction.commit()
    }

    func configure(state: PhotoState, toolTip: String) {
        self.state = state
        self.toolTip = toolTip
        updateBadge()
    }

    func setImage(_ image: CGImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contents = image
        CATransaction.commit()
        updateBadge()
    }

    func markUndecodable() {
        badge.image = symbol("exclamationmark.triangle")
        badge.isHidden = false
    }

    func setSelected(_ value: Bool) {
        applyChrome(selected: value, role: value ? .primary : .none, grouped: false, fileName: "")
    }

    /// Anneau épais pour la principale, anneau fin et coche pour les autres d'un groupe.
    /// Une seule photo garde l'anneau épais, sans coche ni libellé supplémentaire.
    func setPhotoVeil(opacity: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.opacity = Float(opacity)
        CATransaction.commit()
    }

    /// Croix centrée, visible seulement pour un rejet. Aucune vue : les clics traversent.
    func setRejectCross(visible: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if visible { updateRejectInlay() }
        rejectInlay.isHidden = !visible
        CATransaction.commit()
    }

    func resetPresentationChrome() {
        setPhotoVeil(opacity: 1)
        setRejectCross(visible: false)
        coupleBadgeLabel.isHidden = true
        applyChrome(selected: false, role: .none, grouped: false, fileName: "")
    }

    var photoVeilOpacityForTesting: CGFloat { CGFloat(imageLayer.opacity) }
    var rejectCrossVisibleForTesting: Bool { !rejectInlay.isHidden }
    var rejectCrossStrokeForTesting: CGFloat {
        RejectCrossInlay.metrics(width: bounds.width, height: bounds.height).stroke
    }
    /// L'opacité du calque reste 1 : le voile de la photo ne s'applique pas une seconde fois.
    var rejectCrossLayerOpacityForTesting: CGFloat { CGFloat(rejectInlay.opacity) }
    var rejectInlayForTesting: CGImage? {
        guard let contents = rejectInlay.contents else { return nil }
        let ref = contents as CFTypeRef
        guard CFGetTypeID(ref) == CGImage.typeID else { return nil }
        return (ref as! CGImage)
    }
    var imageContentsForTesting: CGImage? {
        guard let contents = imageLayer.contents else { return nil }
        let ref = contents as CFTypeRef
        guard CFGetTypeID(ref) == CGImage.typeID else { return nil }
        return (ref as! CGImage)
    }
    var selectionBorderWidthForTesting: CGFloat { layer?.borderWidth ?? 0 }

    func applyChrome(selected: Bool, role: SelectionRole, grouped: Bool, fileName: String) {
        self.selected = selected
        let inGroup = selected && grouped && role != .none
        let secondary = inGroup && role == .selected
        let width: CGFloat = selected ? (secondary ? 1 : 3) : 0
        layer?.borderWidth = width
        if width > 0 {
            layer?.borderColor = DecisionMarkStyle.nsSelectionBorder.cgColor
        }
        checkBadge.isHidden = !secondary
        if inGroup, role == .primary {
            setAccessibilityLabel(L10n.text("PhotoGrid.accessibility.primary", fileName))
        } else if secondary {
            setAccessibilityLabel(L10n.text("PhotoGrid.accessibility.selected", fileName))
        } else {
            setAccessibilityLabel(nil)
        }
    }

    private func installRejectInlay() {
        rejectInlay.contentsGravity = .resize
        rejectInlay.isHidden = true
        rejectInlay.opacity = 1
        rejectInlay.zPosition = 1
        layer?.addSublayer(rejectInlay)
    }

    /// Recalcule le filigrane seulement quand la taille change. Pas de filtre sur la photo.
    private func updateRejectInlay() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        let radius = layer?.cornerRadius ?? 10
        let key = "\(bounds.width)x\(bounds.height)@\(scale)r\(radius)"
        rejectInlay.frame = bounds
        rejectInlay.contentsScale = scale
        guard key != inlayKey else { return }
        rejectInlay.contents = RejectCrossInlay.image(
            width: bounds.width, height: bounds.height, scale: scale, cornerRadius: radius
        )
        inlayKey = key
    }

    private func raiseBadgesAboveRejectCross() {
        for view in [badge, checkBadge, coupleBadgeLabel] {
            view.layer?.zPosition = 5
        }
    }

    private func updateBadge() {
        switch state {
        case .unreadable:
            badge.image = symbol("exclamationmark.triangle")
            badge.isHidden = false
        case .unavailable:
            badge.image = symbol("externaldrive.badge.xmark")
            badge.isHidden = hasImage
        case .present:
            badge.isHidden = true
        }
    }

    private func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 24, weight: .light))
    }
}

/// Ligne compacte : miniature petite, nom tronqué en fin, étoiles et décision. Une seule ligne de texte.
final class PhotoListItem: NSCollectionViewItem, GridPhotoCell {
    static let identifier = NSUserInterfaceItemIdentifier("PhotoListItem")
    static let rowHeight: CGFloat = 44
    /// Demandes réellement lancées, y compris celles qui ne décodent pas. Les tests bornent ce compte.
    static var startedLoads = 0
    /// Annulations d'une demande encore en cours, quand la ligne quitte l'écran.
    static var cancelledLoads = 0

    private let tile = TileView()
    private let caption = FileNameLabel()
    private let band = NoteBandView()
    private let mark = DecisionMarkView()
    private var photo: Photo?
    private var canDecode = false
    private var request: ThumbnailRequest?
    private var thumbnails: ThumbnailLoader?
    private var loadTask: Task<Void, Never>?
    private var shownDecision: PhotoDecision?
    private var shownNoteKey = 0
    private var selectionRole: SelectionRole = .none
    private var selectionGrouped = false
    private var coupleBadge = false

    var thumbnailRequest: ThumbnailRequest? { request }
    var fileNameText: String { caption.stringValue }
    var fileNameLineBreakMode: NSLineBreakMode { caption.lineBreakMode }
    var noteBand: NoteBand { band.shown }
    var decisionIndicator: DecisionIndicator? { mark.indicator }
    var onStarClick: ((Int) -> Void)? {
        get { band.onStar }
        set { band.onStar = newValue }
    }

    override func loadView() {
        caption.lineBreakMode = .byTruncatingTail
        if let cell = caption.cell as? NSTextFieldCell {
            cell.lineBreakMode = .byTruncatingTail
        }
        view = ListRowView(tile: tile, caption: caption, band: band, mark: mark)
    }

    func configure(
        photo: Photo, libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader?,
        decision: PhotoDecision?, noteKey: Int, role: SelectionRole = .none, grouped: Bool = false
    ) {
        cancelLoading()
        self.photo = photo
        self.thumbnails = thumbnails
        canDecode = rootURL != nil && photo.state == .present
        let file = (rootURL ?? URL(fileURLWithPath: "/")).appendingPathComponent(photo.relativePath)
        request = ThumbnailRequest(
            libraryId: libraryID, relativePath: photo.relativePath, byteSize: photo.byteSize,
            modifiedAt: photo.modifiedAt, fileURL: file
        )
        tile.configure(state: photo.state, toolTip: photo.relativePath)
        caption.stringValue = photo.fileName
        view.toolTip = photo.relativePath
        view.alphaValue = photo.state == .unavailable ? 0.55 : 1
        shownDecision = decision
        shownNoteKey = noteKey
        mark.setDecision(decision)
        band.show(NoteBand(key: noteKey))
        setSelectionRole(role, grouped: grouped)
        announce()
        if let request, let cached = thumbnails?.memoryImage(for: request) {
            tile.setImage(cached.cgImage)
        } else {
            tile.setImage(nil)
        }
        applyDecisionPresentation()
        announce()
    }

    func setSelectionRole(_ role: SelectionRole, grouped: Bool) {
        selectionRole = role
        selectionGrouped = grouped
        tile.applyChrome(
            selected: isSelected, role: role, grouped: grouped, fileName: photo?.fileName ?? ""
        )
        tile.setAccessibilityElement(false)
        announce()
    }

    func updateDecision(_ decision: PhotoDecision?) {
        shownDecision = decision
        mark.setDecision(decision)
        applyDecisionPresentation()
        announce()
    }

    func setCoupleBadge(_ visible: Bool) {
        coupleBadge = visible
        tile.setCoupleBadge(visible: visible)
        announce()
    }

    func updateNote(_ key: Int) {
        shownNoteKey = key
        band.show(NoteBand(key: key))
        announce()
    }

    func startLoading() {
        guard loadTask == nil, let photo, let request, let thumbnails, !tile.hasImage else { return }
        switch photo.state {
        case .unreadable:
            return
        case .present, .unavailable:
            PhotoListItem.startedLoads += 1
            let allowDecoding = canDecode
            let photoID = photo.id
            loadTask = Task { [weak self] in
                let image = await thumbnails.load(request, allowDecoding: allowDecoding)
                guard !Task.isCancelled, let self, self.photo?.id == photoID else { return }
                if let image { self.tile.setImage(image.cgImage) }
                self.applyDecisionPresentation()
                self.loadTask = nil
            }
        }
    }

    func cancelLoading() {
        if loadTask != nil { PhotoListItem.cancelledLoads += 1 }
        loadTask?.cancel()
        loadTask = nil
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        cancelLoading()
        photo = nil
        request = nil
        shownDecision = nil
        shownNoteKey = 0
        selectionRole = .none
        selectionGrouped = false
        tile.resetPresentationChrome()
        tile.setImage(nil)
        caption.stringValue = ""
        onStarClick = nil
        band.show(.stars(0))
        mark.setDecision(nil)
        view.alphaValue = 1
        view.toolTip = nil
        view.setAccessibilityLabel(nil)
    }

    private func applyDecisionPresentation() {
        let state = photo?.state ?? .present
        tile.setPhotoVeil(
            opacity: DecisionMarkStyle.photoVeilOpacity(
                decision: shownDecision, state: state, hasImage: tile.hasImage
            )
        )
        tile.setRejectCross(visible: DecisionMarkStyle.showsRejectCross(decision: shownDecision))
    }

    private func announce() {
        guard let photo else { return }
        let note = NoteBand(key: shownNoteKey).accessibilityLabel
        var parts = [photo.fileName]
        if coupleBadge { parts.append(CoreModelL10n.capturePair(.badge)) }
        parts.append(contentsOf: [
            note,
            DecisionMarkStyle.decisionText(shownDecision),
            DecisionMarkStyle.selectionText(
                isSelected: isSelected, role: selectionRole, grouped: selectionGrouped
            ),
        ])
        view.setAccessibilityElement(true)
        view.setAccessibilityLabel(parts.joined(separator: ", "))
        caption.setAccessibilityElement(false)
        band.setAccessibilityElement(false)
        mark.setAccessibilityElement(false)
    }

    var photoVeilOpacityForTesting: CGFloat { tile.photoVeilOpacityForTesting }
    var selectionBorderWidthForTesting: CGFloat { tile.selectionBorderWidthForTesting }

    func applyThumbnailForTesting(_ image: CGImage?) {
        tile.setImage(image)
        applyDecisionPresentation()
    }
}

/// Une ligne : la miniature cède la place au nom, qui cède la sienne aux étoiles et à la décision.
final class ListRowView: NSView {
    let tile: TileView
    let caption: FileNameLabel
    let band: NoteBandView
    let mark: DecisionMarkView

    init(tile: TileView, caption: FileNameLabel, band: NoteBandView, mark: DecisionMarkView) {
        self.tile = tile
        self.caption = caption
        self.band = band
        self.mark = mark
        super.init(frame: .zero)
        addSubview(tile)
        addSubview(caption)
        addSubview(band)
        addSubview(mark)
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func layout() {
        super.layout()
        let pad: CGFloat = 8
        let gap: CGFloat = 8
        let thumb: CGFloat = 32
        let bandWidth: CGFloat = 72
        let markSide = DecisionMarkView.side
        let midY = bounds.midY
        tile.frame = NSRect(x: pad, y: midY - thumb / 2, width: thumb, height: thumb)
        let markX = bounds.width - pad - markSide
        mark.frame = NSRect(x: markX, y: midY - markSide / 2, width: markSide, height: markSide)
        let bandX = markX - gap - bandWidth
        band.frame = NSRect(x: bandX, y: midY - GridMetrics.noteBandHeight / 2, width: bandWidth, height: GridMetrics.noteBandHeight)
        let captionX = pad + thumb + gap
        caption.frame = NSRect(
            x: captionX, y: midY - GridMetrics.fileNameHeight / 2,
            width: max(0, bandX - gap - captionX), height: GridMetrics.fileNameHeight
        )
    }
}

/// Libellés AppKit de la grille, hors cellules SwiftUI.
enum PhotoGridChrome {
    static var reviewBandLabel: String { L10n.text("FilterCriteria.starsTitle.review") }
    static var fatalInitCoder: String { L10n.text("PhotoGrid.fatalInitCoder") }
}
