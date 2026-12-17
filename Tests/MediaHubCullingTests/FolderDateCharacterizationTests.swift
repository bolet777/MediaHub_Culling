import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Slice 083, caractérisation : ce que fait l'app d'une photo sans date EXIF rangée dans `AAAA/MM`. Écrit et vert sur
/// le code d'avant la slice (photo exclue, comptée « sans date », ligne « sans date de prise de vue ») ; la slice a
/// changé ces verdicts à dessein (mois de dossier). Verdicts d'avant et d'après : `specs/083-repli-dossier/verification.md`.
@MainActor
final class FolderDateCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!
    private var model: AppModel { host.model }

    /// `2024/03/a.jpg` datée du 17/03/2024 ; `2024/03/b.jpg` lue sans date ; `vrac/e.jpg` lue sans date, hors structure.
    private let dated = "2024/03/a.jpg", folder = "2024/03/b.jpg", loose = "vrac/e.jpg"

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        try read(dated, .dated(day("2024-03-17"), .original))
        try read(folder, .undated)
        try read(loose, .undated)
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

    private func apply(_ from: String, _ to: String) async {
        model.setCaptureDayFilter(CaptureDayRange(day(from), day(to)))
        await host.waitUntil { self.model.captureDayStats != nil }
    }

    private func shown() -> Set<String> { Set(model.displayedPhotos.map(\.relativePath)) }

    func testCT_APhotoWithoutExifInAMonthFolderIsKeptWhenTheWholeMonthIsCovered() async {
        await apply("2024-03-01", "2024-03-31")
        XCTAssertEqual(shown(), [dated, folder], "avant la 083 : [dated] ; mois de dossier couvert en entier")
    }

    func testCT_ItIsNoLongerCountedWithoutADate() async {
        await apply("2024-03-01", "2024-03-31")
        let stats = try? XCTUnwrap(model.captureDayStats)
        XCTAssertEqual(stats?.undated, 1 + 5, "avant la 083 : 2 + 5 ; e seule lue sans date, cinq pas encore lues")
        XCTAssertEqual(stats?.unread, 5)
        XCTAssertEqual(stats?.folderPartial, 0)
    }

    func testCT_TheInfoLineGivesTheFolderMonth() throws {
        let line = PreviewInfoLine.text(try host.photo(folder), capture: .undated)
        XCTAssertTrue(line.hasSuffix(" · mars 2024, d'après le dossier"), "avant la 083 : sans date de prise de vue ; \(line)")
        let loose = PreviewInfoLine.text(try host.photo(self.loose), capture: .undated)
        XCTAssertTrue(loose.hasSuffix(" · sans date de prise de vue"), loose)
    }
}
