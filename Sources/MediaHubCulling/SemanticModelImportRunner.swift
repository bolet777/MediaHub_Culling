import CullingCore
import CullingMedia
import Foundation

/// Travail d'un import de modèle, hors du fil principal : charge le texte, le tokenizer et l'encodeur
/// du dossier choisi, puis confie la copie et l'auto-contrôle au magasin. Injectable pour les tests (slice 093).
struct SemanticModelImportRunner: Sendable {
    typealias Run = @Sendable (
        _ source: URL,
        _ store: SemanticModelStore,
        _ isCancelled: @escaping @Sendable () -> Bool,
        _ onStep: @escaping @Sendable (SemanticModelImportStep) -> Void
    ) async -> Result<SemanticModelStoredPackage, SemanticModelImportRefusal>

    var run: Run

    static let production = SemanticModelImportRunner { source, store, isCancelled, onStep in
        let paired = SemanticVectorSpace.msiglipImageFP16V2
        do {
            let textBundle = try SemanticTextBundle.load(from: source, pairedImageSpace: paired)
            let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
            let coreEncoder = try CoreMLSemanticTextEncoder(bundle: textBundle)
            return await store.importPackage(
                from: source,
                textEncoder: coreEncoder,
                tokenize: { text in
                    try tokenizer.encode(text).ids
                },
                isCancelled: isCancelled,
                onStep: onStep
            )
        } catch let error as SemanticTextBundleError {
            if case .legacyImageRecipe = error {
                return .failure(.legacyImageRecipe)
            }
            return .failure(.modelLoadFailed)
        } catch {
            return .failure(.modelLoadFailed)
        }
    }
}
