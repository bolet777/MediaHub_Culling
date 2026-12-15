import CullingCore
import CullingMedia
import Foundation

/// Présentation de l'en-tête de recherche (slice 065), calculée à partir de valeurs déjà connues des contrôleurs.
/// Sans état, sans `AppModel` : les gestes restent des méthodes du modèle.

/// Menu « Trier ». Pendant une recherche par proximité (contenu ou photos semblables), le premier choix est
/// « Proximité » et la sélection suit l'ordre de la session ; sinon elle suit la préférence de tri. Le tri de
/// proximité n'écrit jamais la préférence.
enum SortMenuPresentation {
    struct Item: Equatable {
        let id: PresentationChoice.ID
        let title: String
        let selected: Bool
    }

    static func items(
        proximityActive: Bool, sessionSort: ContentSearchSessionSortOrder?, sortDirection: LibrarySortDirection
    ) -> [Item] {
        var items: [Item] = []
        if proximityActive {
            items.append(Item(id: .relevance, title: ContentSearchText.Sort.proximity, selected: sessionSort == .proximity))
        }
        let ascending = proximityActive ? sessionSort == .pathAscending : sortDirection == .ascending
        let descending = proximityActive ? sessionSort == .pathDescending : sortDirection == .descending
        items.append(Item(id: .ascending, title: L10n.text("AppModel.croissant"), selected: ascending))
        items.append(Item(id: .descending, title: L10n.text("AppModel.decroissant"), selected: descending))
        return items
    }

    /// Valeur accessible du bouton : « Proximité » seulement quand la session trie par proximité ; sinon la
    /// préférence de tri, même pendant une recherche triée par chemin.
    static func accessibilityValue(
        proximityActive: Bool, sessionSort: ContentSearchSessionSortOrder?, sortDirection: LibrarySortDirection
    ) -> String {
        if proximityActive, sessionSort == .proximity {
            return ContentSearchText.Sort.proximity
        }
        return sortDirection == .ascending ? L10n.text("AppModel.croissant") : L10n.text("AppModel.decroissant")
    }
}

/// Textes de l'en-tête en mode Contenu.
enum ContentSearchHeaderText {
    /// Unité de couverture : des prises s'il y a des couples dans la vue, sinon des photos.
    static func coverageUnit(hasCouples: Bool) -> String {
        hasCouples ? L10n.text("AppModel.coverageCaptures") : L10n.text("AppModel.coveragePhotos")
    }

    /// « n sur m » pendant une analyse en cours ; rien sinon (pas de total, encodage d'une seule photo, repos).
    static func progressSuffix(_ phase: SemanticIndexingStatus.Phase) -> String? {
        guard case let .running(done, total) = phase, total > 0 else { return nil }
        let doneText = done.formatted(.number.locale(AppLocale.formatting))
        let totalText = total.formatted(.number.locale(AppLocale.formatting))
        return ContentSearchText.Analysis.running(done: doneText, total: totalText)
    }

    /// Offre de reclasser après de nouvelles analyses : une recherche active, un résultat, au moins une photo.
    static func newlyAnalyzedLabel(isActive: Bool, contentSearch: ContentSearchState) -> String? {
        guard isActive else { return nil }
        guard case let .result(_, _, _, count, _) = contentSearch, count > 0 else { return nil }
        return ContentSearchText.Header.newlyAnalyzed(count)
    }
}
