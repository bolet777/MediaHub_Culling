import CullingCore
import CullingMedia
import XCTest

final class SemanticTextSelfCheckTests: XCTestCase {
    func testSelfCheckPassesWithMatchingMock() async throws {
        let encoder = MockSemanticTextEncoder()
        let vector = try await encoder.encode(ids: Array(repeating: 1, count: 64))
        let entry = SemanticTextBundleManifest.SelfCheckEntry(
            text: "ping",
            expectedEmbedding: vector.map(Double.init),
            minCosine: 0.99
        )
        try await SemanticTextSelfCheck.run(entries: [entry], dimension: 768) { _ in vector }
    }

    func testDistantVectorRefused() async throws {
        let good = try await MockSemanticTextEncoder().encode(ids: Array(repeating: 2, count: 64))
        let bad = good.map { -$0 }
        let entry = SemanticTextBundleManifest.SelfCheckEntry(
            text: "fail",
            expectedEmbedding: good.map(Double.init),
            minCosine: 0.99
        )
        do {
            try await SemanticTextSelfCheck.run(entries: [entry], dimension: 768) { _ in bad }
            XCTFail("expected failure")
        } catch {
            XCTAssertTrue(error is SemanticTextSelfCheckError)
        }
    }

    func testZeroVectorRefused() async {
        let entry = SemanticTextBundleManifest.SelfCheckEntry(
            text: "zero",
            expectedEmbedding: Array(repeating: 0.0, count: 768),
            minCosine: 0.99
        )
        do {
            try await SemanticTextSelfCheck.run(entries: [entry], dimension: 768) { _ in
                Array(repeating: Float(0), count: 768)
            }
            XCTFail("expected failure")
        } catch {
            XCTAssertTrue(error is SemanticTextSelfCheckError || error is SemanticTextEncodingError)
        }
    }
}