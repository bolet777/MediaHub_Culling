import CryptoKit
import CullingCore
import CullingMedia
import Foundation

/// Paquet synthétique image + texte pour les tests d’import (aucun Core ML réel).
public enum SemanticTextPackageFixtures {
    public struct BuiltPackage {
        public var root: URL
        public var imageSpace: SemanticVectorSpace
        public var textManifest: SemanticTextBundleManifest
    }

    public static func writeImportablePackage(
        expectedSelfCheckVectors: [[Float]]? = nil
    ) throws -> BuiltPackage {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        let imageModel = "image-mock.mlmodelc"
        let textModel = "text-mock.mlmodelc"
        let tokenizerPath = "tokenizer/tokenizer.json"
        let tokenizerConfigPath = "tokenizer/tokenizer_config.json"

        let imageWeight = Data("image-weight".utf8)
        let imageCore = Data("image-core".utf8)
        let textWeight = Data("text-weight".utf8)
        let textCore = Data("text-core".utf8)
        let tokenizer = Data("{}".utf8)
        let tokenizerConfig = Data(#"{"tokenizer_class":"T5Tokenizer"}"#.utf8)

        try writeArtifact(imageModel + "/weights/weight.bin", data: imageWeight, root: root)
        try writeArtifact(imageModel + "/coremldata.bin", data: imageCore, root: root)
        try writeArtifact(textModel + "/weights/weight.bin", data: textWeight, root: root)
        try writeArtifact(textModel + "/coremldata.bin", data: textCore, root: root)
        try writeArtifact(tokenizerPath, data: tokenizer, root: root)
        try writeArtifact(tokenizerConfigPath, data: tokenizerConfig, root: root)

        var space = SemanticVectorSpace.testMockV1
        space.weightPrecision = "fp16"
        let imageManifestData = try encodeImageManifest(
            space: space,
            compiledPath: imageModel,
            artifacts: [
                ("\(imageModel)/weights/weight.bin", sha256(imageWeight)),
                ("\(imageModel)/coremldata.bin", sha256(imageCore)),
            ]
        )
        try imageManifestData.write(to: root.appendingPathComponent("msiglip-image-fp16-bundle-manifest.json"))
        space.modelBundleFingerprint = sha256(imageManifestData)

        let mockEncoder = MockSemanticTextEncoder()
        let selfCheckTexts = ["alpha", "beta", "gamma"]
        var selfCheck: [SemanticTextBundleManifest.SelfCheckEntry] = []
        for (index, text) in selfCheckTexts.enumerated() {
            let ids = Array(repeating: Int32(1), count: 64)
            let vector: [Float]
            if let preset = expectedSelfCheckVectors, index < preset.count {
                vector = preset[index]
            } else {
                vector = try awaitBlocking { try await mockEncoder.encode(ids: ids) }
            }
            selfCheck.append(
                SemanticTextBundleManifest.SelfCheckEntry(
                    text: text,
                    expectedEmbedding: vector.map(Double.init),
                    minCosine: 0.99
                )
            )
        }

        let textManifestData = try encodeTextManifest(
            paired: space,
            compiledPath: textModel,
            tokenizerArtifacts: [
                (tokenizerPath, sha256(tokenizer), "tokenizer-json"),
                (tokenizerConfigPath, sha256(tokenizerConfig), "tokenizer-config"),
            ],
            textArtifacts: [
                ("\(textModel)/weights/weight.bin", sha256(textWeight)),
                ("\(textModel)/coremldata.bin", sha256(textCore)),
            ],
            selfCheck: selfCheck
        )
        try textManifestData.write(to: root.appendingPathComponent(SemanticTextBundle.manifestFileName))
        let decoded = try JSONDecoder().decode(SemanticTextBundleManifest.self, from: textManifestData)

        return BuiltPackage(root: root, imageSpace: space, textManifest: decoded)
    }

    public static func writeTextOnlyFragment(
        paired: SemanticVectorSpace,
        pairingBroken: Bool = false,
        manifestVersion: Int = 1,
        weightPrecision: String = "fp16"
    ) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-text-frag-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let textModel = "text-mock.mlmodelc"
        let tokenizerPath = "tokenizer/tokenizer.json"
        let tokenizerConfigPath = "tokenizer/tokenizer_config.json"
        let textWeight = Data("tw".utf8)
        let textCore = Data("tc".utf8)
        let tokenizer = Data("{}".utf8)
        let tokenizerConfig = Data(#"{"tokenizer_class":"T5Tokenizer"}"#.utf8)
        try writeArtifact(textModel + "/weights/weight.bin", data: textWeight, root: root)
        try writeArtifact(textModel + "/coremldata.bin", data: textCore, root: root)
        try writeArtifact(tokenizerPath, data: tokenizer, root: root)
        try writeArtifact(tokenizerConfigPath, data: tokenizerConfig, root: root)

        var pairedSpace = paired
        if pairingBroken {
            pairedSpace.modelRevision = "broken"
        }
        let manifestData = try encodeTextManifest(
            paired: pairedSpace,
            compiledPath: textModel,
            tokenizerArtifacts: [
                (tokenizerPath, sha256(tokenizer), "tokenizer-json"),
                (tokenizerConfigPath, sha256(tokenizerConfig), "tokenizer-config"),
            ],
            textArtifacts: [
                ("\(textModel)/weights/weight.bin", sha256(textWeight)),
                ("\(textModel)/coremldata.bin", sha256(textCore)),
            ],
            selfCheck: [],
            manifestVersion: manifestVersion,
            weightPrecision: weightPrecision
        )
        try manifestData.write(to: root.appendingPathComponent(SemanticTextBundle.manifestFileName))
        return root
    }

    private static func writeArtifact(_ relative: String, data: Data, root: URL) throws {
        let url = root.appendingPathComponent(relative)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func encodeImageManifest(
        space: SemanticVectorSpace,
        compiledPath: String,
        artifacts: [(String, String)]
    ) throws -> Data {
        let manifest = SemanticModelBundleManifest(
            manifestVersion: 1,
            vectorSpace: SemanticModelBundleManifest.ManifestVectorSpace(
                id: space.id,
                modelRevision: space.modelRevision,
                preprocessRecipe: space.preprocessRecipe,
                tokenizerRevision: space.tokenizerRevision,
                weightPrecision: space.weightPrecision,
                dimension: space.dimension,
                normalization: space.normalization,
                schemaVersion: space.schemaVersion
            ),
            compiledModelRelativePath: compiledPath,
            inputFeatureName: "pixel_values",
            outputFeatureName: "embedding",
            artifacts: artifacts.map { SemanticModelBundleManifest.ManifestArtifact(relativePath: $0.0, sha256: $0.1) }
        )
        return try JSONEncoder().encode(manifest)
    }

    private static func encodeTextManifest(
        paired: SemanticVectorSpace,
        compiledPath: String,
        tokenizerArtifacts: [(String, String, String)],
        textArtifacts: [(String, String)],
        selfCheck: [SemanticTextBundleManifest.SelfCheckEntry],
        manifestVersion: Int = 1,
        weightPrecision: String = "fp16"
    ) throws -> Data {
        let tokenizerRevision: String
        if let jsonHash = tokenizerArtifacts.first(where: { $0.2 == "tokenizer-json" })?.1 {
            tokenizerRevision = "sha256:\(jsonHash)"
        } else {
            tokenizerRevision = "test-v1"
        }
        let manifest = SemanticTextBundleManifest(
            manifestVersion: manifestVersion,
            pairedImageVectorSpaceID: paired.id,
            modelRevision: paired.modelRevision,
            dimension: paired.dimension,
            normalization: paired.normalization,
            weightPrecision: weightPrecision,
            tokenizerRevision: tokenizerRevision,
            maxTokens: 64,
            padTokenID: 1,
            eosTokenID: 1,
            compiledModelRelativePath: compiledPath,
            inputFeatureName: "input_ids",
            outputFeatureName: "embedding_normalise",
            tokenizerArtifacts: tokenizerArtifacts.map {
                SemanticTextBundleManifest.TokenizerArtifact(relativePath: $0.0, sha256: $0.1, role: $0.2)
            },
            artifacts: textArtifacts.map {
                SemanticTextBundleManifest.Artifact(relativePath: $0.0, sha256: $0.1)
            },
            selfCheck: selfCheck
        )
        return try JSONEncoder().encode(manifest)
    }

    private static func awaitBlocking<T>(_ work: @escaping () async throws -> T) throws -> T {
        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<T, Error>?
        Task {
            do {
                result = .success(try await work())
            } catch {
                result = .failure(error)
            }
            semaphore.signal()
        }
        semaphore.wait()
        return try result!.get()
    }
}