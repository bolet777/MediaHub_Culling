import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// `PeriodLibraryFixtures.refreshForDemo` et les options `--years` et `--years-refresh` de
/// `Scripts/demo-library.sh` (slice 007, T024) : quatre fichiers **ajoutés**, une seule fois, **seulement** dans un
/// dossier de démonstration reconnu (marqueur), avec le refus de tout autre dossier **avant d'écrire quoi que ce
/// soit**. Rien n'est supprimé ni déplacé. Dossiers temporaires créés par les tests ; aucune bibliothèque réelle
/// n'est touchée.
final class PeriodDemoFixturesTests: XCTestCase {
    private var created: [URL] = []

    override func tearDown() {
        created.forEach { try? FileManager.default.removeItem(at: $0) }
        created = []
    }

    private func demo(marker: Bool = true) throws -> TemporaryLibrary {
        let library = try TemporaryLibrary(prefix: "culling-years-demo")
        created.append(library.root)
        try PeriodLibraryFixtures.populate(library)
        if marker { try KeywordFixtures.writeDemoMarker(in: library) }
        return library
    }

    private func assertRefused(_ library: TemporaryLibrary, _ message: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let before = try library.snapshot()
        XCTAssertThrowsError(try PeriodLibraryFixtures.refreshForDemo(library), message, file: file, line: line) { error in
            guard case TemporaryLibraryError.notAFixtureFolder = error else {
                return XCTFail("mauvaise erreur : \(error)", file: file, line: line)
            }
        }
        XCTAssertEqual(try library.snapshot(), before, "\(message) : rien n'a été écrit", file: file, line: line)
    }

