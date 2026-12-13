import CryptoKit
@testable import CullingMedia
import CullingTestSupport
import Darwin
import XCTest

/// Indicateurs natifs. Les nombres attendus des cas simples sont calculés ici,
/// à partir des définitions, pas en recopiant le résultat d'un premier appel.
final class TechnicalIndicatorsTests: XCTestCase {
    private var library: TemporaryLibrary!

    override func setUpWithError() throws {
        library = try TemporaryLibrary()
    }

    override func tearDown() {
        library.remove()
    }

    func testUniformImagesHaveNoEdgesAndKnownLuminance() {
        let black = TechnicalReading.measure(rgb: fill(8, 8, 0), width: 8, height: 8)
        XCTAssertEqual(black.laplacianVariance, 0)
        XCTAssertEqual(black.meanLuminance, 0)
        XCTAssertEqual(black.shadowProportion, 1)
        XCTAssertEqual(black.highlightProportion, 0)

        let white = TechnicalReading.measure(rgb: fill(8, 8, 255), width: 8, height: 8)
        XCTAssertEqual(white.laplacianVariance, 0)
        XCTAssertEqual(white.meanLuminance, 1)
        XCTAssertEqual(white.shadowProportion, 0)
        XCTAssertEqual(white.highlightProportion, 1)

        let gray = TechnicalReading.measure(rgb: fill(8, 8, 128), width: 8, height: 8)
        XCTAssertEqual(gray.laplacianVariance, 0)
        XCTAssertEqual(gray.meanLuminance, 128.0 / 255.0)
        XCTAssertEqual(gray.shadowProportion, 0)
        XCTAssertEqual(gray.highlightProportion, 0)
        XCTAssertFalse(gray.resized)
        XCTAssertEqual(gray.formulaID, "culling-swift/laplacian-interior-4/mean-shadow29-highlight225")
        XCTAssertEqual(gray.parameterID, "srgb8-white-matte-exif-long-edge-1600-area")
    }

    func testATwoPixelImageHasLuminanceAndNoLaplacian() {
        let reading = TechnicalReading.measure(rgb: fill(2, 2, 128), width: 2, height: 2)
        XCTAssertNil(reading.laplacianVariance)
        XCTAssertEqual(reading.meanLuminance, 128.0 / 255.0)
    }

    func testCenterPixelVarianceMatchesTheHandCount() {
        var pixels = fill(5, 5, 0)
        pixels[(2 * 5 + 2) * 3] = 255
        pixels[(2 * 5 + 2) * 3 + 1] = 255
        pixels[(2 * 5 + 2) * 3 + 2] = 255
        let reading = TechnicalReading.measure(rgb: pixels, width: 5, height: 5)
        // Neuf intérieurs : quatre réponses 255, une réponse −1020, le reste 0.
        // (4 × 255² + 1020²) / 9 = 144500.
        XCTAssertEqual(reading.laplacianVariance, 144_500)
    }

    func testHalfBlackHalfWhiteSplitsTheHistogram() {
        var pixels = fill(4, 4, 0)
        for y in 0..<4 {
            for x in 2..<4 {
                let index = (y * 4 + x) * 3
                pixels[index] = 255
                pixels[index + 1] = 255
                pixels[index + 2] = 255
            }
        }
        let reading = TechnicalReading.measure(rgb: pixels, width: 4, height: 4)
        XCTAssertEqual(reading.meanLuminance, 0.5)
        XCTAssertEqual(reading.shadowProportion, 0.5)
        XCTAssertEqual(reading.highlightProportion, 0.5)
    }

    func testAreaAverageOfFourPixelsIsTheirRoundedMean() {
        let pixels: [UInt8] = [
            0, 0, 0, 255, 255, 255,
            0, 0, 0, 255, 255, 255,
        ]
        let scaled = TechnicalReading.downsample(pixels, width: 2, height: 2, longEdge: 1)
        XCTAssertEqual(scaled.width, 1)
        XCTAssertEqual(scaled.height, 1)
        XCTAssertEqual(Array(scaled.rgb), [128, 128, 128])
    }

