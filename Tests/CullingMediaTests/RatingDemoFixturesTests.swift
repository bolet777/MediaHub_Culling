import CullingTestSupport
import XCTest

final class RatingDemoFixturesTests: XCTestCase {
    func testTheDemoWritesSixFilesAndTheLastCarriesAFileStar() throws {
        let library = try TemporaryLibrary(prefix: "culling-stars-demo")
        defer { library.remove() }
        _ = try StarDemoFixtures.populate(library)
        let files = Set(try library.snapshot().keys)
        for name in StarDemoFixtures.names { XCTAssertTrue(files.contains(name), name) }
        let last = try String(contentsOf: library.url("note-06.jpg"), encoding: .isoLatin1)
        XCTAssertTrue(last.contains("<xmp:Rating>3</xmp:Rating>"))
        let first = try String(contentsOf: library.url("note-01.jpg"), encoding: .isoLatin1)
        XCTAssertFalse(first.contains("xmp:Rating"))
    }

    func testTheScriptNamesTheStarsModeAndDoesNotRemoveATree() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = try String(contentsOf: root.appendingPathComponent("Scripts/demo-library.sh"), encoding: .utf8)
        XCTAssertTrue(script.contains("--stars"))
        XCTAssertFalse(script.contains("rm -rf"))
        XCTAssertFalse(script.contains("rm -fr"))
    }

    func testTheScriptRefusesAFolderOutsideTemporaryDirectories() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = root.appendingPathComponent("Scripts/demo-library.sh")
        let refused = root.appendingPathComponent("stars-demo-must-not-exist-\(UUID().uuidString)")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path, "--stars", refused.path]
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        XCTAssertNotEqual(process.terminationStatus, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: refused.path))
    }
}