    func testTheDemoWritesThe29PhotosTheEmptyFolderAndTheUnsupportedFiles() throws {
        let library = try demo()
        let files = Set(try library.snapshot().filter { $0.value.size > 0 }.keys)
        for path in PeriodLibraryFixtures.photoPaths { XCTAssertTrue(files.contains(path), path) }
        XCTAssertEqual(PeriodLibraryFixtures.photoPaths.count, 29)
        XCTAssertEqual(Set(PeriodLibraryFixtures.photoPaths).count, 29, "29 chemins distincts")
        for file in PeriodLibraryFixtures.unsupportedFiles { XCTAssertTrue(files.contains(file), file) }
        var isDirectory: ObjCBool = false
        for folder in PeriodLibraryFixtures.emptyFolders {
            XCTAssertTrue(FileManager.default.fileExists(atPath: library.url(folder).path, isDirectory: &isDirectory) && isDirectory.boolValue, folder)
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: library.url(folder).path), [], "\(folder) est vide")
        }
    }

    func testItAddsExactlyFourFilesAndNothingElseAndRemovesNothing() throws {
        let library = try demo()
        let before = try library.snapshot()
        try PeriodLibraryFixtures.refreshForDemo(library)
        let after = try library.snapshot()
        for path in PeriodLibraryFixtures.refreshAdditions {
            XCTAssertNil(before[path], "\(path) n'existait pas")
            XCTAssertNotNil(after[path], "\(path) est ajouté")
        }
        XCTAssertEqual(PeriodLibraryFixtures.refreshAdditions.count, 4)
        // Un fichier existant n'est ni supprimé, ni déplacé, ni modifié. (Un dossier qui reçoit un fichier change de
        // date : c'est ce qu'ajouter veut dire ; il doit seulement exister encore.)
        var isDirectory: ObjCBool = false
        for (path, fingerprint) in before {
            FileManager.default.fileExists(atPath: library.url(path).path, isDirectory: &isDirectory)
            if isDirectory.boolValue {
                XCTAssertNotNil(after[path], "\(path) : le dossier existe encore")
            } else {
                XCTAssertEqual(after[path], fingerprint, "\(path) : ni supprimé, ni déplacé, ni modifié")
            }
        }
        let added = Set(after.keys).subtracting(before.keys)
        // Les quatre fichiers, plus les dossiers que leur ajout crée (2024/04, 2025, 2025/01).
        XCTAssertTrue(added.isSuperset(of: PeriodLibraryFixtures.refreshAdditions))
        XCTAssertEqual(added.subtracting(PeriodLibraryFixtures.refreshAdditions), ["2024/04", "2025", "2025/01"])
        XCTAssertEqual(PeriodLibraryFixtures.demoChanges.count, 3)
    }

    func testTheChangesDoWhatTheDemoPromises() async throws {
        let library = try demo()
        try PeriodLibraryFixtures.refreshForDemo(library)
        let store = try TestCatalog()
        defer { store.remove() }
        let root = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        _ = await LibraryDiscovery(catalog: store.catalog).runCollectingSidecars(library: root, root: library.root) { _ in }
        let photos = try store.catalog.photos(inLibrary: root.id)
        XCTAssertEqual(photos.count, PeriodLibraryFixtures.refreshedPhotoCount, "29 + 4")
        let index = PeriodIndex.build(from: photos)
        XCTAssertEqual(index.years.map(\.year), [2160, 2025, 2024, 2023, 2022, 1080])
        XCTAssertEqual(index.years.first { $0.year == 2024 }?.count, 14)
        XCTAssertEqual(index.years.first { $0.year == 2024 }?.months.map(\.month), [3, 4, 11], "avril entre mars et novembre")
    }

    func testItAppliesOnlyOnce() throws {
        let library = try demo()
        try PeriodLibraryFixtures.refreshForDemo(library)
        try assertRefused(library, "deuxième application")
    }

    func testItRefusesAnyFolderThatIsNotADemoFolder() throws {
        try assertRefused(try demo(marker: false), "dossier de fixtures sans marqueur")
        let plain = try TemporaryLibrary(prefix: "culling-years-plain")
        created.append(plain.root)
        try plain.populateStandardLibrary()
        try assertRefused(plain, "dossier de photos quelconque")
        let empty = try TemporaryLibrary(prefix: "culling-years-empty-demo")
        created.append(empty.root)
        try assertRefused(empty, "dossier vide")

        let other = try demo(marker: false)
        try Data("n'importe quoi".utf8).write(to: other.url(KeywordFixtures.demoMarkerName))
        try assertRefused(other, "marqueur d'un autre contenu")

        let opened = try demo()
        try FileManager.default.createDirectory(at: opened.url(".mediahub"), withIntermediateDirectories: true)
        try assertRefused(opened, "dossier .mediahub présent")
    }

    func testItRefusesWhenAnAnchorFileIsMissingOrIsASymbolicLinkAndNeverFollowsIt() throws {
        let missing = try demo()
        try FileManager.default.removeItem(at: missing.url("2024/03/f1.jpg"))
        try assertRefused(missing, "fichier repère manquant")

        let outside = try TemporaryLibrary(prefix: "culling-years-outside")
        created.append(outside.root)
        let precious = outside.url("precieux.txt")
        try Data("à ne pas toucher".utf8).write(to: precious)
        let linked = try demo()
        try FileManager.default.removeItem(at: linked.url("vrac.jpg"))
        try FileManager.default.createSymbolicLink(at: linked.url("vrac.jpg"), withDestinationURL: precious)
        try assertRefused(linked, "fichier repère remplacé par un lien symbolique")
        XCTAssertEqual(try String(contentsOf: precious, encoding: .utf8), "à ne pas toucher", "rien n'est écrit à travers le lien")

        let real = try demo()
        let link = real.root.deletingLastPathComponent().appendingPathComponent("lien-\(UUID().uuidString)")
        created.append(link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real.root)
        try assertRefused(try TemporaryLibrary(existingFolder: link), "dossier atteint par un lien symbolique")
    }

    func testTheScriptKnowsTheYearsOptionsTheSameMarkerAndNeverRemovesAnything() throws {
        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Scripts/demo-library.sh")
        let text = try String(contentsOf: script, encoding: .utf8)
        for needle in ["--years", "--years-refresh", "CULLING_EXPORT_YEARS", "CULLING_YEARS_REFRESH", "/tmp/culling-demo-years",
                       KeywordFixtures.demoMarkerName, "culling-demo-fixtures v1"] {
            XCTAssertTrue(text.contains(needle), "le script contient « \(needle) »")
        }
        let removal = try NSRegularExpression(pattern: #"(^|[;&|(`]|\s)(rm|rmdir|unlink|mv|find\s.*-delete)(\s|$)"#)
        let code = text.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }.joined(separator: "\n")
        XCTAssertEqual(removal.numberOfMatches(in: code, range: NSRange(code.startIndex..., in: code)), 0,
                       "le script ne supprime ni ne déplace jamais un fichier ou un dossier lui-même")
    }
}
