import CullingTestSupport
import XCTest

/// `KeywordFixtures.vanishForMembership` et l'option `--vanish` de `Scripts/demo-library.sh` (slice 005) :
/// la fonction ne supprime, renomme et réécrit que **trois fichiers nommés**, **seulement** dans un
/// dossier de démonstration reconnu (marqueur posé à la création par le script), et refuse tout autre
/// dossier **avant d'écrire quoi que ce soit**. Tout se passe dans des dossiers temporaires créés par le
/// test ; aucune bibliothèque réelle n'est touchée.
final class VanishFixturesTests: XCTestCase {
    private var created: [URL] = []

    override func tearDown() {
        created.forEach { try? FileManager.default.removeItem(at: $0) }
        created = []
    }

    private func demo(marker: Bool = true) throws -> TemporaryLibrary {
        let library = try TemporaryLibrary(prefix: "culling-vanish")
        created.append(library.root)
        try KeywordFixtures.populate(library)
        if marker { try KeywordFixtures.writeDemoMarker(in: library) }
        return library
    }

    private func assertRefused(_ library: TemporaryLibrary, _ message: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let before = try library.snapshot()
        XCTAssertThrowsError(try KeywordFixtures.vanishForMembership(library), message, file: file, line: line) { error in
            guard case TemporaryLibraryError.notAFixtureFolder = error else {
                return XCTFail("mauvaise erreur : \(error)", file: file, line: line)
            }
        }
        XCTAssertEqual(try library.snapshot(), before, "\(message) : rien n'a été écrit, renommé ni supprimé", file: file, line: line)
    }

    // MARK: - Ce que la fonction fait

    func testItDeletesRenamesAndRewritesExactlyThreeNamedFilesAndNothingElse() throws {
        let library = try demo()
        let before = try library.snapshot()
        try KeywordFixtures.vanishForMembership(library)
        let after = try library.snapshot()

        XCTAssertNil(after[KeywordFixtures.vanishDeleted], "supprimé")
        XCTAssertNil(after[KeywordFixtures.vanishRenamedFrom], "renommé : l'ancien nom n'existe plus")
        XCTAssertEqual(after[KeywordFixtures.vanishRenamedTo]?.size, before[KeywordFixtures.vanishRenamedFrom]?.size,
                       "renommé : même fichier sous un autre nom")
        XCTAssertNotEqual(after[KeywordFixtures.vanishRewritten], before[KeywordFixtures.vanishRewritten], "réécrit en place")

        var expected = before
        expected[KeywordFixtures.vanishDeleted] = nil
        expected[KeywordFixtures.vanishRenamedTo] = expected.removeValue(forKey: KeywordFixtures.vanishRenamedFrom)
        expected[KeywordFixtures.vanishRewritten] = after[KeywordFixtures.vanishRewritten]
        XCTAssertEqual(after, expected, "aucun autre fichier ni dossier n'est touché")
        XCTAssertTrue(FileManager.default.fileExists(atPath: library.url(KeywordFixtures.demoMarkerName).path), "le marqueur reste")
        XCTAssertEqual(KeywordFixtures.vanishChanges.count, 3)
    }

