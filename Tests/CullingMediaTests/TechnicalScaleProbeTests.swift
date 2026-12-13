import CoreGraphics
@testable import CullingMedia
import CullingTestSupport
import Darwin
import ImageIO
import XCTest

/// Mesure ciblée, avant l'intégration : décodage réduit et calcul sur des JPEG et PNG
/// de 24 et 48 Mpx. Le décodage complet est refusé par le plafond déjà en place.
/// Les nombres sont imprimés ; ce test ne fixe pas un seuil de coût produit.
final class TechnicalScaleProbeTests: XCTestCase {
    private var library: TemporaryLibrary!

    override func setUpWithError() throws {
        try CullingMeasureTestsGate.skipUnlessFullProfileOrMeasureOptIn()
        library = try TemporaryLibrary()
    }

    override func tearDown() {
        library.remove()
    }

    func testReducedDecodeOfPhotographicSizesSeparatesDecodeFromCalculation() throws {
        let cases: [(label: String, width: Int, height: Int, type: String, name: String)] = [
            ("24mp-jpeg", 6_000, 4_000, "public.jpeg", "demi-24.jpg"),
            ("24mp-png", 6_000, 4_000, "public.png", "demi-24.png"),
            ("48mp-jpeg", 8_000, 6_000, "public.jpeg", "demi-48.jpg"),
            ("48mp-png", 8_000, 6_000, "public.png", "demi-48.png"),
        ]
        for item in cases {
            let url = library.url(item.name)
            try writeHalf(width: item.width, height: item.height, to: url, type: item.type)
            let before = footprint()
            let headerStarted = Date()
            let header = try ImageDecoder.header(of: url)
            let headerSeconds = Date().timeIntervalSince(headerStarted)
            XCTAssertEqual(header.pixelWidth, item.width)
            XCTAssertEqual(header.pixelHeight, item.height)
            XCTAssertGreaterThan(header.weightedPixels, TechnicalReading.pixelLimit)
            XCTAssertLessThanOrEqual(header.weightedPixels, ViewerImageLoader.defaultPixelLimit)

            let refusedAt = Date()
            let readingFromFile = try TechnicalReading.measure(file: url)
            let fileSeconds = Date().timeIntervalSince(refusedAt)
            let afterRefuse = footprint()
            XCTAssertEqual(readingFromFile.parameterID, TechnicalReading.reducedParameterID)
            XCTAssertLessThanOrEqual(max(readingFromFile.analyzedWidth, readingFromFile.analyzedHeight), TechnicalReading.longEdge)
            XCTAssertEqual(readingFromFile.meanLuminance, 0.5, accuracy: 0.05)
            _ = fileSeconds

            let decodedAt = Date()
            let thumbnail = try ImageDecoder.thumbnail(of: url, maxPixel: TechnicalReading.longEdge)
            let decodeSeconds = Date().timeIntervalSince(decodedAt)
            let afterDecode = footprint()
            XCTAssertLessThanOrEqual(max(thumbnail.width, thumbnail.height), TechnicalReading.longEdge)
            XCTAssertGreaterThan(thumbnail.width, 0)
            XCTAssertGreaterThan(thumbnail.height, 0)

            let calculatedAt = Date()
            let bitmap = try XCTUnwrap(TechnicalReading.rgbBitmap(from: thumbnail.cgImage))
            let reading = TechnicalReading.measure(rgb: bitmap.rgb, width: bitmap.width, height: bitmap.height)
            let calculateSeconds = Date().timeIntervalSince(calculatedAt)
            let afterCalculate = footprint()
            XCTAssertLessThanOrEqual(max(reading.analyzedWidth, reading.analyzedHeight), TechnicalReading.longEdge)
            XCTAssertEqual(reading.formulaID, TechnicalReading.formulaID)
            XCTAssertEqual(reading.parameterID, TechnicalReading.parameterID)

            let fileSize = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0
            print(String(
                format: "SCALE %@ fichier=%d en-tête=%.4f s lecture=%.4f s décodage=%.4f s calcul=%.4f s analysé=%dx%d variance=%.3f luminance=%.6f empreinte %llu → lecture %llu → décodage %llu → calcul %llu",
                item.label, fileSize, headerSeconds, fileSeconds, decodeSeconds, calculateSeconds,
                reading.analyzedWidth, reading.analyzedHeight,
                reading.laplacianVariance ?? -1, reading.meanLuminance,
                before, afterRefuse, afterDecode, afterCalculate
            ))
            XCTAssertLessThan(decodeSeconds, 2, "le décodage réduit reste court pour \(item.label)")
            let decodeGrowth = afterDecode > before ? afterDecode - before : 0
            XCTAssertLessThan(decodeGrowth, 80_000_000, "le décodage réduit ne garde pas l'image entière de \(item.label)")
        }
    }

    func testImageIOThumbnailDivergesFromTheAreaFormulaOnAFinePattern() throws {
        let width = 3_200
        let height = 1_800
        let url = library.url("fines.jpg")
        try writeStripes(width: width, height: height, to: url, type: "public.jpeg")
        let turned = try TechnicalReading.orientedRGB(of: url)
        let area = TechnicalReading.measure(rgb: turned.rgb, width: turned.width, height: turned.height)
        let reduced = try TechnicalReading.measure(file: url)
        print(String(
            format: "COMPARE area %dx%d variance=%.3f luminance=%.6f | imageio %dx%d variance=%.3f luminance=%.6f",
            area.analyzedWidth, area.analyzedHeight, area.laplacianVariance ?? -1, area.meanLuminance,
            reduced.analyzedWidth, reduced.analyzedHeight, reduced.laplacianVariance ?? -1, reduced.meanLuminance
        ))
        XCTAssertEqual(area.parameterID, TechnicalReading.parameterID)
        XCTAssertEqual(reduced.parameterID, TechnicalReading.reducedParameterID)
        XCTAssertTrue(area.resized)
        XCTAssertTrue(reduced.resized)
        XCTAssertLessThanOrEqual(max(reduced.analyzedWidth, reduced.analyzedHeight), TechnicalReading.longEdge)
    }

    private func writeHalf(width: Int, height: Int, to url: URL, type: String) throws {
        try write(width: width, height: height, to: url, type: type) { x, y in
            y < height / 2 ? 0 : 255
        }
    }

    private func writeStripes(width: Int, height: Int, to url: URL, type: String) throws {
        try write(width: width, height: height, to: url, type: type) { x, _ in
            x.isMultiple(of: 2) ? 255 : 0
        }
    }

    private func write(
        width: Int, height: Int, to url: URL, type: String, shade: (Int, Int) -> UInt8
    ) throws {
        let bytesPerRow = width * 4
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: height * bytesPerRow, alignment: 16)
        defer { buffer.deallocate() }
        let pixels = buffer.bindMemory(to: UInt8.self, capacity: height * bytesPerRow)
        for y in 0..<height {
            let row = y * bytesPerRow
            for x in 0..<width {
                let value = shade(x, y)
                let index = row + x * 4
                pixels[index] = value
                pixels[index + 1] = value
                pixels[index + 2] = value
                pixels[index + 3] = 255
            }
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: buffer, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, type as CFString, 1, nil)
        else {
            XCTFail("image non écrite")
            return
        }
        CGImageDestinationAddImage(destination, image, nil)
        if !CGImageDestinationFinalize(destination) { XCTFail("écriture \(url.lastPathComponent)") }
    }

    private func footprint() -> UInt64 {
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
