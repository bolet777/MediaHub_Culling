import Combine
import CullingCore
import CullingMedia
import Foundation

/// Couples JPEG/DNG de la bibliothèque affichée : couples enregistrés et fichier consulté par entrée.
/// Ne lit que le catalogue ; séparer, regrouper et montrer le fichier consulté restent à l'app.
@MainActor
final class CapturePairBrowsing: ObservableObject {
    /// Fichier consulté pour une entrée, pour cette session seulement. Absent : le JPEG.
    @Published private(set) var consultedByEntry: [Int64: Int64] = [:]
    /// Couples enregistrés de la bibliothèque affichée.
    private(set) var pairs: [StoredCapturePair] = []

    func reload(catalog: Catalog?, libraryID: Int64?) {
        guard let catalog, let libraryID else {
            pairs = []
            return
        }
        pairs = (try? catalog.capturePairs(inLibrary: libraryID)) ?? []
    }

    func clear() {
        consultedByEntry = [:]
        pairs = []
    }

    func consult(_ fileID: Int64, forEntry identity: Int64) {
        var next = consultedByEntry
        next[identity] = fileID
        consultedByEntry = next
    }

    func consultedFileID(for entry: BrowseEntry) -> Int64 {
        BrowseConsultation.fileID(entry: entry, choice: consultedByEntry)
    }

    /// Couple d'une entrée ou d'un de ses membres.
    func pair(for identity: Int64, entry: BrowseEntry?) -> StoredCapturePair? {
        pairs.first { pair in
            if let jpeg = pair.jpegAssetID, jpeg == identity || entry?.memberIDs.contains(jpeg) == true { return true }
            if let dng = pair.dngAssetID, dng == identity || entry?.memberIDs.contains(dng) == true { return true }
            return false
        }
    }

    /// Couple de la photo sélectionnée : l'un de ses fichiers, ou l'entrée qui le contient.
    func pair(forSelected id: Int64, entry: () -> BrowseEntry?) -> StoredCapturePair? {
        pairs.first { pair in
            pair.jpegAssetID == id || pair.dngAssetID == id
                || entry()?.memberIDs.contains { member in
                    member == pair.jpegAssetID || member == pair.dngAssetID
                } == true
        }
    }

    /// Couples liés dont les deux fichiers sont visés.
    func linkedCouples(in ids: Set<Int64>) -> [(jpeg: Int64, dng: Int64)] {
        pairs.compactMap { pair in
            guard pair.bothLinked, let jpeg = pair.jpegAssetID, let dng = pair.dngAssetID,
                  ids.contains(jpeg), ids.contains(dng) else { return nil }
            return (jpeg, dng)
        }
    }
}
