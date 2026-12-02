import CullingTestSupport
import XCTest

/// Fabrique, **à la demande seulement**, le dossier de démonstration de la slice 007 (navigation par années et
/// mois). Sans variable d'environnement, ces tests sont sautés et n'écrivent rien. Ils ne sont lancés que par
/// `Scripts/demo-library.sh --years` et `--years-refresh`, qui ont fait leurs propres vérifications avant.
///
///     CULLING_EXPORT_YEARS=/tmp/culling-demo-years swift test --filter PeriodFixtureExportTests
///     CULLING_YEARS_REFRESH=/tmp/culling-demo-years swift test --filter PeriodFixtureExportTests
///
/// Tout est synthétique : des images minuscules fabriquées. Aucune photo réelle n'est copiée ni lue. Les 29
/// fixtures prouvent ce qu'elles contiennent ; elles ne disent rien de la forme réelle des dossiers de l'utilisateur.
final class PeriodFixtureExportTests: XCTestCase {
    func testExportPeriodFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_YEARS"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_YEARS n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        try PeriodLibraryFixtures.populate(library)
        // Marqueur d'un dossier de démonstration : sans lui, `refreshForDemo` refuse le dossier.
        try KeywordFixtures.writeDemoMarker(in: library)
        print("Fixtures écrites dans \(library.root.path) (\(PeriodLibraryFixtures.photoCount) photos)")
    }

    func testRefreshPeriodFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_YEARS_REFRESH"], !path.isEmpty else {
            throw XCTSkip("CULLING_YEARS_REFRESH n'est pas défini : rien n'est modifié.")
        }
        let library = try TemporaryLibrary(existingFolder: URL(fileURLWithPath: path, isDirectory: true))
        try PeriodLibraryFixtures.refreshForDemo(library)
        print("Fixtures modifiées dans \(library.root.path) :")
        PeriodLibraryFixtures.demoChanges.forEach { print(" - \($0)") }
    }
}
