import CullingCore
import Foundation

/// Cible d'encodage sémantique (couple groupé → JPEG seul ; DNG masqué comme la grille).
public enum SemanticAnalysisUnitResolver {
    public static func encodingPhotoIDs(
        orderedPhotos: [Photo],
        pairs: [StoredCapturePair]
    ) -> [Int64] {
        let present = Set(orderedPhotos.map(\.id))
        var hiddenDNG = Set<Int64>()
        for pair in pairs where !pair.separated {
            guard let jpeg = pair.jpegAssetID, let dng = pair.dngAssetID,
                  present.contains(jpeg), present.contains(dng)
            else { continue }
            hiddenDNG.insert(dng)
        }
        var seen = Set<Int64>()
        var result: [Int64] = []
        for photo in orderedPhotos {
            if hiddenDNG.contains(photo.id) { continue }
            if seen.insert(photo.id).inserted { result.append(photo.id) }
        }
        return result
    }
}