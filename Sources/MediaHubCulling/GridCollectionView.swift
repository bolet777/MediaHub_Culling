import AppKit
import CullingCore
import CullingMedia

/// Action que la collection adresse à son propriétaire (slice 064). La collection lit l'événement et applique
/// la garde des raccourcis ; le propriétaire exécute.
enum GridIntent {
    case move(GridMove)
    case decide(DecisionAction)
    case rate(PhotoRating?)
    /// Clic sur une étoile de vignette : identité de la cellule, rang de 1 à 5.
    case starClick(Int64, rank: Int)
    /// Espace ou double-clic, sous la garde des décisions (slice 009).
    case openViewer
    /// `C` (slice 010), seulement si le propriétaire prend la comparaison.
    case compare
    case selectionGesture(SelectionGesture)
    case selectAll
    case reduceSelection
    /// Menu contextuel : identité de la cellule sous le clic droit.
    case findSimilar(Int64)
    /// Menu contextuel : « Afficher dans le Finder » pour la cellule sous le clic droit.
    case revealInFinder(Int64)
    case dragBegan(PhotoDrag.Payload)
    case dragFinished
}

/// Ce que la collection lit chez son propriétaire, et la seule voie de ses actions.
@MainActor
protocol GridInteractionOwner: AnyObject {
    /// La sélection appartient au modèle (gestes) plutôt qu'à `NSCollectionView`.
    var usesModelSelection: Bool { get }
    var selectionCount: Int { get }
    func photoID(at path: IndexPath) -> Int64?
    /// Libellé du menu « Semblables », fourni par le pont via L10n ; `nil` ou vide : pas de menu.
    var similarPhotosMenuTitle: String? { get }
    /// Libellé « Afficher dans le Finder », fourni par le pont via L10n ; `nil` ou vide : pas d'élément.
    var revealInFinderMenuTitle: String? { get }
    /// `false` : `C` n'est pas prise par la grille.
    var handlesCompare: Bool { get }
    /// Échap avec une marque à comparer. `nil` : la comparaison ne prend pas Échap ; sinon, la touche est prise
    /// si une marque a été retirée. Lu à la frappe, jamais d'une copie.
    func cancelCompareMark() -> Bool?
    /// Photos emportées par un glissement ; peut ajuster la sélection.
    func dragOffer(for photoID: Int64) -> PhotoDrag.Payload?
    func perform(_ intent: GridIntent)
}

/// `NSCollectionView` qui traite les flèches elle-même : le comportement ne
/// dépend ni d'une sélection préalable, ni de la version de macOS. Elle traite
/// aussi les raccourcis de décision, mais seulement quand elle est le premier
/// répondeur : une zone de saisie reçoit donc sa frappe, jamais la grille
/// (`contracts/decisions-photo.md`).
final class GridCollectionView: NSCollectionView, NSUserInterfaceValidations {
    /// Seule voie des actions. Tab n'est **jamais** pris par la grille : la navigation normale dans les
    /// contrôles reste intacte.
    weak var owner: GridInteractionOwner?
    private var usesModelSelection: Bool { owner?.usesModelSelection ?? false }
    private func photoIDAt(_ path: IndexPath) -> Int64? { owner?.photoID(at: path) }
    /// Annulation du modèle. `nil` : le gestionnaire de la fenêtre (tests sans groupe).
    var groupUndoManager: UndoManager?
    /// Slice 098 : gestionnaire actif, lu à chaque demande du menu Édition (mots-clés ou action groupée).
    var undoManagerSource: (() -> UndoManager?)?
    /// Dit si la fenêtre est la fenêtre principale de l'application active.
    /// Les tests le remplacent : ils ne rendent pas l'application active.
    var windowIsMainAndActive: (NSWindow) -> Bool = { DecisionShortcut.isMainAndActive($0) }

    override var acceptsFirstResponder: Bool { true }

    /// Le menu Édition interroge le premier répondeur, pas `NSWindow.undoManager`.
    /// Un champ de saisie a son propre gestionnaire : ⌘Z n'annule pas le groupe.
    override var undoManager: UndoManager? { undoManagerSource?() ?? groupUndoManager ?? super.undoManager }