    /// Régression de l'essai du script : `/tmp` est un lien vers `/private/tmp`, et `resolvingSymlinksInPath`
    /// retire `/private` : la garde a d'abord refusé le propre dossier du script.
    func testItAcceptsADemoFolderCreatedUnderSlashTmpWhichIsASymbolicLinkToPrivateTmp() throws {
        let folder = URL(fileURLWithPath: "/private/tmp/culling-vanish-slash-tmp-\(UUID().uuidString)", isDirectory: true)
        let library = try TemporaryLibrary(emptyFolder: folder)
        created.append(folder)
        try KeywordFixtures.populate(library)
        try KeywordFixtures.writeDemoMarker(in: library)
        try KeywordFixtures.vanishForMembership(library)
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.url(KeywordFixtures.vanishDeleted).path))
    }

    func testItAppliesOnlyOncePerFolder() throws {
        let library = try demo()
        try KeywordFixtures.vanishForMembership(library)
        try assertRefused(library, "deuxième application")
    }

    // MARK: - Ce qu'elle refuse

    func testItRefusesAFolderWithoutTheMarkerSuchAsAnyOtherPhotoFolder() throws {
        try assertRefused(try demo(marker: false), "dossier de fixtures sans marqueur (export ancien ou autre dossier)")
        let plain = try TemporaryLibrary(prefix: "culling-vanish-plain")
        created.append(plain.root)
        try plain.populateStandardLibrary()
        try assertRefused(plain, "dossier de photos quelconque")
        let empty = try TemporaryLibrary(prefix: "culling-vanish-empty")
        created.append(empty.root)
        try assertRefused(empty, "dossier vide")
    }

    func testItRefusesAMarkerWithAnotherContentOrNotARegularFile() throws {
        let other = try demo(marker: false)
        try Data("n'importe quoi".utf8).write(to: other.url(KeywordFixtures.demoMarkerName))
        try assertRefused(other, "marqueur d'un autre contenu")

        let directory = try demo(marker: false)
        try FileManager.default.createDirectory(at: directory.url(KeywordFixtures.demoMarkerName), withIntermediateDirectories: true)
        try assertRefused(directory, "marqueur qui est un dossier")

        let linked = try demo(marker: false)
        let target = linked.url("elsewhere.txt")
        try Data(KeywordFixtures.demoMarkerContent.utf8).write(to: target)
        try FileManager.default.createSymbolicLink(at: linked.url(KeywordFixtures.demoMarkerName), withDestinationURL: target)
        try assertRefused(linked, "marqueur qui est un lien symbolique")
    }

    func testItRefusesALibraryMarkedAsOpenedAndAnAlreadyRenamedFolder() throws {
        let library = try demo()
        try FileManager.default.createDirectory(at: library.url(".mediahub"), withIntermediateDirectories: true)
        try assertRefused(library, "dossier .mediahub présent")

        let renamed = try demo()
        try Data("x".utf8).write(to: renamed.url(KeywordFixtures.vanishRenamedTo))
        try assertRefused(renamed, "nom de destination déjà pris : rien n'est écrasé")
    }

    func testItRefusesWhenANamedFileIsMissingOrIsNotARegularFile() throws {
        let missing = try demo()
        try FileManager.default.removeItem(at: missing.url(KeywordFixtures.vanishRenamedFrom))
        try assertRefused(missing, "fichier à renommer manquant : rien n'est supprimé avant")

        let directory = try demo()
        try FileManager.default.removeItem(at: directory.url(KeywordFixtures.vanishDeleted))
        try FileManager.default.createDirectory(at: directory.url(KeywordFixtures.vanishDeleted), withIntermediateDirectories: true)
        try assertRefused(directory, "un dossier à la place du fichier à supprimer : jamais supprimé")
    }

    func testItRefusesSymbolicLinksAndNeverFollowsThemToDeleteSomethingElse() throws {
        let outside = try TemporaryLibrary(prefix: "culling-vanish-outside")
        created.append(outside.root)
        let precious = outside.url("precieux.txt")
        try Data("à ne pas toucher".utf8).write(to: precious)

        let library = try demo()
        try FileManager.default.removeItem(at: library.url(KeywordFixtures.vanishDeleted))
        try FileManager.default.createSymbolicLink(at: library.url(KeywordFixtures.vanishDeleted), withDestinationURL: precious)
        try assertRefused(library, "fichier à supprimer remplacé par un lien symbolique")
        XCTAssertEqual(try String(contentsOf: precious, encoding: .utf8), "à ne pas toucher", "la cible du lien est intacte")

        let rewritten = try demo()
        try FileManager.default.removeItem(at: rewritten.url(KeywordFixtures.vanishRewritten))
        try FileManager.default.createSymbolicLink(at: rewritten.url(KeywordFixtures.vanishRewritten), withDestinationURL: precious)
        try assertRefused(rewritten, "fichier à réécrire remplacé par un lien symbolique")
        XCTAssertEqual(try String(contentsOf: precious, encoding: .utf8), "à ne pas toucher", "rien n'est écrit à travers le lien")

        let real = try demo()
        let link = real.root.deletingLastPathComponent().appendingPathComponent("lien-\(UUID().uuidString)")
        created.append(link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real.root)
        let viaLink = try TemporaryLibrary(existingFolder: link)
        try assertRefused(viaLink, "dossier de démonstration atteint par un lien symbolique")
        XCTAssertNotNil(try? real.snapshot()[KeywordFixtures.vanishDeleted], "le dossier réel est intact")
    }

    // MARK: - Le script et le marqueur s'accordent

    func testTheScriptWritesNothingButDemoFoldersAndRequiresTheSameMarker() throws {
        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Scripts/demo-library.sh")
        let text = try String(contentsOf: script, encoding: .utf8)
        XCTAssertTrue(text.contains(KeywordFixtures.demoMarkerName), "le script cherche le même marqueur que la fonction")
        XCTAssertTrue(text.contains("culling-demo-fixtures v1"), "le script reconnaît le même contenu")
        XCTAssertTrue(text.contains("CULLING_VANISH_FIXTURES"))
        XCTAssertTrue(text.contains("--vanish"))
        let removal = try NSRegularExpression(pattern: #"(^|[;&|(`]|\s)(rm|rmdir|unlink|mv|find\s.*-delete)(\s|$)"#)
        let code = text.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }.joined(separator: "\n")
        XCTAssertEqual(removal.numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code)), 0,
                       "le script ne supprime ni ne déplace jamais un fichier ou un dossier lui-même")
        XCTAssertTrue(KeywordFixtures.demoMarkerContent.hasPrefix("culling-demo-fixtures v1"))
    }
}
