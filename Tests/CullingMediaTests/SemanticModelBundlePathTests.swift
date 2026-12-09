import CullingMedia
import XCTest

final class SemanticModelBundlePathTests: XCTestCase {
    func testManifestRejectsPathEscape() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("bundle-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        XCTAssertThrowsError(
            try SemanticModelBundle.confinedArtifactURL(root: root, relativePath: "../outside.bin")
        ) { error in
            XCTAssertEqual(error as? SemanticModelBundleError, .artifactPathNotConfined("../outside.bin"))
        }
        XCTAssertThrowsError(
            try SemanticModelBundle.confinedArtifactURL(root: root, relativePath: "/etc/passwd")
        ) { error in
            XCTAssertEqual(error as? SemanticModelBundleError, .artifactPathNotConfined("/etc/passwd"))
        }
    }
}