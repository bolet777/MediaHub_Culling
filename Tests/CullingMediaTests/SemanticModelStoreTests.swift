import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

private struct NoOpTrialLoader: SemanticTextModelTrialLoading, Sendable {
    func verifyTrialLoad(textBundle: SemanticTextBundle) throws {}
}

private final class ExplodingTrialLoader: SemanticTextModelTrialLoading, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var calls = 0
    func verifyTrialLoad(textBundle: SemanticTextBundle) throws {
        lock.lock()
        calls += 1
        lock.unlock()
    }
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

    func testStoreRefusesV1PairedPackageBeforeCoreML() async throws {
        let fragment = try SemanticTextPackageFixtures.writeTextOnlyFragment(paired: .msiglipImageFP16V1)
        defer { try? FileManager.default.removeItem(at: fragment) }
        let trial = ExplodingTrialLoader()
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory.appendingPathComponent("legacy-import", isDirectory: true),
            pairedImageSpace: .msiglipImageFP16V2,
            trialLoader: trial,
            diskSpace: FixedDiskSpace(bytes: 1_000_000_000)
        )
        let result = await store.importPackage(from: fragment, textEncoder: MockSemanticTextEncoder()) { _ in
            Array(repeating: 1, count: 64)
        }
        XCTAssertEqual(result, .failure(.legacyImageRecipe))
        XCTAssertEqual(trial.calls, 0)
    }

    func testInstalledV1PackageAsksForReimportAndLeavesPhotosUntouched() throws {
        let photoDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("legacy-photos-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: photoDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: photoDir) }
        let photo = photoDir.appendingPathComponent("sentinel.jpg")
        let bytes = Data("photo-sentinel".utf8)
        try bytes.write(to: photo)
        let fragment = try SemanticTextPackageFixtures.writeTextOnlyFragment(paired: .msiglipImageFP16V1)
        let installed = storeDirectory.appendingPathComponent("installed-v1", isDirectory: true)
        try FileManager.default.moveItem(at: fragment, to: installed)
        let trial = ExplodingTrialLoader()
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: .msiglipImageFP16V2,
            trialLoader: trial
        )
        let applicationSupport = storeDirectory.deletingLastPathComponent()
        let activeID = try XCTUnwrap(try store.activePackage()?.packageID)
        try store.markUserReplacementActive(packageID: activeID)
        let outcome = try SemanticModelLaunch.refresh(
            store: store,
            applicationSupport: applicationSupport,
            bundle: Bundle(for: SemanticModelStoreTests.self),
            developmentRoot: nil
        )
        XCTAssertEqual(outcome, .reimportRequired)
        XCTAssertEqual(try Data(contentsOf: photo), bytes)
        XCTAssertEqual(trial.calls, 0)
        let lowered = (
            "Ce modèle est à réimporter. Il a été préparé pour une ancienne recette d\u{2019}image. "
            + "Importez la version mise à jour du modèle."
        ).lowercased()
        for word in ["probabilité", "confiance", "certitude", "reconnu", "identifié", "correspond", "score"] {
            XCTAssertFalse(lowered.contains(word), word)
        }
    }

    func testSamePackageImportWithoutMarkerKeepsEmbeddedAndLeavesTheCopy() throws {
        let fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage()
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
        }
        let store = SemanticModelStore(semanticModelDirectory: storeDirectory, pairedImageSpace: .msiglipImageFP16V2)
        let copy = storeDirectory.appendingPathComponent(fixture.marker.packageID, isDirectory: true)
        try FileManager.default.copyItem(at: fixture.packageRoot, to: copy)
        let outcome = try SemanticModelLaunch.refresh(
            store: store,
            applicationSupport: storeDirectory.deletingLastPathComponent(),
            bundle: Bundle(for: SemanticModelStoreTests.self),
            developmentRoot: nil,
            embeddedRootOverride: fixture.packageRoot,
            trustInjectedEmbeddedRoot: true
        )
        guard case let .ready(root, source, migration) = outcome else {
            return XCTFail("résolution inattendue \(outcome)")
        }
        XCTAssertEqual(source, .embedded)
        XCTAssertEqual(migration, .redundantImport)
        XCTAssertEqual(root.standardizedFileURL.path, fixture.packageRoot.standardizedFileURL.path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertNil(try store.activeUserReplacementPackage())
    }

    func testImportThenRestoreActivatesEmbeddedSource() async throws {
        let fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage()
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
        }
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: builtPackage.imageSpace,
            trialLoader: NoOpTrialLoader(),
            diskSpace: FixedDiskSpace(bytes: 1_000_000_000)
        )
        let imported = await store.importPackage(
            from: builtPackage.root,
            textEncoder: MockSemanticTextEncoder(),
            tokenize: { _ in Array(repeating: Int32(1), count: 64) }
        )
        guard case .success(let package) = imported else {
            return XCTFail("import attendu \(imported)")
        }
        try store.markUserReplacementActive(packageID: package.packageID)
        let replaced = try SemanticModelLaunch.refresh(
            store: store,
            applicationSupport: storeDirectory.deletingLastPathComponent(),
            bundle: Bundle(for: SemanticModelStoreTests.self),
            developmentRoot: nil,
            embeddedRootOverride: fixture.packageRoot,
            trustInjectedEmbeddedRoot: true
        )
        guard case let .ready(replacedRoot, replacedSource, _) = replaced else {
            return XCTFail("remplacement attendu \(replaced)")
        }
        XCTAssertEqual(replacedSource, .userReplacement)
        XCTAssertEqual(replacedRoot.standardizedFileURL.path, package.rootURL.standardizedFileURL.path)

        try store.clearUserReplacementMarker()
        try store.removeActivePackage()
        let restored = try SemanticModelLaunch.refresh(
            store: store,
            applicationSupport: storeDirectory.deletingLastPathComponent(),
            bundle: Bundle(for: SemanticModelStoreTests.self),
            developmentRoot: nil,
            embeddedRootOverride: fixture.packageRoot,
            trustInjectedEmbeddedRoot: true
        )
        guard case let .ready(restoredRoot, restoredSource, migration) = restored else {
            return XCTFail("rétablissement attendu \(restored)")
        }
        XCTAssertEqual(restoredSource, .embedded)
        XCTAssertNil(migration)
        XCTAssertEqual(restoredRoot.standardizedFileURL.path, fixture.packageRoot.standardizedFileURL.path)
        XCTAssertNil(try store.activePackage())
    }

    func testLegacyReplacementUsesEmbeddedAndKeepsReimportNotice() throws {
        let fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage()
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
        }
        let fragment = try SemanticTextPackageFixtures.writeTextOnlyFragment(paired: .msiglipImageFP16V1)
        let installed = storeDirectory.appendingPathComponent("installed-v1-embedded", isDirectory: true)
        try FileManager.default.moveItem(at: fragment, to: installed)
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: .msiglipImageFP16V2
        )
        let activeID = try XCTUnwrap(try store.activePackage()?.packageID)
        try store.markUserReplacementActive(packageID: activeID)
        let outcome = try SemanticModelLaunch.refresh(
            store: store,
            applicationSupport: storeDirectory.deletingLastPathComponent(),
            bundle: Bundle(for: SemanticModelStoreTests.self),
            developmentRoot: nil,
            embeddedRootOverride: fixture.packageRoot,
            trustInjectedEmbeddedRoot: true
        )
        guard case let .ready(root, source, migration) = outcome else {
            return XCTFail("embarqué attendu \(outcome)")
        }
        XCTAssertEqual(source, .embedded)
        XCTAssertEqual(migration, .reimportRequired)
        XCTAssertEqual(root.standardizedFileURL.path, fixture.packageRoot.standardizedFileURL.path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: installed.path))
    }
}

private extension Result {
    var failureValue: Failure? {
        if case .failure(let value) = self { return value }
        return nil
    }
}