import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import XCTest

final class ContentSearchRealModelOptInTests: XCTestCase {
    private struct RankReferenceFile: Decodable {
        struct Query: Decodable {
            var text: String
            var rankedImageIDs: [String]

            enum CodingKeys: String, CodingKey {
                case text
                case rankedImageIDs = "ranked_image_ids"
            }
        }

        var imageIDs: [String]
        var queries: [Query]

        enum CodingKeys: String, CodingKey {
            case imageIDs = "image_ids"
            case queries
        }
    }

    func testRankOrderMatchesPythonReferenceOptIn() async throws {
        guard let packageRoot = SemanticModelBundleLocator.bundleRootFromEnvironment() else {
            throw XCTSkip("MEDIAHUB_SEMANTIC_MODEL_ROOT absent")
        }
        guard let corpusRoot = SemanticModelBundleLocator.corpusImagesRootFromEnvironment() else {
            throw XCTSkip("MEDIAHUB_SEMANTIC_CORPUS_IMAGES absent")
        }
        let textManifest = packageRoot.appendingPathComponent(SemanticTextBundle.manifestFileName)
        guard FileManager.default.isReadableFile(atPath: textManifest.path) else {
            throw XCTSkip("Paquet sans manifeste texte")
        }

        let reference = try loadRankReference()
        XCTAssertEqual(reference.imageIDs.count, 32)

        // Le classement figé vient des vecteurs image Python v1 (fichier de référence, non réencodé).
        // Le manifeste de texte du paquet v2 déclare l’espace image v2. L’égalité de rang n’est pas assouplie.
        let space = SemanticVectorSpace.msiglipImageFP16V2
        let textBundle = try SemanticTextBundle.load(from: packageRoot, pairedImageSpace: space)
        let coreText = try CoreMLSemanticTextEncoder(bundle: textBundle, clock: SteppingSemanticTextEncoderClock())
        let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)

        try assertCorpusImagesReadable(imageIDs: reference.imageIDs, corpusRoot: corpusRoot)
        let corpus = try buildCorpusFromPythonReferenceImages(
            imageIDs: reference.imageIDs,
            space: space
        )

        for queryRef in reference.queries {
            let ids = try tokenizer.encode(queryRef.text).ids
            let queryVector = try await coreText.encode(ids: ids)
            let scan = ExactScan.topK(corpus: corpus, query: queryVector, allowedRows: nil, k: 32)
            let rankedIDs = scan.map { corpus.bindings[$0.row].relativePath }
                .map { ($0 as NSString).deletingPathExtension }
            XCTAssertEqual(
                rankedIDs,
                queryRef.rankedImageIDs,
                "écart de classement pour « \(queryRef.text) »"
            )
        }

        let warmIDs = try tokenizer.encode(reference.queries[0].text).ids
        _ = try await coreText.encode(ids: warmIDs)
        coreText.releaseResources()
        _ = try await coreText.encode(ids: warmIDs)
    }

    private func loadRankReference() throws -> RankReferenceFile {
        let url = SemanticFixturePaths.contentSearchRanks32ReferenceURL
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw XCTSkip("fixtures/content-search-ranks-32-reference.json absent")
        }
        return try JSONDecoder().decode(RankReferenceFile.self, from: Data(contentsOf: url))
    }

    private func assertCorpusImagesReadable(imageIDs: [String], corpusRoot: URL) throws {
        for imageID in imageIDs {
            let url = corpusRoot.appendingPathComponent("\(imageID).jpg")
            guard FileManager.default.isReadableFile(atPath: url.path) else {
                throw XCTSkip("image corpus absente : \(imageID).jpg")
            }
        }
    }

    /// Vecteurs image issus de `validation-32-images` / étape 3 (référence Python), pas de ré-encode Swift ici.
    private func buildCorpusFromPythonReferenceImages(
        imageIDs: [String],
        space: SemanticVectorSpace
    ) throws -> SemanticSearchCorpus {
        let binURL = pythonReferenceImageNormURL()
        guard FileManager.default.isReadableFile(atPath: binURL.path) else {
            throw XCTSkip("ref-lot32-image_fp16-norm.bin absent (\(binURL.path))")
        }
        let floats = try Data(contentsOf: binURL)
        let expectedBytes = imageIDs.count * space.dimension * MemoryLayout<Float>.size
        guard floats.count == expectedBytes else {
            throw XCTSkip("taille inattendue pour ref-lot32-image_fp16-norm.bin")
        }
        var matrix = Data()
        matrix.reserveCapacity(imageIDs.count * space.vectorByteLength)
        var assetIDs: [Int64] = []
        var bindings: [SemanticSourceBinding] = []
        for (index, imageID) in imageIDs.enumerated() {
            let start = index * space.dimension * MemoryLayout<Float>.size
            let chunk = floats.subdata(in: start..<(start + space.dimension * MemoryLayout<Float>.size))
            let vector = chunk.withUnsafeBytes { raw in
                let ptr = raw.bindMemory(to: Float.self)
                return Array(ptr)
            }
            let fp16 = try SemanticVectorFP16.encodeL2Unit(vector, dimension: space.dimension)
            matrix.append(fp16)
            let fileName = "\(imageID).jpg"
            assetIDs.append(Int64(index + 1))
            bindings.append(
                SemanticSourceBinding(
                    libraryId: 1,
                    relativePath: fileName,
                    fingerprint: SemanticSourceFingerprint(byteSize: 1, contentModificationTime: 1)
                )
            )
        }
        return SemanticSearchCorpus(
            catalogInstanceID: UUID(),
            vectorSpaceID: space.id,
            libraryID: 1,
            dimension: space.dimension,
            rows: imageIDs.count,
            assetIDs: assetIDs,
            bindings: bindings,
            matrix: matrix,
            token: SemanticIndex.CorpusInvalidationToken(
                vectorSpaceID: space.id,
                encodingEpoch: 1,
                validCount: imageIDs.count,
                maxUpdatedAt: 0
            )
        )
    }

    private func pythonReferenceImageNormURL() -> URL {
        if let raw = ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_REFERENCE_ROOT"], !raw.isEmpty {
            return URL(fileURLWithPath: raw, isDirectory: true)
                .appendingPathComponent("ref-lot32-image_fp16-norm.bin")
        }
        return URL(fileURLWithPath: "/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/donnees/ref-lot32-image_fp16-norm.bin")
    }
}