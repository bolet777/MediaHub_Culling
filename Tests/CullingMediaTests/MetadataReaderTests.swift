import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Lecture d'une image et d'un sidecar par `MetadataReader`, sur des fichiers
/// fabriqués dans un dossier temporaire (`research.md`, 1 et 1 bis). Les tests
/// marqués « caractérisation » enregistrent ce que fait le système ; ils ne
/// garantissent rien.
final class MetadataReaderTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private let reader = MetadataReader()

    override func setUpWithError() throws { folder = try TemporaryLibrary(prefix: "culling-metadata-reader") }
    override func tearDown() { folder.remove() }

    private func values(_ result: ImageKeywordResult) -> [String] {
        result.keywords.map { "\($0.field.rawValue)=\($0.value)" }.sorted()
    }

    private func readImage(_ data: Data, as path: String) throws -> ImageKeywordResult {
        let url = try KeywordFixtures.write(data, to: path, in: folder)
        return reader.readImage(at: url, fileExtension: url.pathExtension)
    }

    // MARK: - Image

    func testJPEGKeywordsAreReadFieldByFieldWithTheirContainer() throws {
        let result = try readImage(KeywordFixtures.jpeg(xmp: XMPFields(
            dcSubject: ["Architecture", "Paris"], hierarchicalSubject: ["Lieux|Architecture"],
            digiKamTagsList: ["Lieux/Architecture"], microsoftLastKeyword: ["Lieux/Architecture"]
        )), as: "a.jpg")
        XCTAssertEqual(result.status, .read)
        XCTAssertTrue(result.keywords.allSatisfy { $0.container == .image })
        XCTAssertEqual(values(result), [
            "dc:subject=Architecture", "dc:subject=Paris", "digiKam:TagsList=Lieux/Architecture",
            "lr:hierarchicalSubject=Lieux|Architecture", "MicrosoftPhoto:LastKeywordXMP=Lieux/Architecture",
        ].sorted())
        XCTAssertEqual(result.keywords.filter { $0.field == .dcSubject }.map(\.ord).sorted(), [0, 1], "l'ordre de lecture est conservé")
    }

    func testHEICTIFFAndPNGKeywordsAreRead() throws {
        for (type, name) in [("public.heic", "a.heic"), ("public.tiff", "a.tiff"), ("public.png", "a.png")] {
            let result = try readImage(KeywordFixtures.image(type: type, xmp: XMPFields(dcSubject: ["Paris"])), as: name)
            XCTAssertEqual(result.status, .read, name)
            XCTAssertEqual(values(result), ["dc:subject=Paris"], name)
        }
    }

    func testImageWithoutMetadataIsReadWithNoKeyword() throws {
        let result = try readImage(KeywordFixtures.jpeg(), as: "none.jpg")
        XCTAssertEqual(result.status, .read, "lue, sans mot-clé : à ne pas confondre avec « non lue »")
        XCTAssertTrue(result.keywords.isEmpty)
    }

    func testIPTCOnlyKeywordsAreReadAndFlagged() throws {
        let result = try readImage(KeywordFixtures.jpeg(iptc: ["Architecture", "Paris"]), as: "iptc.jpg")
        XCTAssertEqual(result.status, .read)
        XCTAssertEqual(Set(result.keywords.map(\.value)), ["Architecture", "Paris"])
        XCTAssertTrue(result.keywords.allSatisfy { $0.field == .iptcKeywords }, "sans XMP, l'origine IPTC est consignée")
        XCTAssertFalse(result.hasXMP)
        XCTAssertTrue(result.hasIPTC)
    }

    /// Caractérisation (`research.md`, 1 bis) : ImageIO ne fusionne pas XMP et IPTC.
    /// Le mot-clé propre à l'IPTC n'est pas rendu ; les deux drapeaux le signalent.
    func testCharacterization_XMPAndIPTCAreNotMergedByImageIO() throws {
        let result = try readImage(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), iptc: ["Paris"]), as: "both.jpg")
        XCTAssertEqual(values(result), ["dc:subject=Architecture"])
        XCTAssertTrue(result.hasXMP)
        XCTAssertTrue(result.hasIPTC, "la limite est observable : un bloc IPTC existe que la lecture ne rend pas")
        XCTAssertTrue(result.iptcPossiblyUnread, "et elle est signalée")
    }

    func testIPTCWarningIsRaisedOnlyWhenXMPAndIPTCCoexistInAReadImage() throws {
        // XMP seul, IPTC seul, ni l'un ni l'autre : aucun avertissement.
        XCTAssertFalse(try readImage(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Paris"])), as: "xmp.jpg").iptcPossiblyUnread)
        XCTAssertFalse(try readImage(KeywordFixtures.jpeg(iptc: ["Paris"]), as: "iptc.jpg").iptcPossiblyUnread)
        XCTAssertFalse(try readImage(KeywordFixtures.jpeg(), as: "none.jpg").iptcPossiblyUnread)
        // Caractérisation : écrivant un TIFF avec `dc:subject`, ImageIO recopie les mots-clés
        // dans un bloc IPTC. Le fichier a les deux : l'avertissement est levé, alors que tout
        // a été lu. Il sera donc fréquent sur des images passées par un logiciel qui écrit
        // XMP et IPTC (`research.md`, 1 ter). Un PNG écrit de même n'a pas de bloc IPTC.
        XCTAssertTrue(try readImage(KeywordFixtures.image(type: "public.tiff", xmp: XMPFields(dcSubject: ["Paris"])), as: "x.tiff").iptcPossiblyUnread)
        XCTAssertFalse(try readImage(KeywordFixtures.image(type: "public.png", xmp: XMPFields(dcSubject: ["Paris"])), as: "x.png").iptcPossiblyUnread)
        // Les deux, avec ou sans mot-clé XMP : avertissement.
        XCTAssertTrue(try readImage(KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Paris"]), iptc: ["Paris"]), as: "both-same.jpg").iptcPossiblyUnread,
                      "prudent : on ne sait pas si l'IPTC porte autre chose que le XMP")
        XCTAssertTrue(try readImage(KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>3</xmp:Rating>"), iptc: ["Paris"]), as: "norating.jpg").iptcPossiblyUnread)
        // Jamais pour une image non lue ou non prise en charge.
        let cut = try readImage(KeywordFixtures.truncatedJPEG(), as: "cut.jpg")
        XCTAssertFalse(cut.iptcPossiblyUnread)
        XCTAssertFalse(ImageKeywordResult(status: .unsupported, hasXMP: true, hasIPTC: true).iptcPossiblyUnread)
        XCTAssertFalse(ImageKeywordResult(status: .unreadable, hasXMP: true, hasIPTC: true).iptcPossiblyUnread)
    }

    /// Caractérisation : un XMP sans `dc:subject` et un IPTC. ImageIO rend l'IPTC
    /// dans `dc:subject` ; le mot-clé est lu, mais l'avertissement reste levé (on ne
    /// peut pas distinguer ce cas du précédent). L'avertissement est alors en trop,
    /// jamais en moins.
    func testCharacterization_WarningStaysRaisedWhenImageIOHappenedToExposeTheIPTC() throws {
        let result = try readImage(KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>3</xmp:Rating>"), iptc: ["Paris"]), as: "a2.jpg")
        XCTAssertEqual(values(result), ["dc:subject=Paris"])
        XCTAssertTrue(result.iptcPossiblyUnread)
    }

    func testUnsupportedFormatsAreNeverReadAndNeverSaidToHaveNoKeyword() throws {
        try folder.addImage("a.gif", format: .gif)
        try folder.addImage("a.webp", format: .webp)
        XCTAssertEqual(reader.readImage(at: folder.url("a.gif"), fileExtension: "gif").status, .unsupported)
        XCTAssertEqual(reader.readImage(at: folder.url("a.webp"), fileExtension: "WEBP").status, .unsupported)
    }

    func testFileTruncatedInItsHeaderIsUnreadable() throws {
        let result = try readImage(KeywordFixtures.truncatedJPEG(), as: "cut.jpg")
        XCTAssertEqual(result.status, .unreadable)
        XCTAssertTrue(result.keywords.isEmpty)
    }

    func testNotAnImageAndMissingFileAreUnreadable() throws {
        let junk = try folder.addFile("junk.jpg")
        XCTAssertEqual(reader.readImage(at: junk, fileExtension: "jpg").status, .unreadable)
        XCTAssertEqual(reader.readImage(at: folder.url("absent.jpg"), fileExtension: "jpg").status, .unreadable)
    }

    /// Caractérisation (`research.md`, 1 bis (b)) : un JPEG coupé après son en-tête
    /// reste « lisible » pour le système et garde ses mots-clés intacts.
    func testCharacterization_TailTruncatedJPEGKeepsItsKeywords() throws {
        let result = try readImage(KeywordFixtures.tailTruncatedJPEG(xmp: XMPFields(dcSubject: ["Paris"])), as: "tail.jpg")
        XCTAssertEqual(result.status, .read)
        XCTAssertEqual(values(result), ["dc:subject=Paris"])
    }

    // MARK: - Sidecar

    private func readSidecar(_ data: Data, as path: String = "x.xmp") throws -> SidecarKeywordResult {
        reader.readSidecar(at: try KeywordFixtures.write(data, to: path, in: folder))
    }

    func testValidSidecarIsReadWithItsContainer() throws {
        let result = try readSidecar(KeywordFixtures.xmpData(XMPFields(dcSubject: ["Paris"], digiKamTagsList: ["Lieux/Architecture"])))
        guard case let .ok(keywords) = result else { return XCTFail("\(result)") }
        XCTAssertTrue(keywords.allSatisfy { $0.container == .sidecar })
        XCTAssertEqual(keywords.map { "\($0.field.rawValue)=\($0.value)" }.sorted(), ["dc:subject=Paris", "digiKam:TagsList=Lieux/Architecture"])
    }

    func testValidSidecarWithoutKeywordIsOkAndEmpty() throws {
        XCTAssertEqual(try readSidecar(KeywordFixtures.xmpData(XMPFields(extra: "<xmp:Rating>3</xmp:Rating>"))), .ok([]))
    }

    func testTruncatedEmptyAndForeignSidecarsAreUnreadableNeverPartial() throws {
        for (name, data) in [
            ("tronque", KeywordFixtures.truncatedSidecar(XMPFields(dcSubject: ["Architecture", "Paris"]))),
            ("vide", Data()),
            ("texte", Data("pas du XML".utf8)),
            ("xml-sans-xmp", Data("<a><b/></a>".utf8)),
        ] {
            let result = try readSidecar(data, as: "\(name).xmp")
            if case .unreadable = result { continue }
            if name == "xml-sans-xmp", case let .ok(keywords) = result, keywords.isEmpty { continue } // XML valide sans mot-clé
            XCTFail("\(name) : \(result)")
        }
    }

    func testUnicodeInSidecarIsKept() throws {
        let result = try readSidecar(KeywordFixtures.xmpData(XMPFields(dcSubject: ["\u{00C9}glise", "Caf\u{00E9} & <Bar>", "日本"])))
        guard case let .ok(keywords) = result else { return XCTFail("\(result)") }
        XCTAssertEqual(Set(keywords.map(\.value)), ["\u{00C9}glise", "Caf\u{00E9} & <Bar>", "日本"])
    }

    // MARK: - Lecture seule

    func testReadingNeverModifiesAnyFile() throws {
        try KeywordFixtures.populate(folder)
        let before = try folder.snapshot()
        let reader = MetadataReader()
        for (path, _) in before {
            let url = folder.url(path)
            if path.hasSuffix(".xmp") { _ = reader.readSidecar(at: url) } else { _ = reader.readImage(at: url, fileExtension: url.pathExtension) }
        }
        XCTAssertEqual(try folder.snapshot(), before, "taille et date de chaque fichier inchangées, aucun fichier créé")
    }
}
