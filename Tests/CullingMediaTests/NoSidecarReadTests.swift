import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Slice 074 : Culling ne lit aucun `.xmp`. Une photo lue avant 074 avec des valeurs d'un `.xmp` est relue une fois
/// et les perd ; les associations posées dans Culling restent. Dossier temporaire, aucune photo réelle.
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

    func testAPhotoReadBefore074WithAnXMPIsReadOnceAndLosesItsXMPValues() async throws {
        await discover()
        let photo = try photo()
        // État laissé par une lecture d'avant 074 : un `.xmp` rattaché, un mot-clé et une personne qui en viennent.
        let before = PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970, imageStatus: .read,
            sidecars: [SidecarRecord(relativePath: "photo.jpg.xmp", naming: .full, size: 10, mtime: 1, state: .ok)],
            keywords: [
                RawKeyword(container: .image, field: .dcSubject, ord: 0, value: "Image"),
                RawKeyword(container: .sidecar, field: .dcSubject, ord: 0, value: "Annexe"),
            ],
            people: PeopleExtraction(people: [
                RawPerson(container: .sidecar, schema: .iptc, ord: 0, value: "Sophie", isRegion: false),
            ])
        )
        XCTAssertEqual(try store.catalog.writeKeywordRead(before, forPhoto: photo.id), .written)
        _ = try store.catalog.createAndAssociateKeyword(rawName: "Choisi", photoIDs: [photo.id], libraryID: library.id)
        XCTAssertTrue(try store.catalog.keywordInfo(forPhoto: photo.id).summary.contains("Annexe [sidecar]"))

        let first = await index()
        XCTAssertEqual(first, .completed(read: 1, failedPhotos: 0, notReread: 0), "la ligne `.xmp` rend la photo à relire")
        let keywords = try store.catalog.keywordInfo(forPhoto: photo.id)
        XCTAssertFalse(keywords.keywords.contains { $0.sources.contains(.sidecar) })
        XCTAssertFalse(keywords.summary.contains("Annexe [sidecar]"))
        XCTAssertTrue(keywords.summary.contains("Image [image]"))
        XCTAssertEqual(try store.catalog.peopleInfo(forPhoto: photo.id).people.map(\.displayName), [])
        XCTAssertEqual(
            try store.catalog.keywordAssociations(forPhoto: photo.id).map(\.displayPath), ["Choisi"],
            "l'association posée dans Culling reste"
        )

        let second = await index()
        XCTAssertEqual(second, .completed(read: 0, failedPhotos: 0, notReread: 0), "une seule relecture")
    }
}
