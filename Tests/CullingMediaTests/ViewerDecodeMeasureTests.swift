import CoreGraphics
import CullingMedia
import CullingTestSupport
import Darwin
import ImageIO
import XCTest

/// Slice 009, T004 : **mesure et décision**, **sur demande seulement** (`CULLING_VIEWER_MEASURE=1`). Aucune assertion
/// de temps : les chiffres sont **imprimés** et consignés à la main dans `research.md`, section 4. Images
/// synthétiques écrites dans un dossier temporaire ; aucune image réelle.
///
///     CULLING_VIEWER_MEASURE=1 swift test --filter ViewerDecodeMeasureTests
///
/// Ce que cette mesure dit : le comportement d'ImageIO **sur cette machine** (mémoire, temps) pour des images
/// synthétiques compressibles. Elle ne dit rien des vraies photos (bruit, profils de couleur) ni d'une machine moins
/// dotée en mémoire.
final class ViewerDecodeMeasureTests: XCTestCase {
    private var library: TemporaryLibrary!

    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["CULLING_VIEWER_MEASURE"] != nil else {
            throw XCTSkip("CULLING_VIEWER_MEASURE n'est pas défini : aucune mesure.")
        }
        library = try TemporaryLibrary(prefix: "culling-viewer-measure")
    }

    override func tearDown() {
        library?.remove()
    }

    private static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }

    private static func peakMB() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_maxrss) / 1_048_576
    }

    /// Échantillonne l'empreinte du processus toutes les 2 ms pendant un décodage et garde la crête.
    private final class PeakSampler: @unchecked Sendable {
        private let lock = NSLock()
        private var peak = 0.0
        private var running = false

        func start() {
            lock.lock(); running = true; peak = ViewerDecodeMeasureTests.footprintMB(); lock.unlock()
            Thread.detachNewThread { [self] in
                while true {
                    lock.lock()
                    let keepGoing = running
                    if keepGoing { peak = max(peak, ViewerDecodeMeasureTests.footprintMB()) }
                    lock.unlock()
                    if !keepGoing { return }
                    Thread.sleep(forTimeInterval: 0.002)
                }
            }
        }

        func stop() -> Double {
            lock.lock(); running = false; let result = max(peak, ViewerDecodeMeasureTests.footprintMB()); lock.unlock()
            return result
        }
    }

    private func gradient(width: Int, height: Int, bits: Int) throws -> CGImage {
        let bitmapInfo: UInt32 = bits == 16
            ? CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
            : CGImageAlphaInfo.noneSkipLast.rawValue
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: bits, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmapInfo
        ))
        let colors = [CGColor(red: 0.1, green: 0.3, blue: 0.8, alpha: 1), CGColor(red: 0.9, green: 0.6, blue: 0.2, alpha: 1)] as CFArray
        let g = try XCTUnwrap(CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]))
        context.drawLinearGradient(g, start: .zero, end: CGPoint(x: width, y: height), options: [])
        return try XCTUnwrap(context.makeImage())
    }

    /// (1) `maxPixel` = grand côté donne-t-il l'image entière, orientée, pour chaque format ?
    func testMeasure1_MaxPixelEqualToTheLongSideGivesTheWholeOrientedImage() throws {
        print("MESURE 1 : maxPixel = grand côté de l'image orientée")
        let cases: [(String, String, Int?)] = [
            ("jpeg", "public.jpeg", 1), ("jpeg-o6", "public.jpeg", 6), ("png", "public.png", nil),
            ("tiff", "public.tiff", nil), ("heic", "public.heic", nil), ("gif", "com.compuserve.gif", nil),
        ]
        for (name, type, orientation) in cases {
            let source = orientation != nil && orientation! > 4
                ? try ViewerFixtures.storedImage(for: ViewerFixtures.makeScene(width: 2000, height: 1500), orientation: orientation!)
                : try ViewerFixtures.makeScene(width: 2000, height: 1500)
            let url = library.url("m-\(name)")
            do { try ViewerFixtures.write(source, to: url, type: type, orientation: orientation) }
            catch { print("  \(name) : encodeur indisponible, sauté"); continue }
            let header = try ImageDecoder.header(of: url)
            let longSide = max(header.orientedWidth, header.orientedHeight)
            let image = try ImageDecoder.thumbnail(of: url, maxPixel: longSide)
            let more = try ImageDecoder.thumbnail(of: url, maxPixel: longSide * 2)
            print("  \(name) : en-tête orienté \(header.orientedWidth)×\(header.orientedHeight), décodé à maxPixel=\(longSide) : \(image.width)×\(image.height), à maxPixel=\(longSide * 2) : \(more.width)×\(more.height)")
            XCTAssertEqual(image.width, header.orientedWidth, name)
            XCTAssertEqual(image.height, header.orientedHeight, name)
        }
        let webp = library.url("m.webp")
        try library.addImage("m.webp", format: .webp)
        let w = try ImageDecoder.thumbnail(of: webp, maxPixel: 1)
        print("  webp (1×1) : décodé \(w.width)×\(w.height)")
    }

    /// (2) Temps et mémoire d'un décodage de 24, 48 et 100 millions de pixels, en 8 et 16 bits.
    func testMeasure2_DecodeTimeAndMemoryAtTwentyFourFortyEightAndOneHundredMegapixels() throws {
        print("MESURE 2 : décodage pleine résolution (empreinte mémoire du processus, Mo ; crête cumulée du processus)")
        let sizes: [(String, Int, Int, Int, String)] = [
            ("24 Mpx 8 bits JPEG", 6000, 4000, 8, "public.jpeg"),
            ("24 Mpx 8 bits PNG", 6000, 4000, 8, "public.png"),
            ("24 Mpx 16 bits PNG", 6000, 4000, 16, "public.png"),
            ("48 Mpx 8 bits JPEG", 8000, 6000, 8, "public.jpeg"),
            ("48 Mpx 16 bits PNG", 8000, 6000, 16, "public.png"),
            ("100 Mpx 8 bits JPEG", 12500, 8000, 8, "public.jpeg"),
            ("100 Mpx 8 bits PNG", 12500, 8000, 8, "public.png"),
        ]
        for (index, (label, w, h, bits, type)) in sizes.enumerated() {
            let url = library.url("big-\(index)")
            try autoreleasepool { try ViewerFixtures.write(gradient(width: w, height: h, bits: bits), to: url, type: type, quality: 0.8) }
            let fileMB = Double((try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0) / 1_048_576
            let header = try ImageDecoder.header(of: url)
            Thread.sleep(forTimeInterval: 0.3)
            let baseline = Self.footprintMB()
            let sampler = PeakSampler()
            sampler.start()
            let start = Date()
            var held: LoadedImage? = try ImageDecoder.thumbnail(of: url, maxPixel: max(header.orientedWidth, header.orientedHeight))
            let seconds = Date().timeIntervalSince(start)
            let duringDecodePeak = sampler.stop()
            let held1 = Self.footprintMB()
            let decodedMB = Double(held!.cgImage.bytesPerRow * held!.cgImage.height) / 1_048_576
            print(String(format: "  %@ : fichier %.1f Mo, en-tête %d×%d profondeur %d (poids %d), décodage %.2f s, image décodée %.0f Mo (%d bits par pixel), crête d'empreinte pendant le décodage +%.0f Mo, empreinte image tenue +%.0f Mo (de %.0f à %.0f)",
                         label, fileMB, header.orientedWidth, header.orientedHeight, header.bitDepth, header.weightedPixels, seconds, decodedMB, held!.cgImage.bitsPerPixel, duringDecodePeak - baseline, held1 - baseline, baseline, held1))
            held = nil
            // L'image ajustée de la même photo : temps et mémoire.
            let zone = ViewerZone(width: 1280, height: 800, scale: 2)
            let maxPixel = ViewerGeometry.fitDecodeMaxPixel(imageWidth: header.orientedWidth, imageHeight: header.orientedHeight, zone: zone)
            let fitStart = Date()
            let fit = try ImageDecoder.thumbnail(of: url, maxPixel: maxPixel)
            print(String(format: "    ajustée (maxPixel %d) : %.2f s, %d×%d, empreinte après libération de la pleine résolution %.0f Mo", maxPixel, Date().timeIntervalSince(fitStart), fit.width, fit.height, Self.footprintMB()))
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// (3) Coût d'une pleine résolution demandée juste après l'annulation d'un gros décodage (ImageIO non interruptible).
    func testMeasure3_AFullResolutionRequestedRightAfterTheCancellationOfABigDecode() async throws {
        print("MESURE 3 : annulation d'un gros décodage puis nouvelle demande")
        let big = library.url("big"), small = library.url("small")
        try autoreleasepool { try ViewerFixtures.write(gradient(width: 12500, height: 8000, bits: 8), to: big, type: "public.png") }
        try ViewerFixtures.write(ViewerFixtures.makeScene(width: 3000, height: 2000), to: small, type: "public.jpeg")
        let loader = ViewerImageLoader()

        let aloneStart = Date()
        _ = try await loader.full(fileURL: small)
        let alone = Date().timeIntervalSince(aloneStart)

        let bigStart = Date()
        let bigTask = Task { try await loader.full(fileURL: big) }
        try await Task.sleep(nanoseconds: 100_000_000)
        bigTask.cancel()
        let smallStart = Date()
        let smallTask = Task { try await loader.full(fileURL: small) }
        let smallResult = try await smallTask.value
        let afterCancel = Date().timeIntervalSince(smallStart)
        _ = try? await bigTask.value
        let bigDuration = Date().timeIntervalSince(bigStart)
        print(String(format: "  petite image (6 Mpx) seule : %.2f s ; demandée 0,1 s après le début d'un décodage de 100 Mpx annulé : %.2f s (le gros décodage a duré en tout %.2f s) ; %d×%d",
                     alone, afterCancel, bigDuration, smallResult.image.width, smallResult.image.height))
    }
}
