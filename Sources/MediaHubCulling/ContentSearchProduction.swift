import CullingCore
import CullingMedia
import Foundation

@MainActor
enum ContentSearchProduction {
    static func makeDependencies(
        model: AppModel,
        packageRoot: URL,
        textEncoder: SemanticTextEncoding,
        tokenizer: ContentQueryTokenizing
    ) -> ContentSearchController.Dependencies {
        let space = model.semanticServices.configuration.activeVectorSpace
        return ContentSearchController.Dependencies(
            tokenizer: tokenizer,
            textEncoder: textEncoder,
            vectorSpace: space,
            prepareTextEncoder: {
                _ = try await textEncoder.encode(ids: Array(repeating: Int32(1), count: 64))
            },
            rank: { [weak model] input in
                guard let model else { throw CancellationError() }
                return try await Task { @MainActor in
                    try await model.rankContentSearch(input: input)
                }.value
            }
        )
    }

    static func makeTextEncoder(bundleRoot: URL) throws -> SemanticTextEncoding {
        let space = SemanticVectorSpace.msiglipImageFP16V2
        let textBundle = try SemanticTextBundle.load(from: bundleRoot, pairedImageSpace: space)
        let core = try CoreMLSemanticTextEncoder(bundle: textBundle)
        return IdleUnloadingTextEncoder(inner: core, dimension: textBundle.manifest.dimension)
    }
}