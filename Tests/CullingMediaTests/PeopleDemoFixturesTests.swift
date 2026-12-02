import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// `PeopleLibraryFixtures.refreshForDemo` et les options `--people` et `--people-refresh` de
/// `Scripts/demo-library.sh` (slice 006, T033) : deux changements sur deux noms fixes, une seule fois, **seulement**
/// dans un dossier de démonstration reconnu (marqueur), avec le refus de tout autre dossier **avant d'écrire quoi
/// que ce soit**. Dossiers temporaires créés par les tests ; aucune bibliothèque réelle n'est touchée.
final class PeopleDemoFixturesTests: XCTestCase {
    private var created: [URL] = []

    override func tearDown() {
        created.forEach { try? FileManager.default.removeItem(at: $0) }
        created = []
    }

    private func demo(marker: Bool = true) throws -> TemporaryLibrary {
        let library = try TemporaryLibrary(prefix: "culling-people-demo")
        created.append(library.root)
        try PeopleLibraryFixtures.populate(library)
        if marker { try KeywordFixtures.writeDemoMarker(in: library) }
        return library
    }

    private func assertRefused(_ library: TemporaryLibrary, _ message: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let before = try library.snapshot()
        XCTAssertThrowsError(try PeopleLibraryFixtures.refreshForDemo(library), message, file: file, line: line) { error in
            guard case TemporaryLibraryError.notAFixtureFolder = error else {
                return XCTFail("mauvaise erreur : \(error)", file: file, line: line)
            }
        }
        XCTAssertEqual(try library.snapshot(), before, "\(message) : rien n'a été écrit", file: file, line: line)
    }

    func testItChangesExactlyTwoNamedFilesAndNothingElse() throws {
        let library = try demo()
        let before = try library.snapshot()
        try PeopleLibraryFixtures.refreshForDemo(library)
        let after = try library.snapshot()
        XCTAssertNotEqual(after[PeopleLibraryFixtures.demoRewritten], before[PeopleLibraryFixtures.demoRewritten], "réécrit en place")
        XCTAssertNil(before[PeopleLibraryFixtures.demoNewSidecar])
        XCTAssertNotNil(after[PeopleLibraryFixtures.demoNewSidecar], "sidecar ajouté")
        var expected = before
        expected[PeopleLibraryFixtures.demoRewritten] = after[PeopleLibraryFixtures.demoRewritten]
        expected[PeopleLibraryFixtures.demoNewSidecar] = after[PeopleLibraryFixtures.demoNewSidecar]
        XCTAssertEqual(after, expected, "aucun autre fichier ni dossier n'est touché, rien n'est supprimé")
        XCTAssertEqual(PeopleLibraryFixtures.demoChanges.count, 2)
    }

    func testTheChangesDoWhatTheDemoPromises() async throws {
        let library = try demo()
        try PeopleLibraryFixtures.refreshForDemo(library)
        let store = try TestCatalog()
        defer { store.remove() }
        let root = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        // La lecture réelle voit « Camille Durand » à 0 et « Sophie » à 6.
        let discovery = await LibraryDiscovery(catalog: store.catalog).runCollectingSidecars(library: root, root: library.root) { _ in }
        await KeywordIndexer(catalog: store.catalog).run(
            library: root, root: library.root, sidecarFiles: discovery.sidecars, retryUnreadable: false, progress: { _, _ in })
        let people = try store.catalog.people(inLibrary: root.id)
        XCTAssertEqual(people.first { $0.displayName == "Sophie" }?.photoCount, 6)
        XCTAssertNil(people.first { $0.displayName == "Camille Durand" })
    }

    func testItAppliesOnlyOnce() throws {
        let library = try demo()
        try PeopleLibraryFixtures.refreshForDemo(library)
        try assertRefused(library, "deuxième application")
    }

    func testItRefusesAnyFolderThatIsNotADemoFolder() throws {
        try assertRefused(try demo(marker: false), "dossier de fixtures sans marqueur")
        let plain = try TemporaryLibrary(prefix: "culling-people-plain")
        created.append(plain.root)
        try plain.populateStandardLibrary()
        try assertRefused(plain, "dossier de photos quelconque")
        let empty = try TemporaryLibrary(prefix: "culling-people-empty-demo")
        created.append(empty.root)
        try assertRefused(empty, "dossier vide")

        let other = try demo(marker: false)
        try Data("n'importe quoi".utf8).write(to: other.url(KeywordFixtures.demoMarkerName))
        try assertRefused(other, "marqueur d'un autre contenu")

        let opened = try demo()
        try FileManager.default.createDirectory(at: opened.url(".mediahub"), withIntermediateDirectories: true)
        try assertRefused(opened, "dossier .mediahub présent")
    }

    func testItRefusesWhenANamedFileIsMissingOrIsASymbolicLinkAndNeverFollowsIt() throws {
        let missing = try demo()
        try FileManager.default.removeItem(at: missing.url(PeopleLibraryFixtures.demoRewritten))
        try assertRefused(missing, "fichier à réécrire manquant")

        let outside = try TemporaryLibrary(prefix: "culling-people-outside")
        created.append(outside.root)
        let precious = outside.url("precieux.txt")
        try Data("à ne pas toucher".utf8).write(to: precious)
        let linked = try demo()
        try FileManager.default.removeItem(at: linked.url(PeopleLibraryFixtures.demoRewritten))
        try FileManager.default.createSymbolicLink(at: linked.url(PeopleLibraryFixtures.demoRewritten), withDestinationURL: precious)
        try assertRefused(linked, "fichier à réécrire remplacé par un lien symbolique")
        XCTAssertEqual(try String(contentsOf: precious, encoding: .utf8), "à ne pas toucher", "rien n'est écrit à travers le lien")

        let real = try demo()
        let link = real.root.deletingLastPathComponent().appendingPathComponent("lien-\(UUID().uuidString)")
        created.append(link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real.root)
        try assertRefused(try TemporaryLibrary(existingFolder: link), "dossier atteint par un lien symbolique")
    }

    func testTheScriptKnowsThePeopleOptionsTheSameMarkerAndNeverRemovesAnything() throws {
        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Scripts/demo-library.sh")
        let text = try String(contentsOf: script, encoding: .utf8)
        for needle in ["--people", "--people-refresh", "CULLING_EXPORT_PEOPLE", "CULLING_PEOPLE_REFRESH", KeywordFixtures.demoMarkerName, "culling-demo-fixtures v1"] {
            XCTAssertTrue(text.contains(needle), "le script contient « \(needle) »")
        }
        let removal = try NSRegularExpression(pattern: #"(^|[;&|(`]|\s)(rm|rmdir|unlink|mv|find\s.*-delete)(\s|$)"#)
        let code = text.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }.joined(separator: "\n")
        XCTAssertEqual(removal.numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code)), 0,
                       "le script ne supprime ni ne déplace jamais un fichier ou un dossier lui-même")
    }
}