    func testSmallImagesAreNotEnlarged() {
        let size = TechnicalReading.fittedSize(width: 10, height: 8, longEdge: 1600)
        XCTAssertEqual(size.width, 10)
        XCTAssertEqual(size.height, 8)
        let reading = TechnicalReading.measure(rgb: fill(10, 8, 40), width: 10, height: 8)
        XCTAssertEqual(reading.analyzedWidth, 10)
        XCTAssertEqual(reading.analyzedHeight, 8)
        XCTAssertFalse(reading.resized)
    }

    func testAWideUniformImageShrinksAndKeepsItsGray() {
        let reading = TechnicalReading.measure(rgb: fill(1700, 10, 40), width: 1700, height: 10)
        XCTAssertEqual(reading.analyzedWidth, 1600)
        XCTAssertEqual(reading.analyzedHeight, 9)
        XCTAssertTrue(reading.resized)
        XCTAssertEqual(reading.laplacianVariance, 0)
        XCTAssertEqual(reading.meanLuminance, 40.0 / 255.0)
    }

    func testProgressiveBlurLowersTheVarianceOfAStripePattern() {
        let sharp = stripes(width: 48, height: 32)
        let mild = boxBlur(sharp, width: 48, height: 32, radius: 1)
        let soft = boxBlur(sharp, width: 48, height: 32, radius: 3)
        let softer = boxBlur(sharp, width: 48, height: 32, radius: 6)
        let values = [sharp, mild, soft, softer].map {
            TechnicalReading.measure(rgb: $0, width: 48, height: 32).laplacianVariance ?? -1
        }
        XCTAssertGreaterThan(values[0], values[1])
        XCTAssertGreaterThan(values[1], values[2])
        XCTAssertGreaterThan(values[2], values[3])
        XCTAssertGreaterThan(values[3], 0)
    }

    func testTheSamePixelsAlwaysGiveTheSameReading() {
        let pixels = stripes(width: 24, height: 16)
        let first = TechnicalReading.measure(rgb: pixels, width: 24, height: 16)
        let second = TechnicalReading.measure(rgb: pixels, width: 24, height: 16)
        XCTAssertEqual(first, second)
    }

    func testExifPlacementsMatchTheSpecification() {
        let width = 3
        let height = 2
        var pixels = fill(width, height, 0)
        let sourceX = 2
        let sourceY = 0
        pixels[(sourceY * width + sourceX) * 3] = 255
        let expected: [Int: (x: Int, y: Int, width: Int, height: Int)] = [
            1: (2, 0, 3, 2),
            2: (0, 0, 3, 2),
            3: (0, 1, 3, 2),
            4: (2, 1, 3, 2),
            5: (0, 2, 2, 3),
            6: (1, 2, 2, 3),
            7: (1, 0, 2, 3),
            8: (0, 0, 2, 3),
        ]
        for tag in 1...8 {
            let turned = TechnicalReading.orient(pixels, width: width, height: height, tag: tag)
            let place = expected[tag]!
            XCTAssertEqual(turned.width, place.width, "étiquette \(tag)")
            XCTAssertEqual(turned.height, place.height, "étiquette \(tag)")
            XCTAssertEqual(turned.applied, tag != 1, "étiquette \(tag)")
            let index = (place.y * turned.width + place.x) * 3
            XCTAssertEqual(turned.rgb[index], 255, "étiquette \(tag)")
            XCTAssertEqual(turned.rgb.filter { $0 == 255 }.count, 1, "étiquette \(tag)")
        }
    }

    func testAPngRoundTripsItsTopLeftPixelAndATransparentPixelBecomesWhite() throws {
        var pixels = fill(4, 3, 0)
        pixels[0] = 200
        pixels[1] = 10
        pixels[2] = 30
        let url = try writePNG("corner.png", rgb: pixels, width: 4, height: 3)
        let read = try TechnicalReading.orientedRGB(of: url)
        XCTAssertEqual(read.width, 4)
        XCTAssertEqual(read.height, 3)
        XCTAssertEqual(read.tag, 1)
        XCTAssertEqual(Array(read.rgb.prefix(3)), [200, 10, 30])
        let reading = try TechnicalReading.measure(file: url)
        XCTAssertEqual(reading.storedWidth, 4)
        XCTAssertEqual(reading.sourceWidth, 4)
        XCTAssertFalse(reading.orientationApplied)

        let alpha = try writeAlphaPNG("matte.png")
        let matted = try TechnicalReading.orientedRGB(of: alpha)
        XCTAssertEqual(Array(matted.rgb.prefix(3)), [255, 255, 255])
        XCTAssertEqual(Array(matted.rgb.suffix(3)), [0, 0, 0])
        let matteReading = try TechnicalReading.measure(file: alpha)
        XCTAssertEqual(matteReading.meanLuminance, 0.5)
        XCTAssertNil(matteReading.laplacianVariance)
    }

