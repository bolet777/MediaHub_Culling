import XCTest
@testable import CullingMedia

final class MSigLIPTokenizerEngineTests: XCTestCase {
    private func syntheticEngine() -> MSigLIPUnigramEngine {
        MSigLIPUnigramEngine(
            vocab: [
                .init(token: "▁a", score: -1),
                .init(token: "▁b", score: -1.5),
                .init(token: "▁c", score: -2),
                .init(token: "▁ab", score: -0.5),
                .init(token: "<unk>", score: -5),
            ],
            unkId: 4
        )
    }

    func testViterbiPrefersHigherScoreMultiPiecePath() {
        let engine = syntheticEngine()
        let ids = engine.tokenizeUnigram(text: "▁ab")
        XCTAssertEqual(ids, [3], "▁ab doit battre ▁a + ▁b")
    }

    func testUnknownScalarMapsToUnk() {
        let engine = syntheticEngine()
        XCTAssertEqual(engine.tokenIds(forPieces: ["▁q"]), [4])
    }

    func testPadTruncateAlwaysLength64() {
        let padded = MSigLIPTokenizer.padTruncateFill(ids: [10, 11, 12], eosID: 1, maxLength: 64)
        XCTAssertEqual(padded.count, 64)
        XCTAssertEqual(padded.last, 1)
        XCTAssertEqual(padded.prefix(3), [10, 11, 12])
    }

    func testTruncationPreservesEosAtLastPosition() {
        let long = Array(2 ..< 70) + [1]
        let out = MSigLIPTokenizer.padTruncateFill(ids: long, eosID: 1, maxLength: 64)
        XCTAssertEqual(out.count, 64)
        XCTAssertEqual(out.last, 1)
        XCTAssertEqual(out.dropLast().count, 63)
    }

    func testEmptyContentAfterPunctuationOnlyIsDetectedByEncodeStub() {
        let eos = 1
        let onlyPunctuation = MSigLIPTokenizer.padTruncateFill(ids: [eos], eosID: eos, maxLength: 64)
        XCTAssertTrue(onlyPunctuation.allSatisfy { $0 == eos })
    }

    func testEightyWordTruncationFlag() {
        let body = Array(repeating: 42, count: 80)
        let withEos = body + [1]
        XCTAssertTrue(withEos.count > MSigLIPTokenizer.maxTokenLength)
        let truncated = MSigLIPTokenizer.padTruncateFill(ids: withEos, eosID: 1, maxLength: 64)
        XCTAssertEqual(truncated.count, 64)
        XCTAssertEqual(truncated.last, 1)
    }

    func testRemovePunctuationGapsStripsSlashAndChevrons() {
        let cleaned = MSigLIPTokenizer.removePunctuationGapsMissingFromTokenizerJSON("a/b<c>d")
        XCTAssertEqual(cleaned, "abcd")
    }

    func testMetaspacePrependsAndSplits() {
        let engine = syntheticEngine()
        let pieces = engine.metaspacePieces(from: "a b").filter { $0 != "▁" }
        XCTAssertEqual(pieces, ["▁a", "▁b"])
        XCTAssertEqual(engine.metaspacePieces(from: ""), [])
    }
}