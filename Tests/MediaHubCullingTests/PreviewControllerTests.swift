import Combine
import CoreGraphics
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

/// SC-002 : vingt sélections successives, l'aperçu montre toujours la photo
/// sélectionnée, même quand les décodages se terminent dans le désordre.
@MainActor
final class PreviewControllerTests: XCTestCase {
    private var cache: URL!
    private var cancellables: Set<AnyCancellable> = []

    override func setUp() async throws {
        cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-preview-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: cache)
        cancellables.removeAll()
    }

    private static let library = Bibliotheque(
        id: 1, name: "test", bookmark: Data(), volumeUUID: nil, lastPath: "/tmp/culling-nonexistent", state: .online
    )

    private func photo(_ number: Int, state: PhotoState = .present) -> Photo {
        Photo(
            id: Int64(number), libraryId: 1, relativePath: "photo-\(number).jpg", fileExtension: "jpg",
            byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1_700_000_000), state: state
        )
    }

    /// Image fabriquée de `largeur = numéro de la photo`, pour reconnaître
    /// laquelle est affichée. Les premières photos décodent le plus lentement.
    private static func decoder(slowFirst: Bool) -> PreviewCoordinator.Decoder {
        { url, _ in
            let number = Int(url.deletingPathExtension().lastPathComponent.dropFirst("photo-".count)) ?? 1
            if slowFirst { Thread.sleep(forTimeInterval: Double(25 - number) * 0.01) }
            let context = CGContext(
                data: nil, width: number, height: 1, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            return LoadedImage(context.makeImage()!)
        }
    }

    private func controller(slowFirst: Bool) -> PreviewController {
        PreviewController(
            coordinator: PreviewCoordinator(decode: Self.decoder(slowFirst: slowFirst)),
            thumbnails: ThumbnailLoader(cacheDirectory: cache)
        )
    }

    private func waitForImage(_ controller: PreviewController, timeout: TimeInterval = 5) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if case .image = controller.phase { return }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    func testEachSelectionShowsItsOwnImageOnceLoaded() async {
        let controller = controller(slowFirst: false)
        let root = URL(fileURLWithPath: "/tmp/culling-nonexistent")
        for number in 1...20 {
            controller.show(photo: photo(number), library: Self.library, root: root)
            XCTAssertEqual(controller.photoID, Int64(number))
            await waitForImage(controller)
            guard case let .image(image) = controller.phase else { return XCTFail("pas d'image pour \(number)") }
            XCTAssertEqual(image.width, number, "l'aperçu doit correspondre à la sélection \(number)")
        }
    }

    func testRapidSelectionsWithOutOfOrderDecodesEndOnTheLastPhoto() async {
        let controller = controller(slowFirst: true)
        let root = URL(fileURLWithPath: "/tmp/culling-nonexistent")
        var mismatches: [String] = []
        controller.$phase.sink { phase in
            // `$phase` émet avant l'affectation : `photoID` est déjà celui de la demande.
            if case let .image(image) = phase, image.width != Int(controller.photoID ?? -1) {
                mismatches.append("image \(image.width) pour la photo \(controller.photoID ?? -1)")
            }
        }.store(in: &cancellables)

        for number in 1...20 {
            controller.show(photo: photo(number), library: Self.library, root: root)
        }
        await waitForImage(controller)
        // Laisse aux anciens décodages, plus lents, le temps de se terminer.
        try? await Task.sleep(nanoseconds: 400_000_000)

        XCTAssertEqual(controller.photoID, 20)
        guard case let .image(image) = controller.phase else { return XCTFail("pas d'image finale") }
        XCTAssertEqual(image.width, 20, "un décodage plus ancien ne doit pas remplacer le plus récent")
        XCTAssertEqual(mismatches, [])
    }

    func testClearingTheSelectionCancelsPendingWork() async {
        let controller = controller(slowFirst: true)
        controller.show(photo: photo(1), library: Self.library, root: URL(fileURLWithPath: "/tmp/culling-nonexistent"))
        controller.show(photo: nil, library: Self.library, root: nil)
        try? await Task.sleep(nanoseconds: 400_000_000)
        XCTAssertNil(controller.photoID)
        if case .empty = controller.phase {} else { XCTFail("l'aperçu doit rester vide") }
    }

    func testUnreadablePhotoFailsWithoutDecoding() {
        let controller = controller(slowFirst: false)
        controller.show(
            photo: photo(3, state: .unreadable), library: Self.library,
            root: URL(fileURLWithPath: "/tmp/culling-nonexistent")
        )
        if case .failed = controller.phase {} else { XCTFail("une photo illisible donne un échec immédiat") }
    }

    func testAnOlderDecodeCannotReplaceTheReloadedImage() async throws {
        let controller = controller(slowFirst: false)
        let root = URL(fileURLWithPath: "/tmp/culling-nonexistent")
        controller.show(photo: photo(4), library: Self.library, root: root)
        await waitForImage(controller)
        guard case let .image(first) = controller.phase else { return XCTFail("image initiale") }
        let staleGeneration = controller.generation
        var replaced = photo(4)
        replaced.byteSize = 80
        controller.show(photo: replaced, library: Self.library, root: root)
        XCTAssertGreaterThan(controller.generation, staleGeneration)
        let bogus = CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!.makeImage()!
        controller.publish(4, staleGeneration, .image(LoadedImage(bogus)))
        guard case let .image(kept) = controller.phase else { return XCTFail("l'image courante reste") }
        XCTAssertEqual(kept.width, first.width)
        await waitForImage(controller)
        guard case let .image(current) = controller.phase else { return XCTFail("la nouvelle image arrive") }
        XCTAssertEqual(current.width, 4)
        controller.publish(4, staleGeneration, .image(LoadedImage(bogus)))
        guard case let .image(final) = controller.phase else { return XCTFail() }
        XCTAssertEqual(final.width, 4)
    }

    func testOfflineLibraryNeverReadsTheOriginal() async {
        var library = Self.library
        library.state = .missing
        let controller = controller(slowFirst: false)
        controller.show(photo: photo(2), library: library, root: URL(fileURLWithPath: "/tmp/culling-nonexistent"))
        try? await Task.sleep(nanoseconds: 200_000_000)
        // Aucune vignette en cache : échec, et surtout pas de décodage de l'original (largeur 2).
        if case .image = controller.phase { XCTFail("l'original ne doit pas être lu hors ligne") }
    }
}
