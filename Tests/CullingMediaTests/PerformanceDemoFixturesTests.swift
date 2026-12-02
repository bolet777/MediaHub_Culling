import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 012, T005 : étape `--performance` de `Scripts/demo-library.sh`. Dossiers temporaires, jamais d'image réelle,
/// aucun test ne supprime autre chose que les dossiers qu'il a créés (par chemin exact).
final class PerformanceDemoFixturesTests: XCTestCase {
    private var created: [URL] = []

    override func tearDown() {
        created.forEach { try? FileManager.default.removeItem(at: $0) }
        created = []
    }

    private func library() throws -> TemporaryLibrary {
        let library = try TemporaryLibrary(prefix: "culling-performance-demo")
        created.append(library.root)
        return library
    }

    func testAReducedDemoWritesPhotosInYearMonthFoldersAndSomeSidecars() throws {
        let library = try library()
        let written = try PerformanceDemo.populate(library, count: 230)
        try KeywordFixtures.writeDemoMarker(in: library)
        XCTAssertEqual(written, 230)
        let files = try library.snapshot().keys.filter { $0.hasSuffix(".jpg") || $0.hasSuffix(".xmp") }
        XCTAssertEqual(files.filter { $0.hasSuffix(".jpg") }.count, 230)
        XCTAssertEqual(files.filter { $0.hasSuffix(".xmp") }.count, 3, "un sidecar toutes les 100 photos : 0, 100, 200")
        for path in files where path.hasSuffix(".jpg") {
            let parts = path.split(separator: "/")
            XCTAssertEqual(parts.count, 3, path)
            XCTAssertEqual(parts[0].count, 4, "année")
            XCTAssertEqual(parts[1].count, 2, "mois")
        }
        // Ce sont de vraies petites images : la découverte les trouve toutes lisibles.
        XCTAssertTrue(ImageDecoder.isReadable(library.url(PerfFixtures.relativePath(0))))
    }

    func testTheCountIsBoundedToTheDocumentedCeiling() {
        XCTAssertEqual(PerformanceDemo.clamped(0), 1)
        XCTAssertEqual(PerformanceDemo.clamped(-4), 1)
        XCTAssertEqual(PerformanceDemo.clamped(5_000), 5_000)
        XCTAssertEqual(PerformanceDemo.clamped(1_000_000), PerformanceDemo.maximumCount)
        XCTAssertEqual(PerformanceDemo.maximumCount, 50_000)
        XCTAssertEqual(PerformanceDemo.defaultCount, 5_000)
    }

    func testANonEmptyFolderIsRefusedBeforeAnyWrite() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("culling-performance-busy-\(UUID().uuidString)")
        created.append(folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: folder.appendingPathComponent("deja-la.txt"))
        XCTAssertThrowsError(try TemporaryLibrary(emptyFolder: folder)) { error in
            guard case TemporaryLibraryError.folderNotEmpty = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["deja-la.txt"])
    }

    func testTheScriptNamesThePerformanceModeAndRemovesNothing() throws {
        let script = try String(contentsOf: Self.scriptURL, encoding: .utf8)
        XCTAssertTrue(script.contains("--performance"))
        XCTAssertTrue(script.contains("MAXIMUM_PERFORMANCE_COUNT=50000"))
        XCTAssertFalse(script.contains("rm -rf"))
        XCTAssertFalse(script.contains("rm -fr"))
    }

    func testTheScriptRefusesAFolderOutsideTemporaryDirectoriesAndAnExcessiveCount() throws {
        let root = Self.scriptURL.deletingLastPathComponent().deletingLastPathComponent()
        let refused = root.appendingPathComponent("performance-demo-must-not-exist-\(UUID().uuidString)")
        XCTAssertNotEqual(try run(["--performance", refused.path, "10"]), 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: refused.path))

        let tooMany = FileManager.default.temporaryDirectory.appendingPathComponent("culling-performance-many-\(UUID().uuidString)")
        created.append(tooMany)
        XCTAssertNotEqual(try run(["--performance", tooMany.path, "50001"]), 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: tooMany.path), "le plafond est refusé avant toute écriture")
        XCTAssertNotEqual(try run(["--performance", tooMany.path, "0"]), 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: tooMany.path))
    }

    func testTheScriptRefusesALinkAndANonEmptyTemporaryFolder() throws {
        let busy = FileManager.default.temporaryDirectory.appendingPathComponent("culling-performance-busy2-\(UUID().uuidString)")
        created.append(busy)
        try FileManager.default.createDirectory(at: busy, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: busy.appendingPathComponent("deja-la.txt"))
        XCTAssertNotEqual(try run(["--performance", busy.path, "10"]), 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: busy.path), ["deja-la.txt"])

        let target = FileManager.default.temporaryDirectory.appendingPathComponent("culling-performance-target-\(UUID().uuidString)")
        let link = FileManager.default.temporaryDirectory.appendingPathComponent("culling-performance-link-\(UUID().uuidString)")
        created.append(target)
        created.append(link)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        XCTAssertNotEqual(try run(["--performance", link.path, "10"]), 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: target.path), [])
    }

    private static var scriptURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Scripts/demo-library.sh")
    }

    private func run(_ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [Self.scriptURL.path] + arguments
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}
