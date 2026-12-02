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
///
/// Slice 005 : avec `CULLING_VANISH_FIXTURES=<dossier de démonstration>`, supprime, renomme et réécrit
/// en place trois photos **nommées** (`KeywordFixtures.vanishChanges`), pour l'essai manuel des
/// collections manuelles. Il n'agit que sur un dossier créé par `Scripts/demo-library.sh` (marqueur) et
/// refuse tout autre dossier avant d'écrire quoi que ce soit (`VanishFixturesTests`).
///
///     CULLING_VANISH_FIXTURES=/tmp/culling-demo-collections swift test --filter KeywordFixtureExportTests
final class KeywordFixtureExportTests: XCTestCase {
    func testExportFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_FIXTURES"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_FIXTURES n'est pas défini : rien n'est écrit.")
        }
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        try KeywordFixtures.populate(library)
        // Marqueur d'un dossier de démonstration : sans lui, `vanishForMembership` refuse le dossier.
        try KeywordFixtures.writeDemoMarker(in: library)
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

    func testVanishFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_VANISH_FIXTURES"], !path.isEmpty else {
            throw XCTSkip("CULLING_VANISH_FIXTURES n'est pas défini : rien n'est supprimé, renommé ni réécrit.")
        }
        let library = try TemporaryLibrary(existingFolder: URL(fileURLWithPath: path, isDirectory: true))
        try KeywordFixtures.vanishForMembership(library)
        print("Fixtures modifiées dans \(library.root.path) :")
        KeywordFixtures.vanishChanges.forEach { print(" - \($0)") }
    }
}
