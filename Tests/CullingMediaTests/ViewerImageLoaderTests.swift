import CoreGraphics
import CullingMedia
import CullingTestSupport
import ImageIO
import XCTest

/// Compteurs d'un décodeur de test : décodages commencés, simultanés, et leur maximum.
final class DecodeLog: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var started = 0
    private(set) var running = 0
    private(set) var maxRunning = 0
    private(set) var requestedPixels: [Int] = []
    private(set) var decodedURLs: [URL] = []

    func begin(_ url: URL, _ maxPixel: Int) {
        lock.lock(); defer { lock.unlock() }
        started += 1; running += 1; maxRunning = max(maxRunning, running)
        requestedPixels.append(maxPixel)
        decodedURLs.append(url)
    }

    func end() {
        lock.lock(); defer { lock.unlock() }
        running -= 1
    }
}

/// Slice 009, T008 : `ViewerImageLoader` et la lecture d'en-tête sur des fixtures synthétiques : dimensions et
/// orientation lues **sans décoder**, huit orientations, aperçu embarqué jamais utilisé, formats, plafond **avant**
/// décodage, poids des 16 bits, échecs, annulation, **une seule** pleine résolution à la fois, aucun fichier créé.
final class ViewerImageLoaderTests: XCTestCase {
    private var library: TemporaryLibrary!
    private let zone = ViewerZone(width: 1000, height: 700, scale: 2)

    override func setUpWithError() throws {
        library = try TemporaryLibrary(prefix: "culling-viewer-loader")
    }

    override func tearDown() {
        library.remove()
    }

    private func loggingDecoders(_ log: DecodeLog, delay: TimeInterval = 0) -> ViewerDecoders {
        ViewerDecoders(
            header: { try ImageDecoder.header(of: $0) },
            decode: { url, maxPixel in
                log.begin(url, maxPixel)
                defer { log.end() }
                if delay > 0 { Thread.sleep(forTimeInterval: delay) }
                return try ImageDecoder.thumbnail(of: url, maxPixel: maxPixel)
            }
        )
    }

    // MARK: - En-tête sans décodage

    func testTheHeaderGivesDimensionsOrientationAndDepthWithoutDecoding() throws {
        let url = library.url("o6.jpg")
        try ViewerFixtures.writeOriented(6, to: url)
        let header = try ImageDecoder.header(of: url)
        XCTAssertEqual(header.orientation, 6)
        XCTAssertEqual(header.pixelWidth, 400, "dimensions stockées : le fichier est tourné")
        XCTAssertEqual(header.pixelHeight, 600)
        XCTAssertEqual(header.orientedWidth, 600, "dimensions orientées : ce que la personne voit")
        XCTAssertEqual(header.orientedHeight, 400)
        XCTAssertEqual(header.bitDepth, 8)
        XCTAssertEqual(header.weightedPixels, 600 * 400)
    }

    func testTheHeaderDistinguishesAMissingFileFromAnUnreadableOne() throws {
        let empty = library.url("vide.jpg")
        try Data().write(to: empty)
        try Data("pas une image".utf8).write(to: library.url("texte.jpg"))
        XCTAssertThrowsError(try ImageDecoder.header(of: empty)) { XCTAssertEqual($0 as? ImageDecodingError, .unreadable) }
        XCTAssertThrowsError(try ImageDecoder.header(of: library.url("texte.jpg"))) { XCTAssertEqual($0 as? ImageDecodingError, .unreadable) }
        XCTAssertThrowsError(try ImageDecoder.header(of: library.url("absent.jpg"))) { XCTAssertEqual($0 as? ImageDecodingError, .missing) }
    }

    func testASixteenBitImageWeighsTwiceAsMuchAsAnEightBitOneOfTheSameSize() throws {
        let eight = library.url("huit.png"), sixteen = library.url("seize.png")
        try ViewerFixtures.write(ViewerFixtures.makeFlat(width: 100, height: 100, shade: 0.5), to: eight, type: "public.png")
        try writeSixteenBit(to: sixteen, width: 100, height: 100)
        let h8 = try ImageDecoder.header(of: eight), h16 = try ImageDecoder.header(of: sixteen)
        XCTAssertEqual(h8.bitDepth, 8)
        XCTAssertEqual(h16.bitDepth, 16)
        XCTAssertEqual(h8.weightedPixels, 10_000)
        XCTAssertEqual(h16.weightedPixels, 20_000)
    }