    /// Construit le menu depuis la cellule atteinte et enferme son identité dans
    /// l'élément de menu. La sélection peut changer ensuite sans changer la cible.
    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        guard let path = indexPathForItem(at: point), let photoID = photoIDAt(path) else { return nil }
        let menu = NSMenu()
        if let title = owner?.similarPhotosMenuTitle, !title.isEmpty {
            menu.addItem(contextItem(title, #selector(findSimilarPhotosFromContextMenu(_:)), photoID))
        }
        if let title = owner?.revealInFinderMenuTitle, !title.isEmpty {
            if !menu.items.isEmpty { menu.addItem(.separator()) }
            menu.addItem(contextItem(title, #selector(revealInFinderFromContextMenu(_:)), photoID))
        }
        return menu.items.isEmpty ? nil : menu
    }

    private func contextItem(_ title: String, _ action: Selector, _ photoID: Int64) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = NSNumber(value: photoID)
        return item
    }

    @objc private func findSimilarPhotosFromContextMenu(_ sender: NSMenuItem) {
        guard let photoID = (sender.representedObject as? NSNumber)?.int64Value else { return }
        owner?.perform(.findSimilar(photoID))
    }

    @objc private func revealInFinderFromContextMenu(_ sender: NSMenuItem) {
        guard let photoID = (sender.representedObject as? NSNumber)?.int64Value else { return }
        owner?.perform(.revealInFinder(photoID))
    }

    /// ⌘A arrive ici avant le menu quand la grille est le premier répondeur.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard selectsAll(event) else { return super.performKeyEquivalent(with: event) }
        owner?.perform(.selectAll)
        return true
    }

    /// Édition › Tout sélectionner, et le même sélecteur quand le menu livre l'action.
    /// Un champ de texte n'est pas concerné : il reçoit l'action lui-même.
    override func selectAll(_ sender: Any?) {
        guard menuSelectAllIsAllowed else { return }
        owner?.perform(.selectAll)
    }

    func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(NSResponder.selectAll(_:)) { return menuSelectAllIsAllowed }
        return true
    }

    override func keyDown(with event: NSEvent) {
        if let move = GridMove(keyCode: event.keyCode),
           event.modifierFlags.isDisjoint(with: DecisionShortcut.blockingModifiers) {
            owner?.perform(.move(move))
        } else if let action = decisionAction(for: event) {
            owner?.perform(.decide(action))
        } else if let rating = ratingAction(for: event) {
            owner?.perform(.rate(rating.stars))
        } else if opensViewer(event) {
            owner?.perform(.openViewer)
        } else if handleCompareKey(event) {
            // prise : marque posée, retirée ou comparaison ouverte
        } else if reducesSelection(event) {
            owner?.perform(.reduceSelection)
        } else if selectsAll(event) {
            owner?.perform(.selectAll)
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
        guard (owner?.selectionCount ?? 0) >= 2,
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
        ), key == .mark, let owner, owner.handlesCompare {
            owner.perform(.compare)
            return true
        }
        if DecisionShortcut.viewerKey(
               keyCode: event.keyCode, characters: event.charactersIgnoringModifiers, modifiers: event.modifierFlags,
               isRepeat: event.isARepeat, environment: environment
           ) == .escape,
           let taken = owner?.cancelCompareMark() {
            // Lu à la frappe, jamais d'une copie : une marque posée à l'instant est annulée par Échap tout de suite.
            return taken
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
            owner?.perform(.starClick(id, rank: rank))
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
            owner?.perform(.selectionGesture(gesture))
            if event.clickCount >= 2, !command, !shift {
                openViewerAfterDoubleClick(at: point)
            }
        } else {
            owner?.perform(.selectionGesture(.emptyArea(commandOrShiftHeld: command || shift)))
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
        guard let payload = owner?.dragOffer(for: photoID) else { return false }
        owner?.perform(.dragBegan(payload))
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
        owner?.perform(.openViewer)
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
        owner?.perform(.dragFinished)
    }
}
