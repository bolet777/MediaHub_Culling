import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class SemanticTextBundleTests: XCTestCase {
    func testManifestMissingRefused() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("text-bundle-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        XCTAssertThrowsError(try SemanticTextBundle.load(from: root, pairedImageSpace: .testMockV1)) { error in
            XCTAssertEqual(error as? SemanticTextBundleError, .manifestMissing)
        }
    }

    func testV1ImageCouplingRefusedWhenActiveSpaceIsV2() throws {
        let root = try SemanticTextPackageFixtures.writeTextOnlyFragment(paired: .msiglipImageFP16V1)
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertThrowsError(
            try SemanticTextBundle.load(from: root, pairedImageSpace: .msiglipImageFP16V2)
        ) { error in
            XCTAssertEqual(error as? SemanticTextBundleError, .legacyImageRecipe)
        }
    }

    func testPairingMismatchRefused() throws {
        let root = try SemanticTextPackageFixtures.writeTextOnlyFragment(
            paired: .testMockV1, pairingBroken: true
        )
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertThrowsError(try SemanticTextBundle.load(from: root, pairedImageSpace: .testMockV1)) { error in
            XCTAssertEqual(error as? SemanticTextBundleError, .pairingMismatch)
        }
    }

    func testUnknownManifestVersionRefused() throws {
        let root = try SemanticTextPackageFixtures.writeTextOnlyFragment(
            paired: .testMockV1, manifestVersion: 99
        )
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertThrowsError(try SemanticTextBundle.load(from: root, pairedImageSpace: .testMockV1)) { error in
            XCTAssertEqual(error as? SemanticTextBundleError, .manifestInvalid("manifestVersion"))
        }
    }

    func testNonFp16PrecisionRefused() throws {
        let root = try SemanticTextPackageFixtures.writeTextOnlyFragment(
            paired: .testMockV1, weightPrecision: "fp32"
        )
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertThrowsError(try SemanticTextBundle.load(from: root, pairedImageSpace: .testMockV1)) { error in
            XCTAssertEqual(error as? SemanticTextBundleError, .manifestInvalid("weightPrecision"))
        }
    }

    func testPathTraversalRefused() throws {
        let root = try SemanticTextPackageFixtures.writeTextOnlyFragment(paired: .testMockV1)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("{}".utf8).write(to: root.appendingPathComponent("tokenizer/tokenizer.json"))
        let manifestURL = root.appendingPathComponent(SemanticTextBundle.manifestFileName)
        var decoded = try JSONDecoder().decode(
            SemanticTextBundleManifest.self,
            from: try Data(contentsOf: manifestURL)
        )
        decoded.tokenizerArtifacts[0].relativePath = "../outside.json"
        try JSONEncoder().encode(decoded).write(to: manifestURL)
        XCTAssertThrowsError(try SemanticTextBundle.load(from: root, pairedImageSpace: .testMockV1)) { error in
            XCTAssertEqual(error as? SemanticTextBundleError, .artifactPathNotConfined("../outside.json"))
        }
    }

    func testSymlinkEscapeRefused() throws {
        let root = try SemanticTextPackageFixtures.writeTextOnlyFragment(paired: .testMockV1)
        defer { try? FileManager.default.removeItem(at: root) }
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("outside-\(UUID().uuidString).bin")
        try Data([0xAB]).write(to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }
        let link = root.appendingPathComponent("text-mock.mlmodelc/weights/escape.bin")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        let manifestURL = root.appendingPathComponent(SemanticTextBundle.manifestFileName)
        let outsideHash = try SemanticTestSupport.sha256Hex(of: outside)
        var decoded = try JSONDecoder().decode(
            SemanticTextBundleManifest.self,
            from: try Data(contentsOf: manifestURL)
        )
        decoded.artifacts.insert(
            SemanticTextBundleManifest.Artifact(
                relativePath: "text-mock.mlmodelc/weights/escape.bin",
                sha256: outsideHash
            ),
            at: 0
        )
        try JSONEncoder().encode(decoded).write(to: manifestURL)
        XCTAssertThrowsError(try SemanticTextBundle.load(from: root, pairedImageSpace: .testMockV1)) { error in
            guard case .compiledModelSymlinkEscape = error as? SemanticTextBundleError else {
                return XCTFail("expected symlink escape, got \(error)")
            }
        }
    }

    func testAlteredArtifactRefusedBeforeModelLoad() throws {
        let root = try SemanticTextPackageFixtures.writeTextOnlyFragment(paired: .testMockV1)
        defer { try? FileManager.default.removeItem(at: root) }
        let tampered = root.appendingPathComponent("tokenizer/tokenizer.json")
        try Data("tampered".utf8).write(to: tampered)
        XCTAssertThrowsError(try SemanticTextBundle.load(from: root, pairedImageSpace: .testMockV1)) { error in
            XCTAssertEqual(error as? SemanticTextBundleError, .artifactHashMismatch("tokenizer/tokenizer.json"))
        }
    }

    func testAlteredTokenizerConfigRefusedBeforeTokenizerLoad() async throws {
        let root = try SemanticTextPackageFixtures.writeTextOnlyFragment(paired: .testMockV1)
        defer { try? FileManager.default.removeItem(at: root) }
        let tampered = root.appendingPathComponent("tokenizer/tokenizer_config.json")
        try Data("tampered".utf8).write(to: tampered)
        XCTAssertThrowsError(try SemanticTextBundle.load(from: root, pairedImageSpace: .testMockV1)) { error in
            XCTAssertEqual(error as? SemanticTextBundleError, .artifactHashMismatch("tokenizer/tokenizer_config.json"))
        }
    }

    func testTokenizerIgnoresUnmanifestedCopiesAtPackageRoot() async throws {
        let root = try SemanticTextPackageFixtures.writeTextOnlyFragment(paired: .testMockV1)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("evil-root-tokenizer".utf8).write(to: root.appendingPathComponent("tokenizer.json"))
        try Data("evil-root-config".utf8).write(to: root.appendingPathComponent("tokenizer_config.json"))
        let bundle = try SemanticTextBundle.load(from: root, pairedImageSpace: .testMockV1)
        XCTAssertEqual(bundle.tokenizerDirectoryURL.lastPathComponent, "tokenizer")
        XCTAssertTrue(bundle.tokenizerJSONURL.path.hasSuffix("/tokenizer/tokenizer.json"))
        do {
            _ = try await MSigLIPTokenizer.load(from: bundle)
            XCTFail("tokenizer synthétique attendu en échec de chargement Hub")
        } catch {
            // Le chargeur lit tokenizer/ empreinté, pas la copie racine corrompue.
        }
    }
}