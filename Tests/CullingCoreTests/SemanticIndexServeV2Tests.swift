import CullingCore
import CullingTestSupport
import XCTest

/// Mutation M-a : servir un vecteur v1 alors que v2 est actif doit faire échouer
/// `testV1VectorIsNotServedWhenV2IsActive`.
final class SemanticIndexServeV2Tests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testV2IdentityMatchesTheContract() {
        let v2 = SemanticVectorSpace.msiglipImageFP16V2
        XCTAssertEqual(v2.id, "msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768")
        XCTAssertEqual(v2.preprocessRecipe, "exif-thumb512-bicubic-v2")
        XCTAssertEqual(
            v2.modelBundleFingerprint,
            "e1550aacc87b31798a70a557e03e0c6169c2294afd8169eb40307c0d591102dd"
        )
        XCTAssertEqual(v2.modelBundleFingerprint, SemanticVectorSpace.msiglipImageFP16V1.modelBundleFingerprint)
        XCTAssertNotEqual(v2.id, SemanticVectorSpace.msiglipImageFP16V1.id)
        XCTAssertEqual(v2.dimension, 768)
        XCTAssertEqual(v2.normalization, "l2-unit")
        XCTAssertEqual(v2.weightPrecision, "fp16")
    }

    func testV1VectorIsNotServedWhenV2IsActive() throws {
        let library = try store.addLibrary()
        let photo = try store.insertPhotos(1, inLibrary: library.id)[0]
        let v1 = SemanticVectorSpace.msiglipImageFP16V1
        let v2 = SemanticVectorSpace.msiglipImageFP16V2
        let vector = try SemanticTestSupport.mockValidVector(space: v1, seed: 0x43)
        let created = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: v1)
        try created.storeValid(photo: photo, vectorSpaceID: v1.id, vector: vector)
        try created.shutDown()

        let reopened = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: v2)
        defer { try? reopened.shutDown() }

        let still = try reopened.storedEmbedding(assetID: photo.id, vectorSpaceID: v1.id)
        XCTAssertEqual(still?.state, .valid)
        XCTAssertEqual(still?.vector, vector)
        XCTAssertEqual(try reopened.vectorSpaceDefinition(id: v1.id), v1)

        let served = try reopened.servedEmbedding(
            assetID: photo.id,
            context: SemanticTestSupport.serveContext(space: v2, library: library),
            photoInCatalog: photo
        )
        XCTAssertNil(served)
        XCTAssertNil(try reopened.storedEmbedding(assetID: photo.id, vectorSpaceID: v2.id))
    }
}
