import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 085 : la ligne de coordonnées de l'inspecteur prend la position dans `src_location`, jamais dans le
/// fichier ; un clic ouvre Plans. Les fichiers de test n'ont pas de GPS : une position affichée ne peut venir que du
/// catalogue.
@MainActor
final class LocationLineTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    private let located = "2024/03/a.jpg", unlocated = "vrac/e.jpg", unreadable = "vrac/f.jpg"
    private let unread = "vrac/g.jpg", other = "vrac/h.jpg"
    private let tour = GPSPosition(latitude: 48.858374, longitude: 2.294481)!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        try read(located, .located(tour))
        try read(unlocated, .unlocated)
        try read(unreadable, .unreadable)
    }

    override func tearDown() { host?.close() }

    private func read(_ path: String, _ location: LocationRead) throws {
        let photo = try host.photo(path)
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: [], capture: .undated, location: location
        ), forPhoto: photo.id), .written)
    }

    private func position(_ latitude: Double, _ longitude: Double) -> GPSPosition {
        GPSPosition(latitude: latitude, longitude: longitude)!
    }

    /// Même appel que `PhotoPreview` pour la photo montrée.
    private func show(_ path: String) throws {
        model.preview.show(
            photo: try host.photo(path), library: model.selectedLibrary, root: model.selectedRoot, catalog: model.catalog
        )
    }

    private func select(_ path: String, until expected: LocationRead?) async throws {
        try show(path)
        let id = try host.id(path)
        await host.waitUntil { self.model.preview.photoID == id && self.model.preview.location == expected }
        XCTAssertEqual(model.preview.location, expected, path)
    }

    // MARK: - T-Line

    func testTLine_FourQuadrantsFiveDecimalsAndTheCardinalLetter() {
        L10n.resetForTests()
        XCTAssertEqual(PreviewLocationLine.text(tour), "48,85837° N, 2,29448° E")
        XCTAssertEqual(PreviewLocationLine.text(position(-33.8688, -74.006)), "33,86880° S, 74,00600° O")
        XCTAssertEqual(PreviewLocationLine.text(position(-33.8688, 151.2093)), "33,86880° S, 151,20930° E")
        XCTAssertEqual(PreviewLocationLine.text(position(40.7128, -74.006)), "40,71280° N, 74,00600° O")
        XCTAssertEqual(PreviewLocationLine.text(position(0, -0.5)), "0,00000° N, 0,50000° O", "équateur")
        XCTAssertEqual(PreviewLocationLine.text(position(-90, 180)), "90,00000° S, 180,00000° E")
    }

    /// Arrondi au plus proche ; un écart sous 1e-5 degré (environ 1 m) ne change pas le texte.
    func testTLine_RoundsToTheNearestFifthDecimal() {
        XCTAssertEqual(PreviewLocationLine.text(position(48.858374, 2.294481)), "48,85837° N, 2,29448° E")
        XCTAssertEqual(PreviewLocationLine.text(position(48.858376, 2.294486)), "48,85838° N, 2,29449° E")
        XCTAssertEqual(PreviewLocationLine.text(position(48.8583733, 2.2944817)), "48,85837° N, 2,29448° E", "relu d'un GIF")
    }

    func testTLine_NothingWithoutAPosition() {
        L10n.resetForTests()
        for read in [LocationRead.unlocated, .unreadable, nil] {
            XCTAssertNil(PreviewLocationLine(read), "\(String(describing: read))")
        }
        let line = try? XCTUnwrap(PreviewLocationLine(.located(tour)))
        XCTAssertEqual(line?.text, "48,85837° N, 2,29448° E")
        XCTAssertEqual(line?.accessibilityLabel, "Position 48,85837° N, 2,29448° E, ouvrir dans Plans")
    }

    func testTL10n_EnglishLine() {
        L10n.resetForTests()
        AppLanguage.apply(.en)
        defer { L10n.resetForTests() }
        XCTAssertEqual(PreviewLocationLine.text(tour), "48.85837° N, 2.29448° E")
        XCTAssertEqual(PreviewLocationLine.text(position(-33.8688, -74.006)), "33.86880° S, 74.00600° W")
        XCTAssertEqual(L10n.text("PreviewLocation.openInMaps"), "Open in Maps")
        XCTAssertEqual(PreviewLocationLine(.located(tour))?.accessibilityLabel, "Location 48.85837° N, 2.29448° E, open in Maps")
    }

    func testTL10n_FrenchKeysExist() {
        L10n.resetForTests()
        XCTAssertEqual(L10n.text("PreviewLocation.openInMaps"), "Ouvrir dans Plans")
        XCTAssertEqual(L10n.text("PreviewLocation.west"), "O")
    }

    // MARK: - T-URL (SC-002)

    func testTURL_POSIXNumbersWhateverTheLanguage() throws {
        L10n.resetForTests()
        defer { L10n.resetForTests() }
        for language in [AppLanguage.fr, .en] {
            AppLanguage.apply(language)
            XCTAssertEqual(
                PreviewLocationLine.mapsURL(tour)?.absoluteString,
                "maps://?ll=48.85837,2.29448&q=48.85837,2.29448", "\(language)"
            )
            XCTAssertEqual(
                PreviewLocationLine.mapsURL(position(-33.8688, -74.006))?.absoluteString,
                "maps://?ll=-33.86880,-74.00600&q=-33.86880,-74.00600"
            )
            XCTAssertEqual(
                PreviewLocationLine.mapsURL(position(-12.5, 179.123456))?.absoluteString,
                "maps://?ll=-12.50000,179.12346&q=-12.50000,179.12346", "pas de séparateur de milliers ni d'espace"
            )
        }
    }

    // MARK: - T-Open

    func testTOpen_OpeningSendsTheMapsURLOnceAndNothingWithoutAPosition() async throws {
        var opened: [URL] = []
        model.preview.openURL = { opened.append($0) }
        try await select(located, until: .located(tour))
        model.preview.openInMaps()
        XCTAssertEqual(opened.map(\.absoluteString), ["maps://?ll=48.85837,2.29448&q=48.85837,2.29448"])
        try await select(unlocated, until: .unlocated)
        model.preview.openInMaps()
        XCTAssertEqual(opened.count, 1, "sans position : rien")
    }

    // MARK: - Modèle : le catalogue, pas le fichier (T-NoFile, US4)

    func testTNoFile_TheShownPhotoTakesItsPositionFromTheCatalogEvenWithoutTheFile() async throws {
        try await select(located, until: .located(tour))
        try await select(unlocated, until: .unlocated)
        try await select(unreadable, until: .unreadable)
        try FileManager.default.removeItem(at: host.library.root.appendingPathComponent(located))
        try await select(located, until: .located(tour))
    }

    // MARK: - T-Offline

    func testTOffline_ThePositionShowsForAnOfflineLibrary() async throws {
        let photo = try host.photo(located)
        var library = try XCTUnwrap(model.selectedLibrary)
        library.state = .missing
        let controller = PreviewController(
            coordinator: PreviewCoordinator(), thumbnails: ThumbnailLoader(cacheDirectory: host.support)
        )
        controller.show(photo: photo, library: library, root: nil, catalog: model.catalog)
        XCTAssertNil(controller.location, "rien avant la livraison")
        await host.waitUntil { controller.location != nil }
        XCTAssertEqual(controller.location, .located(tour))
    }

    // MARK: - T-Observe (SC-002)

    func testTObserve_AnUnreadPhotoGetsItsPositionWhenTheReadStoresIt() async throws {
        try show(unread)
        let id = try host.id(unread)
        await host.waitUntil { self.model.preview.photoID == id }
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNil(model.preview.location)
        try read(unread, .located(position(-33.8688, 151.2093)))
        await host.waitUntil { self.model.preview.location != nil }
        XCTAssertEqual(model.preview.location?.position, position(-33.8688, 151.2093), "sans changer de sélection")
    }

    func testTObserve_ChangingThePhotoStopsTheOldSubscription() async throws {
        try await select(located, until: .located(tour))
        try await select(other, until: nil)
        let otherID = try host.id(other)
        try read(located, .located(position(1, 1)))
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(model.preview.photoID, otherID)
        XCTAssertNil(model.preview.location, "une livraison pour l'ancienne photo est ignorée")
        try read(other, .unlocated)
        await host.waitUntil { self.model.preview.location == .unlocated }
        XCTAssertEqual(model.preview.location, .unlocated)
    }

    // MARK: - T-Entitlements

    func testTEntitlements_TheAppHasNoNetworkAccess() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Config/MediaHubCulling.entitlements"))
        let entitlements = try XCTUnwrap(
            try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        XCTAssertEqual(entitlements["com.apple.security.app-sandbox"] as? Bool, true)
        XCTAssertEqual(entitlements.keys.filter { $0.contains("network") }, [], "Plans charge sa carte, pas l'app (Q1)")
    }
}
