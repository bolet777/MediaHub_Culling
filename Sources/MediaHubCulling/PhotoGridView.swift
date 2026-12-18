import AppKit
import CullingCore
import CullingMedia

/// Grille AppKit sous le pont `PhotoGrid` : données, sélection reflétée, défilement. Applique un
/// `PhotoGridSnapshot` ; la collection lui adresse ses intentions ; le gardien décide de l'ancre.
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
    var onOpenViewer: (() -> Void)?
    /// Slice 010 : `C` et Échap (avec une marque). Sans fermeture, la grille ne prend pas la touche.
    var onCompare: (() -> Void)?
    var onCancelMark: (() -> Bool)?
    /// Posée : la sélection appartient au modèle, la grille la reflète.
    var onSelectionGesture: ((SelectionGesture) -> SelectionState)?
    var onSelectAll: (() -> SelectionState)?
    var onReduceSelection: (() -> SelectionState)?
    var onPhotoDragBegan: ((PhotoDrag.Payload) -> Void)?
    var onPhotoDragFinished: (() -> Void)?
    var onVisiblePhotos: (([Int64]) -> Void)?
    var findSimilarPhotosMenuTitle: () -> String? = { nil }
    var onFindSimilarPhotos: ((Int64) -> Void)?
    private var appliedState = SelectionState.empty
    private var primaryID: Int64?

    private(set) var photos: [Photo] = [] {
        // Slice 090 : position de chaque photo, recalculée seulement si la liste des identifiants change.
        didSet { if !oldValue.elementsEqual(photos, by: { $0.id == $1.id }) { indexByIDStorage = nil } }
    }
    private var indexByIDStorage: [Int64: Int]?
    private var indexByID: [Int64: Int] {
        if let built = indexByIDStorage { return built }
        var built: [Int64: Int] = [:]
        built.reserveCapacity(photos.count)
        for (index, photo) in photos.enumerated() where built[photo.id] == nil { built[photo.id] = index }
        indexByIDStorage = built
        return built
    }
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
    /// État de l'ancre de défilement ; la grille n'en exécute que les opérations AppKit.
    private let scrollKeeper = GridScrollKeeper()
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
        scrollKeeper.host = self
        collectionView.owner = self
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

    /// Applique un état complet, toujours dans cet ordre : présentation, décisions et notes (avant tout
    /// rechargement, pour qu'une cellule configurée lise déjà les valeurs à jour), données, sélection, focus,
    /// puis ancre de défilement.
    func apply(_ snapshot: PhotoGridSnapshot) {
        isApplying = true
        defer { isApplying = false }
        let change = applyPresentation(snapshot)
        let previousDecisions = decisions
        let previousNotes = noteKeys
        decisions = snapshot.decisions
        noteKeys = snapshot.noteKeys
        coupleIdentities = snapshot.coupleIdentities
        applyData(snapshot, change: change, previousDecisions: previousDecisions, previousNotes: previousNotes)
        applySelection(snapshot)
        if lastFocusToken != snapshot.focusToken {
            lastFocusToken = snapshot.focusToken
            focusSoon()
        }
        reportVisiblePhotos()
        settleScrollAnchor()
    }

    private struct PresentationChange {
        let rootChanged: Bool
        let modeChanged: Bool
        let namesLayoutChanged: Bool
    }

    /// Racine, mode et noms. Un changement d'effet des noms sur la disposition est une transition de largeur.
    private func applyPresentation(_ snapshot: PhotoGridSnapshot) -> PresentationChange {
        thumbnails = snapshot.thumbnails
        let rootChanged = rootURL != snapshot.rootURL
        rootURL = snapshot.rootURL
        let showedNames = layoutShowsFileNames
        let modeChanged = displayMode != snapshot.displayMode
        displayMode = snapshot.displayMode
        showThumbnailFileNames = snapshot.showThumbnailFileNames
        let namesLayoutChanged = showedNames != layoutShowsFileNames
        if namesLayoutChanged { scrollKeeper.beginWidthTransition() }
        return PresentationChange(
            rootChanged: rootChanged, modeChanged: modeChanged, namesLayoutChanged: namesLayoutChanged
        )
    }

    /// Bibliothèque ou mode changés : tout recharger. Sinon `GridUpdatePlan`, puis les rechargements dus à la
    /// racine ou aux noms quand le plan n'a pas déjà tout rechargé, puis pastilles et bandes des cellules
    /// affichées (sans recharger de vignette).
    private func applyData(
        _ snapshot: PhotoGridSnapshot, change: PresentationChange,
        previousDecisions: [Int64: PhotoDecision], previousNotes: [Int64: Int]
    ) {
        if libraryID != snapshot.libraryID || change.modeChanged {
            libraryID = snapshot.libraryID
            photos = snapshot.photos
            collectionView.reloadData()
            return
        }
        let reloaded = photos != snapshot.photos && update(to: snapshot.photos)
        // L'accès au dossier vient de s'ouvrir ou de se fermer : les cellules doivent refaire leur demande.
        if change.rootChanged, !reloaded { collectionView.reloadData() }
        if change.namesLayoutChanged, !reloaded {
            collectionView.collectionViewLayout?.invalidateLayout()
            refreshVisibleThumbnailNameVisibility()
        }
        refreshDecisionBadges(from: previousDecisions)
        refreshNoteBands(from: previousNotes)
    }

    private func applySelection(_ snapshot: PhotoGridSnapshot) {
        reflect(snapshot.selection, reveal: true)
        if lastRevealToken != snapshot.revealToken {
            lastRevealToken = snapshot.revealToken
            revealCurrentPrimary()
        }
    }

    /// Après la sélection : une principale qui vient d'être révélée devient l'ancre ; sinon l'ancre est lue,
    /// sauf pendant une transition de largeur où les cadres sont déjà nouveaux et le défilement encore ancien.
    private func settleScrollAnchor() {
        let pendingWidthRestore = scrollKeeper.isTransitionPending
        if lastReflectRevealedPrimary, let idx = primaryItemIndex {
            scrollKeeper.primaryRevealed(at: idx, duringTransition: pendingWidthRestore)
            lastReflectRevealedPrimary = false
        } else if !pendingWidthRestore {
            scrollKeeper.capture()
        }
        if pendingWidthRestore, scrollKeeper.hasAnchorToRestore {
            scrollKeeper.finishWidthRestore()
        } else {
            scrollKeeper.abandonIfNothingToRestore()
        }
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        reportVisiblePhotos()
        scrollKeeper.capture()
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
        if usesModelSelection { return primaryID }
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
        let positions = indexByID
        let target = Set(state.order.compactMap { positions[$0] }.map { IndexPath(item: $0, section: 0) })
        let primaryChanged = state.primary != appliedSelectionID
        appliedSelectionID = state.primary
        if collectionView.selectionIndexPaths != target {
            collectionView.selectionIndexPaths = target
        }
        refreshSelectionChrome()
        guard reveal, primaryChanged, let id = state.primary, let index = positions[id] else {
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
    var isLaidOut: Bool { collectionView.bounds.width > 0 && contentView.bounds.height > 0 }

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        // La première mise à la taille (largeur nulle, aucune disposition stabilisée) n'est pas une transition :
        // rien à ancrer, et le gel de la capture ne se lèverait jamais.
        let widthChanging = abs(oldSize.width - bounds.width) > 0.5 && oldSize.width > 0
            && scrollKeeper.hasStabilizedLayout
        if widthChanging {
            // L'ancre est lue maintenant, sur la disposition d'avant le changement : l'ancre mémorisée peut être
            // périmée (un clic pose la photo principale par `reflect(reveal: false)` avant que SwiftUI ne
            // rappelle `apply()` ni ne change la largeur).
            scrollKeeper.beginWidthTransition()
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
            scrollKeeper.capture()
            scrollKeeper.recordStabilizedLayout()
            return
        }
        if isLaidOut, !scrollKeeper.isRestoring,
           scrollKeeper.hasAnchorToRestore, scrollKeeper.layoutDiffersFromStabilized {
            scrollKeeper.finishWidthRestore()
            return
        }
        if !scrollKeeper.hasStabilizedLayout {
            scrollKeeper.recordStabilizedLayout()
            if scrollKeeper.anchor == nil { scrollKeeper.capture() }
        }
        scrollKeeper.abandonIfNothingToRestore()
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
    var scrollAnchorForTests: GridScrollAnchor? { scrollKeeper.anchor }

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

    private var primaryItemIndex: Int? {
        primaryID.flatMap { id in photos.firstIndex { $0.id == id } }
    }

    /// Ancre lue sur la disposition et le défilement actuels (nil si la grille n'a pas encore de taille).
    func readScrollAnchor() -> GridScrollAnchor? {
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

    private func applyScrollAnchorRestoration(_ anchor: GridScrollAnchor?) {
        guard let anchor, let layout = collectionView.collectionViewLayout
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
        if usesModelSelection {
            perform(.selectionGesture(.click(photos[index].id)))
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

    /// Slice 090 : seules les cellules visibles ; une cellule qui apparaît reçoit son rôle dans `willDisplay`.
    private func refreshSelectionChrome() {
        let grouped = appliedState.count >= 2
        for path in collectionView.indexPathsForVisibleItems() where path.item < photos.count {
            guard let item = collectionView.item(at: path) as? GridPhotoCell else { continue }
            item.setSelectionRole(selectionRole(for: photos[path.item].id), grouped: grouped)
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
            if usesModelSelection {
                perform(.selectionGesture(.click(photoID)))
            } else if let index = photos.firstIndex(where: { $0.id == photoID }) {
                let path = IndexPath(item: index, section: 0)
                collectionView.selectionIndexPaths = [path]
                publishSelection()
            }
        }
        onRate?(ThumbnailStarClick.value(clicked: rank, current: sharedStarNote()))
    }

    private func selectionContains(_ photoID: Int64) -> Bool {
        if usesModelSelection { return appliedState.ids.contains(photoID) }
        return collectionView.selectionIndexPaths.contains { path in
            path.item < photos.count && photos[path.item].id == photoID
        }
    }

    /// Note commune des photos sélectionnées encore affichées. Nil si elles ne portent pas toutes la même.
    private func sharedStarNote() -> Int? {
        let ids: [Int64]
        if usesModelSelection {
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
        guard !isApplying, !usesModelSelection else { return }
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

extension PhotoGridView: GridInteractionOwner {
    var usesModelSelection: Bool { onSelectionGesture != nil }
    var selectionCount: Int { appliedState.count }

    func photoID(at path: IndexPath) -> Int64? {
        path.item < photos.count ? photos[path.item].id : nil
    }

    var similarPhotosMenuTitle: String? { findSimilarPhotosMenuTitle() }
    var handlesCompare: Bool { onCompare != nil }
    func cancelCompareMark() -> Bool? { onCancelMark?() }
    func dragOffer(for photoID: Int64) -> PhotoDrag.Payload? { makeDragOffer(for: photoID) }

    /// Un geste, ⌘A ou Échap renvoie l'état du modèle : la grille le reflète tout de suite, sans défiler.
    func perform(_ intent: GridIntent) {
        switch intent {
        case let .move(move): moveSelection(move)
        case let .decide(action): onDecision?(action)
        case let .rate(rating): onRate?(rating)
        case let .starClick(id, rank): applyStarClick(photoID: id, rank: rank)
        case .openViewer: onOpenViewer?()
        case .compare: onCompare?()
        case let .selectionGesture(gesture): reflectModelSelection(onSelectionGesture?(gesture))
        case .selectAll: reflectModelSelection(onSelectAll?())
        case .reduceSelection: reflectModelSelection(onReduceSelection?())
        case let .findSimilar(id): onFindSimilarPhotos?(id)
        case let .dragBegan(payload): onPhotoDragBegan?(payload)
        case .dragFinished: onPhotoDragFinished?()
        }
    }

    private func reflectModelSelection(_ state: SelectionState?) {
        guard let state else { return }
        reflect(state, reveal: false)
    }
}

extension PhotoGridView: GridScrollHost {
    var layoutSignature: GridLayoutSignature {
        GridLayoutSignature(width: layoutWidth, columns: layoutColumnCount, showsFileNames: layoutShowsFileNames)
    }

    /// Largeur de la collection calée sur la zone visible, disposition refaite, hauteur du document préparée,
    /// puis défilement vers l'ancre. Le gardien a gelé la capture pendant ce temps.
    func restoreScroll(to anchor: GridScrollAnchor?) {
        syncCollectionWidthToClip()
        collectionView.collectionViewLayout?.invalidateLayout()
        collectionView.layoutSubtreeIfNeeded()
        prepareCollectionContentHeight()
        collectionView.layoutSubtreeIfNeeded()
        applyScrollAnchorRestoration(anchor)
    }
}
