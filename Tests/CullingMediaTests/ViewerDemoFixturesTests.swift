import CullingMedia
import CullingTestSupport
import XCTest

/// `ViewerFixtures.populate`, `moveForDemo` et les options `--viewer` et `--viewer-move` de
/// `Scripts/demo-library.sh` (slice 009, T003) : les étapes ne s'appliquent **qu'une fois**, **seulement** à un
/// dossier de démonstration reconnu (marqueur), et refusent tout autre dossier **avant d'écrire quoi que ce soit**.
/// Dossiers temporaires créés par les tests ; aucune bibliothèque réelle n'est touchée. La très grande image n'est
/// écrite que sur demande (variable d'environnement), jamais par la suite ordinaire.
final class ViewerDemoFixturesTests: XCTestCase {
    private var created: [URL] = []

    override func tearDown() {
        created.forEach { try? FileManager.default.removeItem(at: $0) }
        created = []
    }

    private func demo(marker: Bool = true) throws -> TemporaryLibrary {
        let library = try TemporaryLibrary(prefix: "culling-viewer-demo")
        created.append(library.root)
        try ViewerFixtures.populate(library, profile: .small)
        if marker { try KeywordFixtures.writeDemoMarker(in: library) }
        return library
    }

    private func assertRefused(
        _ library: TemporaryLibrary, _ step: ViewerFixtures.MoveStep, _ message: String,
        file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let before = try ViewerFixtures.contentFingerprint(of: library.root)
        XCTAssertThrowsError(try ViewerFixtures.moveForDemo(library, step: step), message, file: file, line: line) { error in
            guard case TemporaryLibraryError.notAFixtureFolder = error else {
                return XCTFail("mauvaise erreur : \(error)", file: file, line: line)
            }
        }
        XCTAssertEqual(try ViewerFixtures.contentFingerprint(of: library.root), before, "\(message) : rien n'a été écrit", file: file, line: line)
    }

    func testTheDemoWritesTheNamedFilesAndEveryOneOfThemReadsAsItShould() throws {
        let library = try demo()
        let files = Set(try library.snapshot().keys)
        for name in ViewerFixtures.alwaysWrittenNames { XCTAssertTrue(files.contains(name), name) }
        XCTAssertFalse(files.contains(ViewerFixtures.tooLarge), "la très grande image n'est écrite que par l'étape « grande »")
        for name in [ViewerFixtures.mire, ViewerFixtures.sharp, ViewerFixtures.blurred, ViewerFixtures.tiny, ViewerFixtures.panorama,
                     ViewerFixtures.portrait, ViewerFixtures.large, ViewerFixtures.tiff, ViewerFixtures.gif, ViewerFixtures.toDelete]
            + (1...8).map(ViewerFixtures.orientationName) {
            XCTAssertTrue(ImageDecoder.isReadable(library.url(name)), "\(name) est lisible")
        }
        for name in [ViewerFixtures.empty, ViewerFixtures.disguised] {
            XCTAssertFalse(ImageDecoder.isReadable(library.url(name)), "\(name) est illisible")
        }
    }

    func testDisparitionDeletesOnlyTheNamedFileOnceAndNothingElse() throws {
        let library = try demo()
        let before = try ViewerFixtures.contentFingerprint(of: library.root)
        try ViewerFixtures.moveForDemo(library, step: .disparition)
        let after = try ViewerFixtures.contentFingerprint(of: library.root)
        XCTAssertEqual(Set(before.keys).subtracting(after.keys), [ViewerFixtures.toDelete])
        XCTAssertTrue(Set(after.keys).isSubset(of: Set(before.keys)), "rien n'est ajouté")
        for (path, hash) in after { XCTAssertEqual(before[path], hash, "\(path) : ni déplacé, ni modifié") }
        try assertRefused(library, .disparition, "deuxième application")
    }

    func testTheLargeImageIsWrittenOnlyByItsStepAndOnlyOnce() throws {
        // Le refus se teste sans écrire 108 Mpx : un fichier du même nom existe déjà.
        let library = try demo()
        try Data("déjà là".utf8).write(to: library.url(ViewerFixtures.tooLarge))
        try assertRefused(library, .grande, "image déjà présente (étape déjà appliquée)")
    }

    func testTheLargeImageIsReallyWrittenWhenAskedTo() throws {
        guard ProcessInfo.processInfo.environment["CULLING_VIEWER_LARGE"] != nil else {
            throw XCTSkip("CULLING_VIEWER_LARGE n'est pas défini : la très grande image (108 Mpx) n'est pas écrite.")
        }
        let library = try demo()
        try ViewerFixtures.moveForDemo(library, step: .grande)
        let header = try ImageDecoder.header(of: library.url(ViewerFixtures.tooLarge))
        XCTAssertEqual(header.orientedWidth * header.orientedHeight, ViewerFixtures.tooLargePixels)
        try assertRefused(library, .grande, "deuxième application")
    }

    func testItRefusesAnyFolderThatIsNotADemoFolder() throws {
        for step in [ViewerFixtures.MoveStep.disparition, .grande] {
            try assertRefused(try demo(marker: false), step, "dossier de fixtures sans marqueur")
            let plain = try TemporaryLibrary(prefix: "culling-viewer-plain")
            created.append(plain.root)
            try plain.populateStandardLibrary()
            try assertRefused(plain, step, "dossier de photos quelconque")
            let other = try demo(marker: false)
            try Data("n'importe quoi".utf8).write(to: other.url(KeywordFixtures.demoMarkerName))
            try assertRefused(other, step, "marqueur d'un autre contenu")
            let opened = try demo()
            try FileManager.default.createDirectory(at: opened.url(".mediahub"), withIntermediateDirectories: true)
            try assertRefused(opened, step, "dossier .mediahub présent")
        }
    }

    func testItRefusesALinkedTargetAndNeverFollowsIt() throws {
        let library = try demo()
        let outside = try TemporaryLibrary(prefix: "culling-viewer-outside")
        created.append(outside.root)
        let precious = try outside.addImage("precieuse.jpg")
        let target = library.url(ViewerFixtures.toDelete)
        try FileManager.default.removeItem(at: target)
        try FileManager.default.createSymbolicLink(at: target, withDestinationURL: precious)
        let before = try Data(contentsOf: precious)
        try assertRefused(library, .disparition, "fichier cible qui est un lien symbolique")
        XCTAssertEqual(try Data(contentsOf: precious), before, "la cible du lien n'est jamais touchée")
    }

    func testTheScriptKnowsTheTwoStepsAndContainsNoRecursiveRemoval() throws {
        let script = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Scripts/demo-library.sh")
        let text = try String(contentsOf: script, encoding: .utf8)
        XCTAssertTrue(text.contains("--viewer-move"))
        XCTAssertTrue(text.contains("disparition|grande"))
        XCTAssertFalse(text.contains("rm -rf"), "aucun rm -rf")
        XCTAssertFalse(text.contains("rm -r "), "aucune suppression récursive")
    }
}
