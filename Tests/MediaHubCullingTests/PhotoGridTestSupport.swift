import CullingCore
import CullingMedia
import Foundation
@testable import MediaHubCulling

/// Slice 064 : les harnais gardent leurs appels à étiquettes. Cette extension ne fait que construire le
/// `PhotoGridSnapshot` que la grille reçoit en production ; elle n'ajoute aucun comportement.
extension PhotoGridView {
    func apply(
        photos: [Photo], libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader, selectedID: Int64?,
        selection: SelectionState? = nil, focusToken: Int,
        decisions: [Int64: PhotoDecision] = [:],
        noteKeys: [Int64: Int] = [:],
        displayMode: LibraryDisplayMode = .thumbnails,
        showThumbnailFileNames: Bool = true,
        revealToken: Int = 0,
        coupleIdentities: Set<Int64> = [],
        listColumns: Set<LibraryListColumn> = LibraryListColumns.all
    ) {
        apply(PhotoGridSnapshot(
            photos: photos, libraryID: libraryID, rootURL: rootURL, thumbnails: thumbnails,
            selectedID: selectedID, selection: selection, focusToken: focusToken,
            decisions: decisions, noteKeys: noteKeys, displayMode: displayMode,
            showThumbnailFileNames: showThumbnailFileNames, revealToken: revealToken,
            coupleIdentities: coupleIdentities, listColumns: listColumns
        ))
    }
}