    private func writeSixteenBit(to url: URL, width: Int, height: Int) throws {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
        ))
        context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try XCTUnwrap(context.makeImage())
        try ViewerFixtures.write(image, to: url, type: "public.png")
    }

    // MARK: - Orientations

    func testEveryOrientationIsDecodedUprightWithTheDimensionsOfTheHeader() async throws {
        let loader = ViewerImageLoader()
        for orientation in 1...8 {
            let url = library.url(ViewerFixtures.orientationName(orientation))
            try ViewerFixtures.writeOriented(orientation, to: url)
            let header = try ImageDecoder.header(of: url)
            XCTAssertEqual(header.orientation, orientation)
            XCTAssertEqual(header.orientedWidth, 600, "orientation \(orientation)")
            XCTAssertEqual(header.orientedHeight, 400, "orientation \(orientation)")

            let full = try await loader.full(fileURL: url)
            XCTAssertEqual(full.image.width, header.orientedWidth, "orientation \(orientation) : dimensions décodées = en-tête")
            XCTAssertEqual(full.image.height, header.orientedHeight, "orientation \(orientation)")
            // Les quatre coins colorés sont là où ils doivent être : l'image est debout.
            let corners = [(30, 30), (570, 30), (30, 370), (570, 370)]
            for (index, point) in corners.enumerated() {
                let pixel = try ViewerFixtures.pixel(of: full.image.cgImage, x: point.0, y: point.1)
                let expected = ViewerFixtures.cornerColors[index]
                XCTAssertEqual(Int(pixel.r), Int(expected.r), accuracy: 45, "orientation \(orientation), coin \(index) (rouge)")
                XCTAssertEqual(Int(pixel.g), Int(expected.g), accuracy: 45, "orientation \(orientation), coin \(index) (vert)")
                XCTAssertEqual(Int(pixel.b), Int(expected.b), accuracy: 45, "orientation \(orientation), coin \(index) (bleu)")
            }
            // Le « F » : sa tige (x 220…260) est sombre, à gauche d'elle le fond est clair.
            XCTAssertLessThan(try ViewerFixtures.pixel(of: full.image.cgImage, x: 240, y: 200).r, 60, "orientation \(orientation) : tige du F")
            XCTAssertGreaterThan(try ViewerFixtures.pixel(of: full.image.cgImage, x: 120, y: 200).r, 200, "orientation \(orientation) : fond")
            XCTAssertGreaterThan(try ViewerFixtures.pixel(of: full.image.cgImage, x: 320, y: 300).r, 200, "orientation \(orientation) : sous la barre du milieu")
            XCTAssertLessThan(try ViewerFixtures.pixel(of: full.image.cgImage, x: 360, y: 100).r, 60, "orientation \(orientation) : barre du haut")
        }
    }

    // MARK: - Aperçu embarqué jamais utilisé

    func testAnEmbeddedThumbnailIsNeverUsedInPlaceOfTheImage() async throws {
        let url = library.url("avec-apercu.jpg")
        let image = try ViewerFixtures.makeScene(width: 1600, height: 1200)
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [
            kCGImageDestinationEmbedThumbnail: true, kCGImageDestinationLossyCompressionQuality: 0.9,
        ] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let loader = ViewerImageLoader()
        let full = try await loader.full(fileURL: url)
        XCTAssertEqual(full.image.width, 1600, "la pleine résolution est l'original, pas l'aperçu embarqué")
        XCTAssertEqual(full.image.height, 1200)
        let fitted = try await loader.fitted(fileURL: url, zone: ViewerZone(width: 2000, height: 1500, scale: 2))
        XCTAssertEqual(fitted.image.width, 1600, "l'image ajustée entière est aussi l'original")
        XCTAssertTrue(fitted.isUnreduced)
    }

    // MARK: - Image ajustée

    func testTheFittedImageHasTheSizeOfTheZoneInPhysicalPixelsAndIsReduced() async throws {
        let url = library.url("grande.jpg")
        try ViewerFixtures.write(ViewerFixtures.makeFlat(width: 4000, height: 3000, shade: 0.5, gradient: true), to: url, type: "public.jpeg")
        let loader = ViewerImageLoader()
        let fitted = try await loader.fitted(fileURL: url, zone: zone)
        XCTAssertEqual(fitted.orientedWidth, 4000)
        XCTAssertEqual(fitted.orientedHeight, 3000)
        XCTAssertEqual(fitted.requestedMaxPixel, 1867, "4000 × min(2000/4000, 1400/3000) arrondi vers le haut")
        XCTAssertEqual(max(fitted.image.width, fitted.image.height), fitted.requestedMaxPixel)
        XCTAssertFalse(fitted.isUnreduced, "réduite : elle ne peut pas servir au 100 %")
    }

    func testASmallImageIsDecodedWholeAndNeverEnlarged() async throws {
        let url = library.url("petite.png")
        try ViewerFixtures.write(ViewerFixtures.makeFlat(width: 16, height: 16, shade: 0.4), to: url, type: "public.png")
        let fitted = try await ViewerImageLoader().fitted(fileURL: url, zone: zone)
        XCTAssertEqual(fitted.image.width, 16)
        XCTAssertEqual(fitted.image.height, 16)
        XCTAssertTrue(fitted.isUnreduced)
    }

    // MARK: - Formats

    func testEachSupportedFormatIsDecodedWholeAtItsOwnDimensions() async throws {
        let cases: [(String, TestImageFormat)] = [("a.jpg", .jpeg), ("a.png", .png), ("a.tif", .tiff), ("a.gif", .gif), ("a.heic", .heic)]
        let loader = ViewerImageLoader()
        for (name, format) in cases {
            do {
                try library.addImage(name, format: format, width: 200, height: 120)
            } catch TemporaryLibraryError.encoderUnavailable(let type) {
                print("Format sauté : encodeur \(type) indisponible")
                continue
            }
            let full = try await loader.full(fileURL: library.url(name))
            XCTAssertEqual(full.image.width, 200, "\(name) : toute l'image")
            XCTAssertEqual(full.image.height, 120, name)
        }
        try ViewerFixtures.writeAnimatedGIF(to: library.url("anim.gif"))
        let gif = try await loader.full(fileURL: library.url("anim.gif"))
        XCTAssertEqual(gif.image.width, 120, "un GIF animé montre sa première image")
        let first = try ViewerFixtures.pixel(of: gif.image.cgImage, x: 10, y: 10)
        XCTAssertGreaterThan(first.r, 150, "première image : rouge")
        try library.addImage("a.webp", format: .webp)
        let webp = try await loader.full(fileURL: library.url("a.webp"))
        XCTAssertEqual(webp.image.width, 1)
    }

    // MARK: - Plafond avant décodage

    func testAnImageOverTheLimitIsRefusedWithItsNumbersAndNothingIsDecoded() async throws {
        let url = library.url("trop.png")
        try ViewerFixtures.write(ViewerFixtures.makeFlat(width: 1500, height: 1000, shade: 0.5), to: url, type: "public.png")
        let log = DecodeLog()
        let loader = ViewerImageLoader(pixelLimit: 1_000_000, decoders: loggingDecoders(log))
        do {
            _ = try await loader.full(fileURL: url)
            XCTFail("1,5 Mpx dépasse un plafond de 1 Mpx")
        } catch let error as ViewerLoadError {
            XCTAssertEqual(error, .tooLarge(pixels: 1_500_000, limit: 1_000_000))
        }
        XCTAssertEqual(log.started, 0, "aucun décodage")
        // Sous le plafond : décodée.
        let ok = ViewerImageLoader(pixelLimit: 2_000_000, decoders: loggingDecoders(log))
        _ = try await ok.full(fileURL: url)
        XCTAssertEqual(log.started, 1)
        // L'image ajustée de la même photo n'est jamais refusée : elle est petite.
        let fitted = try await loader.fitted(fileURL: url, zone: zone)
        XCTAssertLessThanOrEqual(max(fitted.image.width, fitted.image.height), 1500)
    }

    func testTheSixteenBitWeightCountsDoubleAgainstTheLimit() async throws {
        let eight = library.url("huit.png"), sixteen = library.url("seize.png")
        try ViewerFixtures.write(ViewerFixtures.makeFlat(width: 100, height: 100, shade: 0.5), to: eight, type: "public.png")
        try writeSixteenBit(to: sixteen, width: 100, height: 100)
        let log = DecodeLog()
        let loader = ViewerImageLoader(pixelLimit: 15_000, decoders: loggingDecoders(log))
        _ = try await loader.full(fileURL: eight)
        do {
            _ = try await loader.full(fileURL: sixteen)
            XCTFail("20 000 pixels pondérés dépassent 15 000")
        } catch let error as ViewerLoadError {
            XCTAssertEqual(error, .tooLarge(pixels: 20_000, limit: 15_000))
        }
        XCTAssertEqual(log.started, 1, "seule la huit bits a été décodée")
    }

    // MARK: - Échecs

    func testFailuresAreNamedAndNeverCrash() async throws {
        try Data().write(to: library.url("vide.jpg"))
        try Data("pas une image".utf8).write(to: library.url("texte.jpg"))
        let loader = ViewerImageLoader()
        for name in ["vide.jpg", "texte.jpg"] {
            do { _ = try await loader.full(fileURL: library.url(name)); XCTFail("\(name) est illisible") }
            catch { XCTAssertEqual(error as? ViewerLoadError, .unreadable, name) }
            do { _ = try await loader.fitted(fileURL: library.url(name), zone: zone); XCTFail("\(name) est illisible") }
            catch { XCTAssertEqual(error as? ViewerLoadError, .unreadable, name) }
        }
        do { _ = try await loader.full(fileURL: library.url("absent.jpg")); XCTFail("absent") }
        catch { XCTAssertEqual(error as? ViewerLoadError, .missing) }
    }

    /// Comportement **observé** d'ImageIO sur un JPEG coupé à 40 % (`research.md`, section 4) : consigné, non garanti.
    func testATruncatedJPEGIsEitherUnreadableOrDecodedWithTheDimensionsOfItsHeader() async throws {
        let whole = try ViewerFixtures.jpegData(ViewerFixtures.makeScene(width: 1200, height: 900))
        let url = library.url("tronquee.jpg")
        try whole.prefix(whole.count * 4 / 10).write(to: url)
        let loader = ViewerImageLoader()
        do {
            let full = try await loader.full(fileURL: url)
            XCTAssertEqual(full.image.width, 1200)
            XCTAssertEqual(full.image.height, 900)
            print("JPEG tronqué à 40 % : ImageIO rend une image de \(full.image.width) × \(full.image.height) (partie manquante grise ou vide)")
        } catch {
            XCTAssertEqual(error as? ViewerLoadError, .unreadable)
            print("JPEG tronqué à 40 % : ImageIO ne rend aucune image (illisible)")
        }
    }

    // MARK: - Annulation et une seule pleine résolution

    func testANewFittedRequestCancelsThePreviousOne() async throws {
        let url = library.url("a.jpg")
        try ViewerFixtures.write(ViewerFixtures.makeFlat(width: 800, height: 600, shade: 0.5), to: url, type: "public.jpeg")
        let log = DecodeLog()
        let loader = ViewerImageLoader(decoders: loggingDecoders(log, delay: 0.3))
        let first = Task { try await loader.fitted(fileURL: url, zone: zone) }
        try await waitUntil { log.started == 1 }
        let second = Task { try await loader.fitted(fileURL: url, zone: zone) }
        do {
            _ = try await first.value
            XCTFail("la première demande est remplacée")
        } catch is CancellationError {}
        let result = try await second.value
        XCTAssertGreaterThan(result.image.width, 0)
    }

    func testOnlyOneFullResolutionDecodesAtATimeAndAnOldOneNeverReplacesANewOne() async throws {
        let urls = try (0..<4).map { index -> URL in
            let url = library.url("p\(index).jpg")
            try ViewerFixtures.write(ViewerFixtures.makeFlat(width: 200 + index * 10, height: 100, shade: 0.5), to: url, type: "public.jpeg")
            return url
        }
        let log = DecodeLog()
        let loader = ViewerImageLoader(decoders: loggingDecoders(log, delay: 0.15))
        var tasks: [Task<ViewerFullImage, Error>] = []
        for url in urls {
            tasks.append(Task { try await loader.full(fileURL: url) })
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        var results: [Int?] = []
        for task in tasks {
            results.append(try? await task.value.image.width)
        }
        XCTAssertEqual(log.maxRunning, 1, "jamais deux pleines résolutions décodées en même temps")
        XCTAssertNil(results[0], "remplacée : annulée, son résultat est jeté")
        XCTAssertNil(results[1])
        XCTAssertNil(results[2])
        XCTAssertEqual(results[3], 230, "la dernière demande aboutit")
    }

    func testTheLoaderKeepsNoImageOnceTheRequestsAreDone() async throws {
        let url = library.url("a.jpg")
        try ViewerFixtures.write(ViewerFixtures.makeFlat(width: 800, height: 600, shade: 0.5), to: url, type: "public.jpeg")
        let loader = ViewerImageLoader()
        weak var weakFull: CGImage?
        weak var weakFit: CGImage?
        do {
            let full = try await loader.full(fileURL: url)
            let fit = try await loader.fitted(fileURL: url, zone: zone)
            weakFull = full.image.cgImage
            weakFit = fit.image.cgImage
            XCTAssertNotNil(weakFull)
        }
        await loader.cancelAll()
        try await waitUntil { weakFull == nil && weakFit == nil }
        XCTAssertNil(weakFull, "l'acteur ne retient aucune pleine résolution")
        XCTAssertNil(weakFit, "ni image ajustée")
    }

    // MARK: - Aucune écriture

    func testNothingIsCreatedInTheFolder() async throws {
        try ViewerFixtures.populate(library, profile: .small)
        let before = try ViewerFixtures.contentFingerprint(of: library.root)
        let loader = ViewerImageLoader()
        for name in [ViewerFixtures.mire, ViewerFixtures.sharp, ViewerFixtures.tiff, ViewerFixtures.empty, ViewerFixtures.truncated] {
            _ = try? await loader.fitted(fileURL: library.url(name), zone: zone)
            _ = try? await loader.full(fileURL: library.url(name))
        }
        XCTAssertEqual(try ViewerFixtures.contentFingerprint(of: library.root), before, "aucun fichier créé, modifié ni supprimé")
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
        if !condition() { XCTFail("délai dépassé") }
    }
}
