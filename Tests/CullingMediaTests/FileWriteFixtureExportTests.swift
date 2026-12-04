import CullingTestSupport
import XCTest

/// Fabrique, à la demande seulement, le dossier `Scripts/demo-library.sh --file-write`.
final class FileWriteFixtureExportTests: XCTestCase {
    func testExportFileWriteFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_FILE_WRITE"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_FILE_WRITE n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        let written = try FileWriteDemoFixtures.populate(library)
        print("Fixtures écrites dans \(library.root.path) (\(written.count) fichiers)")
    }
}
