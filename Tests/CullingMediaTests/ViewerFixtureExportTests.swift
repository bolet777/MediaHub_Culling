import CullingTestSupport
import XCTest

/// Fabrique, **à la demande seulement**, le dossier de démonstration de la slice 009 (vue agrandie). Sans variable
/// d'environnement, ces tests sont sautés et n'écrivent rien. Ils ne sont lancés que par
/// `Scripts/demo-library.sh --viewer` et `--viewer-move`, qui ont fait leurs propres vérifications avant.
///
///     CULLING_EXPORT_VIEWER=/tmp/culling-demo-viewer swift test --filter ViewerFixtureExportTests
///     CULLING_VIEWER_MOVE=/tmp/culling-demo-viewer CULLING_VIEWER_STEP=disparition swift test --filter ViewerFixtureExportTests
///
/// Tout est synthétique. La très grande image (108 Mpx) n'est écrite que par l'étape `grande`.
final class ViewerFixtureExportTests: XCTestCase {
    func testExportViewerFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_VIEWER"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_VIEWER n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        let skipped = try ViewerFixtures.populate(library, profile: .demo)
        try KeywordFixtures.writeDemoMarker(in: library)
        let count = try library.snapshot().filter { $0.value.size > 0 }.count
        print("Fixtures écrites dans \(library.root.path) (\(count) fichiers)")
        skipped.forEach { print("Fixture sautée : \($0)") }
    }

    func testMoveViewerFixturesWhenAskedTo() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["CULLING_VIEWER_MOVE"], !path.isEmpty else {
            throw XCTSkip("CULLING_VIEWER_MOVE n'est pas défini : rien n'est modifié.")
        }
        guard let name = environment["CULLING_VIEWER_STEP"], let step = ViewerFixtures.MoveStep(rawValue: name) else {
            throw XCTSkip("CULLING_VIEWER_STEP absent ou inconnu : rien n'est modifié.")
        }
        let library = try TemporaryLibrary(existingFolder: URL(fileURLWithPath: path, isDirectory: true))
        try ViewerFixtures.moveForDemo(library, step: step)
        print("Fixtures modifiées dans \(library.root.path) :")
        print(" - \(ViewerFixtures.demoChanges[step] ?? name)")
    }
}
