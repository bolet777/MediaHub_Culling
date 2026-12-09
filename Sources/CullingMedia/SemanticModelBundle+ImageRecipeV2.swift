import CullingCore
import Foundation

extension SemanticModelBundle {
    /// Poids du manifeste image v1 (fichier inchangé, empreinte `e1550aac…`) exposés comme espace actif v2.
    ///
    /// Le manifeste d’image décrit encore `pillow-bicubic-v1`. On ne le réécrit pas.
    /// L’espace renvoyé est v2 : l’encodeur de production et l’index s’en servent.
    public static func loadProductionImageWeights(from rootURL: URL) throws -> SemanticModelBundle {
        let loaded = try load(from: rootURL, expectedSpace: .msiglipImageFP16V1)
        let v2 = SemanticVectorSpace.msiglipImageFP16V2
        guard loaded.manifestFingerprint == v2.modelBundleFingerprint else {
            throw SemanticModelBundleError.manifestFingerprintMismatch(
                expected: v2.modelBundleFingerprint,
                manifest: loaded.manifestFingerprint
            )
        }
        guard loaded.manifest.matches(.msiglipImageFP16V1) else {
            throw SemanticModelBundleError.vectorSpaceMismatch
        }
        return SemanticModelBundle(
            rootURL: loaded.rootURL,
            manifest: loaded.manifest,
            manifestFingerprint: loaded.manifestFingerprint,
            compiledModelURL: loaded.compiledModelURL,
            vectorSpace: v2
        )
    }
}
