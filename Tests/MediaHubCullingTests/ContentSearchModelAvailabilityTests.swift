import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

@MainActor
final class ContentSearchModelAvailabilityTests: XCTestCase {
    private var support: URL!
    private var storeDirectory: URL!

    override func setUpWithError() throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-cs-avail-\(UUID().uuidString)", isDirectory: true)
        storeDirectory = support.appendingPathComponent("SemanticModel", isDirectory: true)
        try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: support)
    }

    func testAbsentWhenNoPackage() async throws {
        let model = try makeModel()
        await model.start()?.value
        XCTAssertEqual(model.contentSearchModelAvailability, .absent)
        XCTAssertEqual(model.semanticModelReadiness, .unconfigured)
    }

    func testReadyAfterSyntheticImport() async throws {
        let built = try SemanticTextPackageFixtures.writeImportablePackage()
        defer { try? FileManager.default.removeItem(at: built.root) }
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: built.imageSpace,
            trialLoader: NoOpTrialLoader(),
            diskSpace: FixedDiskSpace(bytes: 2_000_000_000)
        )
        let importResult = await store.importPackage(
            from: built.root,
            textEncoder: MockSemanticTextEncoder(),
            tokenize: { _ in Array(repeating: Int32(1), count: 64) }
        )
        guard case .success(let package) = importResult else {
            return XCTFail("import attendu")
        }

        let model = try makeModel()
        model.testingSetSemanticModelStore(store)
        model.semanticServices = SemanticIndexingServices.configured(bundleRoot: package.rootURL)
        model.applyContentSearchModelAvailability(.ready)
        XCTAssertEqual(model.contentSearchModelAvailability, .ready)
        XCTAssertEqual(model.semanticModelReadiness, .ready)
    }

    func testRefusedImportLeavesPreviousReadyState() async throws {
        let built = try SemanticTextPackageFixtures.writeImportablePackage()
        defer { try? FileManager.default.removeItem(at: built.root) }
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: built.imageSpace,
            trialLoader: NoOpTrialLoader(),
            diskSpace: FixedDiskSpace(bytes: 2_000_000_000)
        )
        _ = await store.importPackage(
            from: built.root,
            textEncoder: MockSemanticTextEncoder(),
            tokenize: { _ in Array(repeating: Int32(1), count: 64) }
        )
        let model = try makeModel()
        model.testingSetSemanticModelStore(store)
        model.refreshContentSearchModelAvailability()
        model.semanticServices = SemanticIndexingServices.configured(bundleRoot: try XCTUnwrap(try store.activePackage()).rootURL)
        model.applyContentSearchModelAvailability(.ready)
        XCTAssertEqual(model.contentSearchModelAvailability, .ready)

        let empty = support.appendingPathComponent("empty-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        model.runSemanticModelImportForTests(from: empty, result: .failure(.manifestMissing))
        XCTAssertEqual(model.contentSearchModelAvailability, .ready)
        XCTAssertEqual(model.contentSearchImportFailure, ContentSearchText.importRefusalMessage(.manifestMissing))
    }

    func testStagingCleanedOnRefresh() async throws {
        let staging = storeDirectory.appendingPathComponent(".staging-leftover", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let store = SemanticModelStore(semanticModelDirectory: storeDirectory, pairedImageSpace: .testMockV1)
        let model = try makeModel()
        model.testingSetSemanticModelStore(store)
        model.refreshContentSearchModelAvailability()
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))
    }

    private func makeModel() throws -> AppModel {
        AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            preferences: UserDefaults(suiteName: "culling-cs-avail-\(UUID().uuidString)")!,
            chooseFolder: { nil },
            chooseSemanticModelFolder: { nil },
            chooseSemanticModelRemovalConfirmation: { true }
        )
    }
}

private struct NoOpTrialLoader: SemanticTextModelTrialLoading, Sendable {
    func verifyTrialLoad(textBundle: SemanticTextBundle) throws {}
}

private struct FixedDiskSpace: SemanticModelDiskSpaceProviding, Sendable {
    var bytes: Int64
    func availableBytes(at directory: URL) throws -> Int64 { bytes }
}

private struct PassThroughTokenizer: ContentQueryTokenizing {
    func encode(_ text: String) throws -> TokenizedQuery {
        TokenizedQuery(ids: Array(repeating: 3, count: 64), truncated: false, isEmpty: text.isEmpty)
    }
}

extension AppModel {
    fileprivate func runSemanticModelImportForTests(
        from source: URL,
        result: Result<SemanticModelStoredPackage, SemanticModelImportRefusal>
    ) {
        applyContentSearchModelAvailability(.importing(step: ContentSearchText.Import.verify))
        switch result {
        case .success(let package):
            applyReadySemanticPackage(root: package.rootURL)
        case .failure(let refusal):
            if refusal != .cancelled {
                contentSearchImportFailure = ContentSearchText.importRefusalMessage(refusal)
            }
            reconcileContentSearchModelAfterFailedImport()
        }
    }
}