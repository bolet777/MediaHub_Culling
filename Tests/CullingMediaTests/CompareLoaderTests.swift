import CoreGraphics
import CullingMedia
import XCTest

/// Slice 010 (T009) : `ViewerImageLoader` avec des **ressources partagées** entre deux volets. Décodeurs **injectés**
/// (aucun fichier, aucune image réelle) : dimensions annoncées par le nom, retards et compteur de concurrence.
///
/// Ce que ces tests prouvent : un seul décodage de pleine résolution **à travers deux chargeurs**, le refus de budget
/// **sans décodage**, le billet rendu **à la fin réelle** d'un décodage annulé, le plafond **commun** des décodages
/// ajustés, et qu'une pleine résolution ne fait pas attendre une image ajustée. Ce qu'ils ne prouvent pas : la mémoire
/// réelle (mesurée à part, `CompareMeasureTests`).
final class CompareLoaderTests: XCTestCase {
    /// Porte qui retient les décodages tant qu'elle est fermée.
    private final class Gate: @unchecked Sendable {
        private let semaphore = DispatchSemaphore(value: 0)
        private let lock = NSLock()
        private var opened = false
        func wait() {
            lock.lock()
            let alreadyOpen = opened
            lock.unlock()
            if !alreadyOpen { semaphore.wait(); semaphore.signal() }
        }
        func open() {
            lock.lock(); opened = true; lock.unlock()
            semaphore.signal()
        }
    }

    private let zone = ViewerZone(width: 700, height: 600, scale: 2)
    private let twelveMegapixels = 4000 * 3000

    private static func tinyImage() -> LoadedImage {
        LoadedImage(CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!.makeImage()!)
    }

    /// `a.jpg`, `b.jpg`, `c.jpg` : 4 000 × 3 000 (12 Mpx) ; `huge.jpg` : 12 000 × 9 000 (108 Mpx).
    private func decoders(log: DecodeLog, delay: TimeInterval = 0, gate: Gate? = nil) -> ViewerDecoders {
        ViewerDecoders(
            header: { url in
                url.lastPathComponent == "huge.jpg"
                    ? ImageHeader(pixelWidth: 12000, pixelHeight: 9000)
                    : ImageHeader(pixelWidth: 4000, pixelHeight: 3000)
            },
            decode: { url, maxPixel in
                log.begin(url, maxPixel)
                defer { log.end() }
                gate?.wait()
                if delay > 0 { Thread.sleep(forTimeInterval: delay) }
                return Self.tinyImage()
            }
        )
    }

    private func url(_ name: String) -> URL { URL(fileURLWithPath: "/tmp/culling-compare-loader/\(name)") }

