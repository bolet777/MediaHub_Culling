import CullingCore
import CullingMedia
import XCTest

final class SemanticTextEncodingTests: XCTestCase {
    func testMockEncoderProducesUnitVector() async throws {
        let encoder = MockSemanticTextEncoder()
        let ids = Array(repeating: Int32(2), count: 64)
        let vector = try await encoder.encode(ids: ids)
        XCTAssertEqual(vector.count, 768)
        XCTAssertNoThrow(try SemanticTextVectorValidation.validate(vector, dimension: 768))
    }

    func testInvalidOutputRejected() {
        XCTAssertThrowsError(try SemanticTextVectorValidation.validate([0, 1, 2], dimension: 768)) { error in
            XCTAssertEqual(error as? SemanticTextEncodingError, .dimensionMismatch(expected: 768, actual: 3))
        }
        let flat = [Float](repeating: 0, count: 768)
        XCTAssertThrowsError(try SemanticTextVectorValidation.validate(flat, dimension: 768)) { error in
            XCTAssertEqual(error as? SemanticTextEncodingError, .invalidOutput)
        }
    }
}