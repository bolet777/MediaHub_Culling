import CullingTestSupport
import XCTest

/// Fabrique, **à la demande seulement**, le dossier de démonstration de la slice 010 (comparer deux prises). Sans
/// variable d'environnement, ces tests sont sautés et n'écrivent rien. Ils ne sont lancés que par
/// `Scripts/demo-library.sh --compare` et `--compare-move`, qui ont fait leurs propres vérifications avant.
///
///     CULLING_EXPORT_COMPARE=/tmp/culling-demo-compare swift test --filter CompareFixtureExportTests
///     CULLING_COMPARE_MOVE=/tmp/culling-demo-compare CULLING_COMPARE_STEP=disparition swift test --filter CompareFixtureExportTests
///
/// Tout est synthétique. Les deux grandes images (48 et 56 Mpx) ne sont écrites que par l'étape `grandes`.
final class CompareFixtureExportTests: XCTestCase {
    func testExportCompareFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_COMPARE"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_COMPARE n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        let written = try CompareFixtures.populate(library, profile: .demo)
        try KeywordFixtures.writeDemoMarker(in: library)
        print("Fixtures écrites dans \(library.root.path) (\(written.count) fichiers)")
    }

    func testMoveCompareFixturesWhenAskedTo() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["CULLING_COMPARE_MOVE"], !path.isEmpty else {
            throw XCTSkip("CULLING_COMPARE_MOVE n'est pas défini : rien n'est modifié.")
        }
        guard let name = environment["CULLING_COMPARE_STEP"], let step = CompareFixtures.MoveStep(rawValue: name) else {
            throw XCTSkip("CULLING_COMPARE_STEP absent ou inconnu : rien n'est modifié.")
        }
        let library = try TemporaryLibrary(existingFolder: URL(fileURLWithPath: path, isDirectory: true))
        try CompareFixtures.moveForDemo(library, step: step)
        print("Fixtures modifiées dans \(library.root.path) :")
        print(" - \(CompareFixtures.demoChanges[step] ?? name)")
    }
}
