import CullingTestSupport
import XCTest

/// Fabrique, à la demande seulement, le dossier `Scripts/demo-library.sh --selection`.
///
///     CULLING_EXPORT_SELECTION=/tmp/culling-demo-selection swift test --filter SelectionFixtureExportTests
///     CULLING_SELECTION_MOVE=/tmp/culling-demo-selection swift test --filter SelectionFixtureExportTests
final class SelectionFixtureExportTests: XCTestCase {
    func testExportSelectionFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_SELECTION"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_SELECTION n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        let written = try SelectionFixtures.populate(library)
        try KeywordFixtures.writeDemoMarker(in: library)
        print("Fixtures écrites dans \(library.root.path) (\(written.count) fichiers)")
    }

    func testMoveSelectionFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_SELECTION_MOVE"], !path.isEmpty else {
            throw XCTSkip("CULLING_SELECTION_MOVE n'est pas défini : rien n'est modifié.")
        }
        let library = try TemporaryLibrary(existingFolder: URL(fileURLWithPath: path, isDirectory: true))
        try SelectionFixtures.moveForDemo(library)
        print("Fixtures modifiées dans \(library.root.path) :")
        print(" - \(SelectionFixtures.toDelete) : le fichier est supprimé")
    }
}
