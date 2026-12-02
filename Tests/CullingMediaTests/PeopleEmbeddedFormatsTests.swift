import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// Ce que `MetadataReader.readImageWithPeople` (la voie de production) lit dans une image **embarquée**, format par
/// format (`specs/006-people-from-metadata/research.md`, 3.3). Fichiers **synthétiques** écrits dans un dossier
/// temporaire : ces tests prouvent ce que ces fichiers contiennent, pas ce qu'écrivent digiKam ou un autre outil.
///
/// Chaque cas est lu sous deux formes pour JPEG-assemblé / TIFF / PNG / HEIC : écrit par ImageIO, et « étranger »
/// (octets XMP remplacés sur place, ImageIO n'a jamais re-sérialisé le paquet avant la lecture).
final class PeopleEmbeddedFormatsTests: XCTestCase {
    private var folder: TemporaryLibrary!

    override func setUpWithError() throws { folder = try TemporaryLibrary(prefix: "culling-people-embedded") }
    override func tearDown() { folder.remove() }

    private enum Route: String, CaseIterable { case written, foreign }

    private func file(_ format: PeopleImages.Format, _ route: Route, _ fragments: [PeopleXMP.Fragment]) throws -> URL {
        let packet = PeopleXMP.packet(fragments)
        let data: Data
        switch (format, route) {
        case (.jpeg, _), (_, .written):
            guard case let .written(bytes) = try PeopleImages.image(format, packet: packet) else {
                throw XCTSkip("ImageIO n'a pas pu fabriquer l'image \(format.rawValue) : ce cas n'est pas prouvé ici.")
            }
            data = bytes
        case (_, .foreign):
            guard case let .written(bytes) = try PeopleImages.foreignImage(format, packet: packet) else {
                throw XCTSkip("Image étrangère \(format.rawValue) impossible à fabriquer : ce cas n'est pas prouvé ici.")
            }
            data = bytes
        }
        return try KeywordFixtures.write(data, to: "\(format.rawValue)-\(route.rawValue)-\(UUID().uuidString.prefix(6)).\(format.fileExtension)", in: folder)
    }

    private func read(_ url: URL, _ format: PeopleImages.Format) -> (ImageKeywordResult, PeopleExtraction) {
        let result = MetadataReader().readImageWithPeople(at: url, fileExtension: format.fileExtension)
        return (result.keywords, result.people ?? PeopleExtraction())
    }

    private func names(_ extraction: PeopleExtraction, _ schema: PersonSchema) -> [String] {
        extraction.people.filter { $0.schema == schema }.map(\.value).sorted()
    }

    private func face(_ name: String, x: Double = 0.5) -> PeopleRegion { PeopleRegion(name: name, x: x, y: 0.5, w: 0.2, h: 0.3) }

    private let reliable: [PeopleImages.Format] = [.jpeg, .tiff, .png]

    func testMWGMicrosoftAndPersonInImageAreReadInJPEGTIFFAndPNG() throws {
        for format in reliable {
            for route in Route.allCases {
                let mwg = read(try file(format, route, [PeopleXMP.mwg([face("Camille", x: 0.3), face("Thomas", x: 0.7)])]), format)
                XCTAssertEqual(mwg.0.status, .read, "\(format) \(route)")
                XCTAssertEqual(names(mwg.1, .mwg), ["Camille", "Thomas"], "MWG \(format) \(route)")
                XCTAssertFalse(mwg.1.mwgNamesUnsupported || mwg.1.regionsNotInterpreted, "aucune limite pour \(format) \(route)")

                let microsoft = read(try file(format, route, [PeopleXMP.microsoft([PeopleRegion(name: "Sophie", type: nil, x: 0.1, y: 0.1, w: 0.2, h: 0.3)])]), format)
                XCTAssertEqual(names(microsoft.1, .mp), ["Sophie"], "Microsoft \(format) \(route)")

                let iptc = read(try file(format, route, [PeopleXMP.personInImage(["Thomas", "\u{00C9}lo\u{00EF}se"])]), format)
                XCTAssertEqual(names(iptc.1, .iptc), ["Thomas", "\u{00C9}lo\u{00EF}se"].sorted(), "PersonInImage \(format) \(route)")
                XCTAssertTrue(iptc.1.people.allSatisfy { $0.container == .image })
            }
        }
    }

    func testHEICReadsMicrosoftAndPersonInImageButFlagsTheMWGLimitInsteadOfConcluding() throws {
        for route in Route.allCases {
            let microsoft = read(try file(.heic, route, [PeopleXMP.microsoft([PeopleRegion(name: "Sophie", type: nil, x: 0.1, y: 0.1, w: 0.2, h: 0.3)])]), .heic)
            XCTAssertEqual(names(microsoft.1, .mp), ["Sophie"], "Microsoft HEIC \(route)")
            XCTAssertFalse(microsoft.1.mwgNamesUnsupported, "sans région MWG, pas de limite")

            let iptc = read(try file(.heic, route, [PeopleXMP.personInImage(["Thomas"])]), .heic)
            XCTAssertEqual(names(iptc.1, .iptc), ["Thomas"], "PersonInImage HEIC \(route)")

            let mwg = read(try file(.heic, route, [PeopleXMP.mwg([face("Camille")])]), .heic)
            XCTAssertTrue(mwg.1.mwgNamesUnsupported, "limite MWG signalée pour HEIC \(route)")
            XCTAssertEqual(names(mwg.1, .mwg), [], "le nom MWG n'est pas lu : jamais inventé")

            // Les noms lus ailleurs sont conservés avec la limite.
            let both = read(try file(.heic, route, [PeopleXMP.mwg([face("Camille")]), PeopleXMP.personInImage(["Thomas"])]), .heic)
            XCTAssertTrue(both.1.mwgNamesUnsupported)
            XCTAssertEqual(names(both.1, .iptc), ["Thomas"])
        }
    }

    func testGIFAndWebPEmbeddedXMPIsNotReadAtAll() throws {
        for ext in ["gif", "webp"] {
            let url = try KeywordFixtures.write(Data("pas une image".utf8), to: "x.\(ext)", in: folder)
            let result = MetadataReader().readImageWithPeople(at: url, fileExtension: ext)
            XCTAssertEqual(result.keywords.status, .unsupported, ext)
            XCTAssertEqual(result.people, PeopleExtraction(), "\(ext) : aucune personne lue depuis l'image")
        }
    }
}
