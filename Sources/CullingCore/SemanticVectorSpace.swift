import Foundation

/// Métadonnées figées d’un espace vectoriel sémantique.
public struct SemanticVectorSpace: Sendable, Equatable {
    public var id: String
    public var modelRevision: String
    public var preprocessRecipe: String
    public var tokenizerRevision: String
    public var weightPrecision: String
    public var dimension: Int
    public var normalization: String
    public var schemaVersion: Int
    public var modelBundleFingerprint: String
    /// `true` pour les encodeurs injectés de test (jamais servis comme espace réel).
    public var isSimulated: Bool

    public init(
        id: String,
        modelRevision: String,
        preprocessRecipe: String,
        tokenizerRevision: String,
        weightPrecision: String,
        dimension: Int,
        normalization: String,
        schemaVersion: Int,
        modelBundleFingerprint: String,
        isSimulated: Bool = false
    ) {
        self.id = id
        self.modelRevision = modelRevision
        self.preprocessRecipe = preprocessRecipe
        self.tokenizerRevision = tokenizerRevision
        self.weightPrecision = weightPrecision
        self.dimension = dimension
        self.normalization = normalization
        self.schemaVersion = schemaVersion
        self.modelBundleFingerprint = modelBundleFingerprint
        self.isSimulated = isSimulated
    }

    /// Encodeur déterministe de test — distinct de tout espace Core ML réel.
    public static let testMockV1 = SemanticVectorSpace(
        id: "test-mock-deterministic-v1",
        modelRevision: "none",
        preprocessRecipe: "none-mock",
        tokenizerRevision: "none",
        weightPrecision: "mock",
        dimension: 768,
        normalization: "l2-unit",
        schemaVersion: 1,
        modelBundleFingerprint: "test-mock-no-coreml",
        isSimulated: true
    )

    /// Alias historique des tests T001–T022 (simulé).
    public static let prototypeV1 = testMockV1

    /// Espace image mSigLIP FP16 validé POC (empreinte = SHA256 du manifeste bundle).
    public static let msiglipImageFP16V1 = SemanticVectorSpace(
        id: "msiglip-8952a4e-pillow-bicubic-v1-fp16-768",
        modelRevision: "8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6",
        preprocessRecipe: "pillow-bicubic-v1",
        tokenizerRevision: "none-indexation-image-only",
        weightPrecision: "fp16",
        dimension: 768,
        normalization: "l2-unit",
        schemaVersion: 1,
        modelBundleFingerprint: "e1550aacc87b31798a70a557e03e0c6169c2294afd8169eb40307c0d591102dd",
        isSimulated: false
    )

    public var vectorByteLength: Int { dimension * MemoryLayout<Float16>.size }
}