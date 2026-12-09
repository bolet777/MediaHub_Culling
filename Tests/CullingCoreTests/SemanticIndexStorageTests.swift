import CullingTestSupport
import XCTest
@testable import CullingCore

final class SemanticIndexStorageTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testCatalogMigrationAssignsStableInstanceID() throws {
        let first = try store.catalog.catalogInstanceID()
        _ = try store.reopen()
        let second = try store.catalog.catalogInstanceID()
        XCTAssertEqual(first, second)
    }

    func testSemanticFileNamingConvention() throws {
        let id = try store.catalog.catalogInstanceID()
        let url = SemanticIndexPaths.databaseURL(
            catalogInstanceID: id, in: store.catalog.catalogDirectory
        )
        XCTAssertTrue(url.path.contains("SemanticIndex/semantic-"))
        XCTAssertTrue(url.lastPathComponent.hasSuffix(".sqlite"))
        XCTAssertEqual(
            url.lastPathComponent,
            "semantic-\(id.uuidString.lowercased()).sqlite"
        )
    }

    func testCreateOpenAndReopenPersistence() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(2, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 0xAB)
        try index.storeValid(photo: photos[0], vectorSpaceID: space.id, vector: vector)

        _ = try store.reopen()
        switch try SemanticIndex.open(catalog: store.catalog, activeVectorSpace: space) {
        case let .bound(reopened):
            let served = try reopened.servedEmbedding(
                assetID: photos[0].id,
                context: SemanticTestSupport.serveContext(space: space, library: library),
                photoInCatalog: try store.catalog.photo(id: photos[0].id)
            )
            XCTAssertEqual(served, vector)
        case .absent, .refused:
            XCTFail("expected bound index")
        }
    }

    func testRefuseMismatchingCatalogInstance() throws {
        let space = SemanticVectorSpace.prototypeV1
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)

        let other = try TestCatalog()
        defer { other.remove() }
        let sourceURL = SemanticIndexPaths.databaseURL(
            catalogInstanceID: try store.catalog.catalogInstanceID(),
            in: store.catalog.catalogDirectory
        )
        let misplacedURL = SemanticIndexPaths.databaseURL(
            catalogInstanceID: try other.catalog.catalogInstanceID(),
            in: other.catalog.catalogDirectory
        )
        try FileManager.default.createDirectory(
            at: misplacedURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try FileManager.default.copyItem(at: sourceURL, to: misplacedURL)

        let result = try SemanticIndex.open(catalog: other.catalog, activeVectorSpace: space)
        guard case let .refused(.catalogInstanceMismatch(expected, found)) = result else {
            return XCTFail("expected mismatch refusal, got \(result)")
        }
        XCTAssertEqual(expected, try other.catalog.catalogInstanceID())
        XCTAssertEqual(found, try store.catalog.catalogInstanceID())
        XCTAssertNotEqual(expected, found)
    }

    func testRestoredCatalogSameInstanceDifferentFingerprintDoesNotServe() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let assetID = photos[0].id
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 0xCD)
        try index.storeValid(photo: photos[0], vectorSpaceID: space.id, vector: vector)
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: assetID, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: photos[0]
        ))

        // Même identifiant photo, autre contenu simulé (restauration d'instantané).
        try store.catalog.upsertPhotos([
            DiscoveredPhoto(
                relativePath: photos[0].relativePath,
                fileExtension: "jpg",
                byteSize: photos[0].byteSize + 99,
                modifiedAt: photos[0].modifiedAt,
                state: .present
            ),
        ], inLibrary: library.id)
        let updated = try XCTUnwrap(try store.catalog.photo(id: assetID))
        XCTAssertNil(try index.servedEmbedding(
            assetID: assetID, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: updated
        ))
    }

    func testReusedAssetIDWrongCatalogNeverServes() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1

        let other = try TestCatalog()
        defer { other.remove() }
        let otherLibrary = try other.addLibrary()
        let otherPhotos = try other.insertPhotos(1, inLibrary: otherLibrary.id)
        XCTAssertEqual(photos[0].id, otherPhotos[0].id, "AUTOINCREMENT typically matches on fresh DBs")

        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let indexA = try SemanticIndex.openOrCreate(catalog: store.catalog)
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 1)
        try indexA.storeValid(photo: photos[0], vectorSpaceID: space.id, vector: vector)

        if case .absent = try SemanticIndex.open(catalog: other.catalog, activeVectorSpace: space) {
            // expected
        } else {
            XCTFail("expected absent semantic file for other catalog")
        }
        XCTAssertNotEqual(
            try store.catalog.catalogInstanceID(),
            try other.catalog.catalogInstanceID()
        )
        XCTAssertEqual(photos[0].id, otherPhotos[0].id)
    }

    func testUniqueConstraintPreventsDuplicateRows() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 2)
        try index.storeValid(photo: photos[0], vectorSpaceID: space.id, vector: vector)
        try index.storeValid(photo: photos[0], vectorSpaceID: space.id, vector: vector)
        XCTAssertEqual(try index.embeddingRows(vectorSpaceID: space.id).count, 1)
    }

    func testDiskFullLeavesNoValidVector() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        index.simulateDiskFullOnNextWrite = true
        XCTAssertThrowsError(try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0)
        )) { error in
            XCTAssertEqual(error as? SemanticIndexError, .diskFull)
        }
        XCTAssertNil(try index.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)?.vector)
    }

    func testStuckInProgressResetsToPending() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.recordPending(photo: photos[0], vectorSpaceID: space.id)
        try index.markInProgress(assetID: photos[0].id, vectorSpaceID: space.id)

        _ = try store.reopen()
        let rebound = try SemanticIndex.openOrCreate(catalog: store.catalog)
        XCTAssertEqual(
            try rebound.recoverAbandonedInProgress(vectorSpaceID: space.id, preservingSessionIDs: []),
            1
        )
        let stored = try rebound.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)
        XCTAssertEqual(stored?.state, .pending)
    }

    func testServedRequiresMatchingLibraryAndRelativePath() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0x11)
        )
        let assetID = photos[0].id
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: assetID, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: photos[0]
        ))

        try store.rawExecute("""
            UPDATE src_asset SET rel_path = 'p/relocated.jpg' WHERE id = \(assetID)
            """)
        let relocated = try XCTUnwrap(try store.catalog.photo(id: assetID))
        XCTAssertEqual(relocated.relativePath, "p/relocated.jpg")
        XCTAssertEqual(relocated.byteSize, photos[0].byteSize)
        XCTAssertNil(try index.servedEmbedding(
            assetID: assetID, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: relocated
        ))

        let libraryB = try store.addLibrary(path: "/culling-test/lib-b", name: "B")
        try store.rawExecute("""
            UPDATE src_asset SET root_id = \(libraryB.id), rel_path = 'q/other.jpg' WHERE id = \(assetID)
            """)
        let movedLibrary = try XCTUnwrap(try store.catalog.photo(id: assetID))
        XCTAssertEqual(movedLibrary.libraryId, libraryB.id)
        XCTAssertNil(try index.servedEmbedding(
            assetID: assetID,
            context: SemanticTestSupport.serveContext(space: space, library: libraryB),
            photoInCatalog: movedLibrary
        ))
    }

    func testServedRefusesWithdrawnLibraryDespiteValidRow() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0x21)
        )
        let visible = try SemanticTestSupport.visibleLibraryIDs(in: store.catalog)
        let ctx = SemanticTestSupport.serveContext(space: space, visibleLibraryIDs: visible)
        XCTAssertNotNil(try index.servedEmbedding(assetID: photos[0].id, context: ctx, photoInCatalog: photos[0]))

        try store.catalog.withdrawLibrary(id: library.id)
        let hiddenVisible = try SemanticTestSupport.visibleLibraryIDs(in: store.catalog)
        let hiddenCtx = SemanticTestSupport.serveContext(space: space, visibleLibraryIDs: hiddenVisible)
        let stillThere = try XCTUnwrap(try store.catalog.photo(id: photos[0].id))
        XCTAssertNil(try index.servedEmbedding(assetID: photos[0].id, context: hiddenCtx, photoInCatalog: stillThere))
    }

    func testServedRefusesUnreadablePhoto() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0x22)
        )
        var unreadable = photos[0]
        unreadable.state = .unreadable
        XCTAssertNil(try index.servedEmbedding(
            assetID: unreadable.id,
            context: SemanticTestSupport.serveContext(space: space, library: library),
            photoInCatalog: unreadable
        ))
    }

    func testServedRequiresActiveVectorSpace() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let spaceA = SemanticVectorSpace.prototypeV1
        var spaceB = spaceA
        spaceB.id = "other-space-id-for-serve-test"
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: spaceA)
        try index.register(vectorSpace: spaceB)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: spaceA.id,
            vector: try SemanticTestSupport.mockValidVector(space: spaceA, seed: 0x23)
        )
        XCTAssertNotNil(try index.servedEmbedding(
            assetID: photos[0].id,
            context: SemanticTestSupport.serveContext(space: spaceA, library: library),
            photoInCatalog: photos[0]
        ))
        XCTAssertNil(try index.servedEmbedding(
            assetID: photos[0].id,
            context: SemanticTestSupport.serveContext(space: spaceB, library: library),
            photoInCatalog: photos[0]
        ))
    }

    func testVectorSpaceMetadataRegistered() throws {
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        _ = index
        let rows = try index.embeddingRows(vectorSpaceID: space.id)
        XCTAssertTrue(rows.isEmpty)
        let openAgain = try SemanticIndex.openOrCreate(catalog: store.catalog)
        try openAgain.register(vectorSpace: space)
    }

    func testServedEmbeddingRecordVectorMatchesBindingSnapshot() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0x31)
        )
        let ctx = SemanticTestSupport.serveContext(space: space, library: library)
        let record = try XCTUnwrap(try index.servedEmbeddingRecord(
            assetID: photos[0].id, context: ctx, photoInCatalog: photos[0]
        ))
        XCTAssertTrue(record.sourceBinding.matches(photo: photos[0]))
        XCTAssertEqual(try index.servedEmbedding(
            assetID: photos[0].id, context: ctx, photoInCatalog: photos[0]
        ), record.vector)
    }
}