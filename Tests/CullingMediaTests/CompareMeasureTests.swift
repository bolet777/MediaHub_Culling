import CoreGraphics
import CullingMedia
import CullingTestSupport
import Darwin
import XCTest

/// Slice 010, T004 : **mesure et décision**, **sur demande seulement** (`CULLING_COMPARE_MEASURE=1`). Aucune
/// assertion de temps ni de mémoire : les chiffres sont **imprimés** et consignés à la main dans `research.md`,
/// section 3. Images synthétiques compressibles écrites dans un dossier temporaire ; aucune image réelle.
///
///     CULLING_COMPARE_MEASURE=1 swift test --filter CompareMeasureTests
///
/// Ce que ces mesures disent : le comportement d'ImageIO **sur cette machine** (empreinte du processus de test,
/// échantillonnée toutes les 2 ms) pour des images synthétiques. Elles ne disent rien des vraies photos (bruit,
/// profils de couleur), d'une machine à 8 Go, ni de la mémoire **réelle** d'une session : le budget en pixels
/// pondérés **compte des images décodées**, il ne compte ni les tampons temporaires d'ImageIO, ni les images
/// ajustées, ni les décodages annulés encore en cours. C'est précisément ce que **M1 à M4** observent.
///
/// - **M1** : une image de 48 Mpx résidente pendant le décodage d'une seconde de 48 Mpx.
/// - **M2** : deux décodages d'images **ajustées** de PNG 48 Mpx pendant un décodage de pleine résolution.
/// - **M3** : attente d'une nouvelle image ajustée quand l'autre volet décode en pleine résolution.
/// - **M4** : un décodage de pleine résolution **annulé et encore en cours**, une image résidente, et deux images
///   ajustées demandées pendant ce temps (avec les ressources partagées de la slice).
final class CompareMeasureTests: XCTestCase {
    private var library: TemporaryLibrary!

    override func setUpWithError() throws {
        guard ProcessInfo.processInfo.environment["CULLING_COMPARE_MEASURE"] != nil else {
            throw XCTSkip("CULLING_COMPARE_MEASURE n'est pas défini : aucune mesure.")
        }
        library = try TemporaryLibrary(prefix: "culling-compare-measure")
    }

    override func tearDown() {
        library?.remove()
    }

    // MARK: Outils

    /// Empreinte (`phys_footprint`) et mémoire résidente (`resident_size`) du processus, en Mo. L'empreinte **ne
    /// compte pas** toujours le tampon d'une image décodée tenue (constaté en 009 et ici) ; la mémoire résidente
    /// le compte, mais aussi toute page touchée : les deux sont imprimées, aucune n'est « la » mémoire réelle.
    private struct Sample { var footprint = 0.0, resident = 0.0 }

