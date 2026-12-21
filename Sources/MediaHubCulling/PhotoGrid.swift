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
    /// Colonnes facultatives de la liste (slice 102).
    var listColumns: Set<LibraryListColumn> = LibraryListColumns.all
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
    /// Slice 098 : quand il est donné, il choisit le gestionnaire à chaque ⌘Z (prioritaire sur `undoManager`).
    var undoManagerSource: (() -> UndoManager?)? = nil
    /// Entrées groupées : le badge « DNG + JPG » suit l'identité JPEG, pas une vignette du DNG.
    var coupleIdentities: Set<Int64> = []
    /// Photos actuellement à l'écran, pour lire d'abord leur décision de fichier.
    var onVisiblePhotos: ([Int64]) -> Void = { _ in }
    /// Le libellé visible vient du bridge afin que l'appelant le fournisse via son point d'accès L10n.
    var findSimilarPhotosMenuTitle: () -> String? = { nil }
    /// Menu contextuel : l'identité est celle de la cellule sous le clic droit.
    var onFindSimilarPhotos: (Int64) -> Void = { _ in }
    /// « Afficher dans le Finder » : libellé du bridge (L10n) et identité de la cellule du clic droit.
    var revealInFinderMenuTitle: () -> String? = { nil }
    var onRevealInFinder: (Int64) -> Void = { _ in }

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
        nsView.revealInFinderMenuTitleSource = revealInFinderMenuTitle
        nsView.onRevealInFinder = onRevealInFinder
        nsView.collectionView.groupUndoManager = undoManager
        nsView.collectionView.undoManagerSource = undoManagerSource
        nsView.apply(snapshot)
    }

    /// L'état que la grille applique, construit depuis les propriétés du pont.
    var snapshot: PhotoGridSnapshot {
        PhotoGridSnapshot(
            photos: photos, libraryID: libraryID, rootURL: rootURL,
            thumbnails: thumbnails, selectedID: selectedID, selection: selection, focusToken: focusToken,
            decisions: decisions, noteKeys: noteKeys, displayMode: displayMode,
            showThumbnailFileNames: showThumbnailFileNames, revealToken: revealToken,
            coupleIdentities: coupleIdentities, listColumns: listColumns
        )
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

/// Libellés AppKit de la grille, hors cellules SwiftUI.
enum PhotoGridChrome {
    static var reviewBandLabel: String { L10n.text("FilterCriteria.starsTitle.review") }
    static var fatalInitCoder: String { L10n.text("PhotoGrid.fatalInitCoder") }
}
