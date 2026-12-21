import CullingCore
import SwiftUI

// MARK: - Centre : grille ou vue agrandie

/// Le centre de la fenêtre : la grille **ou** la vue agrandie (slice 009), jamais les deux porteuses du clavier à
/// la fois. Séparée de `LibraryContent` pour que les tests montent exactement ce que la fenêtre monte.
struct PhotoArea: View {
    @ObservedObject var model: AppModel
    let library: Bibliotheque

    var body: some View {
        if model.viewerSession.isComparing {
            PhotoComparison(model: model, comparison: model.comparison, library: library)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.viewerSession.isViewerOpen {
            VStack(spacing: 0) {
                CompareMarkBanner(model: model, inViewer: true)
                PhotoViewer(model: model, viewer: model.viewer, library: library)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                CompareMarkBanner(model: model, inViewer: false)
                SelectionCounterBanner(model: model)
            PhotoGrid(
                photos: model.displayedPhotos,
                libraryID: library.id,
                rootURL: model.selectedRoot,
                thumbnails: model.thumbnails,
                focusToken: model.gridFocusToken,
                decisions: model.decisionState.decisions,
                noteKeys: model.displayedRatingKeys,
                selection: model.selection,
                displayMode: model.presentation.displayMode,
                showThumbnailFileNames: model.presentation.showThumbnailFileNames,
                revealToken: model.presentation.revealToken,
                listColumns: model.presentation.listColumns,
                selectedID: $model.selectedPhotoID,
                onDecision: { model.decide($0) },
                onRate: { model.rate($0) },
                onOpenViewer: { model.openViewer() },
                onCompare: { model.markOrCompare() },
                onCancelMark: { model.cancelCompareMark() },
                onSelectionGesture: { gesture in
                    model.applySelectionGesture(gesture)
                    return model.selection
                },
                onSelectAll: {
                    model.selectAllDisplayed()
                    return model.selection
                },
                onReduceSelection: {
                    model.reduceSelectionToPrimary()
                    return model.selection
                },
                onPhotoDragBegan: { model.beginPhotoDrag($0) },
                onPhotoDragFinished: { model.photoDrag.finish() },
                undoManager: model.groupActions.undoManager,
                undoManagerSource: { [weak model] in model?.activeUndoManager },
                coupleIdentities: model.coupleIdentities,
                onVisiblePhotos: { model.noteVisiblePhotos($0) },
                findSimilarPhotosMenuTitle: {
                    SimilarPhotoSearchText.contextMenuTitle
                },
                onFindSimilarPhotos: { model.beginSimilarPhotoSearch(entryIdentity: $0) },
                revealInFinderMenuTitle: { OriginalFileText.revealInFinder },
                onRevealInFinder: { model.revealOriginalInFinder(entryIdentity: $0) }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .opacity(model.contentSearchGridIsAttenuated ? 0.55 : 1)
            .accessibilityLabel(model.contentSearchGridAccessibilityHint ?? "")
            .overlay(alignment: .center) {
                if let explanation = model.contentSearchGridExplanation {
                    ContentSearchGridStatus(text: explanation)
                }
            }
                ContentSearchGridFooter(model: model)
            }
        }
    }
}

/// Pagination recherche par contenu (047) : sous la grille, hors zone d'état.
private struct ContentSearchGridFooter: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.isContentSearchActive, model.contentSearchDisplayWindowCanShowMore {
            Button(ContentSearchText.WeakMatch.showTwoHundredMore) { model.showMoreContentSearchResults() }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .center)
                .padding(.vertical, 6)
                .accessibilityLabel(ContentSearchText.WeakMatch.showTwoHundredMoreAccessibility)
                .background(
                    LayoutMarker(
                        name: "content-search-grid-show-more",
                        label: ContentSearchText.WeakMatch.showTwoHundredMore
                    )
                )
        }
    }
}
