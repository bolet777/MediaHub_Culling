import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import XCTest

final class SemanticRealModelOptInTests: XCTestCase {
    private static let cosineThreshold = 0.99

    func testRealCoreMLEncoderMatchesPOCReferencesOptIn() throws {
        guard let compileRoot = resolvedCompileRoot() else {
            throw XCTSkip("Set MEDIAHUB_SEMANTIC_MODEL_COMPILE to etape-2/controle-image/compile")
        }
        guard let corpusImages = SemanticModelBundleLocator.corpusImagesRootFromEnvironment() else {
            throw XCTSkip("Set MEDIAHUB_SEMANTIC_CORPUS_IMAGES to etape-1/corpus/images for POC reference check")
        }

        let bundleRoot = try SemanticFixturePaths.stageImageBundle(linkingCompiledModelFrom: compileRoot)
        defer { try? FileManager.default.removeItem(at: bundleRoot) }

        let bundle = try SemanticModelBundle.load(from: bundleRoot, expectedSpace: .msiglipImageFP16V1)
        let encoder = try CoreMLSemanticImageEncoder(bundle: bundle)
        XCTAssertFalse(encoder.isSimulated)

        let references = try loadReferenceVectors()
        XCTAssertGreaterThanOrEqual(references.count, 1)

        for reference in references.prefix(3) {
            let imageURL = corpusImages.appendingPathComponent(reference.imageFileName)
            guard FileManager.default.isReadableFile(atPath: imageURL.path) else {
                throw XCTSkip("Missing corpus image \(reference.imageFileName)")
            }
            let hashBefore = try SemanticTestSupport.sha256Hex(of: imageURL)
            let photo = Photo(
                id: 1,
                libraryId: 1,
                relativePath: reference.imageFileName,
                fileExtension: "jpg",
                byteSize: Int64(try Data(contentsOf: imageURL).count),
                modifiedAt: Date(),
                state: .present
            )
            let fp = SemanticSourceFingerprint(byteSize: photo.byteSize, contentModificationTime: photo.modifiedAt.timeIntervalSince1970)
            // Seuil 0,99 inchangé : comparaison à la référence Python de la recette v1,
            // via le prétraitement historique. Le chemin de production est la recette v2.
            let vector = try encoder.encodeHistoricalPillowV1(photo: photo, sourceFileURL: imageURL, fingerprint: fp)
            try SemanticVectorFP16.validate(vector, space: bundle.vectorSpace)
            let cosine = try SemanticVectorFP16.cosineSimilarity(vector, reference.fp16Data, dimension: bundle.vectorSpace.dimension)
            XCTAssertGreaterThanOrEqual(cosine, Self.cosineThreshold, "image \(reference.imageId) cosine \(cosine)")
            XCTAssertEqual(try SemanticTestSupport.sha256Hex(of: imageURL), hashBefore)
        }
    }

    private func resolvedCompileRoot() -> URL? {
        if let extra = ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_MODEL_COMPILE"], !extra.isEmpty {
            return URL(fileURLWithPath: extra, isDirectory: true)
        }
        if let root = SemanticModelBundleLocator.bundleRootFromEnvironment() {
            if FileManager.default.fileExists(atPath: root.appendingPathComponent("image-fp16.mlmodelc").path) {
                return root
            }
            if FileManager.default.fileExists(atPath: root.appendingPathComponent("compile/image-fp16.mlmodelc").path) {
                return root.appendingPathComponent("compile", isDirectory: true)
            }
        }
        return nil
    }

    private struct ReferenceVector: Decodable {
        var imageId: String
        var imageFileName: String
        var fp16Base64: String

        var fp16Data: Data { Data(base64Encoded: fp16Base64) ?? Data() }
    }

    private struct ReferenceFile: Decodable {
        var dimension: Int
        var references: [ReferenceVector]
    }

    private func loadReferenceVectors() throws -> [ReferenceVector] {
        let url = SemanticFixturePaths.referenceVectorsURL
        let data = try Data(contentsOf: url)
        let decoded = try JSONDecoder().decode(ReferenceFile.self, from: data)
        return decoded.references.filter { !$0.fp16Data.isEmpty }
    }
}