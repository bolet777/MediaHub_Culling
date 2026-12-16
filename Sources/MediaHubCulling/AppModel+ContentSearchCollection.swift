import CullingCore
import Foundation

// Slice 079 : lectures de l'état de la recherche par contenu pour « Enregistrer comme collection… ».
// L'ouverture et la validation de la feuille restent dans `AppModel.swift`, seul à écrire le brouillon.

extension AppModel {
    /// Bouton de la ligne d'état actif (US4, FR-014).
    var canSaveContentSearchAsCollection: Bool {
        guard let controller = contentSearchController, controller.isActive else { return false }
        return ContentSearchCollectionPlan.isAvailable(
            state: contentSearch,
            rankedPrefix: controller.rankedEntries.prefix(controller.displayWindow.visibleCount).map(\.entryIdentity),
            displayedEntries: browseEntries.map(\.identity),
            gridDimmedForWeakMatch: contentSearchWeakMatchPresentation?.gridDimmedForWeakMatch == true
        )
    }

    /// « Tous les résultats affichés » : les entrées de la grille, dans l'ordre d'affichage, couples complets.
    var contentSearchCollectionAllIDs: [Int64] {
        BrowsePublication.expand(browseEntries.map(\.identity), entries: browseEntries)
    }

    /// « Seulement la sélection » : la cible des actions groupées ; vide sans sélection.
    var contentSearchCollectionSelectionIDs: [Int64] {
        selection.order.isEmpty ? [] : actionTargetPhotoIDs()
    }
}
