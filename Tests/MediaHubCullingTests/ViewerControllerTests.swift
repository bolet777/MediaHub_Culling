import CoreGraphics
import CullingCore
@testable import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Slice 009 (T012, T017, T024) : le contrôleur de la vue agrandie, avec des décodeurs **injectés** (retards dans
/// le désordre, journal des appels). Aucune image réelle, aucun écran.
@MainActor
final class ViewerControllerTests: XCTestCase {
    /// Journal des appels d'ImageIO simulés, lisible depuis n'importe quel fil.
    final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var headers: [String] = []
        private var decodes: [(name: String, maxPixel: Int)] = []
        /// Dernière image produite, faiblement tenue : pour vérifier la libération.
        weak var lastImage: CGImage?

        func header(_ name: String) { lock.lock(); headers.append(name); lock.unlock() }
        func decode(_ name: String, _ maxPixel: Int) { lock.lock(); decodes.append((name, maxPixel)); lock.unlock() }
        var headerCount: Int { lock.lock(); defer { lock.unlock() }; return headers.count }
        var decodeCalls: [(name: String, maxPixel: Int)] { lock.lock(); defer { lock.unlock() }; return decodes }
    }

    private var cache: URL!
    private var root: URL!
    private let log = Log()
    private var thumbnails: ThumbnailLoader!

    private static let library = Bibliotheque(
        id: 1, name: "test", bookmark: Data(), volumeUUID: nil, lastPath: "/tmp/culling-nonexistent-viewer", state: .online
    )

    override func setUp() async throws {
        cache = FileManager.default.temporaryDirectory.appendingPathComponent("culling-viewer-ctl-\(UUID().uuidString)")
        root = URL(fileURLWithPath: "/tmp/culling-nonexistent-viewer")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: cache)
    }

    private func photo(_ number: Int, state: PhotoState = .present, name: String? = nil) -> Photo {
        Photo(
            id: Int64(number), libraryId: 1, relativePath: name ?? "photo-\(number).jpg", fileExtension: "jpg",
            byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: state
        )
    }

    private func library(_ state: LibraryState) -> Bibliotheque {
        Bibliotheque(id: 1, name: "test", bookmark: Data(), volumeUUID: nil, lastPath: "/tmp/culling-nonexistent-viewer", state: state)
    }

    /// Dimensions simulées : la photo `photo-N.jpg` mesure (4 000 + N) × 3 000 ; `big.jpg` 12 000 × 9 000 ;
    /// `small.jpg` 600 × 400.
    private nonisolated static func dimensions(of name: String) -> (Int, Int) {
        if name == "big.jpg" { return (12000, 9000) }
        if name == "small.jpg" { return (600, 400) }
        let number = Int(name.dropFirst("photo-".count).dropLast(".jpg".count)) ?? 0
        return (4000 + number, 3000)
    }

    /// Image de `width × height` pixels.
    private nonisolated static func makeImage(width: Int, height: Int) -> CGImage {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!.makeImage()!
    }

    /// Décodeurs simulés ; `unreadable.jpg` n'est pas une image ; `missing.jpg` n'existe plus. Avec `slowFirst`, le
    /// décodage de la photo N dort `(25 - N) × 8 ms` : les premières photos finissent les dernières.
    private func decoders(slowFirst: Bool = false, depth: Int = 8) -> ViewerDecoders {
        let log = self.log
        return ViewerDecoders(
            header: { url in
                let name = url.lastPathComponent
                log.header(name)
                if name == "unreadable.jpg" { throw ImageDecodingError.unreadable }
                if name == "missing.jpg" { throw ImageDecodingError.missing }
                let (w, h) = Self.dimensions(of: name)
                return ImageHeader(pixelWidth: w, pixelHeight: h, orientation: 1, bitDepth: depth)
            },
            decode: { url, maxPixel in
                let name = url.lastPathComponent
                log.decode(name, maxPixel)
                if slowFirst {
                    let number = Int(name.dropFirst("photo-".count).dropLast(".jpg".count)) ?? 25
                    Thread.sleep(forTimeInterval: Double(max(0, 25 - number)) * 0.008)
                }
                let (w, h) = Self.dimensions(of: name)
                let scale = Double(maxPixel) / Double(max(w, h))
                let image = Self.makeImage(
                    width: max(1, Int((Double(w) * scale).rounded())), height: max(1, Int((Double(h) * scale).rounded()))
                )
                log.lastImage = image
                return LoadedImage(image)
            }
        )
    }

    private func controller(
        slowFirst: Bool = false, pixelLimit: Int = ViewerImageLoader.defaultPixelLimit, depth: Int = 8,
        zone: ViewerZone? = nil
    ) -> ViewerController {
        let loader = ViewerImageLoader(pixelLimit: pixelLimit, decoders: decoders(slowFirst: slowFirst, depth: depth))
        let controller = ViewerController(loader: loader, thumbnails: thumbnails)
        if let zone { controller.updateZone(zone) }
        return controller
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 5_000_000) }
    }

    private let zone = ViewerZone(width: 1000, height: 700, scale: 2)

    // MARK: Image ajustée (T012)

    func testFittedImageThenTruthfulFittedLevel() async throws {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        XCTAssertEqual(viewer.photoID, 1)
        XCTAssertEqual(viewer.level, .loading, "rien n'est prêt : ni vignette ni image")
        await waitUntil { viewer.fit != nil }
        let fit = try XCTUnwrap(viewer.fit)
        // 4 001 × 3 000 dans 2 000 × 1 400 pixels : zoom = min(2000 / 4001, 1400 / 3000).
        let zoom = min(2000.0 / 4001, 1400.0 / 3000)
        XCTAssertEqual(viewer.level, .fitted(percent: ViewerGeometry.percent(zoom: zoom)))
        XCTAssertLessThan(fit.image.width, 4001, "ajustée : réduite, jamais la pleine résolution")
        XCTAssertFalse(fit.isUnreduced)
        if case .fit = viewer.plan.content {} else { XCTFail("l'image ajustée est dessinée en mode ajusté") }
        XCTAssertEqual(viewer.fullStatus, .notRequested, "la pleine résolution n'est jamais demandée à l'ouverture")
        XCTAssertEqual(log.decodeCalls.count, 1)
    }

    func testProvisionalThumbnailOnlyWhenAlreadyInMemoryNeverFromDisk() async throws {
        // Une vignette réelle, chargée (donc en mémoire et sur disque temporaire).
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("culling-viewer-prov-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let context = CGContext(
            data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        let url = folder.appendingPathComponent("photo-1.jpg")
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))

        let request = ThumbnailRequest(
            libraryId: 1, relativePath: "photo-1.jpg", byteSize: 10,
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), fileURL: url
        )
        _ = await thumbnails.load(request)
        XCTAssertNotNil(thumbnails.memoryImage(for: request), "préparation : la vignette est en mémoire")

        let withMemory = controller(zone: zone)
        withMemory.show(photo: photo(1), library: Self.library, root: folder)
        XCTAssertNotNil(withMemory.provisional, "vignette en mémoire : montrée tout de suite")
        XCTAssertEqual(withMemory.level, .provisional)
        if case .thumbnail(_, dimmed: false) = withMemory.plan.content {} else { XCTFail("vignette non atténuée") }

        // Même dossier : la mémoire est partagée. On lâche les tampons pour vérifier
        // que le provisoire ne lit pas le disque.
        let coldThumbnails = ThumbnailLoader(cacheDirectory: cache)
        coldThumbnails.discardDecodedImages()
        let cold = ViewerController(loader: ViewerImageLoader(decoders: decoders()), thumbnails: coldThumbnails)
        cold.show(photo: photo(1), library: Self.library, root: folder)
        XCTAssertNil(cold.provisional, "le cache disque n'est pas lu pour le provisoire")
        XCTAssertEqual(cold.level, .loading)
    }

    func testTwentyQuickNavigationsPublishOnlyTheCurrentPhotoAndEndOnTheLast() async {
        let viewer = controller(slowFirst: true, zone: zone)
        var wrong: [String] = []
        viewer.onPublish = { publication in
            if publication.photoID != viewer.photoID { wrong.append("\(publication)") }
        }
        for number in 1...20 {
            viewer.show(photo: photo(number), library: Self.library, root: root)
            XCTAssertEqual(viewer.photoID, Int64(number))
        }
        await waitUntil { viewer.fit != nil }
        // Laisse les décodages annulés finir : leurs résultats doivent être jetés.
        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertEqual(wrong, [], "aucune image d'une autre photo n'a été publiée")
        XCTAssertEqual(viewer.fit?.header.pixelWidth, 4020, "la photo 20 est celle qui est montrée")
        XCTAssertTrue(viewer.publications.allSatisfy { $0.photoID == 20 }, "\(viewer.publications)")
    }

    func testShowingTheSamePhotoAgainChangesNothing() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        let calls = log.decodeCalls.count
        viewer.show(photo: photo(1), library: Self.library, root: root)
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(log.decodeCalls.count, calls, "même photo, même état : aucune nouvelle demande")
        XCTAssertNotNil(viewer.fit)
    }

    func testCloseCancelsAndReleasesEverything() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        viewer.toggleActual()
        await waitUntil { viewer.full != nil }
        XCTAssertNotNil(viewer.full)
        weak var weakImage = log.lastImage
        XCTAssertNotNil(weakImage)
        viewer.close()
        XCTAssertNil(viewer.photoID)
        XCTAssertNil(viewer.fit)
        XCTAssertNil(viewer.full)
        XCTAssertNil(viewer.provisional)
        XCTAssertEqual(viewer.fitStatus, .idle)
        XCTAssertEqual(viewer.fullStatus, .notRequested)
        XCTAssertFalse(viewer.isActualRequested)
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertNil(weakImage, "après la fermeture plus rien ne retient l'image décodée (I4)")
    }

    // MARK: Pleine résolution à la demande (T017)

    func testActualShowsLoadingThenActualWithoutEnlargingTheFittedImage() async throws {
        let viewer = controller(slowFirst: false, zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        let fitImage = try XCTUnwrap(viewer.fit?.image.cgImage)
        viewer.toggleActual()
        XCTAssertTrue(viewer.isActualRequested)
        XCTAssertEqual(viewer.level, .loadingFull, "« Chargement de la pleine résolution… » tant qu'elle n'est pas là")
        guard case let .fit(image, w, h) = viewer.plan.content else { return XCTFail("l'image ajustée reste affichée") }
        XCTAssertTrue(image === fitImage)
        XCTAssertEqual(w, 4001)
        XCTAssertEqual(h, 3000)
        await waitUntil { viewer.full != nil }
        XCTAssertEqual(viewer.level, .actual)
        guard case let .actual(full) = viewer.plan.content else { return XCTFail("pleine résolution dessinée") }
        XCTAssertEqual(full.width, 4001, "tous les pixels de l'original")
        XCTAssertEqual(full.height, 3000)
    }

    func testNeverSaysOneHundredPercentForAReducedImage() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        var seen: [ViewerLevel] = []
        for _ in 0..<400 {
            seen.append(viewer.level)
            if viewer.fit != nil { break }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        seen.append(viewer.level)
        viewer.toggleActual()
        for _ in 0..<400 {
            seen.append(viewer.level)
            if viewer.full != nil { break }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
        let firstActual = seen.firstIndex(of: .actual)
        let fullReadyAt = seen.count - 1
        if let firstActual {
            XCTAssertEqual(firstActual, fullReadyAt, "« 100 % » n'apparaît qu'une fois la pleine résolution prête: \(seen)")
        }
        XCTAssertFalse(seen.dropLast().contains(.actual), "\(seen)")
    }

    func testTooLargeImageIsRefusedWithItsNumbersAndNothingIsDecoded() async {
        let viewer = controller(pixelLimit: 1_000_000, zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        let decodesBefore = log.decodeCalls.count
        viewer.toggleActual()
        await waitUntil { viewer.fullStatus != .loading }
        XCTAssertEqual(viewer.fullStatus, .refused(pixels: 4001 * 3000, limit: 1_000_000))
        XCTAssertEqual(viewer.level, .actualRefused(pixels: 4001 * 3000, limit: 1_000_000))
        XCTAssertEqual(log.decodeCalls.count, decodesBefore, "refus **avant** tout décodage")
        XCTAssertNil(viewer.full)
        if case .fit = viewer.plan.content {} else { XCTFail("l'image ajustée reste montrée, non agrandie") }
        // Z de nouveau : retour à l'ajusté.
        viewer.toggleActual()
        XCTAssertFalse(viewer.isActualRequested)
        XCTAssertEqual(viewer.fullStatus, .notRequested)
    }

    func testSixteenBitWeighsDoubleAgainstTheLimit() async {
        // 4 001 × 3 000 = 12 Mpx ; en 16 bits : 24 Mpx pondérés. Plafond à 20 Mpx : refusée en 16 bits, acceptée en 8.
        let eight = controller(pixelLimit: 20_000_000, depth: 8, zone: zone)
        eight.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { eight.fit != nil }
        eight.toggleActual()
        await waitUntil { eight.full != nil }
        XCTAssertEqual(eight.level, .actual)

        let sixteen = controller(pixelLimit: 20_000_000, depth: 16, zone: zone)
        sixteen.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { sixteen.fit != nil }
        sixteen.toggleActual()
        await waitUntil { sixteen.fullStatus != .loading }
        XCTAssertEqual(sixteen.level, .actualRefused(pixels: 24_006_000, limit: 20_000_000))
    }

    func testOnlyOneFullResolutionAliveAndReturnToFittedReleasesIt() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        viewer.toggleActual()
        await waitUntil { viewer.full != nil }
        weak var first = viewer.full?.image.cgImage
        XCTAssertNotNil(first)
        viewer.toggleActual() // retour à l'ajusté
        XCTAssertNil(viewer.full, "retour à l'ajusté : la pleine résolution est libérée")
        XCTAssertFalse(viewer.isActualRequested)
        XCTAssertEqual(viewer.level.isFitted, true)
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNil(first, "plus aucune référence à la pleine résolution")
    }

    func testContinuousZoomIntermediateLevelAndZToggle() async throws {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        let fitZ = try XCTUnwrap(viewer.fitZoom)
        viewer.commitDisplayZoom(fitZ * 1.15)
        guard case let .scaled(percent) = viewer.level else { return XCTFail("\(viewer.level)") }
        XCTAssertGreaterThan(percent, ViewerGeometry.percent(zoom: fitZ))
        viewer.toggleActual()
        await waitUntil { viewer.full != nil }
        XCTAssertEqual(viewer.level, .actual)
        viewer.toggleActual()
        XCTAssertFalse(viewer.isActualRequested)
        XCTAssertEqual(viewer.displayZoom, fitZ, accuracy: 1e-9)
        guard case .fitted = viewer.level else { return XCTFail("retour ajusté") }
    }

    func testContinuousZoomAtFullRequestsFullResolution() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        viewer.commitDisplayZoom(1)
        XCTAssertTrue(viewer.isActualRequested)
        await waitUntil { viewer.full != nil }
        XCTAssertEqual(viewer.level, .actual)
    }

    func testChangingPhotoGoesBackToFittedAndForgetsThePosition() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        viewer.toggleActual(aim: ViewerPoint(x: 0.9, y: 0.1))
        await waitUntil { viewer.full != nil }
        XCTAssertEqual(viewer.aim, ViewerPoint(x: 0.9, y: 0.1))
        let token = viewer.recenterToken
        viewer.show(photo: photo(2), library: Self.library, root: root)
        XCTAssertFalse(viewer.isActualRequested, "chaque changement de photo revient en mode ajusté")
        XCTAssertNil(viewer.full)
        XCTAssertEqual(viewer.aim, ViewerPoint(x: 0.5, y: 0.5))
        XCTAssertNotEqual(viewer.recenterToken, token)
        await waitUntil { viewer.fit != nil }
        XCTAssertTrue(viewer.level.isFitted)
    }

    func testFullResolutionOfAnAbandonedPhotoIsNeverPublished() async {
        let viewer = controller(slowFirst: true, zone: zone)
        var wrong: [String] = []
        viewer.onPublish = { publication in
            if publication.photoID != viewer.photoID { wrong.append("\(publication)") }
        }
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        viewer.toggleActual() // pleine résolution de la photo 1, lente
        viewer.show(photo: photo(2), library: Self.library, root: root)
        try? await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(wrong, [])
        XCTAssertNil(viewer.full, "la pleine résolution de la photo 1 n'a jamais été publiée pour la photo 2")
        XCTAssertFalse(viewer.publications.contains { $0.lane == .full })
    }

    // Mutation V03 : un résultat d'une génération précédente ne doit jamais être publié, même si les autres garde-fous
    // (annulation de la tâche, annulation côté chargeur) ne le retenaient pas. Le résultat périmé est présenté
    // **directement** à la publication.

    func testAStaleFittedResultOfTheSamePhotoIsRejectedByItsGeneration() async throws {
        let viewer = controller(zone: ViewerZone(width: 500, height: 350, scale: 2))
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        let stale = try XCTUnwrap(viewer.fit)
        let staleToken = viewer.fitToken

        viewer.updateZone(ViewerZone(width: 1200, height: 800, scale: 2))
        await waitUntil { (viewer.fit?.requestedMaxPixel ?? 0) > stale.requestedMaxPixel }
        let current = try XCTUnwrap(viewer.fit)
        XCTAssertGreaterThan(current.requestedMaxPixel, stale.requestedMaxPixel)
        XCTAssertGreaterThan(viewer.fitToken, staleToken)
        let published = viewer.publications.count

        viewer.publishFit(stale, id: 1, token: staleToken)
        XCTAssertEqual(viewer.fit?.requestedMaxPixel, current.requestedMaxPixel, "la génération périmée n'écrase rien")
        XCTAssertEqual(viewer.publications.count, published, "et n'est pas publiée")
    }

    func testAFittedResultOfAnotherPhotoIsRejectedEvenWithTheCurrentGeneration() async throws {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        let first = try XCTUnwrap(viewer.fit)
        viewer.show(photo: photo(2), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil && viewer.fit?.orientedWidth != first.orientedWidth }
        let second = try XCTUnwrap(viewer.fit)
        let published = viewer.publications.count

        viewer.publishFit(first, id: 1, token: viewer.fitToken)
        XCTAssertEqual(viewer.fit?.orientedWidth, second.orientedWidth)
        XCTAssertEqual(viewer.publications.count, published)
    }

    func testAStaleFullResolutionIsRejectedByItsGeneration() async throws {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        viewer.toggleActual()
        await waitUntil { viewer.full != nil }
        let stale = try XCTUnwrap(viewer.full)
        let staleToken = viewer.fullToken
        viewer.toggleActual() // retour à l'ajusté : libère la pleine résolution
        XCTAssertNil(viewer.full)
        viewer.toggleActual() // nouvelle demande : nouvelle génération
        XCTAssertGreaterThan(viewer.fullToken, staleToken)
        await waitUntil { viewer.full != nil }
        let current = try XCTUnwrap(viewer.full)
        let published = viewer.publications.count

        viewer.publishFull(stale, id: 1, token: staleToken)
        XCTAssertTrue(viewer.full?.image.cgImage === current.image.cgImage, "la demande précédente n'écrase pas la courante")
        XCTAssertEqual(viewer.publications.count, published, "et n'est pas publiée")
    }

    func testImageSmallerThanTheZoneIsAlreadyAtOneHundredPercent() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(0, name: "small.jpg"), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        XCTAssertEqual(viewer.fit?.isUnreduced, true)
        XCTAssertEqual(viewer.level, .actual, "décodée entière, non agrandie : c'est du 100 %")
        XCTAssertTrue(viewer.imageFitsZone)
        let decodes = log.decodeCalls.count
        viewer.toggleActual()
        XCTAssertEqual(viewer.notice, "Cette photo est déjà à 100 %.")
        XCTAssertFalse(viewer.isActualRequested)
        XCTAssertEqual(log.decodeCalls.count, decodes, "aucune pleine résolution à demander")
        // Le message passager s'efface au geste suivant.
        viewer.show(photo: photo(1), library: Self.library, root: root)
        XCTAssertNil(viewer.notice)
    }

    func testZoneChangeRedecodesOnlyWhenTheZoneGrows() async throws {
        let viewer = controller(zone: ViewerZone(width: 500, height: 350, scale: 2))
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        let first = try XCTUnwrap(log.decodeCalls.last?.maxPixel)
        XCTAssertEqual(log.decodeCalls.count, 1)

        viewer.updateZone(ViewerZone(width: 400, height: 280, scale: 2))
        try? await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(log.decodeCalls.count, 1, "une zone plus petite ne redemande rien")

        viewer.updateZone(ViewerZone(width: 1200, height: 800, scale: 2))
        await waitUntil { self.log.decodeCalls.count >= 2 }
        await waitUntil { (viewer.fit?.requestedMaxPixel ?? 0) > first }
        XCTAssertGreaterThan(viewer.fit?.requestedMaxPixel ?? 0, first, "zone agrandie : image ajustée redemandée plus grande")
        XCTAssertEqual(viewer.photoID, 1)
    }

    func testScreenWithAnotherScaleChangesTheFitPercentAndRequestedSize() async {
        let viewer = controller(zone: ViewerZone(width: 1000, height: 700, scale: 1))
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        let low = viewer.level
        viewer.updateZone(ViewerZone(width: 1000, height: 700, scale: 2))
        await waitUntil { (viewer.fit?.requestedMaxPixel ?? 0) > 1000 }
        XCTAssertNotNil(viewer.fit)
        XCTAssertNotEqual(viewer.level, low, "même zone en points, autre échelle : le pourcentage réel change")
        // 4 001 × 3 000 dans 2 000 × 1 400 pixels : zoom 1 400 / 3 000, grand côté 1 868 (934 à l'échelle 1).
        XCTAssertEqual(viewer.fit?.requestedMaxPixel, 1868, "la zone en pixels physiques double")
    }

    // MARK: États d'échec (T024)

    func testUnreadablePhotoShowsItsStateAndZoomSaysItHasNoFullResolution() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1, state: .unreadable), library: Self.library, root: root)
        XCTAssertEqual(viewer.level, .unreadable)
        XCTAssertEqual(log.headerCount, 0, "un fichier connu illisible n'est même pas ouvert")
        viewer.toggleActual()
        XCTAssertEqual(viewer.notice, "Cette photo n'a pas de pleine résolution à afficher.")
        XCTAssertFalse(viewer.isActualRequested)
        if case .none = viewer.plan.content {} else { XCTFail("espace réservé : rien n'est dessiné") }
    }

    func testPhotoWhoseFileNoLongerDecodesIsUnreadableAndOneThatVanishedIsGone() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1, name: "unreadable.jpg"), library: Self.library, root: root)
        await waitUntil { viewer.fitStatus != .loading }
        XCTAssertEqual(viewer.level, .unreadable)
        XCTAssertEqual(ViewerText.help(for: viewer.level), ViewerText.unreadableDetail)

        viewer.show(photo: photo(2, name: "missing.jpg"), library: Self.library, root: root)
        await waitUntil { viewer.fitStatus != .loading }
        XCTAssertEqual(viewer.level, .gone)
        XCTAssertEqual(ViewerText.indication(for: viewer.level), "Ce fichier ne peut pas être affiché. Il reste dans la liste.")
        viewer.toggleActual()
        XCTAssertEqual(viewer.notice, ViewerText.zoomUnavailable)
        XCTAssertNil(viewer.fit)
    }

    func testUnavailablePhotoNeverReadsTheOriginalAndShowsADimmedCachedThumbnail() async throws {
        // Une vignette en cache disque pour cette photo.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("culling-viewer-unavail-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let context = CGContext(
            data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        let original = folder.appendingPathComponent("photo-1.jpg")
        let destination = CGImageDestinationCreateWithURL(original as CFURL, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let unavailableLibrary = Bibliotheque(
            id: 1, name: "test", bookmark: Data(), volumeUUID: nil, lastPath: folder.path, state: .missing
        )
        let request = ThumbnailRequest(
            libraryId: 1, relativePath: "photo-1.jpg", byteSize: 10,
            modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), fileURL: original
        )
        _ = await thumbnails.load(request) // met la vignette en cache disque
        let cold = ThumbnailLoader(cacheDirectory: cache)
        let viewer = ViewerController(loader: ViewerImageLoader(decoders: decoders()), thumbnails: cold)

        viewer.show(photo: photo(1), library: unavailableLibrary, root: nil)
        XCTAssertEqual(viewer.level, .unavailable(denied: false))
        await waitUntil { viewer.cachedThumbnail != nil }
        XCTAssertNotNil(viewer.cachedThumbnail, "la vignette en cache est montrée, atténuée")
        if case .thumbnail(_, dimmed: true) = viewer.plan.content {} else { XCTFail("vignette atténuée") }
        XCTAssertEqual(log.headerCount, 0)
        XCTAssertEqual(log.decodeCalls.count, 0, "l'original n'est jamais lu pour une photo indisponible")
        viewer.toggleActual()
        XCTAssertEqual(viewer.notice, ViewerText.zoomUnavailable)

        let denied = Bibliotheque(id: 1, name: "test", bookmark: Data(), volumeUUID: nil, lastPath: folder.path, state: .inaccessible)
        viewer.show(photo: photo(1), library: denied, root: nil)
        XCTAssertEqual(viewer.level, .unavailable(denied: true))
        XCTAssertEqual(ViewerText.help(for: viewer.level), "Photo indisponible : l'accès au dossier est refusé.")
    }

    func testUnavailablePhotoWithoutACachedThumbnailShowsAPlaceholder() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(9), library: library(.missing), root: nil)
        try? await Task.sleep(nanoseconds: 60_000_000)
        XCTAssertNil(viewer.cachedThumbnail)
        if case .none = viewer.plan.content {} else { XCTFail("espace réservé") }
        XCTAssertEqual(viewer.level, .unavailable(denied: false))
    }

    func testReplacingTheOpenPhotoReloadsAndKeepsTheAim() async throws {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        viewer.toggleActual(aim: ViewerPoint(x: 0.2, y: 0.7))
        await waitUntil { viewer.full != nil }
        let aim = viewer.aim
        let token = viewer.recenterToken
        let calls = log.decodeCalls.count
        var replaced = photo(1)
        replaced.byteSize = 99
        replaced.modifiedAt = Date(timeIntervalSince1970: 1_800_000_000)
        viewer.show(photo: replaced, library: Self.library, root: root)
        XCTAssertEqual(viewer.aim, aim)
        XCTAssertTrue(viewer.isActualRequested)
        XCTAssertEqual(viewer.recenterToken, token, "mêmes dimensions : le cadrage n'est pas recalculé")
        if case .actual = viewer.plan.content {} else { XCTFail("l'image déjà décodée reste visible pendant le rechargement") }
        await waitUntil { log.decodeCalls.count > calls }
        XCTAssertEqual(viewer.photoID, 1)
        XCTAssertEqual(viewer.aim, aim)
    }

    func testAReplacedPhotoRecentersWhenItsOrientedSizeChanges() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        viewer.toggleActual(aim: ViewerPoint(x: 0.25, y: 0.8))
        await waitUntil { viewer.full != nil }
        let token = viewer.recenterToken
        var replaced = photo(1, name: "photo-8.jpg")
        replaced.byteSize = 80
        viewer.show(photo: replaced, library: Self.library, root: root)
        await waitUntil { viewer.fit?.orientedWidth == 4008 && viewer.recenterToken > token }
        XCTAssertEqual(viewer.aim, ViewerPoint(x: 0.25, y: 0.8))
        XCTAssertEqual(viewer.photoID, 1)
    }

    func testAStaleReloadOfTheSamePhotoCannotRestoreThePreviousImage() async throws {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        let stale = try XCTUnwrap(viewer.fit)
        let staleToken = viewer.fitToken
        var replaced = photo(1)
        replaced.byteSize = 42
        viewer.show(photo: replaced, library: Self.library, root: root)
        await waitUntil { viewer.fitToken > staleToken && viewer.fit != nil }
        let current = try XCTUnwrap(viewer.fit)
        let published = viewer.publications.count
        viewer.publishFit(stale, id: 1, token: staleToken)
        XCTAssertTrue(viewer.fit?.image.cgImage === current.image.cgImage)
        XCTAssertEqual(viewer.publications.count, published)
    }

    func testFailureLeavesNavigationFreeAndTheNextPhotoLoads() async {
        let viewer = controller(zone: zone)
        viewer.show(photo: photo(1, name: "unreadable.jpg"), library: Self.library, root: root)
        await waitUntil { viewer.fitStatus != .loading }
        viewer.show(photo: photo(2), library: Self.library, root: root)
        await waitUntil { viewer.fit != nil }
        XCTAssertTrue(viewer.level.isFitted)
        XCTAssertEqual(viewer.photoID, 2)
    }
}

private extension ViewerLevel {
    var isFitted: Bool {
        if case .fitted = self { return true }
        return false
    }
}
