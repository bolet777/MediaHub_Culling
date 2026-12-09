import CullingCore
import Foundation

/// Ligne d'inspecteur pendant une recherche par contenu ([contracts/interface.md](specs/042-recherche-par-contenu/contracts/interface.md) § 7).
enum ContentSearchInspectorLine {
    static func text(isContentSearchActive: Bool, browseEntries: [BrowseEntry], selectedPhotoID: Int64?) -> String? {
        guard isContentSearchActive, let selectedPhotoID else { return nil }
        guard let entry = browseEntries.first(where: {
            $0.identity == selectedPhotoID || $0.memberIDs.contains(selectedPhotoID)
        }) else { return nil }
        guard entry.kind == .couple else { return nil }
        return ContentSearchText.inspectorJPEGProvenance
    }
}