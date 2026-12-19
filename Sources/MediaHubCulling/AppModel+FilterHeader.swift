import CullingCore

/// Façade de l'en-tête de recherche (slice 065) : chaque propriété lit les contrôleurs et délègue à
/// `FilterHeaderPresentation`. Aucune règle ici.
extension AppModel {
    var contentSearchCoverageUnit: String {
        ContentSearchHeaderText.coverageUnit(hasCouples: browseEntries.contains { $0.kind == .couple })
    }

    var contentSearchAnalysisProgressSuffix: String? {
        ContentSearchHeaderText.progressSuffix(semanticIndexingStatus.phase)
    }

    var contentSearchAnalysisStatusText: String? {
        contentSearchAnalysisPresentation?.primaryStatusText
    }

    var contentSearchAnalysisAccessibilityLabel: String {
        contentSearchAnalysisPresentation?.accessibilityLabel ?? ""
    }

    struct ContentSearchRefreshPresentation {
        var label: String
    }

    var contentSearchNewlyAnalyzedPresentation: ContentSearchRefreshPresentation? {
        ContentSearchHeaderText.newlyAnalyzedLabel(isActive: isContentSearchActive, contentSearch: contentSearch)
            .map(ContentSearchRefreshPresentation.init(label:))
    }

    var contentSearchDisplayWindowCanShowMore: Bool {
        contentSearchController?.displayWindow.canShowMore == true
    }

    var sortMenuChoices: [PresentationChoice] {
        SortMenuPresentation.items(
            proximityActive: isProximitySearchActive, sessionSort: contentSearchState.contentSearchSessionSort, sortDirection: presentation.sortDirection
        ).map { item in
            PresentationChoice(id: item.id, title: item.title, selected: item.selected) { self.chooseSort(item.id) }
        }
    }

    /// Libellé d'accessibilité du bouton « Trier ».
    var sortMenuAccessibilityValue: String {
        SortMenuPresentation.accessibilityValue(
            proximityActive: isProximitySearchActive, sessionSort: contentSearchState.contentSearchSessionSort, sortDirection: presentation.sortDirection
        )
    }

    func contentSearchHeaderAccessibilityLabel() -> String {
        contentSearchStatusLineModel?.accessibilitySummary ?? ""
    }

    private func chooseSort(_ id: PresentationChoice.ID) {
        switch id {
        case .relevance: setContentSearchProximitySort()
        case .ascending: setSortDirection(.ascending)
        case .descending: setSortDirection(.descending)
        case .thumbnails, .list: break
        }
    }
}