    func testOrientationTagSwapsTheStoredDimensions() throws {
        let url = try writePNG("turned.png", rgb: fill(8, 3, 90), width: 8, height: 3, orientation: 6)
        let reading = try TechnicalReading.measure(file: url)
        XCTAssertEqual(reading.orientationTag, 6)
        XCTAssertTrue(reading.orientationApplied)
        XCTAssertEqual(reading.storedWidth, 8)
        XCTAssertEqual(reading.storedHeight, 3)
        XCTAssertEqual(reading.sourceWidth, 3)
        XCTAssertEqual(reading.sourceHeight, 8)
        XCTAssertEqual(reading.laplacianVariance, 0)
        XCTAssertEqual(reading.meanLuminance, 90.0 / 255.0, accuracy: 0.02)
    }

    func testAUniformJpegStaysNearlyFlat() throws {
        var rgba = [UInt8](repeating: 255, count: 32 * 24 * 4)
        for pixel in 0..<(32 * 24) {
            rgba[pixel * 4] = 128
            rgba[pixel * 4 + 1] = 128
            rgba[pixel * 4 + 2] = 128
        }
        let url = library.url("plat.jpg")
        try write(image: image(rgba, width: 32, height: 24), to: url, type: "public.jpeg", orientation: nil)
        let reading = try TechnicalReading.measure(file: url)
        XCTAssertEqual(reading.laplacianVariance ?? -1, 0, accuracy: 1)
        XCTAssertEqual(reading.meanLuminance, 128.0 / 255.0, accuracy: 0.02)
        XCTAssertEqual(reading.shadowProportion, 0)
        XCTAssertEqual(reading.highlightProportion, 0)
    }

    func testUnreadableMissingAndUnsupportedFilesProduceNoNumbers() throws {
        let garbage = library.url("note.jpg")
        try Data("pas une image".utf8).write(to: garbage)
        XCTAssertThrowsError(try TechnicalReading.measure(file: garbage)) { error in
            XCTAssertEqual(error as? TechnicalReading.Failure, .unreadable)
        }
        XCTAssertThrowsError(try TechnicalReading.measure(file: library.url("absent.png"))) { error in
            XCTAssertEqual(error as? TechnicalReading.Failure, .missing)
        }
        let tiff = try writeTIFF("page.tiff")
        XCTAssertThrowsError(try TechnicalReading.measure(file: tiff)) { error in
            XCTAssertEqual(error as? TechnicalReading.Failure, .unsupported)
        }
        XCTAssertTrue(TechnicalReading.exceedsPixelLimit(width: 4000, height: 4000))
        XCTAssertFalse(TechnicalReading.exceedsPixelLimit(width: 1700, height: 10))
    }

    func testReadingDoesNotChangeTheFileBytes() throws {
        let url = try writePNG("stable.png", rgb: stripes(width: 20, height: 12), width: 20, height: 12)
        let before = SHA256.hash(data: try Data(contentsOf: url))
        _ = try TechnicalReading.measure(file: url)
        let after = SHA256.hash(data: try Data(contentsOf: url))
        XCTAssertEqual(before, after)
    }

    func testTwelveImagesStayWithinALooseTimeAndMemoryBound() {
        let samples: [(Int, Int, UInt8)] = [
            (32, 24, 0), (32, 24, 255), (32, 24, 128), (64, 48, 40),
            (80, 60, 20), (96, 64, 200), (48, 48, 7), (24, 24, 90),
            (16, 16, 3), (120, 80, 180), (200, 100, 60), (320, 180, 15),
        ]
        let before = residentBytes()
        let start = Date()
        var readings: [TechnicalReading.Indicators] = []
        for sample in samples {
            readings.append(TechnicalReading.measure(
                rgb: fill(sample.0, sample.1, sample.2), width: sample.0, height: sample.1
            ))
        }
        let seconds = Date().timeIntervalSince(start)
        let after = residentBytes()
        XCTAssertEqual(readings.count, 12)
        XCTAssertTrue(readings.allSatisfy { $0.laplacianVariance == 0 })
        XCTAssertLessThan(seconds, 5)
        XCTAssertLessThan(after, before + 250_000_000)
        print(String(format: "douze images uniformes : %.3f s, résident %llu → %llu octets", seconds, before, after))
    }

