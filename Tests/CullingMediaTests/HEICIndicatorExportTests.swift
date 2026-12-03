import CullingTestSupport
import XCTest

/// Écrit, à la demande seulement, le dossier de `Scripts/demo-heic-indicators.sh`.
/// Sans variable, rien n'est créé.
///
///     CULLING_EXPORT_HEIC=/tmp/culling-014-demo swift test --filter HEICIndicatorExportTests
final class HEICIndicatorExportTests: XCTestCase {
    func testExportHEICDemoWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_HEIC"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_HEIC n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        let demo: HEICIndicatorFixtures.Demo
        do {
            demo = try HEICIndicatorFixtures.prepareDemo(library)
        } catch HEICFixtureError.encoderMissing {
            print("Encodeur HEIC absent : la démonstration ne se fait pas. Aucun fichier n'est téléchargé.")
            throw XCTSkip("Encodeur HEIC absent.")
        }
        print("Fixtures écrites dans \(library.root.path). Contrôle 3 : \(demo.limitFileName). \(demo.limitNote)")
        for line in demo.lines {
            print("Compte rendu : \(line.note)")
        }
    }
}
