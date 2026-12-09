import CullingTestSupport
import XCTest
@testable import CullingMedia

final class MSigLIPTokenizerGoldenTests: XCTestCase {
    private struct GoldenFile: Decodable {
        struct CaseItem: Decodable {
            var key: String
            var text: String
            var ids: [Int32]
        }

        var revision: String
        var maxLength: Int
        var caseCount: Int
        var cases: [CaseItem]
    }

    private func loadGolden() throws -> GoldenFile {
        let url = SemanticFixturePaths.tokenizerGoldenURL(fromTestFile: URL(fileURLWithPath: #filePath))
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(GoldenFile.self, from: data)
    }

    func testGoldenFixtureShape() throws {
        let golden = try loadGolden()
        XCTAssertEqual(golden.maxLength, 64)
        XCTAssertEqual(golden.cases.count, golden.caseCount)
        XCTAssertGreaterThanOrEqual(golden.cases.count, 200)
        for item in golden.cases {
            XCTAssertEqual(item.ids.count, 64, item.key)
        }
    }

    func testGoldenIdsAgainstRealTokenizerWhenModelRootSet() async throws {
        guard let root = SemanticModelBundleLocator.bundleRootFromEnvironment() else {
            throw XCTSkip("MEDIAHUB_SEMANTIC_MODEL_ROOT absent")
        }
        let textManifest = root.appendingPathComponent(SemanticTextBundle.manifestFileName)
        guard FileManager.default.isReadableFile(atPath: textManifest.path) else {
            throw XCTSkip("Paquet sans manifeste texte — pointer MEDIAHUB_SEMANTIC_MODEL_ROOT sur un paquet complet")
        }
        let textBundle = try SemanticTextBundle.load(from: root, pairedImageSpace: .msiglipImageFP16V1)
        let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
        let golden = try loadGolden()
        var mismatches: [String] = []
        for item in golden.cases {
            let encoded = try tokenizer.encode(item.text)
            if encoded.ids != item.ids {
                mismatches.append(item.key)
            }
        }
        XCTAssertTrue(mismatches.isEmpty, "écarts : \(mismatches.prefix(10))")
    }

    func testOptInCorpusFrWhenModelRootSet() async throws {
        try await assertOptInCorpus(language: "fr", expectedCount: 8_562)
    }

    func testOptInCorpusEnWhenModelRootSet() async throws {
        try await assertOptInCorpus(language: "en", expectedCount: 7_200)
    }

    private func assertOptInCorpus(language: String, expectedCount: Int) async throws {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_SEMANTIC_MODEL_ROOT"] != nil else {
            throw XCTSkip("MEDIAHUB_SEMANTIC_MODEL_ROOT absent")
        }
        let pocRoot = URL(fileURLWithPath: "/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-3/donnees-tokenizer")
        guard FileManager.default.fileExists(atPath: pocRoot.path) else {
            throw XCTSkip("donnees-tokenizer POC indisponible")
        }
        let textsURL = pocRoot.appendingPathComponent("textes-corpus-\(language).json")
        let refURL = pocRoot.appendingPathComponent("ref-corpus-\(language)-input_ids.npy")
        guard FileManager.default.fileExists(atPath: textsURL.path),
              FileManager.default.fileExists(atPath: refURL.path)
        else {
            throw XCTSkip("corpus opt-in absent")
        }
        let texts = try JSONDecoder().decode([String].self, from: Data(contentsOf: textsURL))
        XCTAssertEqual(texts.count, expectedCount)
        let ref = try NumpyInt32Matrix.load(path: refURL, rows: expectedCount, columns: 64)
        guard let modelRoot = SemanticModelBundleLocator.bundleRootFromEnvironment() else {
            throw XCTSkip("MEDIAHUB_SEMANTIC_MODEL_ROOT absent")
        }
        let textManifest = modelRoot.appendingPathComponent(SemanticTextBundle.manifestFileName)
        guard FileManager.default.isReadableFile(atPath: textManifest.path) else {
            throw XCTSkip("Paquet sans manifeste texte")
        }
        let textBundle = try SemanticTextBundle.load(from: modelRoot, pairedImageSpace: .msiglipImageFP16V1)
        let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)
        for index in 0 ..< texts.count {
            let encoded = try tokenizer.encode(texts[index])
            if encoded.ids != ref.row(index) {
                XCTFail("écart corpus \(language) index \(index)")
                return
            }
        }
    }
}

/// Lecteur `.npy` minimal (entête v1, dtype `<i4`, C-order).
private struct NumpyInt32Matrix {
    static func load(path: URL, rows: Int, columns: Int) throws -> Self {
        let data = try Data(contentsOf: path)
        guard let newline = data.firstIndex(of: 0x0A) else {
            throw NSError(domain: "npy", code: 1)
        }
        let header = String(decoding: data[..<newline], as: UTF8.self)
        guard header.contains("'descr': '<i4'"), header.contains("'fortran_order': False") else {
            throw NSError(domain: "npy", code: 2)
        }
        let offset = newline + 1
        let expected = rows * columns * 4
        guard data.count >= offset + expected else {
            throw NSError(domain: "npy", code: 3)
        }
        var matrix: [[Int32]] = []
        matrix.reserveCapacity(rows)
        for row in 0 ..< rows {
            var line: [Int32] = []
            line.reserveCapacity(columns)
            let start = offset + row * columns * 4
            for col in 0 ..< columns {
                let base = start + col * 4
                let value = data.withUnsafeBytes {
                    $0.load(fromByteOffset: base, as: Int32.self)
                }
                line.append(value)
            }
            matrix.append(line)
        }
        return NumpyInt32Matrix(matrix: matrix)
    }

    private let matrix: [[Int32]]
    func row(_ index: Int) -> [Int32] { matrix[index] }
}