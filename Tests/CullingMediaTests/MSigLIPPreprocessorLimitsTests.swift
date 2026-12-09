import CullingMedia
import XCTest

final class MSigLIPPreprocessorLimitsTests: XCTestCase {
    func testRejectsOversizedDimensionsBeforeDecode() {
        XCTAssertThrowsError(
            try MSigLIPImagePreprocessor.validateControlledDecodeSize(
                width: MSigLIPImagePreprocessor.maxDecodeDimension + 1,
                height: 4
            )
        ) { error in
            XCTAssertEqual(error as? MSigLIPPreprocessorError, .resourceLimitExceeded)
        }
        XCTAssertThrowsError(
            try MSigLIPImagePreprocessor.validateControlledDecodeSize(width: 8_192, height: 8_192)
        ) { error in
            XCTAssertEqual(error as? MSigLIPPreprocessorError, .resourceLimitExceeded)
        }
    }

    func testAcceptsBoundaryDecodeSize() throws {
        try MSigLIPImagePreprocessor.validateControlledDecodeSize(width: 256, height: 256)
        let side = Int(Double(MSigLIPImagePreprocessor.maxDecodePixels).squareRoot().rounded(.down))
        try MSigLIPImagePreprocessor.validateControlledDecodeSize(width: side, height: side)
    }
}