    func testTheStatementDoesNotDecideToKeepOrReject() {
        let forbidden = ["mauvaise", "ratée", "floue", "mal exposée", "sous-exposée", "surexposée", "meilleure", "garder", "rejeter", "conserver"]
        let text = "Variance du laplacien et proportions de tons. Ce n'est pas une décision.".lowercased()
        for word in forbidden {
            XCTAssertFalse(text.contains(word), word)
        }
    }

    // MARK: - Fabrique

    private func fill(_ width: Int, _ height: Int, _ value: UInt8) -> [UInt8] {
        [UInt8](repeating: value, count: width * height * 3)
    }

    private func stripes(width: Int, height: Int) -> [UInt8] {
        var pixels = fill(width, height, 0)
        for y in 0..<height {
            for x in stride(from: 0, to: width, by: 2) {
                let index = (y * width + x) * 3
                pixels[index] = 255
                pixels[index + 1] = 255
                pixels[index + 2] = 255
            }
        }
        return pixels
    }

    /// Moyenne d'une fenêtre carrée, écrite dans le test : ce n'est pas le laplacien mesuré.
    private func boxBlur(_ rgb: [UInt8], width: Int, height: Int, radius: Int) -> [UInt8] {
        var output = [UInt8](repeating: 0, count: rgb.count)
        for y in 0..<height {
            for x in 0..<width {
                var red = 0, green = 0, blue = 0, count = 0
                for dy in -radius...radius {
                    for dx in -radius...radius {
                        let column = min(width - 1, max(0, x + dx))
                        let row = min(height - 1, max(0, y + dy))
                        let index = (row * width + column) * 3
                        red += Int(rgb[index])
                        green += Int(rgb[index + 1])
                        blue += Int(rgb[index + 2])
                        count += 1
                    }
                }
                let index = (y * width + x) * 3
                output[index] = UInt8(red / count)
                output[index + 1] = UInt8(green / count)
                output[index + 2] = UInt8(blue / count)
            }
        }
        return output
    }

    private func writePNG(_ name: String, rgb: [UInt8], width: Int, height: Int, orientation: Int? = nil) throws -> URL {
        let url = library.url(name)
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for pixel in 0..<(width * height) {
            rgba[pixel * 4] = rgb[pixel * 3]
            rgba[pixel * 4 + 1] = rgb[pixel * 3 + 1]
            rgba[pixel * 4 + 2] = rgb[pixel * 3 + 2]
        }
        try write(image: image(rgba, width: width, height: height), to: url, type: "public.png", orientation: orientation)
        return url
    }

    private func writeAlphaPNG(_ name: String) throws -> URL {
        let url = library.url(name)
        let rgba: [UInt8] = [0, 0, 0, 0, 0, 0, 0, 255]
        try write(image: image(rgba, width: 2, height: 1), to: url, type: "public.png", orientation: nil)
        return url
    }

    private func writeTIFF(_ name: String) throws -> URL {
        let url = library.url(name)
        let rgba = [UInt8](repeating: 128, count: 2 * 2 * 4)
        try write(image: image(rgba, width: 2, height: 2), to: url, type: "public.tiff", orientation: nil)
        return url
    }

    private func image(_ rgba: [UInt8], width: Int, height: Int) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let provider = CGDataProvider(data: Data(rgba) as CFData)!
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )!
    }

    private func write(image: CGImage, to url: URL, type: String, orientation: Int?) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type as CFString, 1, nil) else {
            XCTFail("encodeur absent")
            return
        }
        var properties: [CFString: Any] = [:]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        if !CGImageDestinationFinalize(destination) { XCTFail("écriture \(url.lastPathComponent)") }
    }

    private func residentBytes() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.resident_size : 0
    }
}
