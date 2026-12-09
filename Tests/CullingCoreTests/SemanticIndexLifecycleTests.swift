import CryptoKit
import CullingCore
import CullingTestSupport
import XCTest

final class SemanticIndexLifecycleTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
        SemanticIndexLiveCoordination.activeEncodingSessions = { [] }
    }

    override func tearDown() {
        SemanticIndexLiveCoordination.activeEncodingSessions = { [] }
        store?.remove()
        store = nil
    }

    func testEraseRemovesOnlyLinkedSemanticFiles() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0x01)
        )
        let url = index.databaseURL
        let instance = try store.catalog.catalogInstanceID()
        let otherURL = SemanticIndexPaths.databaseURL(
            catalogInstanceID: UUID(), in: store.catalog.catalogDirectory
        )
        try Data("orphan".utf8).write(to: otherURL)

        XCTAssertEqual(
            try SemanticIndex.erase(for: store.catalog, closing: index),
            .erased
        )
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: otherURL.path))

        let reopened = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        XCTAssertEqual(reopened.catalogInstanceID, instance)
    }

    func testShutDownHandleDoesNotServeAfterErase() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0x02)
        )
        XCTAssertThrowsError(try {
            _ = try SemanticIndex.erase(for: store.catalog, closing: index)
            _ = try index.servedEmbedding(
                assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: photos[0]
            )
        }()) { error in
            XCTAssertEqual(error as? SemanticIndexError, .closed)
        }
    }

    func testEraseRefusesWhenEncodingSessionsActive() throws {
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .prototypeV1)
        let session = UUID()
        SemanticIndexLiveCoordination.activeEncodingSessions = { [session] }
        XCTAssertThrowsError(try SemanticIndex.erase(for: store.catalog, closing: nil)) { error in
            guard case .eraseRefusedActiveSessions(let set) = error as? SemanticIndexError else {
                return XCTFail("wrong error \(error)")
            }
            XCTAssertEqual(set, [session])
        }
    }

    func testEraseRefusesRenamedForeignInstanceFile() throws {
        let other = try TestCatalog()
        defer { other.remove() }
        let foreignIndex = try SemanticIndex.create(catalog: other.catalog, activeVectorSpace: .prototypeV1)
        defer { try? foreignIndex.shutDown() }
        let foreignURL = foreignIndex.databaseURL
        let targetURL = SemanticIndexPaths.databaseURL(
            catalogInstanceID: try store.catalog.catalogInstanceID(),
            in: store.catalog.catalogDirectory
        )
        let directory = targetURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let bytes = try Data(contentsOf: foreignURL)
        let hashBefore = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        try bytes.write(to: targetURL)

        XCTAssertThrowsError(try SemanticIndex.erase(for: store.catalog, closing: nil)) { error in
            XCTAssertEqual(error as? SemanticIndexError, .eraseRefusedUnverifiedIdentity)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: targetURL.path))
        XCTAssertEqual(try SemanticTestSupport.sha256Hex(of: targetURL), hashBefore)
    }

    func testEraseRefusesWhileSecondHandleOpen() throws {
        let space = SemanticVectorSpace.prototypeV1
        let indexA = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let indexB = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: space)
        defer {
            try? indexB.shutDown()
            try? indexA.shutDown()
        }
        XCTAssertThrowsError(try SemanticIndex.erase(for: store.catalog, closing: indexA)) { error in
            guard case .eraseRefusedOpenHandles(let count) = error as? SemanticIndexError else {
                return XCTFail("wrong error \(error)")
            }
            XCTAssertEqual(count, 2)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: indexA.databaseURL.path))
    }

    func testEraseResetDoesNotServePreviousEmbedding() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0xEE)
        )
        _ = try SemanticIndex.erase(for: store.catalog, closing: index)
        let fresh = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        defer { try? fresh.shutDown() }
        XCTAssertNil(try fresh.servedEmbedding(
            assetID: photos[0].id, context: SemanticTestSupport.serveContext(space: space, library: library), photoInCatalog: photos[0]
        ))
    }

    func testEraseCloseFailureLeavesFilesIntact() throws {
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        index.testingSimulateCloseFailure = true
        let url = index.databaseURL
        XCTAssertThrowsError(try SemanticIndex.erase(for: store.catalog, closing: index)) { error in
            XCTAssertEqual(error as? SemanticIndexError, .closeFailed)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testCorruptIndexQuarantinedAndRecreated() throws {
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .prototypeV1)
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let instance = try store.catalog.catalogInstanceID()
        let url = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instance, in: store.catalog.catalogDirectory
        )
        let index = try SemanticIndex.openOrCreate(catalog: store.catalog)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: SemanticVectorSpace.prototypeV1.id,
            vector: try SemanticTestSupport.mockValidVector(space: .prototypeV1, seed: 0x42)
        )
        try? index.shutDown()
        try Data(repeating: 0x00, count: 64).write(to: url)

        let recreated = try SemanticIndex.openOrCreate(catalog: store.catalog)
        defer { try? recreated.shutDown() }
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "index recréé au chemin canonique")
        let quarantined = try FileManager.default.contentsOfDirectory(
            at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil
        ).filter {
            $0.lastPathComponent.contains("-quarantine-")
                && $0.lastPathComponent.hasSuffix(SemanticIndexPaths.fileSuffix)
        }
        XCTAssertEqual(quarantined.count, 1)
        XCTAssertEqual(
            try recreated.countEmbeddings(
                inState: .valid, vectorSpaceID: SemanticVectorSpace.prototypeV1.id
            ),
            0
        )
    }

    func testTruncatedSemanticFileRefused() throws {
        _ = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .prototypeV1)
        let instance = try store.catalog.catalogInstanceID()
        let url = SemanticIndexPaths.databaseURL(
            catalogInstanceID: instance, in: store.catalog.catalogDirectory
        )
        try Data(repeating: 0x00, count: 64).write(to: url)
        switch try SemanticIndex.open(catalog: store.catalog) {
        case .bound:
            XCTFail("expected corrupt refusal")
        case .absent:
            XCTFail("file exists")
        case let .refused(.corruptOrUnreadable):
            break
        case let .refused(other):
            XCTFail("wrong refusal \(other)")
        }
    }

    func testDeinitReleasesOpenHandleWithoutExplicitShutDown() throws {
        let url: URL
        do {
            let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .testMockV1)
            url = index.databaseURL
            XCTAssertEqual(SemanticIndexOpenHandleRegistry.shared.openCount(for: url), 1)
        }
        XCTAssertEqual(SemanticIndexOpenHandleRegistry.shared.openCount(for: url), 0)
    }

    func testShutDownClosesDatabasePool() throws {
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: .prototypeV1)
        let url = index.databaseURL
        XCTAssertEqual(SemanticIndexOpenHandleRegistry.shared.openCount(for: url), 1)
        try index.shutDown()
        XCTAssertEqual(SemanticIndexOpenHandleRegistry.shared.openCount(for: url), 0)
        try index.shutDown()
    }

    func testConcurrentShutDownOnSameHandleUnregistersOnceAndSecondHandleProtectsErase() throws {
        let space = SemanticVectorSpace.testMockV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        let url = index.databaseURL
        let second = try SemanticIndex.openOrCreate(catalog: store.catalog, activeVectorSpace: space)
        XCTAssertEqual(SemanticIndexOpenHandleRegistry.shared.openCount(for: url), 2)

        let group = DispatchGroup()
        for _ in 0..<2 {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                defer { group.leave() }
                try? index.shutDown()
            }
        }
        XCTAssertEqual(group.wait(timeout: .now() + 3), .success)
        XCTAssertEqual(SemanticIndexOpenHandleRegistry.shared.openCount(for: url), 1)

        XCTAssertThrowsError(try SemanticIndex.erase(for: store.catalog, closing: nil)) { error in
            guard case .eraseRefusedOpenHandles(let count) = error as? SemanticIndexError else {
                return XCTFail("\(error)")
            }
            XCTAssertEqual(count, 1)
        }
        try second.shutDown()
        XCTAssertEqual(SemanticIndexOpenHandleRegistry.shared.openCount(for: url), 0)
    }

    func testOpenExistingV1FileWithActiveV2KeepsTheRow() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let photo = photos[0]
        let v1 = SemanticVectorSpace.msiglipImageFP16V1
        let vector = try SemanticTestSupport.mockValidVector(space: v1, seed: 0x11)
        let created = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: v1)
        try created.storeValid(photo: photo, vectorSpaceID: v1.id, vector: vector)
        try created.shutDown()

        let reopened = try SemanticIndex.openOrCreate(
            catalog: store.catalog, activeVectorSpace: .msiglipImageFP16V2
        )
        defer { try? reopened.shutDown() }
        let still = try reopened.storedEmbedding(assetID: photo.id, vectorSpaceID: v1.id)
        XCTAssertEqual(still?.state, .valid)
        XCTAssertEqual(still?.vector, vector)
        XCTAssertEqual(try reopened.vectorSpaceDefinition(id: v1.id), v1)
        XCTAssertEqual(
            try reopened.vectorSpaceDefinition(id: SemanticVectorSpace.msiglipImageFP16V2.id)?.preprocessRecipe,
            "exif-thumb512-bicubic-v2"
        )
    }
}