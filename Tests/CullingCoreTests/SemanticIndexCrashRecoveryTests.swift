import CullingCore
import CullingTestSupport
import XCTest

final class SemanticIndexCrashRecoveryTests: XCTestCase {
    private var store: TestCatalog!

    override func setUpWithError() throws {
        store = try TestCatalog()
    }

    override func tearDown() {
        store?.remove()
        store = nil
    }

    func testChildProcessKillMidTransactionRollsBackOpenSucceeds() throws {
        let library = try store.addLibrary()
        let photos = try store.insertPhotos(1, inLibrary: library.id)
        let space = SemanticVectorSpace.prototypeV1
        let index = try SemanticIndex.create(catalog: store.catalog, activeVectorSpace: space)
        try index.storeValid(
            photo: photos[0], vectorSpaceID: space.id,
            vector: try SemanticTestSupport.mockValidVector(space: space, seed: 0xAB)
        )
        let catalogHashBefore = try SemanticTestSupport.sha256Hex(of: store.catalog.databaseURL)
        let dbURL = index.databaseURL
        try index.shutDown()

        let root = SemanticTestSupport.packageRoot(fromTestFile: URL(fileURLWithPath: #filePath))
        guard let probe = SemanticTestSupport.crashProbeExecutable(packageRoot: root) else {
            throw XCTSkip("build SemanticIndexCrashProbe first (swift build --product SemanticIndexCrashProbe)")
        }

        let syncFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-probe-sync-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: syncFile) }

        let process = Process()
        process.executableURL = probe
        process.arguments = [dbURL.path, syncFile.path, String(photos[0].id)]
        try process.run()

        let deadline = Date().addingTimeInterval(15)
        while !FileManager.default.fileExists(atPath: syncFile.path), Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: syncFile.path), "probe sync timeout")

        let pid = process.processIdentifier
        kill(pid, SIGKILL)
        process.waitUntilExit()
        XCTAssertFalse(process.isRunning)

        switch try SemanticIndex.open(catalog: store.catalog, activeVectorSpace: space) {
        case let .bound(reopened):
            let stored = try reopened.storedEmbedding(assetID: photos[0].id, vectorSpaceID: space.id)
            XCTAssertEqual(stored?.state, .valid)
            XCTAssertEqual(stored?.vector?.count, space.vectorByteLength)
            XCTAssertEqual(
                try SemanticTestSupport.sha256Hex(of: store.catalog.databaseURL),
                catalogHashBefore
            )
        case .absent:
            XCTFail("expected reopen after crash rollback")
        case let .refused(reason):
            XCTFail("unexpected refusal: \(reason)")
        }
    }
}