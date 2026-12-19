import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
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
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .absent)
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
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .ready)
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
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .ready)

        let empty = support.appendingPathComponent("empty-import-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        model.runSemanticModelImportForTests(from: empty, result: .failure(.manifestMissing))
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .ready)
        XCTAssertEqual(model.semanticModel.contentSearchImportFailure, ContentSearchText.importRefusalMessage(.manifestMissing))
    }

    func testInjectedEmbeddedRootIsReadyWithoutUserPackage() throws {
        let fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage()
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
        }
        let model = try makeModel()
        let store = SemanticModelStore(semanticModelDirectory: storeDirectory, pairedImageSpace: .msiglipImageFP16V2)
        model.testingSetSemanticModelStore(store)
        model.semanticModel.testingEmbeddedSemanticRoot = fixture.packageRoot
        model.semanticModel.testingTrustInjectedEmbeddedRoot = true
        model.semanticModel.testingIgnoreDevelopmentSemanticRoot = true
        model.refreshContentSearchModelAvailability()

        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .ready)
        XCTAssertEqual(model.semanticModel.contentSearchModelSource, .embedded)
        XCTAssertEqual(
            model.semanticServices.configuration.bundleRootURL?.standardizedFileURL.path,
            fixture.packageRoot.standardizedFileURL.path
        )
        XCTAssertNil(try store.activePackage())
        XCTAssertFalse(ContentSearchText.Panel.noModelBody.lowercased().contains("importer"))
        model.setFilterSearchMode(.content)
        model.refreshContentSearchPanelPresentation()
        XCTAssertNotEqual(model.contentSearchState.contentSearchPanelPresentation, .noModel)
    }

    func testFirstIntegrityPassSurfacesVerifyingThenReady() async throws {
        let fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage(buildReference: "verify-pass")
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
        }
        let directory = fixture.applicationSupport.appendingPathComponent("SemanticModel", isDirectory: true)
        let model = try makeModel()
        model.testingSetSemanticModelStore(
            SemanticModelStore(semanticModelDirectory: directory, pairedImageSpace: .msiglipImageFP16V2)
        )
        model.semanticModel.testingEmbeddedSemanticRoot = fixture.packageRoot
        model.semanticModel.testingTrustInjectedEmbeddedRoot = true
        model.semanticModel.testingIgnoreDevelopmentSemanticRoot = true
        model.semanticModel.contentSearchAvailabilityTrace = []
        await model.resolveContentSearchModelForLaunch()

        XCTAssertEqual(model.semanticModel.contentSearchAvailabilityTrace.first, .verifying)
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .ready)
        XCTAssertEqual(model.semanticModel.contentSearchModelSource, .embedded)
    }

    func testDamagedEmbeddedModelAsksToReinstall() throws {
        let fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage()
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
        }
        var broken = fixture.marker
        broken.artifactManifestDigest = String(repeating: "ab", count: 32)
        try SemanticPackageIntegrity.writeIntegrityMarker(broken, to: fixture.packageRoot)
        let model = try makeModel()
        model.testingSetSemanticModelStore(
            SemanticModelStore(semanticModelDirectory: storeDirectory, pairedImageSpace: .msiglipImageFP16V2)
        )
        model.semanticModel.testingEmbeddedSemanticRoot = fixture.packageRoot
        model.semanticModel.testingTrustInjectedEmbeddedRoot = false
        model.semanticModel.testingIgnoreDevelopmentSemanticRoot = true
        model.refreshContentSearchModelAvailability()

        XCTAssertEqual(
            model.semanticModel.contentSearchModelAvailability,
            .invalid(notice: .embeddedDamaged)
        )
        XCTAssertTrue(ContentSearchL10n.semanticNotice(.embeddedDamaged).contains("Réinstallez"))
        model.setFilterSearchMode(.content)
        model.refreshContentSearchPanelPresentation()
        XCTAssertEqual(model.contentSearchState.contentSearchPanelPresentation, .damaged)
    }

    func testReplaceThenRestoreActivatesEmbeddedSource() async throws {
        let fixture = try EmbeddedSemanticPackageFixtures.writeVerifiedMiniPackage()
        let built = try SemanticTextPackageFixtures.writeImportablePackage()
        defer {
            try? FileManager.default.removeItem(at: fixture.packageRoot)
            try? FileManager.default.removeItem(at: fixture.applicationSupport)
            try? FileManager.default.removeItem(at: built.root)
        }
        let store = SemanticModelStore(
            semanticModelDirectory: storeDirectory,
            pairedImageSpace: built.imageSpace,
            trialLoader: NoOpTrialLoader(),
            diskSpace: FixedDiskSpace(bytes: 2_000_000_000)
        )
        let model = try makeModel()
        model.testingSetSemanticModelStore(store)
        model.semanticModel.testingEmbeddedSemanticRoot = fixture.packageRoot
        model.semanticModel.testingTrustInjectedEmbeddedRoot = true
        model.semanticModel.testingIgnoreDevelopmentSemanticRoot = true

        let catalog = try XCTUnwrap(model.catalog)
        let library = try catalog.addOrUpdateLibrary(
            path: "/culling-test/restore-\(UUID().uuidString)",
            name: "Restore",
            bookmark: Data([1]),
            volumeUUID: nil
        )
        try catalog.upsertPhotos(
            [
                DiscoveredPhoto(
                    relativePath: "p/IMG_0000.jpg",
                    fileExtension: "jpg",
                    byteSize: 12,
                    modifiedAt: Date(timeIntervalSince1970: 1_700_000_000),
                    state: .present
                ),
            ],
            inLibrary: library.id
        )
        let photo = try XCTUnwrap(try catalog.photos(inLibrary: library.id).first)
        let space = SemanticVectorSpace.msiglipImageFP16V2
        let vector = try SemanticTestSupport.mockValidVector(space: space, seed: 6)
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? index.shutDown() }
        try index.storeValid(photo: photo, vectorSpaceID: space.id, vector: vector)
        let before = try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: space.id)

        let imported = await store.importPackage(
            from: built.root,
            textEncoder: MockSemanticTextEncoder(),
            tokenize: { _ in Array(repeating: Int32(1), count: 64) }
        )
        guard case .success(let package) = imported else {
            return XCTFail("import attendu \(imported)")
        }
        try model.finishSemanticModelReplacement(package)
        XCTAssertEqual(model.semanticModel.contentSearchModelSource, .userReplacement)
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .ready)
        let marker = storeDirectory.appendingPathComponent(SemanticModelStore.userReplacementMarkerFileName)
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path))

        model.confirmSemanticModelRestore()
        XCTAssertEqual(model.semanticModel.contentSearchModelSource, .embedded)
        XCTAssertEqual(model.semanticModel.contentSearchModelAvailability, .ready)
        XCTAssertEqual(
            model.semanticServices.configuration.bundleRootURL?.standardizedFileURL.path,
            fixture.packageRoot.standardizedFileURL.path
        )
        XCTAssertNil(try store.activeUserReplacementPackage())
        XCTAssertFalse(FileManager.default.fileExists(atPath: marker.path))
        XCTAssertEqual(try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: space.id), before)
        XCTAssertEqual(
            try index.servedEmbedding(
                assetID: photo.id,
                context: SemanticTestSupport.serveContext(space: space, visibleLibraryIDs: [library.id]),
                photoInCatalog: photo
            ),
            vector
        )
    }

    func testSettingsButtonsExposeVoiceOverLabels() async throws {
        let model = try makeModel()
        model.semanticModel.setSource(.userReplacement)
        model.semanticModel.setMigrationNotice(.redundantImport)
        model.applyContentSearchModelAvailability(.ready)
        let host = NSHostingView(rootView: ContentSearchSettingsRow(model: model))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 280),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        host.frame = window.contentView?.bounds ?? .zero
        window.makeKeyAndOrderFront(nil)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        host.layoutSubtreeIfNeeded()
        let labels = markerLabels(in: host)
        XCTAssertEqual(labels["content-search-replace-model"], ContentSearchText.Settings.replaceAccessibility)
        XCTAssertEqual(labels["content-search-restore-embedded-model"], ContentSearchText.Settings.restoreAccessibility)
        XCTAssertEqual(labels["content-search-model-source"], ContentSearchText.Settings.replacement)
        window.orderOut(nil)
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

private func markerLabels(in root: NSView) -> [String: String] {
    var found: [String: String] = [:]
    func walk(_ view: NSView) {
        if let marker = view as? LayoutMarker.MarkerView {
            let name = marker.accessibilityIdentifier()
            if !name.isEmpty {
                found[name] = marker.accessibilityLabel() ?? ""
            }
        }
        view.subviews.forEach(walk)
    }
    walk(root)
    return found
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
            try? finishSemanticModelReplacement(package)
        case .failure(let refusal):
            if refusal != .cancelled {
                semanticModel.setImportFailure(ContentSearchText.importRefusalMessage(refusal))
            }
            reconcileContentSearchModelAfterFailedImport()
        }
    }
}