    private static func sample() -> Sample {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return Sample(footprint: -1, resident: -1) }
        return Sample(footprint: Double(info.phys_footprint) / 1_048_576, resident: Double(info.resident_size) / 1_048_576)
    }

    private static func footprintMB() -> Double { sample().footprint }

    /// Taille du tampon d'une image décodée, en Mo (octets par ligne × hauteur) : la borne calculée.
    private static func decodedMB(_ image: LoadedImage) -> Double {
        Double(image.cgImage.bytesPerRow * image.cgImage.height) / 1_048_576
    }

    /// Échantillonne le processus toutes les 2 ms et garde les crêtes (empreinte et mémoire résidente).
    private final class PeakSampler: @unchecked Sendable {
        private let lock = NSLock()
        private var peak = Sample()
        private var running = false

        func start() {
            lock.lock(); running = true; peak = CompareMeasureTests.sample(); lock.unlock()
            Thread.detachNewThread { [self] in
                while true {
                    lock.lock()
                    let keepGoing = running
                    if keepGoing {
                        let now = CompareMeasureTests.sample()
                        peak = Sample(footprint: max(peak.footprint, now.footprint), resident: max(peak.resident, now.resident))
                    }
                    lock.unlock()
                    if !keepGoing { return }
                    Thread.sleep(forTimeInterval: 0.002)
                }
            }
        }

        func stop() -> Sample {
            lock.lock(); running = false
            let now = CompareMeasureTests.sample()
            let result = Sample(footprint: max(peak.footprint, now.footprint), resident: max(peak.resident, now.resident))
            lock.unlock()
            return result
        }
    }

    private func writePNG(_ name: String, width: Int, height: Int, shade: Double) throws -> URL {
        let url = library.url(name)
        try autoreleasepool {
            try ViewerFixtures.write(
                ViewerFixtures.makeFlat(width: width, height: height, shade: shade, gradient: true), to: url, type: "public.png"
            )
        }
        return url
    }

    private func writeJPEG(_ name: String, width: Int, height: Int) throws -> URL {
        let url = library.url(name)
        try ViewerFixtures.write(try CompareFixtures.makeDetailedScene(width: width, height: height), to: url, type: "public.jpeg")
        return url
    }

    private func settle() { Thread.sleep(forTimeInterval: 0.4) }

    private func line(_ label: String, baseline: Sample, peak: Sample, extra: String = "") {
        print(String(
            format: "  %@ : crête d'empreinte +%.0f Mo, crête de mémoire résidente +%.0f Mo (départ : %.0f et %.0f Mo)%@",
            label, peak.footprint - baseline.footprint, peak.resident - baseline.resident,
            baseline.footprint, baseline.resident, extra
        ))
    }

    private let zone = ViewerZone(width: 700, height: 600, scale: 2)

    // MARK: M1

    /// M1 : une 48 Mpx **résidente** (tenue par `held`) pendant le décodage complet d'une seconde 48 Mpx.
    func testM1_AResidentFortyEightMegapixelImageWhileAnotherOneDecodes() throws {
        print("M1 : 48 Mpx résidente + décodage d'une seconde 48 Mpx (pleine résolution, 8 bits)")
        for (label, make): (String, (String) throws -> URL) in [
            ("PNG", { try self.writePNG($0, width: 8000, height: 6000, shade: 0.4) }),
            ("JPEG", { try self.writeJPEG($0, width: 8000, height: 6000) }),
        ] {
            let first = try make("m1-a-\(label)"), second = try make("m1-b-\(label)")
            settle()
            let baseline = Self.sample()
            var resident: LoadedImage? = try ImageDecoder.thumbnail(of: first, maxPixel: 8000)
            settle()
            let residentOnly = Self.sample()
            let sampler = PeakSampler()
            sampler.start()
            let start = Date()
            var second1: LoadedImage? = try ImageDecoder.thumbnail(of: second, maxPixel: 8000)
            let seconds = Date().timeIntervalSince(start)
            let peak = sampler.stop()
            let residentMB = Self.decodedMB(resident!)
            line("M1 \(label)", baseline: baseline, peak: peak)
            print(String(
                format: "    résidente seule : empreinte +%.0f Mo, mémoire résidente +%.0f Mo, tampon calculé %.0f Mo ; décodage de la seconde %.2f s ; image %d×%d ; crête d'empreinte mesurée + tampon résident calculé = %.0f Mo",
                residentOnly.footprint - baseline.footprint, residentOnly.resident - baseline.resident, residentMB, seconds,
                second1!.width, second1!.height, peak.footprint - baseline.footprint + residentMB
            ))
            XCTAssertNotNil(resident)
            resident = nil
            second1 = nil
        }
    }

    // MARK: M2

    /// M2 : une pleine résolution de PNG 48 Mpx pendant que deux décodages d'images **ajustées** de PNG 48 Mpx
    /// tournent (une par volet, hors du limiteur des pleines résolutions, comme en 009).
    func testM2_TwoFittedDecodesOfFortyEightMegapixelPNGWhileAFullResolutionDecodes() async throws {
        print("M2 : pleine résolution 48 Mpx + deux images ajustées de PNG 48 Mpx simultanées")
        let full = try writePNG("m2-full", width: 8000, height: 6000, shade: 0.3)
        let fitLeft = try writePNG("m2-fit-left", width: 8000, height: 6000, shade: 0.4)
        let fitRight = try writePNG("m2-fit-right", width: 8000, height: 6000, shade: 0.5)
        settle()
        let left = ViewerImageLoader(), right = ViewerImageLoader()
        let baseline = Self.sample()
        let sampler = PeakSampler()
        sampler.start()
        let start = Date()
        async let fullImage = left.full(fileURL: full)
        async let fitA = left.fitted(fileURL: fitLeft, zone: zone)
        async let fitB = right.fitted(fileURL: fitRight, zone: zone)
        let results = try await (fullImage, fitA, fitB)
        let seconds = Date().timeIntervalSince(start)
        let peak = sampler.stop()
        line("M2", baseline: baseline, peak: peak, extra: String(
            format: " ; tout fini en %.2f s ; tampon de la pleine résolution (calculé) %.0f Mo ; pleine %d×%d, ajustées %d×%d et %d×%d",
            seconds, Self.decodedMB(results.0.image), results.0.image.width, results.0.image.height, results.1.image.width, results.1.image.height,
            results.2.image.width, results.2.image.height
        ))
    }

    // MARK: M3

    /// M3 : attente d'une nouvelle image ajustée quand l'autre volet décode une pleine résolution de 48 Mpx.
    /// (a) l'image ajustée **ne passe pas** par le limiteur (réglage par défaut du plan) ; (b) elle **passe** par le
    /// limiteur de la pleine résolution (repli prévu). Pour un JPEG de 12 Mpx et pour un PNG de 48 Mpx.
    func testM3_WaitForAFittedImageWhileTheOtherPaneDecodesFullResolution() async throws {
        print("M3 : image ajustée demandée pendant la pleine résolution de l'autre volet")
        let big = try writePNG("m3-big", width: 8000, height: 6000, shade: 0.3)
        let jpeg = try writeJPEG("m3-jpeg", width: 4000, height: 3000)
        let png = try writePNG("m3-png", width: 8000, height: 6000, shade: 0.6)
        let other = ViewerImageLoader(), pane = ViewerImageLoader()

        for (label, url) in [("JPEG 12 Mpx", jpeg), ("PNG 48 Mpx", png)] {
            let aloneStart = Date()
            _ = try await pane.fitted(fileURL: url, zone: zone)
            let alone = Date().timeIntervalSince(aloneStart)

            // (a) hors du limiteur : contention seulement.
            let bigTask = Task { try await other.full(fileURL: big) }
            try await Task.sleep(nanoseconds: 100_000_000)
            let aStart = Date()
            _ = try await pane.fitted(fileURL: url, zone: zone)
            let outside = Date().timeIntervalSince(aStart)
            _ = try await bigTask.value

            // (b) derrière le limiteur de la pleine résolution (simulé : même limiteur, un décodage à la fois).
            let limiter = ConcurrencyLimiter(limit: 1)
            let held = Task {
                await limiter.acquire()
                defer { Task { await limiter.release() } }
                _ = try await other.full(fileURL: big)
            }
            try await Task.sleep(nanoseconds: 100_000_000)
            let bStart = Date()
            await limiter.acquire()
            let waited = Date().timeIntervalSince(bStart)
            _ = try await pane.fitted(fileURL: url, zone: zone)
            await limiter.release()
            let behind = Date().timeIntervalSince(bStart)
            try await held.value
            print(String(
                format: "  %@ : seule %.2f s ; hors limiteur pendant la pleine résolution %.2f s ; derrière le limiteur %.2f s (dont attente %.2f s)",
                label, alone, outside, behind, waited
            ))
        }
    }

    // MARK: M5

    /// M5 : **remplacements rapides** : douze images ajustées de PNG 48 Mpx demandées à 20 ms d'intervalle sur un
    /// même volet. Chaque demande annule la précédente, mais ImageIO ne s'interrompt pas : les décodages annulés
    /// **continuent**. Sans plafond commun, ils s'empilent. Mesure du chargeur **sans** ressources partagées (009).
    func testM5_RapidReplacementsStackCancelledFittedDecodesWithoutACommonCap() async throws {
        print("M5 : douze images ajustées de PNG 48 Mpx demandées à 20 ms d'intervalle (chargeur de la 009, sans plafond commun)")
        let files = try (0..<3).map { try writePNG("m5-\($0)", width: 8000, height: 6000, shade: 0.3 + Double($0) * 0.1) }
        let loader = ViewerImageLoader()
        settle()
        let baseline = Self.sample()
        let sampler = PeakSampler()
        sampler.start()
        let start = Date()
        var tasks: [Task<ViewerFitImage, Error>] = []
        for index in 0..<12 {
            let url = files[index % files.count]
            tasks.append(Task { [zone] in try await loader.fitted(fileURL: url, zone: zone) })
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        var delivered = 0
        for task in tasks { if (try? await task.value) != nil { delivered += 1 } }
        // Les décodages annulés finissent en arrière-plan : on attend leur fin réelle avant d'arrêter la mesure.
        try await Task.sleep(nanoseconds: 1_500_000_000)
        let peak = sampler.stop()
        line("M5", baseline: baseline, peak: peak, extra: String(
            format: " ; %d image(s) livrée(s) sur 12 ; tout fini en %.2f s", delivered, Date().timeIntervalSince(start) - 1.5
        ))
    }

    // MARK: M4

    /// M4 : **décodage annulé encore en cours**, avec les ressources partagées de la slice : une image résidente
    /// (le volet droit), un décodage de pleine résolution du volet gauche annulé aussitôt (ImageIO ne s'interrompt
    /// pas), puis le remplacement et deux images ajustées demandées pendant ce temps.
    func testM4_ACancelledFullDecodeStillRunningWithAResidentImageAndTwoFittedDecodes() async throws {
        print("M4 : résidente + pleine résolution annulée en cours + remplacement + deux images ajustées (ressources partagées)")
        let resident = try writePNG("m4-resident", width: 8000, height: 6000, shade: 0.3)
        let cancelled = try writePNG("m4-cancelled", width: 8000, height: 6000, shade: 0.4)
        let replacement = try writePNG("m4-replacement", width: 8000, height: 6000, shade: 0.5)
        let fitFiles = [try writePNG("m4-fit-1", width: 8000, height: 6000, shade: 0.6),
                        try writePNG("m4-fit-2", width: 8000, height: 6000, shade: 0.7)]
        let shared = ViewerSharedResources()
        let left = ViewerImageLoader(shared: shared, owner: .left), right = ViewerImageLoader(shared: shared, owner: .right)
        settle()
        let baseline = Self.sample()
        let sampler = PeakSampler()
        sampler.start()
        let start = Date()
        let held = try await right.full(fileURL: resident) // le volet droit garde 48 Mpx
        let residentMB = Self.decodedMB(held.image)
        let cancelledTask = Task { try await left.full(fileURL: cancelled) }
        try await Task.sleep(nanoseconds: 100_000_000)
        cancelledTask.cancel()
        let inUseDuring = shared.budget.inUse
        let replacementTask = Task { try await left.full(fileURL: replacement) } // attend la fin du décodage annulé
        let fitA = Task { try await left.fitted(fileURL: fitFiles[0], zone: zone) }
        let fitB = Task { try await right.fitted(fileURL: fitFiles[1], zone: zone) }
        _ = try? await cancelledTask.value
        let replaced = try await replacementTask.value
        _ = try await fitA.value
        _ = try await fitB.value
        let seconds = Date().timeIntervalSince(start)
        let peak = sampler.stop()
        line("M4", baseline: baseline, peak: peak, extra: String(
            format: " ; deux images tenues (calculé) %.0f Mo ; crête d'empreinte mesurée + tampons tenus calculés = %.0f Mo ; tout fini en %.2f s ; budget réservé pendant l'annulation %d, à la fin %d pixels pondérés (budget %d)",
            residentMB + Self.decodedMB(replaced.image), peak.footprint - baseline.footprint + residentMB + Self.decodedMB(replaced.image),
            seconds, inUseDuring, shared.budget.inUse, shared.budget.total
        ))
        XCTAssertLessThanOrEqual(shared.budget.peakInUse, shared.budget.total)
        right.release(held.reservation)
        left.release(replaced.reservation)
        XCTAssertTrue(shared.budget.isEmpty)
    }

    // MARK: M5 (suite)

    /// M5 bis : les mêmes douze remplacements rapides, **avec** le plafond commun de deux décodages ajustés.
    func testM5bis_RapidReplacementsWithTheCommonFittedCap() async throws {
        print("M5 bis : douze images ajustées de PNG 48 Mpx demandées à 20 ms d'intervalle (ressources partagées, plafond de deux)")
        let files = try (0..<3).map { try writePNG("m5b-\($0)", width: 8000, height: 6000, shade: 0.3 + Double($0) * 0.1) }
        let shared = ViewerSharedResources()
        let loader = ViewerImageLoader(shared: shared, owner: .left)
        settle()
        let baseline = Self.sample()
        let sampler = PeakSampler()
        sampler.start()
        let start = Date()
        var tasks: [Task<ViewerFitImage, Error>] = []
        for index in 0..<12 {
            let url = files[index % files.count]
            tasks.append(Task { [zone] in try await loader.fitted(fileURL: url, zone: zone) })
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        var delivered = 0
        let lastStart = Date()
        for task in tasks { if (try? await task.value) != nil { delivered += 1 } }
        let lastWait = Date().timeIntervalSince(lastStart)
        try await Task.sleep(nanoseconds: 1_500_000_000)
        let peak = sampler.stop()
        line("M5 bis", baseline: baseline, peak: peak, extra: String(
            format: " ; %d image(s) livrée(s) sur 12 ; attente de la dernière après la fin des demandes %.2f s ; tout fini en %.2f s",
            delivered, lastWait, Date().timeIntervalSince(start) - 1.5
        ))
    }
}
