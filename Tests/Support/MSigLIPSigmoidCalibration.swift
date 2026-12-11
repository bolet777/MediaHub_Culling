import Foundation

/// Probabilité SigLIP pour l’outillage slice 046 — **hors** `Sources/`.
///
/// Source des constantes : [docs/05-recherche-semantique/etape-1/resultats.json](../../../../docs/05-recherche-semantique/etape-1/resultats.json),
/// bloc `modeles.msiglip.echelles_non_utilisees_pour_le_rang`, mesure PyTorch float32 du checkpoint
/// `google/siglip-base-patch16-256-multilingual` révision `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6`
/// (même révision que `SemanticVectorSpace.msiglipImageFP16V2`).
///
/// Le protocole étape 1 documente : le **rang** par cosinus (produit scalaire sur vecteurs L2)
/// est identique à celui par `sigmoïde(exp(logit_scale) × cosinus + logit_bias)`.
/// Les sorties Core ML / `ExactScan` sont des cosinus sur embeddings **déjà normalisés L2**
/// (comme le modèle d’origine) — la sigmoïde est donc applicable pour un **seuil sur p₁**,
/// pas pour réordonner le top-k (monotone en cosinus).
public enum MSigLIPSigmoidCalibration {
    /// Paramètre appris `logit_scale` du checkpoint (PyTorch), **pas** `exp(scale)` dans le tenseur.
    public static let logitScale: Double = 4.709_494_113_922_119
    /// Biais appris `logit_bias` du checkpoint.
    public static let logitBias: Double = -12.885_268_211_364_746
    public static let modelRevision = "8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6"

    /// `p = σ(exp(logit_scale) × cos + logit_bias)` avec cos ∈ [-1, 1] (cosinus interne).
    public static func probability(cosine: Double) -> Double {
        let logit = exp(logitScale) * cosine + logitBias
        return 1.0 / (1.0 + exp(-logit))
    }
}