    private func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 5, _ message: String = "", line: UInt = #line) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 5_000_000) }
        XCTAssertTrue(condition(), "délai dépassé : \(message)", line: line)
    }

    // MARK: 009 inchangée

    func testWithoutSharedResourcesTheLoaderReservesNothingAndKeepsTheNinthSliceBehaviour() async throws {
        let log = DecodeLog()
        let loader = ViewerImageLoader(decoders: decoders(log: log))
        let full = try await loader.full(fileURL: url("a.jpg"))
        XCTAssertNil(full.reservation, "hors comparaison, aucun billet")
        loader.release(full.reservation) // sans effet
        do {
            _ = try await loader.full(fileURL: url("huge.jpg"))
            XCTFail("108 Mpx dépassent le plafond d'une photo")
        } catch let ViewerLoadError.tooLarge(pixels, limit) {
            XCTAssertEqual(pixels, 108_000_000)
            XCTAssertEqual(limit, ViewerImageLoader.defaultPixelLimit)
        }
        XCTAssertEqual(log.started, 1, "refus avant tout décodage")
    }

    // MARK: Un seul décodage de pleine résolution à travers deux chargeurs

    func testOneFullResolutionDecodeAtATimeAcrossTwoLoaders() async throws {
        let log = DecodeLog()
        let shared = ViewerSharedResources(budgetTotal: 1_000_000_000)
        let decoders = decoders(log: log, delay: 0.08)
        let left = ViewerImageLoader(decoders: decoders, shared: shared, owner: .left)
        let right = ViewerImageLoader(decoders: decoders, shared: shared, owner: .right)
        async let a = left.full(fileURL: url("a.jpg"))
        async let b = right.full(fileURL: url("b.jpg"))
        let results = try await (a, b)
        XCTAssertEqual(log.started, 2)
        XCTAssertEqual(log.maxRunning, 1, "le limiteur est commun aux deux volets")
        XCTAssertNotNil(results.0.reservation)
        XCTAssertNotNil(results.1.reservation)
        XCTAssertEqual(shared.budget.inUse, 2 * twelveMegapixels, "chaque image conservée garde son billet")
        left.release(results.0.reservation)
        right.release(results.1.reservation)
        XCTAssertTrue(shared.budget.isEmpty)
    }

    // MARK: Refus de budget

    func testARefusedBudgetDecodesNothingAndNamesTheFigures() async throws {
        let log = DecodeLog()
        let shared = ViewerSharedResources(budgetTotal: 20_000_000)
        let decoders = decoders(log: log)
        let left = ViewerImageLoader(decoders: decoders, shared: shared, owner: .left)
        let right = ViewerImageLoader(decoders: decoders, shared: shared, owner: .right)
        let first = try await left.full(fileURL: url("a.jpg"))
        XCTAssertEqual(shared.budget.inUse, 12_000_000)
        do {
            _ = try await right.full(fileURL: url("b.jpg"))
            XCTFail("12 + 12 = 24 Mpx dépassent les 20 Mpx du budget")
        } catch let ViewerLoadError.budgetRefused(requested, others, total) {
            XCTAssertEqual(requested, 12_000_000)
            XCTAssertEqual(others, 12_000_000)
            XCTAssertEqual(total, 20_000_000)
        }
        XCTAssertEqual(log.started, 1, "le volet refusé n'a rien décodé")
        XCTAssertEqual(log.decodedURLs.map(\.lastPathComponent), ["a.jpg"])
        XCTAssertEqual(shared.budget.inUse, 12_000_000, "le premier volet garde son image : jamais d'éviction silencieuse")
        // Le premier volet lâche son image : le second peut la demander.
        left.release(first.reservation)
        let second = try await right.full(fileURL: url("b.jpg"))
        XCTAssertEqual(shared.budget.inUse, 12_000_000)
        right.release(second.reservation)
        XCTAssertTrue(shared.budget.isEmpty)
    }

    func testTwoSimultaneousRequestsEndWithOneImageAndOneChiffredRefusal() async {
        let log = DecodeLog()
        let shared = ViewerSharedResources(budgetTotal: 20_000_000)
        let decoders = decoders(log: log, delay: 0.05)
        let left = ViewerImageLoader(decoders: decoders, shared: shared, owner: .left)
        let right = ViewerImageLoader(decoders: decoders, shared: shared, owner: .right)
        async let a: ViewerFullImage? = try? await left.full(fileURL: url("a.jpg"))
        async let b: ViewerFullImage? = try? await right.full(fileURL: url("b.jpg"))
        let results = await (a, b)
        XCTAssertEqual([results.0, results.1].compactMap { $0 }.count, 1, "un seul des deux tient dans le budget")
        XCTAssertEqual(log.started, 1, "le refusé n'a rien décodé, même arrivé en même temps")
        XCTAssertEqual(shared.budget.inUse, 12_000_000)
        XCTAssertLessThanOrEqual(shared.budget.peakInUse, 20_000_000, "jamais plus que le budget")
    }

    func testAPhotoAboveThePerPhotoCeilingIsRefusedAsTooLargeNotAsABudgetMatter() async {
        let log = DecodeLog()
        let shared = ViewerSharedResources()
        let loader = ViewerImageLoader(decoders: decoders(log: log), shared: shared, owner: .left)
        do {
            _ = try await loader.full(fileURL: url("huge.jpg"))
            XCTFail("108 Mpx dépassent le plafond d'une photo")
        } catch let ViewerLoadError.tooLarge(pixels, limit) {
            XCTAssertEqual(pixels, 108_000_000)
            XCTAssertEqual(limit, 100_000_000)
        } catch {
            XCTFail("mauvaise erreur : \(error)")
        }
        XCTAssertEqual(log.started, 0)
        XCTAssertTrue(shared.budget.isEmpty)
    }

    // MARK: Annulation

    func testARequestCancelledBeforeTheLimiterReservesNothingAndDecodesNothing() async throws {
        let log = DecodeLog()
        let shared = ViewerSharedResources()
        let gate = Gate()
        let decoders = decoders(log: log, gate: gate)
        let left = ViewerImageLoader(decoders: decoders, shared: shared, owner: .left)
        let right = ViewerImageLoader(decoders: decoders, shared: shared, owner: .right)
        let holder = Task { try await left.full(fileURL: url("a.jpg")) }
        await waitUntil({ log.running == 1 }, "le premier décodage tient le limiteur")
        let queued = Task { try await right.full(fileURL: url("b.jpg")) }
        try await Task.sleep(nanoseconds: 50_000_000)
        queued.cancel()
        XCTAssertEqual(shared.budget.inUse, 12_000_000, "seul le décodage en cours est réservé ; la demande en file n'a rien pris")
        gate.open()
        let image = try await holder.value
        _ = try? await queued.value
        XCTAssertEqual(log.started, 1, "la demande annulée en file n'a jamais décodé")
        XCTAssertEqual(shared.budget.inUse, 12_000_000)
        left.release(image.reservation)
        XCTAssertTrue(shared.budget.isEmpty)
    }

    func testARequestCancelledDuringTheDecodeKeepsItsTicketUntilTheDecodeReallyEnds() async throws {
        let log = DecodeLog()
        let shared = ViewerSharedResources()
        let gate = Gate()
        let loader = ViewerImageLoader(decoders: decoders(log: log, gate: gate), shared: shared, owner: .left)
        let task = Task { try await loader.full(fileURL: url("a.jpg")) }
        await waitUntil({ log.running == 1 }, "le décodage a commencé")
        task.cancel()
        try await Task.sleep(nanoseconds: 80_000_000)
        XCTAssertEqual(log.running, 1, "ImageIO ne s'interrompt pas : le décodage annulé continue")
        XCTAssertEqual(shared.budget.inUse, 12_000_000, "le billet reste tant que le décodage tourne")
        gate.open()
        do {
            _ = try await task.value
            XCTFail("la demande annulée ne livre rien")
        } catch is CancellationError {}
        await waitUntil({ shared.budget.isEmpty }, "le billet est rendu à la fin réelle")
        XCTAssertEqual(log.running, 0)
    }

    func testANewRequestWaitsForTheCancelledDecodeAndIsNotRefusedBecauseOfIt() async throws {
        let log = DecodeLog()
        let shared = ViewerSharedResources(budgetTotal: 20_000_000)
        let gate = Gate()
        let loader = ViewerImageLoader(decoders: decoders(log: log, gate: gate), shared: shared, owner: .left)
        let cancelled = Task { try await loader.full(fileURL: url("a.jpg")) }
        await waitUntil({ log.running == 1 }, "le premier décodage a commencé")
        // Le volet change de photo : le décodage est annulé, mais continue ; le suivant doit attendre, pas être refusé.
        let next = Task { try await loader.full(fileURL: url("b.jpg")) }
        try await Task.sleep(nanoseconds: 50_000_000)
        gate.open()
        _ = try? await cancelled.value
        let image = try await next.value
        XCTAssertEqual(log.maxRunning, 1, "jamais deux décodages de pleine résolution en même temps")
        XCTAssertEqual(shared.budget.inUse, 12_000_000, "un seul billet : celui de l'image livrée")
        loader.release(image.reservation)
        XCTAssertTrue(shared.budget.isEmpty)
    }

    func testCancelAllGivesBackTheImagesThePaneKeptButNotTheOtherPanes() async throws {
        let log = DecodeLog()
        let shared = ViewerSharedResources()
        let decoders = decoders(log: log)
        let left = ViewerImageLoader(decoders: decoders, shared: shared, owner: .left)
        let right = ViewerImageLoader(decoders: decoders, shared: shared, owner: .right)
        _ = try await left.full(fileURL: url("a.jpg"))
        let kept = try await right.full(fileURL: url("b.jpg"))
        await left.cancelAll()
        XCTAssertEqual(shared.budget.current.map(\.owner), [.right])
        right.release(kept.reservation)
        XCTAssertTrue(shared.budget.isEmpty)
    }

    // MARK: Images ajustées

    func testFittedDecodesAreCappedAcrossBothPanesCancelledOnesIncluded() async throws {
        let log = DecodeLog()
        let shared = ViewerSharedResources()
        let decoders = decoders(log: log, delay: 0.05)
        let left = ViewerImageLoader(decoders: decoders, shared: shared, owner: .left)
        let right = ViewerImageLoader(decoders: decoders, shared: shared, owner: .right)
        var tasks: [Task<ViewerFitImage, Error>] = []
        for index in 0..<16 {
            let loader = index % 4 == 3 ? right : left
            tasks.append(Task { [zone] in try await loader.fitted(fileURL: self.url("fit-\(index).jpg"), zone: zone) })
            try await Task.sleep(nanoseconds: 4_000_000)
        }
        var delivered = 0
        for task in tasks { if (try? await task.value) != nil { delivered += 1 } }
        await waitUntil({ log.running == 0 }, "tous les décodages annulés ont fini")
        XCTAssertGreaterThan(delivered, 0, "au moins la dernière demande de chaque volet est livrée")
        XCTAssertLessThanOrEqual(log.maxRunning, shared.fitDecodes, "au plus deux décodages ajustés à la fois, annulés compris")
    }

    func testAFittedImageDoesNotWaitForAFullResolutionDecodeOfTheOtherPane() async throws {
        let log = DecodeLog()
        let shared = ViewerSharedResources()
        let gate = Gate()
        let slow = decoders(log: log, gate: gate)
        let left = ViewerImageLoader(decoders: slow, shared: shared, owner: .left)
        // Le décodage ajustée n'est pas retenu par la porte : un autre jeu de décodeurs pour le volet droit.
        let fastLog = DecodeLog()
        let right = ViewerImageLoader(decoders: decoders(log: fastLog), shared: shared, owner: .right)
        let full = Task { try await left.full(fileURL: url("a.jpg")) }
        await waitUntil({ log.running == 1 }, "la pleine résolution du volet gauche est en cours")
        let fit = try await right.fitted(fileURL: url("b.jpg"), zone: zone)
        XCTAssertEqual(fit.image.width, 4)
        XCTAssertEqual(log.running, 1, "la pleine résolution tournait encore pendant que l'image ajustée arrivait")
        gate.open()
        let image = try await full.value
        left.release(image.reservation)
    }
}
