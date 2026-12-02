import CullingTestSupport
import XCTest

/// Fabrique, **à la demande seulement**, le dossier de démonstration de la slice 006 (personnes lues dans les
/// métadonnées). Sans variable d'environnement, ces tests sont sautés et n'écrivent rien. Ils ne sont lancés que
/// par `Scripts/demo-library.sh --people` et `--people-refresh`, qui ont fait leurs propres vérifications avant.
///
///     CULLING_EXPORT_PEOPLE=/tmp/culling-demo-people swift test --filter PeopleFixtureExportTests
///     CULLING_PEOPLE_REFRESH=/tmp/culling-demo-people swift test --filter PeopleFixtureExportTests
///
/// Tout est synthétique : des noms inventés, des images fabriquées. Aucune photo réelle n'est copiée ni lue. Les
/// 29 fixtures prouvent ce qu'elles contiennent ; elles ne disent rien des fichiers réels de digiKam.
final class PeopleFixtureExportTests: XCTestCase {
    func testExportPeopleFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_PEOPLE"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_PEOPLE n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        try PeopleLibraryFixtures.populate(library)
        // Marqueur d'un dossier de démonstration : sans lui, `refreshForDemo` refuse le dossier.
        try KeywordFixtures.writeDemoMarker(in: library)
        print("Fixtures écrites dans \(library.root.path) (\(PeopleLibraryFixtures.photoCount) photos)")
    }

    func testRefreshPeopleFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_PEOPLE_REFRESH"], !path.isEmpty else {
            throw XCTSkip("CULLING_PEOPLE_REFRESH n'est pas défini : rien n'est modifié.")
        }
        let library = try TemporaryLibrary(existingFolder: URL(fileURLWithPath: path, isDirectory: true))
        try PeopleLibraryFixtures.refreshForDemo(library)
        print("Fixtures modifiées dans \(library.root.path) :")
        PeopleLibraryFixtures.demoChanges.forEach { print(" - \($0)") }
    }
}
