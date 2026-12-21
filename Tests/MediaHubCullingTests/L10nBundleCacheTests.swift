import CullingCore
import CullingMedia
import XCTest
@testable import MediaHubCulling

/// Slice 101 (H15) : le bundle de langue gardé d'un texte au suivant suit la langue et le bundle de base.
@MainActor
final class L10nBundleCacheTests: XCTestCase {
    override func tearDown() {
        L10n.resetForTests()
        super.tearDown()
    }

    // MARK: - Bundle de langue (H15)

    func testLanguageSwitchIsFollowedByTheNextText() {
        XCTAssertEqual(L10n.text("DecisionAction.keep.label"), "Conserver")
        AppLanguage.apply(.en)
        XCTAssertEqual(L10n.text("DecisionAction.keep.label"), "Keep")
        AppLanguage.apply(.fr)
        XCTAssertEqual(L10n.text("DecisionAction.keep.label"), "Conserver")
    }

    func testBundleWithoutLanguageFallsBackToItAndOriginalReturns() throws {
        XCTAssertEqual(L10n.text("DecisionAction.keep.label"), "Conserver")
        let stage = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-l10n-cache-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: stage) }
        let original = L10n.bundle
        L10n.bundle = try XCTUnwrap(Bundle(url: stage))
        XCTAssertNotEqual(L10n.text("DecisionAction.keep.label"), "Conserver")
        L10n.bundle = original
        XCTAssertEqual(L10n.text("DecisionAction.keep.label"), "Conserver")
    }
}
