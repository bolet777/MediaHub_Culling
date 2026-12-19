import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 083 : date approximative d'après le dossier dans le modèle. a datée par l'EXIF du 12/07/2019 mais rangée
/// dans `2024/03` ; b lue sans date dans `2024/03` ; d lue sans date dans `2024/04` ; e lue sans date dans `vrac` ;
/// c, f, g, h pas encore lues.
@MainActor
final class FolderDateModelTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    private let a = "2024/03/a.jpg", b = "2024/03/b.jpg", d = "2024/04/d.jpg", e = "vrac/e.jpg"

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        try read(a, .dated(day("2019-07-12"), .original))
        try read(b, .undated)
        try read(d, .undated)
        try read(e, .undated)
    }

    override func tearDown() { host?.close() }

    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }
    private func range(_ from: String, _ to: String) -> CaptureDayRange { CaptureDayRange(day(from), day(to)) }
    private func shown() -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }

    private func read(_ path: String, _ capture: CaptureRead) throws {
        let photo = try host.photo(path)
        XCTAssertEqual(try model.catalog?.writeKeywordRead(PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970,
            imageStatus: .read, keywords: [], capture: capture
        ), forPhoto: photo.id), .written)
    }

    private func apply(_ range: CaptureDayRange) async {
        model.setCaptureDayFilter(range)
        await host.waitUntil { self.model.captureDayStats != nil }
    }

    // MARK: - US1

    func testUS1_AFolderDatedPhotoIsKeptOnlyWhenItsWholeMonthIsCovered() async {
        await apply(range("2024-03-01", "2024-03-31"))
        XCTAssertEqual(shown(), [b], "mars couvert ; a datée 2019 par l'EXIF ; avril non couvert")
        await apply(range("2024-03-10", "2024-03-20"))
        XCTAssertEqual(shown(), [], "mois coupé : aucun faux positif")
        await apply(CaptureDayRange(day: day("2024-03-17")))
        XCTAssertEqual(shown(), [], "un seul jour ne couvre jamais un mois")
        await apply(range("2024-02-15", "2024-04-30"))
        XCTAssertEqual(shown(), [b, d], "mars et avril couverts")
        await apply(range("2024-02-15", "2024-04-29"))
        XCTAssertEqual(shown(), [b], "avril coupé d'un jour")
    }

    func testUS1_TheExifDatePrevailsOverTheFolder() async {
        await apply(CaptureDayRange(day: day("2019-07-12")))
        XCTAssertEqual(shown(), [a])
        await apply(range("2024-03-01", "2024-03-31"))
        XCTAssertFalse(shown().contains(a), "le dossier ne corrige jamais une date EXIF")
    }

    // MARK: - US2

    func testUS2_ThePartialMonthLineIsCountedApartAndOnlyWhenNotZero() async {
        await apply(range("2024-03-01", "2024-03-31"))
        var stats = model.captureDayStats
        XCTAssertEqual(stats?.undated, 1 + 4, "e, et c f g h pas encore lues")
        XCTAssertEqual(stats?.unread, 4)
        XCTAssertEqual(stats?.folderPartial, 1, "d : avril non couvert")
        XCTAssertEqual(
            model.captureDayExclusionText,
            "5 photos sans date de prise de vue, exclues (dont 4 pas encore lues)\n"
                + "1 photo datée d'après le dossier, mois incomplet, exclue"
        )

        await apply(range("2024-02-15", "2024-04-30"))
        stats = model.captureDayStats
        XCTAssertEqual(stats?.folderPartial, 0)
        XCTAssertEqual(
            model.captureDayExclusionText, "5 photos sans date de prise de vue, exclues (dont 4 pas encore lues)",
            "pas de ligne « mois incomplet » à zéro"
        )

        await apply(range("2024-03-10", "2024-03-20"))
        XCTAssertEqual(model.captureDayStats?.folderPartial, 2)
    }

    func testUS2_OnlyThePartialMonthLineWhenEveryOtherPhotoIsDated() {
        XCTAssertEqual(
            FilterDateText.exclusion(undated: 0, unread: 0, folderPartial: 12),
            "12 photos datées d'après le dossier, mois incomplet, exclues"
        )
        XCTAssertNil(FilterDateText.exclusion(undated: 0, unread: 0, folderPartial: 0))
    }

    // MARK: - US3

    func testUS3_TheInfoLineGivesTheFolderMonthOrNoDate() throws {
        func line(_ path: String, _ capture: CaptureRead?) throws -> String {
            PreviewInfoLine.text(try host.photo(path), capture: capture)
        }
        XCTAssertTrue(try line(b, .undated).hasSuffix(" · mars 2024, d'après le dossier"))
        XCTAssertTrue(try line(d, .unreadable).hasSuffix(" · avril 2024, d'après le dossier"))
        XCTAssertTrue(try line(e, .undated).hasSuffix(" · sans date de prise de vue"))
        XCTAssertTrue(try line(a, .dated(day("2019-07-12"), .original)).hasSuffix(" · 12 juil. 2019"), "l'EXIF prime")
        XCTAssertEqual(try line(b, nil).components(separatedBy: " · ").count, 2, "pas encore lue : rien")
        let fixture = Photo(
            id: 9, libraryId: 1, relativePath: "1970/01/x.jpg", fileExtension: "jpg", byteSize: 1,
            modifiedAt: Date(timeIntervalSince1970: 0), state: .present
        )
        XCTAssertTrue(PreviewInfoLine.text(fixture, capture: .undated).hasSuffix(" · sans date de prise de vue"), "1970")
    }

    func testUS3_EnglishTexts() {
        AppLanguage.apply(.en)
        defer { AppLocale.useFrenchForTests() }
        let photo = Photo(
            id: 9, libraryId: 1, relativePath: "2015/03/x.jpg", fileExtension: "jpg", byteSize: 1,
            modifiedAt: Date(timeIntervalSince1970: 0), state: .present
        )
        XCTAssertTrue(PreviewInfoLine.text(photo, capture: .undated).hasSuffix(" · March 2015, from the folder"))
        XCTAssertEqual(
            FilterDateText.exclusion(undated: 0, unread: 0, folderPartial: 1),
            "1 photo dated from its folder, month not fully covered, excluded"
        )
    }

    func testUS3_TheMonthNeverSlipsWhateverTheComputerTimeZone() {
        let saved = NSTimeZone.default
        defer { NSTimeZone.default = saved }
        let month = FolderMonth.of(relativePath: "2015/03/x.jpg")!
        for zone in ["Pacific/Kiritimati", "Pacific/Pago_Pago", "America/Montreal"] {
            NSTimeZone.default = TimeZone(identifier: zone)!
            XCTAssertEqual(FilterDateText.month(month), "mars 2015", zone)
        }
    }

    // MARK: - US4

    func testUS4_AVersionThreeCollectionCountsFolderDatedPhotosLikeItsGrid() async throws {
        await apply(range("2024-02-15", "2024-04-30"))
        model.beginSavingCollection()
        model.setCollectionDraftName("Printemps")
        model.submitCollectionDraft()
        let summary = try XCTUnwrap(model.collectionLists.collections.first)
        XCTAssertEqual(summary.photoCount, 2, "b et d, comme la grille")
        XCTAssertEqual(shown(), [b, d])

        // d gagne une date EXIF hors intervalle : elle sort de la grille et du nombre ensemble.
        try read(d, .dated(day("2020-01-05"), .original))
        await host.waitUntil { self.shown() == [self.b] && self.model.collectionLists.collections.first?.photoCount == 1 }
        XCTAssertEqual(shown(), [b])
        XCTAssertEqual(model.collectionLists.collections.first?.photoCount, 1)
    }
}
