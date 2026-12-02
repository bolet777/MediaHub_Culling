import CullingMedia
import CullingTestSupport
import XCTest

/// `CompareFixtures.populate`, `moveForDemo` et les options `--compare` et `--compare-move` de
/// `Scripts/demo-library.sh` (slice 010, T003) : les étapes ne s'appliquent **qu'une fois**, **seulement** à un
/// dossier de démonstration reconnu (marqueur), et refusent tout autre dossier **avant d'écrire quoi que ce soit**.
/// Dossiers temporaires créés par les tests ; aucune bibliothèque réelle n'est touchée. Les deux grandes images ne
/// sont écrites que sur demande (variable `CULLING_COMPARE_LARGE`), jamais par la suite ordinaire.
final class CompareDemoFixturesTests: XCTestCase {
    private var created: [URL] = []

    override func tearDown() {
        created.forEach { try? FileManager.default.removeItem(at: $0) }
        created = []
    }

    private func demo(marker: Bool = true) throws -> TemporaryLibrary {
        let library = try TemporaryLibrary(prefix: "culling-compare-demo")
        created.append(library.root)
        try CompareFixtures.populate(library, profile: .small)
        if marker { try KeywordFixtures.writeDemoMarker(in: library) }
        return library
    }

    private func assertRefused(
        _ library: TemporaryLibrary, _ step: CompareFixtures.MoveStep, _ message: String,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let before = try CompareFixtures.fingerprint(of: library.root)
        XCTAssertThrowsError(try CompareFixtures.moveForDemo(library, step: step), message, file: file, line: line) { error in
            guard case TemporaryLibraryError.notAFixtureFolder = error else {
                return XCTFail("mauvaise erreur : \(error)", file: file, line: line)
            }
        }
        XCTAssertEqual(try CompareFixtures.fingerprint(of: library.root), before, "\(message) : rien n'a été écrit", file: file, line: line)
    }

    func testTheDemoWritesTheNamedFilesAndEachReadsAsItShould() throws {
        let library = try demo()
        let files = Set(try library.snapshot().keys)
        for name in CompareFixtures.alwaysWrittenNames { XCTAssertTrue(files.contains(name), name) }
        XCTAssertFalse(files.contains(CompareFixtures.largeA), "les grandes images ne sont écrites que par l'étape « grandes »")
        XCTAssertFalse(files.contains(CompareFixtures.largeB))
        for name in CompareFixtures.alwaysWrittenNames where name != CompareFixtures.unreadable {
            XCTAssertTrue(ImageDecoder.isReadable(library.url(name)), "\(name) est lisible")
        }
        XCTAssertFalse(ImageDecoder.isReadable(library.url(CompareFixtures.unreadable)), "le fichier de 0 octet est illisible")
    }

    func testTheOrientedPortraitReadsAsPortraitAndNeighboursDifferByTheirBars() throws {
        let library = try demo()
        let header = try ImageDecoder.header(of: library.url(CompareFixtures.portraitExif6))
        XCTAssertEqual(header.orientation, 6)
        XCTAssertGreaterThan(header.orientedHeight, header.orientedWidth, "affichée en portrait")
        var fingerprints = Set<String>()
        let all = try CompareFixtures.fingerprint(of: library.root)
        for name in CompareFixtures.neighbours { fingerprints.insert(all[name] ?? "") }
        XCTAssertEqual(fingerprints.count, CompareFixtures.neighbours.count, "les voisines sont toutes distinguables")
    }

    func testDisparitionDeletesOnlyTheNamedFileOnceAndNothingElse() throws {
        let library = try demo()
        let before = try CompareFixtures.fingerprint(of: library.root)
        try CompareFixtures.moveForDemo(library, step: .disparition)
        let after = try CompareFixtures.fingerprint(of: library.root)
        XCTAssertEqual(Set(before.keys).subtracting(after.keys), [CompareFixtures.toDelete])
        XCTAssertTrue(Set(after.keys).isSubset(of: Set(before.keys)), "rien n'est ajouté")
        for (path, hash) in after { XCTAssertEqual(before[path], hash, "\(path) n'est pas modifié") }
        try assertRefused(library, .disparition, "étape déjà appliquée")
    }

    func testStepsRefuseAFolderWithoutTheMarkerOrWithASymbolicLinkOrAnotherContent() throws {
        try assertRefused(try demo(marker: false), .disparition, "sans marqueur")
        try assertRefused(try demo(marker: false), .grandes, "sans marqueur")

        let other = try demo()
        try Data("autre contenu\n".utf8).write(to: other.url(".culling-demo-fixtures"))
        try assertRefused(other, .disparition, "marqueur d'un autre contenu")

        let linked = try demo()
        let target = linked.url(CompareFixtures.toDelete)
        let hidden = linked.root.deletingLastPathComponent().appendingPathComponent("culling-compare-link-\(UUID().uuidString).jpg")
        try FileManager.default.moveItem(at: target, to: hidden)
        created.append(hidden)
        try FileManager.default.createSymbolicLink(at: target, withDestinationURL: hidden)
        try assertRefused(linked, .disparition, "fichier cible qui est un lien symbolique")
    }

    func testGrandesWritesTheTwoLargeImagesOnlyOnDemandAndOnlyOnce() throws {
        guard ProcessInfo.processInfo.environment["CULLING_COMPARE_LARGE"] == "1" else {
            throw XCTSkip("CULLING_COMPARE_LARGE=1 pour écrire les deux grandes images (48 et 56 Mpx) : sautée par défaut.")
        }
        let library = try demo()
        try CompareFixtures.moveForDemo(library, step: .grandes)
        let a = try ImageDecoder.header(of: library.url(CompareFixtures.largeA))
        let b = try ImageDecoder.header(of: library.url(CompareFixtures.largeB))
        XCTAssertEqual(a.pixelWidth * a.pixelHeight, 48_000_000)
        XCTAssertEqual(b.pixelWidth * b.pixelHeight, 56_000_000)
        try assertRefused(library, .grandes, "étape déjà appliquée")
    }

    func testTheScriptKnowsTheCompareModesAndKeepsTheSameGuards() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = try String(contentsOf: root.appendingPathComponent("Scripts/demo-library.sh"), encoding: .utf8)
        for needle in ["--compare", "--compare-move", "disparition|grandes", "CULLING_EXPORT_COMPARE", "CULLING_COMPARE_MOVE",
                       "CULLING_COMPARE_STEP", "DEFAULT_COMPARE_TARGET=\"/tmp/culling-demo-compare\""] {
            XCTAssertTrue(script.contains(needle), needle)
        }
        XCTAssertFalse(script.contains("rm -rf"), "le script ne supprime jamais un dossier")
        XCTAssertTrue(script.contains("n'est pas dans un répertoire temporaire"), "la garde des répertoires temporaires est conservée")
    }
}
