import CullingTestSupport
import XCTest

final class LocalizationLiteralScannerTests: XCTestCase {
    func testStructuralScannerReportsNoViolationsAfterFixes() throws {
        let repo = repositoryRoot()
        let config = try LocalizationLiteralConfig.load(from: repo)
        let exempt = config.exemptFiles()
        let roots = [
            repo.appendingPathComponent("Sources/MediaHubCulling"),
            repo.appendingPathComponent("Sources/CullingMedia"),
            repo.appendingPathComponent("Sources/CullingCore"),
        ]
        var all: [String] = []
        for root in roots {
            let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)!
            for case let file as URL in enumerator where file.pathExtension == "swift" {
                let rel = file.path.replacingOccurrences(of: repo.path + "/", with: "")
                let text = try String(contentsOf: file, encoding: .utf8)
                all += LocalizationLiteralScanner.violations(inFile: text, path: rel, exempt: exempt.contains(rel))
            }
        }
        XCTAssertTrue(all.isEmpty, all.prefix(20).joined(separator: "\n"))
    }

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}