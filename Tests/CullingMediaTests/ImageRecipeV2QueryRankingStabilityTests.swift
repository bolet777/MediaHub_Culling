import CoreGraphics
import CullingCore
import CullingMedia
import CullingTestSupport
import Foundation
import XCTest

/// T018 : stabilité du classement sous rotation EXIF (sans modèle Core ML).
final class ImageRecipeV2QueryRankingStabilityTests: XCTestCase {
    private let preprocessor = MSigLIPImagePreprocessorV2()

    func testRankingScoreStableAcrossEXIFOrientationsWithoutModel() throws {
        let upright = try pattern(width: 240, height: 160)
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        var tensors: [[Float]] = []
        for tag in [1, 3, 6, 8] {
            let stored = tag == 1 ? upright : try ViewerFixtures.storedImage(for: upright, orientation: tag)
            let url = root.appendingPathComponent("o\(tag).png")
            try ViewerFixtures.write(stored, to: url, type: "public.png", orientation: tag, quality: 1)
            tensors.append(try preprocessor.pixelValuesNCHW(fileURL: url))
        }

        let query = tensors[0]
        let scores = tensors.map { cosine(query, $0) }
        for score in scores.dropFirst() {
            XCTAssertGreaterThanOrEqual(score, 0.995)
            XCTAssertEqual(score, scores[0], accuracy: 0.005)
        }

        var corpus = tensors
        corpus.append(try preprocessor.pixelValuesNCHW(fileURL: makeDistractor(root: root)))
        let baselineRank = rankedIndices(vectors: corpus, query: query)
        for tensor in tensors.dropFirst() {
            let rotatedRank = rankedIndices(vectors: corpus, query: tensor)
            XCTAssertEqual(rotatedRank.prefix(4), baselineRank.prefix(4))
        }
    }

    private func makeDistractor(root: URL) throws -> URL {
        let other = try pattern(width: 200, height: 140)
        let url = root.appendingPathComponent("other.png")
        try ViewerFixtures.write(other, to: url, type: "public.png", orientation: 1, quality: 1)
        return url
    }

    private func pattern(width: Int, height: Int) throws -> CGImage {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw MSigLIPPreprocessorError.graphicsContext }
        ctx.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.8, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0.95, green: 0.2, blue: 0.1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width / 5, height: height / 3))
        guard let image = ctx.makeImage() else { throw MSigLIPPreprocessorError.sourceImage }
        return image
    }

    private func rankedIndices(vectors: [[Float]], query: [Float]) -> [Int] {
        let scored = vectors.enumerated().map { index, vector in
            (index, cosine(query, vector))
        }
        return scored.sorted { $0.1 > $1.1 }.map(\.0)
    }

    private func cosine(_ a: [Float], _ b: [Float]) -> Double {
        var dot = 0.0, na = 0.0, nb = 0.0
        for i in 0..<min(a.count, b.count) {
            let x = Double(a[i]), y = Double(b[i])
            dot += x * y
            na += x * x
            nb += y * y
        }
        return dot / (sqrt(na) * sqrt(nb))
    }

    private func makeRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("image-recipe-v2-rank-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}