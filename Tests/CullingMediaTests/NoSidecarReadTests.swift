import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 074 : Culling ne lit aucun `.xmp`. Une photo lue avant 074 avec des valeurs d'un `.xmp` perd cette lecture à
/// la migration v22 (slice 075, `NoSidecarStorageMigrationTests`). Dossier temporaire, aucune photo réelle.
final class NoSidecarReadTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var store: TestCatalog!
    private var library: Bibliotheque!

    override func setUpWithError() throws {
        folder = try TemporaryLibrary(prefix: "culling-no-sidecar")
        store = try TestCatalog()
        try KeywordFixtures.write(
            KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Image"])), to: "photo.jpg", in: folder
        )
        try KeywordFixtures.write(
            PeopleXMP.packet([PeopleXMP.mwg([PeopleRegion(name: "Sophie", x: 0.5, y: 0.5, w: 0.2, h: 0.3)])]),
            to: "photo.jpg.xmp", in: folder
        )
        library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
    }

    override func tearDown() {
        folder.remove()
        store.remove()
    }

    private func discover() async {
        _ = await LibraryDiscovery(catalog: store.catalog).run(library: library, root: folder.root) { _ in }
    }

    @discardableResult
    private func index() async -> KeywordIndexOutcome {
        await KeywordIndexer(catalog: store.catalog)
            .run(library: library, root: folder.root, retryUnreadable: false) { _, _ in }
    }

    private func photo() throws -> Photo {
        try XCTUnwrap(try store.catalog.photos(inLibrary: library.id).first { $0.relativePath == "photo.jpg" })
    }

    func testANeighbouringXMPGivesNoKeywordNoPersonAndNoNotice() async throws {
        await discover()
        await index()
        let id = try photo().id
        let keywords = try store.catalog.keywordInfo(forPhoto: id)
        XCTAssertEqual(keywords.summary, ["Image [image]"])
        XCTAssertEqual(keywords.notices, [])
        let people = try store.catalog.peopleInfo(forPhoto: id)
        XCTAssertEqual(people.people.map(\.displayName), [])
        XCTAssertEqual(people.notices, [])
    }
}
