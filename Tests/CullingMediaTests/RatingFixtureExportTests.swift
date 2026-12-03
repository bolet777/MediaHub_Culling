import CullingTestSupport
import XCTest

/// Fabrique, à la demande seulement, le dossier `Scripts/demo-library.sh --stars`.
final class RatingFixtureExportTests: XCTestCase {
    func testExportStarFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_STARS"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_STARS n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        let written = try StarDemoFixtures.populate(library)
        print("Fixtures écrites dans \(library.root.path) (\(written.count) fichiers)")
    }
}
