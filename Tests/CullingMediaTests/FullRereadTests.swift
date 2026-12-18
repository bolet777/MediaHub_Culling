import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 084, point de l'auteur : un outil peut réécrire les métadonnées en gardant la taille et la date
/// (`exiftool -P`, digiKam avec conservation de l'horodatage). La lecture ordinaire ne relit pas une telle photo
/// (règle « taille et date », d'avant la 084) ; « Actualiser » (`rereadAll`) la relit.
final class FullRereadTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var store: TestCatalog!

    override func setUpWithError() throws {
        library = try TemporaryLibrary()
        store = try TestCatalog()
    }

    override func tearDown() {
        library.remove()
        store.remove()
    }

    func testRefreshRereadsMetadataChangedWithoutSizeOrDateChange() async throws {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let first = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Avant"]))
        let second = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Apres"]))
        XCTAssertEqual(first.count, second.count, "même taille : seule la relecture forcée voit le changement")
        try KeywordFixtures.write(first, to: "p.jpg", in: library, modified: date)
        let bibliotheque = try LibraryAccess(catalog: store.catalog).add(folder: library.root)
        _ = await LibraryDiscovery(catalog: store.catalog).run(library: bibliotheque, root: library.root) { _ in }
        let indexer = KeywordIndexer(catalog: store.catalog)
        _ = await indexer.run(library: bibliotheque, root: library.root) { _, _ in }
        let id = try XCTUnwrap(try store.catalog.photos(inLibrary: bibliotheque.id).first?.id)
        func keywords() throws -> [String] {
            try store.catalog.keywordInfo(forPhoto: id).keywords.flatMap(\.components)
        }
        XCTAssertEqual(try keywords(), ["Avant"])

        try KeywordFixtures.write(second, to: "p.jpg", in: library, modified: date)
        _ = await LibraryDiscovery(catalog: store.catalog).run(library: bibliotheque, root: library.root) { _ in }
        let ordinary = await indexer.run(library: bibliotheque, root: library.root) { _, _ in }
        XCTAssertEqual(ordinary, .completed(read: 0, failedPhotos: 0))
        XCTAssertEqual(try keywords(), ["Avant"], "risque connu : taille et date inchangées, pas de relecture")

        _ = await LibraryDiscovery(catalog: store.catalog, recheck: .everyFile)
            .run(library: bibliotheque, root: library.root) { _ in }
        let forced = await indexer.run(
            library: bibliotheque, root: library.root, retryUnreadable: true, rereadAll: true
        ) { _, _ in }
        XCTAssertEqual(forced, .completed(read: 1, failedPhotos: 0))
        XCTAssertEqual(try keywords(), ["Apres"])
    }
}
