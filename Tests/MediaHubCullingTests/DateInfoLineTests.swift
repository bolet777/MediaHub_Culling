import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 082 : la ligne d'info de l'inspecteur prend sa date dans `src_capture`, jamais dans le fichier ni dans la
/// date du fichier. Les fichiers de test n'ont pas d'EXIF : une date affichée ne peut venir que du catalogue.
@MainActor
final class DateInfoLineTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    /// Photos sans date hors d'un dossier `AAAA/MM` : aucun mois de dossier (slice 083), donc « sans date ».
    private let dated = "2024/03/a.jpg", undated = "vrac/e.jpg", unreadable = "vrac/f.jpg"
    private let unread = "vrac/g.jpg", other = "vrac/h.jpg"

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        try read(dated, .dated(day("2024-03-17"), .original))
        try read(undated, .undated)
        try read(unreadable, .unreadable)
    }

    override func tearDown() { host?.close() }

    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }

    private func read(_ path: String, _ capture: CaptureRead) throws {
        let photo = try host.photo(path)
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: [], capture: capture
        ), forPhoto: photo.id), .written)
    }

    /// Photo dont la date du fichier est en décembre 2026 : jamais celle d'une ligne attendue.
    private func file(_ path: String = "a.jpg") -> Photo {
        Photo(
            id: 1, libraryId: 1, relativePath: path, fileExtension: "jpg", byteSize: 10_800_000,
            modifiedAt: Date(timeIntervalSince1970: 1_796_600_000), state: .present
        )
    }

    private func line(_ path: String) throws -> String {
        PreviewInfoLine.text(try host.photo(path), capture: model.preview.capture)
    }

    /// Même appel que `PhotoPreview` pour la photo montrée.
    private func show(_ path: String) throws {
        model.preview.show(
            photo: try host.photo(path), library: model.selectedLibrary, root: model.selectedRoot, catalog: model.catalog
        )
    }

    private func select(_ path: String, until expected: CaptureRead?) async throws {
        try show(path)
        let id = try host.id(path)
        await host.waitUntil { self.model.preview.photoID == id && self.model.preview.capture == expected }
        XCTAssertEqual(model.preview.capture, expected, path)
    }

    // MARK: - T-Line, T-Same

    func testTLine_EachStateEndsTheLineAndNeverWithTheFileDate() {
        let fileDate = file().modifiedAt.formatted(.dateTime.year())
        let shot = PreviewInfoLine.text(file(), capture: .dated(day("2019-07-14"), .original))
        XCTAssertEqual(shot, "JPG · \(Format.bytes(10_800_000)) · 14 juil. 2019")
        for capture in [CaptureRead.undated, .unreadable] {
            XCTAssertEqual(
                PreviewInfoLine.text(file(), capture: capture),
                "JPG · \(Format.bytes(10_800_000)) · sans date de prise de vue", "\(capture)"
            )
        }
        XCTAssertEqual(PreviewInfoLine.text(file(), capture: nil), "JPG · \(Format.bytes(10_800_000))", "pas encore lue")
        for capture in [CaptureRead.undated, .unreadable, nil] {
            let text = PreviewInfoLine.text(file(), capture: capture)
            XCTAssertFalse(text.contains(fileDate) || text.contains("déc."), "jamais la date du fichier : \(text)")
        }
    }

    func testTSame_TheDayIsWrittenLikeTheFilterChip() {
        for text in ["2024-03-17", "2024-02-29", "2003-08-01", "2026-12-31"] {
            let line = PreviewInfoLine.text(file(), capture: .dated(day(text), .digitized))
            XCTAssertTrue(line.hasSuffix(" · \(FilterDateText.title(CaptureDayRange(day: day(text))))"), line)
        }
    }

    func testTL10n_EnglishLine() {
        AppLanguage.apply(.en)
        defer { AppLocale.useFrenchForTests() }
        XCTAssertTrue(PreviewInfoLine.text(file(), capture: .undated).hasSuffix(" · no capture date"))
        XCTAssertTrue(PreviewInfoLine.text(file(), capture: .dated(day("2024-03-17"), .original)).hasSuffix(" · Mar 17, 2024"))
    }

    // MARK: - T-Zone (SC-002)

    func testTZone_TheDayNeverSlipsWhateverTheComputerTimeZone() {
        let saved = NSTimeZone.default
        defer { NSTimeZone.default = saved }
        for zone in ["Pacific/Kiritimati", "Pacific/Pago_Pago", "America/Montreal", "Asia/Kolkata"] {
            NSTimeZone.default = TimeZone(identifier: zone)!
            XCTAssertTrue(
                PreviewInfoLine.text(file(), capture: .dated(day("2024-03-17"), .original)).hasSuffix(" · 17 mars 2024"),
                zone
            )
        }
    }

    // MARK: - Modèle : le catalogue, pas le fichier (T-NoFile, US1, US2)

    func testTNoFile_TheShownPhotoTakesItsDateFromTheCatalogEvenWithoutTheFile() async throws {
        try await select(dated, until: .dated(day("2024-03-17"), .original))
        XCTAssertTrue(try line(dated).hasSuffix(" · 17 mars 2024"), "fichier sans EXIF : la date vient du catalogue")
        try await select(undated, until: .undated)
        XCTAssertTrue(try line(undated).hasSuffix(" · sans date de prise de vue"))
        try await select(unreadable, until: .unreadable)
        XCTAssertTrue(try line(unreadable).hasSuffix(" · sans date de prise de vue"))

        // Fichier retiré du disque : la date ne dépend pas de lui.
        try FileManager.default.removeItem(at: host.library.root.appendingPathComponent(dated))
        try await select(dated, until: .dated(day("2024-03-17"), .original))
    }

    // MARK: - T-Offline

    func testTOffline_TheDateShowsForAnOfflineLibrary() async throws {
        let photo = try host.photo(dated)
        var library = try XCTUnwrap(model.selectedLibrary)
        library.state = .missing
        let controller = PreviewController(
            coordinator: PreviewCoordinator(), thumbnails: ThumbnailLoader(cacheDirectory: host.support)
        )
        controller.show(photo: photo, library: library, root: nil, catalog: model.catalog)
        XCTAssertNil(controller.capture, "rien avant la livraison")
        await host.waitUntil { controller.capture != nil }
        XCTAssertEqual(controller.capture, .dated(day("2024-03-17"), .original))
    }

    // MARK: - T-Observe (US3)

    func testTObserve_AnUnreadPhotoGetsItsDateWhenTheReadStoresIt() async throws {
        try show(unread)
        let id = try host.id(unread)
        await host.waitUntil { self.model.preview.photoID == id }
        try await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertNil(model.preview.capture)
        XCTAssertEqual(try line(unread).components(separatedBy: " · ").count, 2, "pas encore lue : rien")
        try read(unread, .dated(day("2015-03-02"), .original))
        await host.waitUntil { self.model.preview.capture != nil }
        XCTAssertTrue(try line(unread).hasSuffix(" · 2 mars 2015"), "sans changer de sélection")
    }

    func testTObserve_ChangingThePhotoStopsTheOldSubscription() async throws {
        try await select(dated, until: .dated(day("2024-03-17"), .original))
        try await select(other, until: nil)
        let otherID = try host.id(other)
        try read(dated, .undated)
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(model.preview.photoID, otherID)
        XCTAssertNil(model.preview.capture, "une livraison pour l'ancienne photo est ignorée")
        try read(other, .undated)
        await host.waitUntil { self.model.preview.capture == .undated }
        XCTAssertEqual(model.preview.capture, .undated)
    }
}
