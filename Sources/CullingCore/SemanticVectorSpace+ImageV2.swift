import Foundation

extension SemanticVectorSpace {
    /// Espace image v2 : mêmes poids que v1, recette `exif-thumb512-bicubic-v2`.
    /// L’espace v1 reste déclaré pour ouvrir une base déjà écrite et prouver qu’elle n’est pas servie.
    public static let msiglipImageFP16V2 = SemanticVectorSpace(
        id: "msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768",
        modelRevision: "8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6",
        preprocessRecipe: "exif-thumb512-bicubic-v2",
        tokenizerRevision: "none-indexation-image-only",
        weightPrecision: "fp16",
        dimension: 768,
        normalization: "l2-unit",
        schemaVersion: 1,
        modelBundleFingerprint: "e1550aacc87b31798a70a557e03e0c6169c2294afd8169eb40307c0d591102dd",
        isSimulated: false
    )
}
