import AppKit
import CullingCore
import CullingMedia

extension PhotoGridView {
    func revealCurrentPrimary() {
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

    func selectionRole(for id: Int64) -> SelectionRole {
        if id == appliedState.primary { return .primary }
        if appliedState.order.contains(id) { return .selected }
        return .none
    }

    /// Une étoile de la cellule. La photo cliquée hors sélection devient la sélection, puis
    /// `onRate` note cette sélection : une photo, ou tout le groupe s'il y en a plusieurs.
    /// Recliquer l'étoile 1 n'éteint la note que si la cible affiche déjà 1.
    func applyStarClick(photoID: Int64, rank: Int) {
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
    func publishSelection() {
        guard !isApplying, !usesModelSelection else { return }
        onSelectionChange?(selectedID)
    }
}

extension PhotoGridView: GridInteractionOwner {
    var usesModelSelection: Bool { onSelectionGesture != nil }
    var selectionCount: Int { appliedState.count }

    func photoID(at path: IndexPath) -> Int64? {
        path.item < photos.count ? photos[path.item].id : nil
    }

    var similarPhotosMenuTitle: String? { findSimilarPhotosMenuTitle() }
    var revealInFinderMenuTitle: String? { revealInFinderMenuTitleSource() }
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
        case let .revealInFinder(id): onRevealInFinder?(id)
        case let .dragBegan(payload): onPhotoDragBegan?(payload)
        case .dragFinished: onPhotoDragFinished?()
        }
    }

    private func reflectModelSelection(_ state: SelectionState?) {
        guard let state else { return }
        reflect(state, reveal: false)
    }
}
