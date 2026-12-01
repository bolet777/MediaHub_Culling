import CullingTestSupport
import XCTest

/// Fabrique, **à la demande seulement**, le dossier de fixtures de l'essai manuel
/// de la slice 003 (jalon 1). Sans la variable `CULLING_EXPORT_FIXTURES`, le test
/// est sauté et n'écrit rien. Il refuse un dossier qui n'est pas vide. Il sera
/// remplacé par `Scripts/make-keyword-fixtures.swift` (T042).
///
///     CULLING_EXPORT_FIXTURES=/tmp/culling-keyword-fixtures swift test --filter KeywordFixtureExportTests
///
/// Story 3 : avec `CULLING_MUTATE_FIXTURES=<dossier exporté>`, applique **une fois** les
/// modifications d'un autre outil (`KeywordFixtures.refreshMutations`) à ce dossier de
/// fixtures, pour l'essai manuel de l'actualisation. Il refuse tout dossier qui n'est pas un
/// export de fixtures intact (fichiers attendus absents, `.mediahub`, déjà modifié).
///
///     CULLING_MUTATE_FIXTURES=/tmp/culling-refresh-fixtures swift test --filter KeywordFixtureExportTests
final class KeywordFixtureExportTests: XCTestCase {
    func testExportFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_FIXTURES"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_FIXTURES n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        try KeywordFixtures.populate(library)
        print("Fixtures écrites dans \(library.root.path) (\(KeywordFixtures.photoCount) photos)")
    }

    func testMutateFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_MUTATE_FIXTURES"], !path.isEmpty else {
            throw XCTSkip("CULLING_MUTATE_FIXTURES n'est pas défini : rien n'est modifié.")
        }
        let library = try TemporaryLibrary(existingFolder: URL(fileURLWithPath: path, isDirectory: true))
        try KeywordFixtures.mutateForRefresh(library)
        print("Fixtures modifiées dans \(library.root.path) :")
        KeywordFixtures.refreshMutations.forEach { print(" - \($0)") }
    }
}
