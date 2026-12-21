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

    /// Options du menu Affichage de la barre d'outils (slice 096).
    var displayMenuChoices: [PresentationChoice] {
        let mode = presentation.displayMode
        return [
            PresentationChoice(id: .thumbnails, title: L10n.text("FilterSearchRow.vignettes"), selected: mode == .thumbnails) {
                self.chooseDisplay(.thumbnails)
            },
            PresentationChoice(id: .list, title: L10n.text("FilterSearchRow.liste"), selected: mode == .list) {
                self.chooseDisplay(.list)
            },
        ]
    }

    /// Slice 102 : colonnes de la liste, dans le menu Affichage, seulement en mode liste.
    var listColumnToggles: [PresentationToggle] {
        guard presentation.displayMode == .list else { return [] }
        return LibraryListColumn.allCases.map { column in
            PresentationToggle(
                id: column, title: ListColumnText.title(column), isOn: presentation.listColumns.contains(column)
            ) { visible in
                self.abandonFilterDraftForPresentationChoice()
                self.presentation.setListColumn(column, visible: visible)
            }
        }
    }

    /// Valeur accessible du menu Affichage.
    var displayMenuAccessibilityValue: String {
        presentation.displayMode == .list ? L10n.text("FilterSearchRow.liste") : L10n.text("FilterSearchRow.vignettes")
    }

    /// Édition › Rechercher… (⌘F) : actif quand la barre montre le champ (bibliothèque affichée, ni vue agrandie
    /// ni comparaison).
    var canFocusSearchField: Bool {
        selectedLibrary != nil && fatalError == nil && !viewerSession.isViewerOpen && !viewerSession.isComparing
    }

    /// Slice 096 (D7) : un menu natif ne signale pas son ouverture. Choisir une option de Trier ou d'Affichage
    /// abandonne un brouillon de filtres ouvert, sans rendre le focus à « Filtres ».
    private func abandonFilterDraftForPresentationChoice() {
        if filterPanelModel.isOpen { abandonFilterDraft(returnFocusToFiltersButton: false) }
    }

    private func chooseDisplay(_ mode: LibraryDisplayMode) {
        abandonFilterDraftForPresentationChoice()
        setDisplayMode(mode)
    }

    private func chooseSort(_ id: PresentationChoice.ID) {
        abandonFilterDraftForPresentationChoice()
        switch id {
        case .relevance: setContentSearchProximitySort()
        case .ascending: setSortDirection(.ascending)
        case .descending: setSortDirection(.descending)
        case .thumbnails, .list: break
        }
    }
}
