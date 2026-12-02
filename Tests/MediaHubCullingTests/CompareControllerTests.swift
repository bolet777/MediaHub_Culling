import CoreGraphics
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// Slice 010 (T017, T020, T023, T024) : le contrôleur de comparaison, avec des décodeurs **injectés** (retards dans
/// le désordre, journal des appels). Aucune image réelle, aucun écran, aucun dossier réel.
@MainActor
final class CompareControllerTests: XCTestCase {
    private var cache: URL!
    private var thumbnails: ThumbnailLoader!
    private let root = URL(fileURLWithPath: "/tmp/culling-nonexistent-compare")

    private static let library = Bibliotheque(
        id: 1, name: "test", bookmark: Data(), volumeUUID: nil, lastPath: "/tmp/culling-nonexistent-compare", state: .online
    )
    private let zone = ViewerZone(width: 600, height: 700, scale: 2)

    override func setUp() async throws {
        cache = FileManager.default.temporaryDirectory.appendingPathComponent("culling-compare-ctl-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: cache)
    }

    private func photo(_ number: Int, name: String? = nil) -> Photo {
        Photo(
            id: Int64(number), libraryId: 1, relativePath: name ?? "photo-\(number).jpg", fileExtension: "jpg",
            byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: .present
        )
    }

    /// `photo-N.jpg` : (4 000 + N) × 3 000 ; `wide-N.jpg` : 8 000 × 7 500 (60 Mpx) ; `missing.jpg` : disparue.
    private nonisolated static func dimensions(of name: String) -> (Int, Int) {
        if name.hasPrefix("wide-") { return (8000, 7500) }
        let digits = name.filter(\.isNumber)
        return (4000 + (Int(digits) ?? 0), 3000)
    }

    private nonisolated static func makeImage(width: Int, height: Int) -> CGImage {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!.makeImage()!
    }

    private func decoders(slowFirst: Bool = false) -> ViewerDecoders {
        ViewerDecoders(
            header: { url in
                let name = url.lastPathComponent
                if name == "missing.jpg" { throw ImageDecodingError.missing }
                let (w, h) = Self.dimensions(of: name)
                return ImageHeader(pixelWidth: w, pixelHeight: h, orientation: 1, bitDepth: 8)
            },
            decode: { url, maxPixel in
                let name = url.lastPathComponent
                if slowFirst {
                    let number = Int(name.filter(\.isNumber)) ?? 25
                    Thread.sleep(forTimeInterval: Double(max(0, 25 - number)) * 0.006)
                }
                let (w, h) = Self.dimensions(of: name)
                let scale = Double(maxPixel) / Double(max(w, h))
                return LoadedImage(Self.makeImage(
                    width: max(1, Int((Double(w) * scale).rounded())), height: max(1, Int((Double(h) * scale).rounded()))
                ))
            }
        )
    }

    private func controller(slowFirst: Bool = false, budget: Int = 100_000_000) -> CompareController {
        let controller = CompareController(
            thumbnails: thumbnails, shared: ViewerSharedResources(budgetTotal: budget),
            decoders: decoders(slowFirst: slowFirst)
        )
        controller.left.updateZone(zone)
        controller.right.updateZone(zone)
        return controller
    }

    private func open(_ controller: CompareController, _ a: Int, _ b: Int) {
        controller.open(leftPhoto: photo(a), rightPhoto: photo(b), library: Self.library, root: root)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 5_000_000) }
    }

    /// Ce qui définit « la même vue » d'un volet : image, niveau, zoom demandé, position visée.
    private func signature(_ viewer: ViewerController) -> String {
        "\(viewer.photoID ?? -1)|\(viewer.level)|\(viewer.isActualRequested)|\(viewer.recenterToken)|\(viewer.aim.x),\(viewer.aim.y)|\(viewer.fit?.orientedWidth ?? -1)"
    }

    // MARK: Ouverture et volet actif

    func testOpenShowsTwoDistinctPhotosWithTheSecondActiveAndRefusesTheSamePhotoTwice() async {
        let controller = controller()
        XCTAssertFalse(controller.open(leftPhoto: photo(1), rightPhoto: photo(1), library: Self.library, root: root))
        XCTAssertFalse(controller.isOpen)
        XCTAssertNil(controller.left.photoID)
        open(controller, 1, 2)
        XCTAssertTrue(controller.isOpen)
        XCTAssertEqual(controller.left.photoID, 1)
        XCTAssertEqual(controller.right.photoID, 2)
        XCTAssertEqual(controller.active, .right)
        XCTAssertEqual(controller.activePhotoID, 2)
        XCTAssertTrue(controller.showsTwoDistinctPhotos)
        await waitUntil { controller.left.fit != nil && controller.right.fit != nil }
        XCTAssertNotNil(controller.left.fit)
        XCTAssertNotNil(controller.right.fit)
    }

    func testActivatingAPaneChangesNeitherImageNorLevelNorPosition() async {
        let controller = controller()
        open(controller, 1, 2)
        await waitUntil { controller.left.fit != nil && controller.right.fit != nil }
        controller.right.toggleActual()
        await waitUntil { controller.right.level == .actual }
        let before = (signature(controller.left), signature(controller.right))
        XCTAssertTrue(controller.activate(.left))
        XCTAssertEqual(controller.active, .left)
        XCTAssertEqual(signature(controller.left), before.0)
        XCTAssertEqual(signature(controller.right), before.1, "le volet qui était actif garde son 100 % et sa position")
        XCTAssertTrue(controller.activate(.left), "idempotent")
    }

    func testReplacingTheActivePaneNeverTouchesTheOtherAndNeverDuplicatesIt() async {
        let controller = controller()
        open(controller, 1, 2)
        await waitUntil { controller.left.fit != nil && controller.right.fit != nil }
        let leftSignature = signature(controller.left)
        controller.replaceActive(with: photo(2), library: Self.library, root: root)
        XCTAssertEqual(controller.right.photoID, 2, "ni son autre volet : refus")
        controller.activate(.right)
        controller.replaceActive(with: photo(1), library: Self.library, root: root)
        XCTAssertEqual(controller.right.photoID, 2, "la photo de l'autre volet n'est jamais dupliquée")
        controller.replaceActive(with: photo(7), library: Self.library, root: root)
        XCTAssertEqual(controller.right.photoID, 7)
        XCTAssertEqual(controller.left.photoID, 1)
        XCTAssertEqual(signature(controller.left), leftSignature, "l'autre volet n'est pas touché")
        XCTAssertFalse(controller.right.isActualRequested, "la nouvelle photo s'ouvre ajustée")
    }

    // MARK: Résultats périmés et changements rapides (US4)

    func testTwentyRapidReplacementsPublishOnlyTheFinalPhotoInTheActivePaneAndNothingInTheOther() async {
        let controller = controller(slowFirst: true)
        open(controller, 1, 2)
        await waitUntil { controller.left.fit != nil && controller.right.fit != nil }
        let leftPublications = controller.left.publications
        for number in 3...22 {
            controller.replaceActive(with: photo(number), library: Self.library, root: root)
        }
        await waitUntil { controller.right.fit != nil && controller.right.photoID == 22 && controller.right.fitStatus == .ready }
        try? await Task.sleep(nanoseconds: 300_000_000) // les décodages annulés finissent en arrière-plan
        XCTAssertEqual(controller.right.photoID, 22)
        let published = controller.right.publications.filter { $0.lane == .fit }.map(\.photoID)
        XCTAssertTrue(published.allSatisfy { $0 == 2 || $0 == 22 }, "aucun résultat périmé publié : \(published)")
        XCTAssertEqual(controller.right.fit?.orientedWidth, 4022, "l'image montrée est celle de la photo 22")
        XCTAssertEqual(controller.left.publications, leftPublications, "l'autre volet ne reçoit aucune publication")
        XCTAssertEqual(controller.left.photoID, 1)
    }

    func testResultsOfAPreviousSessionNeverReachTheNextOne() async {
        let controller = controller(slowFirst: true)
        open(controller, 1, 2)
        controller.close()
        XCTAssertNil(controller.left.photoID)
        let first = controller.session
        open(controller, 10, 11)
        XCTAssertEqual(controller.session, first + 1)
        await waitUntil { controller.left.fit != nil && controller.right.fit != nil }
        try? await Task.sleep(nanoseconds: 250_000_000)
        let all = (controller.left.publications + controller.right.publications).map(\.photoID)
        XCTAssertFalse(all.contains(1) || all.contains(2), "rien de la session précédente : \(all)")
        XCTAssertEqual(controller.left.fit?.orientedWidth, 4010)
        XCTAssertEqual(controller.right.fit?.orientedWidth, 4011)
    }

    func testStaleResultsPresentedDirectlyToAPaneAreDiscardedByPhotoAndGeneration() async {
        let controller = controller()
        open(controller, 1, 2)
        await waitUntil { controller.left.fit != nil && controller.right.fit != nil }
        let stale = controller.left.fit!
        let leftFit = controller.left.fit
        // Un résultat de la photo 1 présenté au volet de droite (photo 2) : jeté.
        controller.right.publishFit(stale, id: 1, token: controller.right.fitToken)
        XCTAssertEqual(controller.right.fit?.orientedWidth, 4002, "le volet de droite garde sa propre image")
        // Un résultat de la photo 2 présenté au volet de gauche, avec la bonne génération du volet de droite : jeté.
        controller.left.publishFit(controller.right.fit!, id: 2, token: controller.right.fitToken)
        XCTAssertEqual(controller.left.fit?.orientedWidth, leftFit?.orientedWidth)
        // La bonne photo avec une génération passée : jetée.
        controller.left.publishFit(stale, id: 1, token: controller.left.fitToken - 1)
        XCTAssertEqual(controller.left.fit?.orientedWidth, 4001)
    }

    // MARK: Budget partagé (refus dans son propre volet)

    func testBudgetRefusalIsShownInItsOwnPaneOnlyAndIsLiftedWhenTheOtherReturnsToFit() async {
        let controller = controller(budget: 100_000_000)
        controller.open(
            leftPhoto: photo(1, name: "wide-1.jpg"), rightPhoto: photo(2, name: "wide-2.jpg"), library: Self.library, root: root
        )
        await waitUntil { controller.left.fit != nil && controller.right.fit != nil }
        controller.left.toggleActual()
        await waitUntil { controller.left.level == .actual }
        XCTAssertEqual(controller.left.level, .actual, "60 millions de pixels : dans le budget")
        controller.right.toggleActual()
        await waitUntil {
            if case .actualRefusedBudget = controller.right.level { return true }
            return false
        }
        guard case let .actualRefusedBudget(requested, others, total) = controller.right.level else {
            return XCTFail("le deuxième 100 % dépasse le budget : \(controller.right.level)")
        }
        XCTAssertEqual(requested, 60_000_000)
        XCTAssertEqual(others, 60_000_000)
        XCTAssertEqual(total, 100_000_000)
        XCTAssertEqual(controller.left.level, .actual, "l'autre volet garde son 100 %")
        XCTAssertNil(controller.right.full, "rien n'est décodé pour le volet refusé")
        // Repasser le volet refusé en ajusté, puis l'autre en ajusté, puis réessayer : accordé.
        controller.right.toggleActual()
        XCTAssertFalse(controller.right.isActualRequested)
        controller.left.toggleActual()
        XCTAssertTrue(controller.shared.budget.isEmpty, "le billet de l'autre volet est rendu")
        controller.right.toggleActual()
        await waitUntil { controller.right.level == .actual }
        XCTAssertEqual(controller.right.level, .actual)
        XCTAssertLessThanOrEqual(controller.shared.budget.peakInUse, 100_000_000)
    }

    // MARK: États propres à chaque volet

    func testOneUnreadablePaneNeverBlocksTheOther() async {
        let controller = controller()
        controller.open(
            leftPhoto: photo(1), rightPhoto: photo(2, name: "missing.jpg"), library: Self.library, root: root
        )
        await waitUntil { controller.left.fit != nil && controller.right.fitStatus != .loading }
        XCTAssertNotNil(controller.left.fit)
        XCTAssertNil(controller.right.fit)
        XCTAssertEqual(controller.right.level, .gone, "la photo disparue le dit dans son volet")
        XCTAssertNotNil(controller.left.level.percentValue, "l'autre volet montre son image ajustée")
        // L'autre volet reste utilisable : Z, flèches.
        controller.left.toggleActual()
        XCTAssertTrue(controller.left.isActualRequested)
    }

    func testPaneWhosePhotoLeftTheListIsMarkedRemovedAndNeverBecomesActive() async {
        let controller = controller()
        open(controller, 1, 2)
        controller.updateRemoved(displayedIDs: [2, 3])
        XCTAssertTrue(controller.isRemoved(.left))
        XCTAssertFalse(controller.isRemoved(.right))
        XCTAssertFalse(controller.activate(.left), "un volet retiré de la liste ne devient pas actif")
        XCTAssertEqual(controller.active, .right)
        controller.updateRemoved(displayedIDs: [1, 2, 3])
        XCTAssertFalse(controller.isRemoved(.left), "la photo revenue dans la liste n'est plus retirée")
        controller.replaceActive(with: photo(5), library: Self.library, root: root)
        controller.updateRemoved(displayedIDs: [1, 5])
        XCTAssertFalse(controller.isRemoved(.right))
    }

    // MARK: Fermeture

    func testCloseReleasesEveryImageEveryTicketAndEveryRequest() async {
        let controller = controller()
        controller.open(
            leftPhoto: photo(1, name: "wide-1.jpg"), rightPhoto: photo(2), library: Self.library, root: root
        )
        await waitUntil { controller.left.fit != nil && controller.right.fit != nil }
        controller.left.toggleActual()
        await waitUntil { controller.left.level == .actual }
        XCTAssertFalse(controller.shared.budget.isEmpty)
        controller.close()
        XCTAssertFalse(controller.isOpen)
        XCTAssertNil(controller.left.photoID)
        XCTAssertNil(controller.right.photoID)
        XCTAssertNil(controller.left.fit)
        XCTAssertNil(controller.left.full)
        XCTAssertNil(controller.right.fit)
        XCTAssertTrue(controller.shared.budget.isEmpty, "C8 : tout est libéré à la fermeture")
        controller.close() // idempotent
    }
}

private extension ViewerLevel {
    var percentValue: Int? {
        if case let .fitted(percent) = self { return percent }
        return nil
    }
}
