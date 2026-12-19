import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

final class ContentSearchLegacyRecipeTests: XCTestCase {
    func testDetailsAndHeaderNameTheOldRecipeAndKeepTheSum() {
        let coverage = CoverageReport(
            entriesInView: 5,
            eligible: 2,
            shown: 2,
            ineligible: [.legacyRecipe: 2, .notIndexed: 1]
        )
        XCTAssertTrue(coverage.satisfiesInvariant)
        XCTAssertEqual(coverage.eligible + (coverage.ineligible.values.reduce(0, +)), coverage.entriesInView)
        XCTAssertEqual(ContentSearchDetailsFormatting.displayedIneligibleSum(coverage: coverage), 3)
        let rows = ContentSearchDetailsFormatting.rows(coverage: coverage)
        XCTAssertEqual(rows.map(\.1).first, ContentSearchText.Details.legacyRecipe)
        XCTAssertEqual(ContentSearchText.Details.legacyRecipe, "analyse ancienne (à refaire)")
        let lines = ContentSearchDetailsFormatting.legacyHeaderLines(coverage: coverage)
        XCTAssertEqual(lines, [
            "Analyse sur l’ancienne recette — à refaire",
            "2 photos analysées avec la recette actuelle",
            "2 photos encore sur l’ancienne analyse",
        ])
        XCTAssertEqual(
            ContentSearchText.Panel.analyzeLibraryButton,
            "Analyser le contenu des photos de cette bibliothèque"
        )
        for lang in ForbiddenJudgementWords.declaredLanguages() {
            L10n.locale = Locale(identifier: lang == "fr" ? "fr_FR" : "en_US")
            let spoken = ContentSearchDetailsFormatting.legacyHeaderLines(coverage: coverage)
                .joined(separator: " ")
                .lowercased()
            for word in ForbiddenJudgementWords.words(for: lang, domain: .contentSearch) where word != "%" {
                XCTAssertFalse(spoken.contains(word.lowercased()), "[\(lang)] \(word)")
            }
        }
        L10n.resetForTests()
    }

    func testReimportMessageUsesPlainWords() {
        let message = ContentSearchL10n.semanticNotice(.reimportRequired)
        XCTAssertTrue(message.contains("à réimporter"))
        XCTAssertEqual(ContentSearchText.importRefusalMessage(.legacyImageRecipe), message)
        for lang in ForbiddenJudgementWords.declaredLanguages() {
            L10n.locale = Locale(identifier: lang == "fr" ? "fr_FR" : "en_US")
            let lowered = ContentSearchL10n.semanticNotice(.reimportRequired).lowercased()
            for word in ForbiddenJudgementWords.words(for: lang, domain: .contentSearch) where word != "%" {
                XCTAssertFalse(lowered.contains(word.lowercased()), "[\(lang)] \(word)")
            }
        }
        L10n.resetForTests()
    }
}

@MainActor
final class ContentSearchLegacyRecipeAutoStartTests: XCTestCase {
    func testLegacyVectorsDoNotStartAnalysis() async throws {
        let tracker = EncodeInvocationTracker()
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("cs-legacy-\(UUID().uuidString)", isDirectory: true)
        let library = try TemporaryLibrary(prefix: "cs-legacy-lib")
        defer {
            library.remove()
            try? FileManager.default.removeItem(at: support)
        }
        let v2 = SemanticVectorSpace.msiglipImageFP16V2
        let preferences = UserDefaults(suiteName: "cs-legacy-\(UUID().uuidString)")!
        let services = SemanticIndexingServices(
            configuration: SemanticIndexingConfiguration(
                bundleRootURL: URL(fileURLWithPath: "/dev/null"),
                activeVectorSpace: v2
            ),
            makeIndexer: { SemanticIndexer() },
            makeEncoder: { _ in
                TrackingSemanticImageEncoder(space: v2, tracker: tracker)
            }
        )
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(),
            preferences: preferences,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: services,
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        defer { model.shutDown() }
        await model.start()?.value
        try library.addImage("2024/01/p.jpg", format: .jpeg, shade: 0.4)
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(10)
        while model.photos.count != 1 || model.libraryRun.activeRun != nil, Date() < deadline {
            await Task.yield()
        }
        XCTAssertEqual(model.photos.count, 1)
        let photo = try XCTUnwrap(model.photos.first)
        let catalog = try XCTUnwrap(model.catalog)
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: .msiglipImageFP16V1)
        try index.storeValid(
            photo: photo,
            vectorSpaceID: SemanticVectorSpace.msiglipImageFP16V1.id,
            vector: try SemanticTestSupport.mockValidVector(space: .msiglipImageFP16V1, seed: 0x2)
        )
        try index.shutDown()

        // `start()` remplace un espace non simulé quand aucun paquet n’est installé.
        // On remet l’espace v2 injecté : le bouton n’est pas pressé.
        model.semanticServices = services
        XCTAssertNotNil(model.selectedLibraryID)
        model.applyContentSearchModelAvailability(.ready)
        model.setFilterSearchMode(.content)
        XCTAssertEqual(model.semanticIndexingStatus.phase, .idle)
        XCTAssertEqual(tracker.encodeCallCount, 0)
        XCTAssertEqual(model.contentSearchLegacyRecipeNotice, ContentSearchText.Legacy.needsReanalysis)
        XCTAssertEqual(model.semanticIndexingStatus.phase, .idle)
        XCTAssertEqual(tracker.encodeCallCount, 0)
    }
}
