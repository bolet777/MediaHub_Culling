import AppKit
import CullingCore
import CullingMedia

extension PhotoGridView {
    /// Slice 102 : les lignes affichées suivent les colonnes choisies, sans rechargement.
    func refreshVisibleListColumns() {
        for path in collectionView.indexPathsForVisibleItems() {
            (collectionView.item(at: path) as? PhotoListItem)?.setColumns(listColumns)
        }
    }

    private var layoutWidth: CGFloat {
        let width = bounds.width
        return width > 0 ? width : collectionView.bounds.width
    }

    private var layoutColumnCount: Int {
        displayMode == .list ? 1 : GridMetrics.columns(forWidth: layoutWidth)
    }

    var layoutShowsFileNames: Bool {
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

    func prepareCollectionContentHeight() {
        guard let layout = collectionView.collectionViewLayout else { return }
        let contentHeight = documentContentHeight(layout: layout)
        let width = max(contentView.bounds.width, collectionView.frame.width)
        let height = max(collectionView.frame.height, contentHeight)
        if abs(collectionView.frame.width - width) > 0.5 || collectionView.frame.height < contentHeight {
            collectionView.setFrameSize(NSSize(width: width, height: height))
        }
    }

    var primaryItemIndex: Int? {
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
    func scrollIntoView(_ path: IndexPath) {
        guard let frame = collectionView.collectionViewLayout?.layoutAttributesForItem(at: path)?.frame else { return }
        collectionView.scrollToVisible(frame.insetBy(dx: 0, dy: -GridMetrics.spacing))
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
