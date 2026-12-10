import CullingCore
import Foundation

/// Indique s’il reste au moins une photo à encoder pour l’espace actif (démarrage auto 044).
public enum SemanticIndexingPendingWork {
    public static func hasPendingEncoding(
        catalog: Catalog,
        library: Bibliotheque,
        vectorSpace: SemanticVectorSpace
    ) throws -> Bool {
        guard library.state == .online else { return false }
        let photos = try catalog.photos(inLibrary: library.id)
        let pairs = try catalog.capturePairs(inLibrary: library.id)
        let encodingIDs = Set(SemanticAnalysisUnitResolver.encodingPhotoIDs(orderedPhotos: photos, pairs: pairs))
        let candidates = photos.filter { encodingIDs.contains($0.id) }
        guard !candidates.isEmpty else { return false }

        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: vectorSpace)
        defer { try? index.shutDown() }

        let serveContext = SemanticEmbeddingServeContext(
            activeVectorSpaceID: vectorSpace.id,
            visibleLibraryIDs: [library.id]
        )

        for photo in candidates {
            guard photo.state == .present, SemanticImageEncodingFormats.admits(extension: photo.fileExtension) else {
                continue
            }
            if let stored = try index.storedEmbedding(assetID: photo.id, vectorSpaceID: vectorSpace.id),
               stored.state == .valid,
               stored.sourceBinding.matches(photo: photo)
            {
                if (try? index.servedEmbedding(assetID: photo.id, context: serveContext, photoInCatalog: photo)) != nil {
                    continue
                }
            }
            return true
        }
        return false
    }
}