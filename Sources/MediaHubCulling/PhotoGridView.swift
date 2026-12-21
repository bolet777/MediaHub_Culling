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
    var revealInFinderMenuTitleSource: () -> String? = { nil }
    var onRevealInFinder: ((Int64) -> Void)?
    private(set) var appliedState = SelectionState.empty
    private(set) var primaryID: Int64?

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
    private(set) var isApplying = false
    /// Décisions affichées, par identifiant de photo (absent : « Sans décision »).
    private(set) var decisions: [Int64: PhotoDecision] = [:]
    /// Clés de note déjà calculées. Absente : « Sans note », comme la clé 0.
    private(set) var noteKeys: [Int64: Int] = [:]
    private(set) var coupleIdentities: Set<Int64> = []
    private(set) var displayMode: LibraryDisplayMode = .thumbnails
    private(set) var showThumbnailFileNames = true
    /// Slice 102 : colonnes de la liste et lecteur de leurs détails (date, réglages), gardé le temps de la grille.
    private(set) var listColumns = LibraryListColumns.all
    let listDetails = ShootingDetailsLoader()
    private var lastRevealToken = 0
    /// État de l'ancre de défilement ; la grille n'en exécute que les opérations AppKit.
    let scrollKeeper = GridScrollKeeper()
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
        let trace = GalleryTrace.begin(.gridApply)
        defer { GalleryTrace.end(trace) }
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
        if listColumns != snapshot.listColumns {
            listColumns = snapshot.listColumns
            refreshVisibleListColumns()
        }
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
        let trace = GalleryTrace.begin(.gridScroll)
        defer { GalleryTrace.end(trace) }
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
    func reflect(_ state: SelectionState, reveal: Bool) {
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
    var pendingReveal: IndexPath?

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
        (cell as? PhotoListItem)?.attachDetails(listDetails, columns: listColumns)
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
