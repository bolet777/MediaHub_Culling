import AppKit
import CullingCore
import CullingMedia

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

// MARK: - Gardien de l'ancre (slice 064)

/// Ce qui définit une disposition stabilisée : un changement de l'un d'eux est une transition de largeur.
struct GridLayoutSignature: Equatable {
    var width: CGFloat
    var columns: Int
    var showsFileNames: Bool

    func differs(from other: GridLayoutSignature) -> Bool {
        abs(width - other.width) > 0.5 || columns != other.columns || showsFileNames != other.showsFileNames
    }
}

/// Opérations AppKit dont le gardien a besoin. La grille les exécute ; le gardien décide quand.
@MainActor
protocol GridScrollHost: AnyObject {
    /// La grille a une largeur et une zone visible : défiler a un effet.
    var isLaidOut: Bool { get }
    var layoutSignature: GridLayoutSignature { get }
    /// Ancre lue sur la disposition et le défilement actuels.
    func readScrollAnchor() -> GridScrollAnchor?
    /// Remet la disposition à la largeur visible, puis défile vers l'ancre si elle existe.
    func restoreScroll(to anchor: GridScrollAnchor?)
}

/// État de l'ancre de défilement (slice 055), sorti de `PhotoGridView`. Pendant une transition de largeur,
/// la capture est gelée : AppKit reclampe le défilement avant que la grille ne restaure l'ancre figée au début.
/// Invariant : une transition en attente gèle toujours la capture ; les deux sont posés et levés ensemble.
@MainActor
final class GridScrollKeeper {
    weak var host: GridScrollHost?

    /// Dernière ancre capturée.
    private(set) var anchor: GridScrollAnchor?
    /// Dernière ancre capturée hors transition de largeur.
    private var lastStable: GridScrollAnchor?
    /// Ancre figée au début d'une transition, avant le reclamp AppKit.
    private var widthRestoreAnchor: GridScrollAnchor?
    private(set) var needsWidthRestore = false
    private var suppressCapture = false
    private(set) var isRestoring = false
    private var stabilized: GridLayoutSignature?

    var hasStabilizedLayout: Bool { stabilized != nil }
    var hasAnchorToRestore: Bool { widthRestoreAnchor != nil || anchor != nil }

    /// La disposition actuelle n'est plus celle qui a été stabilisée.
    var layoutDiffersFromStabilized: Bool {
        guard let stabilized, let host else { return false }
        return host.layoutSignature.differs(from: stabilized)
    }

    var isTransitionPending: Bool { needsWidthRestore || layoutDiffersFromStabilized }

    /// Début d'une transition (largeur, ou effet des noms sur la disposition). Une transition déjà en cours garde
    /// son ancre ; sinon on la lit maintenant, sur la disposition d'avant le changement.
    func beginWidthTransition() {
        if !needsWidthRestore {
            widthRestoreAnchor = host?.readScrollAnchor() ?? anchor ?? lastStable
        }
        needsWidthRestore = true
        suppressCapture = true
    }

    /// Lit l'ancre, sauf pendant une restauration ou une transition, ou avant que la grille ait une taille.
    func capture() {
        guard !isRestoring, !suppressCapture, let host, host.isLaidOut else { return }
        let captured = host.readScrollAnchor()
        anchor = captured
        if let captured { lastStable = captured }
    }

    func recordStabilizedLayout() {
        stabilized = host?.layoutSignature
    }

    /// Une principale qui vient d'être révélée devient l'ancre. Pendant une transition, elle prime sur l'ancre
    /// figée : la largeur a changé dans le même passage.
    func primaryRevealed(at index: Int, duringTransition: Bool) {
        let centered = GridScrollAnchor.primaryCentered(itemIndex: index)
        anchor = centered
        lastStable = centered
        if duringTransition { widthRestoreAnchor = centered }
    }

    /// Un seul épilogue, que la restauration parte de `layout()` ou de `apply()`.
    func finishWidthRestore() {
        guard !isRestoring else { return }
        let target = widthRestoreAnchor ?? anchor
        isRestoring = true
        host?.restoreScroll(to: target)
        isRestoring = false
        recordStabilizedLayout()
        widthRestoreAnchor = nil
        suppressCapture = false
        needsWidthRestore = false
        capture()
    }

    /// Une transition sans ancre exploitable ne doit jamais laisser la capture gelée.
    func abandonIfNothingToRestore() {
        guard needsWidthRestore || suppressCapture,
              widthRestoreAnchor == nil, anchor == nil, !isRestoring, let host, host.isLaidOut
        else { return }
        needsWidthRestore = false
        suppressCapture = false
        recordStabilizedLayout()
        capture()
    }
}
