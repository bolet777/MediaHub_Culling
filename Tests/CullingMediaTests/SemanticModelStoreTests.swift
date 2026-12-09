import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

private struct NoOpTrialLoader: SemanticTextModelTrialLoading, Sendable {
    func verifyTrialLoad(textBundle: SemanticTextBundle) throws {}
}

private struct FixedDiskSpace: SemanticModelDiskSpaceProviding, Sendable {
    var bytes: Int64
    func availableBytes(at directory: URL) throws -> Int64 { bytes }
}

final class SemanticModelStoreTests: XCTestCase {
  private var builtPackage: SemanticTextPackageFixtures.BuiltPackage!
  private var storeDirectory: URL!

    override func setUpWithError() throws {
        builtPackage = try SemanticTextPackageFixtures.writeImportablePackage()
        storeDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("semantic-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        if let builtPackage { try? FileManager.default.removeItem(at: builtPackage.root) }
        if let storeDirectory { try? FileManager.default.removeItem(at: storeDirectory) }
    }

    func testImportSuccess() async throws {
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: builtPackage.imageSpace,
            trialLoader: NoOpTrialLoader(),
            diskSpace: FixedDiskSpace(bytes: 1_000_000_000)
        )
        let encoder = MockSemanticTextEncoder()
        let result = await store.importPackage(from: builtPackage.root, textEncoder: encoder) { _ in
            Array(repeating: Int32(1), count: 64)
        }
        guard case .success(let package) = result else {
            return XCTFail("expected success, got \(result)")
        }
        XCTAssertFalse(package.packageID.isEmpty)
        XCTAssertNotNil(try store.activePackage())
    }

    func testInsufficientDiskLeavesNoActivePackage() async throws {
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: builtPackage.imageSpace,
            trialLoader: NoOpTrialLoader(),
            diskSpace: FixedDiskSpace(bytes: 1)
        )
        let result = await store.importPackage(from: builtPackage.root, textEncoder: MockSemanticTextEncoder()) { _ in
            Array(repeating: 1, count: 64)
        }
        guard case .failure(.insufficientDisk) = result else {
            return XCTFail("expected insufficientDisk, got \(result)")
        }
        XCTAssertNil(try store.activePackage())
    }

    func testManifestMissingRefusal() async {
        let empty = storeDirectory.appendingPathComponent("empty-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        let store = SemanticModelStore(semanticModelDirectory: storeDirectory, pairedImageSpace: .testMockV1)
        let result = await store.importPackage(from: empty, textEncoder: MockSemanticTextEncoder()) { _ in [] }
        XCTAssertEqual(result, .failure(.manifestMissing))
    }

    func testCancellationBeforeCopy() async throws {
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: builtPackage.imageSpace,
            diskSpace: FixedDiskSpace(bytes: 1_000_000_000)
        )
        let result = await store.importPackage(
            from: builtPackage.root,
            textEncoder: MockSemanticTextEncoder(),
            tokenize: { _ in Array(repeating: 1, count: 64) },
            isCancelled: { true }
        )
        XCTAssertEqual(result, .failure(.cancelled))
        XCTAssertNil(try store.activePackage())
    }

    func testStagingCleanedOnLaunchAfterInterruptedImport() async throws {
        let staging = storeDirectory.appendingPathComponent(".staging-interrupted", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let store = SemanticModelStore(semanticModelDirectory: storeDirectory, pairedImageSpace: .testMockV1)
        try store.cleanupStagingOnLaunch()
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))
    }

    func testSelfCheckFailureLeavesPreviousPackage() async throws {
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: builtPackage.imageSpace,
            trialLoader: NoOpTrialLoader(),
            diskSpace: FixedDiskSpace(bytes: 1_000_000_000)
        )
        _ = await store.importPackage(from: builtPackage.root, textEncoder: MockSemanticTextEncoder()) { _ in
            Array(repeating: 1, count: 64)
        }
        let first = try store.activePackage()

        let broken = try SemanticTextPackageFixtures.writeImportablePackage()
        defer { try? FileManager.default.removeItem(at: broken.root) }
        let imageManifest = builtPackage.root.appendingPathComponent("msiglip-image-fp16-bundle-manifest.json")
        try Data(contentsOf: imageManifest).write(
            to: broken.root.appendingPathComponent("msiglip-image-fp16-bundle-manifest.json")
        )

        let fail = await store.importPackage(from: broken.root, textEncoder: MockSemanticTextEncoder()) { _ in
            Array(repeating: 99, count: 64)
        }
        XCTAssertEqual(fail, .failure(.selfCheckFailed))
        XCTAssertEqual(try store.activePackage()?.packageID, first?.packageID)
    }
}

private extension Result {
    var failureValue: Failure? {
        if case .failure(let value) = self { return value }
        return nil
    }
}