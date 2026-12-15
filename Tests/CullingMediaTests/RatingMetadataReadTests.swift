import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

final class RatingMetadataReadTests: XCTestCase {
    private let reader = MetadataReader()

    func testEmbeddedXMPRatingIsReadAndISOSpeedRatingsIsIgnored() throws {
        let folder = try TemporaryLibrary(prefix: "culling-rating-read")
        defer { folder.remove() }
        let rated = try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>3</xmp:Rating>"))
        try rated.write(to: folder.url("note.jpg"))
        XCTAssertEqual(reader.readImage(at: folder.url("note.jpg"), fileExtension: "jpg").rating, .stars(3))

        let iso = try KeywordFixtures.jpeg(xmp: XMPFields(
            extra: "<exif:ISOSpeedRatings><rdf:Seq><rdf:li>400</rdf:li></rdf:Seq></exif:ISOSpeedRatings>"
        ))
        try iso.write(to: folder.url("iso.jpg"))
        XCTAssertEqual(reader.readImage(at: folder.url("iso.jpg"), fileExtension: "jpg").rating, .absent)
    }

    func testRejectedInvalidAndContradictoryRatingsStayDistinct() throws {
        let folder = try TemporaryLibrary(prefix: "culling-rating-states")
        defer { folder.remove() }
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>-1</xmp:Rating>"))
            .write(to: folder.url("rejet.jpg"))
        XCTAssertEqual(reader.readImage(at: folder.url("rejet.jpg"), fileExtension: "jpg").rating, .rejected)
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>non</xmp:Rating>"))
            .write(to: folder.url("invalide.jpg"))
        XCTAssertEqual(reader.readImage(at: folder.url("invalide.jpg"), fileExtension: "jpg").rating, .invalid)
        try KeywordFixtures.jpeg(xmp: XMPFields(
            extra: "<xmp:Rating>4</xmp:Rating><MicrosoftPhoto:Rating>1</MicrosoftPhoto:Rating>"
        )).write(to: folder.url("conflit.jpg"))
        XCTAssertEqual(reader.readImage(at: folder.url("conflit.jpg"), fileExtension: "jpg").rating, .contradictory)
    }

    func testTheSidecarRatingWinsWhenItContainsTheField() throws {
        let folder = try TemporaryLibrary(prefix: "culling-rating-sidecar")
        defer { folder.remove() }
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"))
            .write(to: folder.url("photo.jpg"))
        let sidecar = """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
        <rdf:Description xmlns:xmp="http://ns.adobe.com/xap/1.0/"><xmp:Rating>5</xmp:Rating></rdf:Description>\
        </rdf:RDF></x:xmpmeta>
        """
        try sidecar.write(to: folder.url("photo.jpg.xmp"), atomically: true, encoding: .utf8)
        XCTAssertEqual(reader.readSidecarRating(at: folder.url("photo.jpg.xmp")), .stars(5))
        XCTAssertEqual(reader.readImage(at: folder.url("photo.jpg"), fileExtension: "jpg").rating, .stars(2))
    }

    func testTheImageSuppliesTheRatingAndSidecarsAreStillClassified() async throws {
        let folder = try TemporaryLibrary(prefix: "culling-rating-two-sidecars")
        defer { folder.remove() }
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"))
            .write(to: folder.url("photo.jpg"))
        let older = KeywordFixtures.xmpString(XMPFields(extra: "<xmp:Rating>1</xmp:Rating>"))
        let newer = KeywordFixtures.xmpString(XMPFields(extra: "<xmp:Rating>5</xmp:Rating>"))
        try older.write(to: folder.url("photo.xmp"), atomically: true, encoding: .utf8)
        try newer.write(to: folder.url("photo.jpg.xmp"), atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_000)], ofItemAtPath: folder.url("photo.xmp").path
        )
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 2_000)], ofItemAtPath: folder.url("photo.jpg.xmp").path
        )
        let before = try folder.snapshot()
        let store = try TestCatalog()
        defer { store.remove() }
        let library = try LibraryAccess(catalog: store.catalog).add(folder: folder.root)
        let sidecars = await LibraryDiscovery(catalog: store.catalog)
            .runCollectingSidecars(library: library, root: folder.root) { _ in }.sidecars
        let outcome = await KeywordIndexer(catalog: store.catalog).run(
            library: library, root: folder.root, sidecarFiles: sidecars, retryUnreadable: false
        ) { _, _ in }
        guard case .completed = outcome else { return XCTFail("\(outcome)") }
        // Slice 072 : la note d'un fichier annexe n'est plus lue ; seule celle de l'image est enregistrée.
        XCTAssertEqual(
            try store.rawQuery("SELECT image_token, sidecar_token FROM src_file_rating"),
            [["stars:2", "NULL"]]
        )
        XCTAssertEqual(
            try store.rawQuery("SELECT state FROM src_sidecar ORDER BY rel_path"),
            [["ok"], ["superseded"]]
        )
        XCTAssertEqual(try store.rawQuery("SELECT COUNT(*) FROM cull_rating"), [["0"]])
        XCTAssertEqual(try folder.snapshot(), before)
    }

    func testACDSeeRatingContradictsXMPAndDoesNotReplaceIt() throws {
        let folder = try TemporaryLibrary(prefix: "culling-rating-acdsee")
        defer { folder.remove() }
        let agreeing = """
        <acdsee:rating xmlns:acdsee="http://ns.acdsee.com/iptc/1.0/">3</acdsee:rating><xmp:Rating>3</xmp:Rating>
        """
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: agreeing)).write(to: folder.url("accord.jpg"))
        XCTAssertEqual(reader.readImage(at: folder.url("accord.jpg"), fileExtension: "jpg").rating, .stars(3))
        let opposing = """
        <acdsee:rating xmlns:acdsee="http://ns.acdsee.com/iptc/1.0/">1</acdsee:rating><xmp:Rating>3</xmp:Rating>
        """
        try KeywordFixtures.jpeg(xmp: XMPFields(extra: opposing)).write(to: folder.url("ecart.jpg"))
        XCTAssertEqual(reader.readImage(at: folder.url("ecart.jpg"), fileExtension: "jpg").rating, .contradictory)
    }

    func testGIFEmbeddedMetadataIsUnsupportedWithoutOpeningAsARating() throws {
        let folder = try TemporaryLibrary(prefix: "culling-rating-gif")
        defer { folder.remove() }
        try Data().write(to: folder.url("anim.gif"))
        XCTAssertEqual(reader.readImage(at: folder.url("anim.gif"), fileExtension: "gif").rating, .unsupported)
    }
}
