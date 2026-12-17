@testable import CullingCore
import CullingTestSupport
import XCTest

/// Slice 083 : mois d'après le dossier `AAAA/MM`, couverture par un intervalle, instantané du catalogue.
final class FolderMonthTests: XCTestCase {
    private func day(_ text: String) -> CaptureDay { CaptureDay(isoText: text)! }
    private func range(_ from: String, _ to: String) -> CaptureDayRange { CaptureDayRange(day(from), day(to)) }
    private func month(_ path: String) -> String? { FolderMonth.of(relativePath: path)?.description }

    // MARK: - T-Month

    func testTMonth_OnlyAYearAndMonthFolderAtTheTopGivesAMonth() {
        XCTAssertEqual(month("2015/03/a.jpg"), "2015-03")
        XCTAssertEqual(month("2015/03/x/y/b.jpg"), "2015-03", "sous-dossiers d'un mois : règle de la 007")
        XCTAssertEqual(month("2003/12/c.jpg"), "2003-12")
        XCTAssertNil(month("2015/a.jpg"), "année seule : pas de date")
        XCTAssertNil(month("2015/13/b.jpg"))
        XCTAssertNil(month("2015/3/b.jpg"), "mois sur deux chiffres")
        XCTAssertNil(month("Archive/2015/03/c.jpg"), "pas en tête du chemin")
        XCTAssertNil(month("a.jpg"))
        XCTAssertNil(month("1970/01/d.jpg"), "1970 : horloge remise à zéro")
        XCTAssertNil(month("1970/06/d.jpg"))
        XCTAssertNil(month("1080/03/e.jpg"), "année hors des jours de prise de vue (1800 à 2200)")
    }

    func testTMonth_FirstAndLastDays() {
        let feb = FolderMonth.of(relativePath: "2024/02/a.jpg")!
        XCTAssertEqual(feb.firstDay, day("2024-02-01"))
        XCTAssertEqual(feb.lastDay, day("2024-02-29"), "bissextile")
        XCTAssertEqual(FolderMonth.of(relativePath: "2023/02/a.jpg")!.lastDay, day("2023-02-28"))
        XCTAssertEqual(FolderMonth.of(relativePath: "2015/04/a.jpg")!.lastDay, day("2015-04-30"))
        XCTAssertEqual(FolderMonth.of(relativePath: "2015/12/a.jpg")!.lastDay, day("2015-12-31"))
        XCTAssertEqual(FolderMonth.of(relativePath: "1900/02/a.jpg")!.lastDay, day("1900-02-28"), "1900 n'est pas bissextile")
    }

    // MARK: - T-Covers

    func testTCovers_TheWholeMonthMustBeInTheInterval() {
        let march = FolderMonth.of(relativePath: "2015/03/a.jpg")!
        XCTAssertTrue(range("2015-03-01", "2015-03-31").covers(march), "bornes exactes")
        XCTAssertTrue(range("2015-02-15", "2015-04-02").covers(march))
        XCTAssertFalse(range("2015-03-02", "2015-03-31").covers(march), "coupé au début")
        XCTAssertFalse(range("2015-03-01", "2015-03-30").covers(march), "coupé à la fin")
        XCTAssertFalse(range("2015-03-10", "2015-03-20").covers(march))
        XCTAssertFalse(CaptureDayRange(day: day("2015-03-17")).covers(march), "un seul jour")
        XCTAssertFalse(range("2015-04-01", "2015-04-30").covers(march))
        let feb = FolderMonth.of(relativePath: "2024/02/a.jpg")!
        XCTAssertTrue(range("2024-02-01", "2024-02-29").covers(feb))
        XCTAssertFalse(range("2024-02-01", "2024-02-28").covers(feb))
    }

    func testTCovers_TheCriterionAdmitsADayByContainmentAndAMonthByCoverage() {
        let criteria = FilterCriteria(captureDays: range("2015-03-01", "2015-03-31"))
        let photo = Photo(
            id: 1, libraryId: 1, relativePath: "2015/03/a.jpg", fileExtension: "jpg", byteSize: 1,
            modifiedAt: Date(timeIntervalSince1970: 0), state: .present
        )
        func matches(_ date: PhotoCaptureDate?) -> Bool {
            criteria.matches(
                photo: photo, decision: nil, hasKeyword: false,
                note: { .unrated(provenance: .none, differs: false, review: nil) }, captureDate: { date }
            )
        }
        XCTAssertTrue(matches(.day(day("2015-03-17"))))
        XCTAssertTrue(matches(.folderMonth(FolderMonth.of(relativePath: "2015/03/a.jpg")!)))
        XCTAssertFalse(matches(.folderMonth(FolderMonth.of(relativePath: "2015/04/a.jpg")!)))
        XCTAssertFalse(matches(nil))
    }

    // MARK: - Instantané du catalogue (T-Precedence, 1970, pas encore lue)

    func testTSnapshot_OnlyAPhotoReadWithoutDayGetsItsFolderMonth() throws {
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try store.addLibrary(name: "Dossiers")
        for folder in ["2015/03", "1970/01", "vrac", "2016/07"] {
            _ = try store.insertPhotos(2, inLibrary: library.id, folder: folder)
        }
        let photos = try store.catalog.photos(inLibrary: library.id)
        func photo(_ folder: String, _ index: Int) -> Photo {
            photos.first { $0.relativePath == "\(folder)/IMG_\(String(format: "%04d", index)).jpg" }!
        }
        func read(_ photo: Photo, _ capture: CaptureRead) throws {
            try store.catalog.writeKeywordRead(PhotoKeywordRead(
                imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970, imageStatus: .read,
                keywords: [], people: PeopleExtraction(), capture: capture
            ), forPhoto: photo.id)
        }
        try read(photo("2015/03", 0), .undated)
        try read(photo("2015/03", 1), .dated(day("2019-07-12"), .original))
        try read(photo("1970/01", 0), .undated)
        try read(photo("1970/01", 1), .dated(day("2008-05-04"), .original))
        try read(photo("vrac", 0), .unreadable)
        try read(photo("2016/07", 0), .unreadable)
        // photo("vrac", 1) et photo("2016/07", 1) : pas encore lues.

        let snapshot = try store.catalog.pool.read { db in
            try Catalog.fetchCaptureDaySnapshot(libraryId: library.id, db: db)
        }
        XCTAssertEqual(snapshot.folderMonths.mapValues(\.description), [
            photo("2015/03", 0).id: "2015-03", photo("2016/07", 0).id: "2016-07",
        ])
        XCTAssertEqual(snapshot.date(of: photo("2015/03", 1).id), .day(day("2019-07-12")), "l'EXIF prime sur le dossier")
        XCTAssertEqual(snapshot.date(of: photo("1970/01", 1).id), .day(day("2008-05-04")), "1970 garde sa date EXIF")
        XCTAssertNil(snapshot.date(of: photo("1970/01", 0).id), "1970 sans EXIF : sans date")
        XCTAssertNil(snapshot.date(of: photo("vrac", 0).id))
        XCTAssertNil(snapshot.date(of: photo("2016/07", 1).id), "pas encore lue : aucune date, même dans un mois")
        XCTAssertEqual(
            snapshot.date(of: photo("2016/07", 0).id), .folderMonth(FolderMonth.of(relativePath: "2016/07/x.jpg")!),
            "illisible : mois du dossier aussi"
        )
    }
}
