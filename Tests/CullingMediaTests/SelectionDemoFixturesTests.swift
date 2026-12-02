import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

/// Dossier `--selection` et catalogue temporaire de la slice 011. Refus avant toute écriture.
final class SelectionDemoFixturesTests: XCTestCase {
    private var created: [URL] = []

    override func tearDown() {
        created.forEach { try? FileManager.default.removeItem(at: $0) }
        created = []
    }

    private func demo(marker: Bool = true) throws -> TemporaryLibrary {
        let library = try TemporaryLibrary(prefix: "culling-selection-demo")
        created.append(library.root)
        try SelectionFixtures.populate(library)
        if marker { try KeywordFixtures.writeDemoMarker(in: library) }
        return library
    }

    func testTheDemoWritesNumberedFilesAndACatalogDump() throws {
        let library = try demo()
        let files = Set(try library.snapshot().keys)
        for name in SelectionFixtures.demoNames { XCTAssertTrue(files.contains(name), name) }
        let fingerprint = try SelectionFixtures.fingerprint(of: library.root)
        XCTAssertEqual(fingerprint.count, SelectionFixtures.demoNames.count + 1, "photos et marqueur")
        XCTAssertEqual(Set(fingerprint.keys).subtracting([KeywordFixtures.demoMarkerName]), Set(SelectionFixtures.demoNames))

        let prepared = try SelectionFixtures.makeCatalog(count: 12)
        defer { prepared.remove() }
        let decisions = try SelectionFixtures.decisionDump(at: prepared.store.catalog.databaseURL)
        let members = try SelectionFixtures.memberDump(at: prepared.store.catalog.databaseURL)
        XCTAssertEqual(decisions.count, 9, "trois photos sur quatre ont une décision")
        XCTAssertEqual(members.count, 3)
        XCTAssertEqual(try SelectionFixtures.decisionDump(at: prepared.store.catalog.databaseURL), decisions)
        XCTAssertEqual(try SelectionFixtures.memberDump(at: prepared.store.catalog.databaseURL), members)
    }

    func testDisparitionDeletesOnlyTheNamedFileOnce() throws {
        let library = try demo()
        let before = try SelectionFixtures.fingerprint(of: library.root)
        try SelectionFixtures.moveForDemo(library)
        let after = try SelectionFixtures.fingerprint(of: library.root)
        XCTAssertEqual(Set(before.keys).subtracting(after.keys), [SelectionFixtures.toDelete])
        for (path, hash) in after { XCTAssertEqual(before[path], hash, path) }
        XCTAssertThrowsError(try SelectionFixtures.moveForDemo(library)) { error in
            guard case TemporaryLibraryError.notAFixtureFolder = error else {
                return XCTFail("\(error)")
            }
        }
        XCTAssertEqual(try SelectionFixtures.fingerprint(of: library.root), after)
    }

    func testDisparitionRefusesBeforeWriting() throws {
        let bare = try TemporaryLibrary(prefix: "culling-selection-bare")
        created.append(bare.root)
        try SelectionFixtures.populate(bare)
        let before = try SelectionFixtures.fingerprint(of: bare.root)
        XCTAssertThrowsError(try SelectionFixtures.moveForDemo(bare))
        XCTAssertEqual(try SelectionFixtures.fingerprint(of: bare.root), before)

        let linked = try demo()
        let target = linked.url(SelectionFixtures.toDelete)
        let hidden = linked.root.deletingLastPathComponent()
            .appendingPathComponent("culling-selection-link-\(UUID().uuidString).jpg")
        try FileManager.default.moveItem(at: target, to: hidden)
        created.append(hidden)
        try FileManager.default.createSymbolicLink(at: target, withDestinationURL: hidden)
        let linkedBefore = try SelectionFixtures.fingerprint(of: linked.root)
        XCTAssertThrowsError(try SelectionFixtures.moveForDemo(linked))
        XCTAssertEqual(try SelectionFixtures.fingerprint(of: linked.root), linkedBefore)
    }

    func testTheScriptNamesTheSelectionModeAndDoesNotRemoveATree() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = try String(contentsOf: root.appendingPathComponent("Scripts/demo-library.sh"), encoding: .utf8)
        XCTAssertTrue(script.contains("--selection"))
        XCTAssertTrue(script.contains("--selection-move"))
        XCTAssertFalse(script.contains("rm -rf"))
        XCTAssertFalse(script.contains("rm -fr"))
    }

    func testTheScriptRefusesAFolderOutsideTemporaryDirectories() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = root.appendingPathComponent("Scripts/demo-library.sh")
        let refused = root.appendingPathComponent("selection-demo-must-not-exist-\(UUID().uuidString)")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path, "--selection", refused.path]
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        XCTAssertNotEqual(process.terminationStatus, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: refused.path))
    }
}
