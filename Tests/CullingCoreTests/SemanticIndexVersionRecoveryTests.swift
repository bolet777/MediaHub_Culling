import CullingCore
import CullingTestSupport
import GRDB
import XCTest

final class SemanticIndexVersionRecoveryTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testOpenOrCreateRefusesMetadataDriftWithoutQuarantine() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 0x91)
        try index.storeValid(photo: photos[0], vectorSpaceID: space.id, vector: vector)
        let url = index.databaseURL
        try index.shutDown()

        var drifted = space
        drifted.modelBundleFingerprint = "different-fingerprint"
        XCTAssertThrowsError(try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: drifted)) { error in
            XCTAssertEqual(error as? SemanticIndexError, .vectorSpaceMetadataMismatch)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let quarantined = try FileManager.default.contentsOfDirectory(
            at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil
        ).filter {
            $0.lastPathComponent.contains("-quarantine-")
                && $0.lastPathComponent.hasSuffix(SemanticIndexPaths.fileSuffix)
        }
        XCTAssertTrue(quarantined.isEmpty)
        let probe = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: space)
        defer { try? probe.shutDown() }
        let stored = try XCTUnwrap(
            try probe.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.vector
        )
        XCTAssertEqual(stored, vector)
        try probe.shutDown()

    }

    func testOpenOrCreateDatabaseBusyPreservesFileWithoutQuarantine() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 0x42)
        try index.storeValid(photo: photos[0], vectorSpaceID: space.id, vector: vector)
        let url = index.databaseURL
        try index.shutDown()

        SemanticIndex.testingDatabasePoolOpener = { path, configuration in
            throw DatabaseError(resultCode: .SQLITE_BUSY, message: "test busy")
        }
        defer { SemanticIndex.testingDatabasePoolOpener = nil }

        XCTAssertThrowsError(try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: space)) { error in
            XCTAssertEqual(error as? SemanticIndexError, .databaseUnavailable)
        }
        SemanticIndex.testingDatabasePoolOpener = nil
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let quarantined = try FileManager.default.contentsOfDirectory(
            at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil
        ).filter {
            $0.lastPathComponent.contains("-quarantine-")
                && $0.lastPathComponent.hasSuffix(SemanticIndexPaths.fileSuffix)
        }
        XCTAssertTrue(quarantined.isEmpty)

        let reopened = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: space)
        defer { try? reopened.shutDown() }
        let stored = try XCTUnwrap(
            try reopened.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.vector
        )
        XCTAssertEqual(stored, vector)
    }

    func testTruncatedDatabaseStillQuarantinesAndRecreates() throws {
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .testMockV1)
        let instance = try store.catalog.catalogInstanceID()
        let url = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instance, in: store.catalog.catalogDirectory
        )
        let warm = try SemanticIndex.openOrCreate(catalog: store.catalog)
        try warm.shutDown()
        try Data(repeating: 0x00, count: 64).write(to: url)

        let recreated = try SemanticIndex.openOrCreate(catalog: store.catalog)
        defer { try? recreated.shutDown() }
        let quarantined = try FileManager.default.contentsOfDirectory(
            at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil
        ).filter {
            $0.lastPathComponent.contains("-quarantine-")
                && $0.lastPathComponent.hasSuffix(SemanticIndexPaths.fileSuffix)
        }
        XCTAssertEqual(quarantined.count, 1)
        XCTAssertEqual(
            try recreated.countEmbeddings(inState: .valid, vectorSpaceID: SemanticVectorSpace.testMockV1.id), 0
        )
    }
}