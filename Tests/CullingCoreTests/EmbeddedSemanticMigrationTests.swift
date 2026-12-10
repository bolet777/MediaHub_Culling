import CullingCore
import CullingTestSupport
import XCTest

/// Migration 045 : les vecteurs v2 restent servis ; un import v1 demande un réimport sans effacer l'index.
final class EmbeddedSemanticMigrationTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testSamePackageIDKeepsV2VectorsServed() throws {
        let library = try store.addLibrary()
        let photo = try store.insertPhotos(1, inLibrary: library.id)[0]
        let v2 = SemanticVectorSpace.msiglipImageFP16V2
        let vector = try SemanticTestSupport.mockValidVector(space: v2, seed: 9)
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: v2)
        defer { try? index.shutDown() }
        try index.storeValid(photo: photo, vectorSpaceID: v2.id, vector: vector)
        let before = try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: v2.id)

        let decision = EmbeddedSemanticMigration.assess(
            importedPackageID: "same-package",
            importedPairedImageVectorSpaceID: v2.id,
            embeddedPackageID: "same-package"
        )

        XCTAssertEqual(decision.notice, .redundantImport)
        XCTAssertTrue(decision.preservesExistingVectors)
        XCTAssertTrue(decision.redundantCopyRemovable)
        XCTAssertEqual(try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: v2.id), before)
        XCTAssertEqual(
            try index.servedEmbedding(
                assetID: photo.id,
                context: SemanticTestSupport.serveContext(space: v2, library: library),
                photoInCatalog: photo
            ),
            vector
        )
    }

    func testDifferentPackageIDLeavesV2VectorsUnchanged() throws {
        let library = try store.addLibrary()
        let photo = try store.insertPhotos(1, inLibrary: library.id)[0]
        let v2 = SemanticVectorSpace.msiglipImageFP16V2
        let vector = try SemanticTestSupport.mockValidVector(space: v2, seed: 4)
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: v2)
        defer { try? index.shutDown() }
        try index.storeValid(photo: photo, vectorSpaceID: v2.id, vector: vector)
        let before = try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: v2.id)

        let decision = EmbeddedSemanticMigration.assess(
            importedPackageID: "imported-other",
            importedPairedImageVectorSpaceID: v2.id,
            embeddedPackageID: "embedded"
        )

        XCTAssertEqual(decision.notice, .importedPackageLeftInPlace)
        XCTAssertTrue(decision.preservesExistingVectors)
        XCTAssertFalse(decision.redundantCopyRemovable)
        XCTAssertEqual(try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: v2.id), before)
        XCTAssertEqual(
            try index.servedEmbedding(
                assetID: photo.id,
                context: SemanticTestSupport.serveContext(space: v2, library: library),
                photoInCatalog: photo
            ),
            vector
        )
    }

    func testLegacyImportRequiresReimportAndDoesNotServeV1() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let current = photos[0]
        let legacy = photos[1]
        let v1 = SemanticVectorSpace.msiglipImageFP16V1
        let v2 = SemanticVectorSpace.msiglipImageFP16V2
        let currentVector = try SemanticTestSupport.mockValidVector(space: v2, seed: 2)
        let legacyVector = try SemanticTestSupport.mockValidVector(space: v1, seed: 1)
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: v2)
        defer { try? index.shutDown() }
        try index.register(vectorSpace: v1)
        try index.storeValid(photo: current, vectorSpaceID: v2.id, vector: currentVector)
        try index.storeValid(photo: legacy, vectorSpaceID: v1.id, vector: legacyVector)
        let before = try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: v2.id)

        let decision = EmbeddedSemanticMigration.assess(
            importedPackageID: "legacy-import",
            importedPairedImageVectorSpaceID: v1.id,
            embeddedPackageID: "embedded-v2"
        )

        XCTAssertEqual(decision.notice, .reimportRequired)
        XCTAssertTrue(decision.preservesExistingVectors)
        XCTAssertEqual(try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: v2.id), before)
        let context = SemanticTestSupport.serveContext(space: v2, library: library)
        XCTAssertEqual(
            try index.servedEmbedding(assetID: current.id, context: context, photoInCatalog: current),
            currentVector
        )
        XCTAssertNil(try index.servedEmbedding(assetID: legacy.id, context: context, photoInCatalog: legacy))
        XCTAssertEqual(try index.storedEmbedding(assetID: legacy.id, vectorSpaceID: v1.id)?.vector, legacyVector)
    }
}
