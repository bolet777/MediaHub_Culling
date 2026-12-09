import CullingCore
import Foundation

/// Disponibilité du paquet pour la recherche par contenu (mémoire, non persistée).
public enum ContentSearchModelAvailability: Equatable, Sendable {
    case absent
    case importing(step: String)
    case invalid(message: String)
    case ready
}

public enum SemanticModelLaunchOutcome: Equatable, Sendable {
    case noPackage
    case ready(root: URL)
    case damaged(message: String)
    /// Paquet déjà installé, manifeste de texte encore couplé à l’espace v1.
    case reimportRequired(message: String)
}

public enum SemanticModelLaunch {
    public static let damagedUserMessage = "Le modèle importé est endommagé. Importez-le de nouveau."
    /// Mots simples, sans les mots interdits de la recherche (042).
    public static let reimportUserMessage =
        "Ce modèle est à réimporter. Il a été préparé pour une ancienne recette d’image. Importez la version mise à jour du modèle."

    /// Relance : nettoie les `.staging-*`, vérifie empreintes sans charger Core ML pour le texte.
    public static func refresh(
        store: SemanticModelStore,
        developmentRoot: URL? = SemanticModelBundleLocator.bundleRootFromEnvironment()
    ) throws -> SemanticModelLaunchOutcome {
        let pairedImageSpace = store.pairedImageSpace
        try store.cleanupStagingOnLaunch()
        if let developmentRoot {
            return try verifyPackage(at: developmentRoot, pairedImageSpace: pairedImageSpace)
        }
        guard let active = try store.activePackage() else { return .noPackage }
        return try verifyPackage(at: active.rootURL, pairedImageSpace: pairedImageSpace)
    }

    private static func verifyPackage(
        at root: URL,
        pairedImageSpace: SemanticVectorSpace
    ) throws -> SemanticModelLaunchOutcome {
        do {
            _ = try SemanticTextBundle.load(from: root, pairedImageSpace: pairedImageSpace)
            if pairedImageSpace.id == SemanticVectorSpace.msiglipImageFP16V2.id {
                _ = try SemanticModelBundle.loadProductionImageWeights(from: root)
            } else {
                _ = try SemanticModelBundle.load(from: root, expectedSpace: pairedImageSpace)
            }
            return .ready(root: root)
        } catch SemanticTextBundleError.legacyImageRecipe {
            return .reimportRequired(message: reimportUserMessage)
        } catch {
            return .damaged(message: damagedUserMessage)
        }
    }
}