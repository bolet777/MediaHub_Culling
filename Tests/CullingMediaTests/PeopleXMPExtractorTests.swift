import CullingCore
@testable import CullingMedia
import CullingTestSupport
import XCTest

/// L'extracteur pur (`PeopleXMPExtractor`) : des octets en entrée, rien d'autre. Paquets **écrits par nous**
/// (`PeopleFixtures.swift`) : ils prouvent la lecture de ces formes, pas ce qu'écrit un logiciel donné.
final class PeopleXMPExtractorTests: XCTestCase {
    private let regions = [
        PeopleRegion(name: "Camille", x: 0.30, y: 0.40, w: 0.10, h: 0.15),
        PeopleRegion(name: "Thomas", x: 0.70, y: 0.45, w: 0.10, h: 0.15),
    ]

    private func extract(_ packet: Data, container: KeywordContainer = .image, reliable: Bool = true) -> PeopleExtraction? {
        PeopleXMPExtractor.extract(from: packet, container: container, mwgNamesReliable: reliable)
    }

    private func names(_ extraction: PeopleExtraction?) -> [String] { extraction?.people.map(\.value) ?? [] }

    private func xmp(_ inner: String, namespaces: String = "") -> Data {
        Data("""
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
            <rdf:Description rdf:about=""\(namespaces)>\(inner)</rdf:Description></rdf:RDF></x:xmpmeta>
            """.utf8)
    }

    // MARK: - Formes

    func testMWGInTheFourRDFSerializations() throws {
        for form in PeopleRDFForm.allCases {
            let result = try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.mwg(regions, form: form)])), form.rawValue)
            XCTAssertEqual(names(result), ["Camille", "Thomas"], form.rawValue)
            XCTAssertEqual(result.people.map(\.schema), [.mwg, .mwg])
            XCTAssertEqual(result.people.map(\.ord), [0, 1])
            XCTAssertEqual(result.people.first?.region, RawRegion(anchor: .center, x: 0.3, y: 0.4, w: 0.1, h: 0.15), form.rawValue)
            XCTAssertFalse(result.regionsNotInterpreted)
            XCTAssertFalse(result.mwgNamesUnsupported)
        }
    }

    func testMicrosoftInTheFourRDFSerializationsWithCornerAnchor() throws {
        for form in PeopleRDFForm.allCases {
            let result = try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.microsoft(regions, form: form)])), form.rawValue)
            XCTAssertEqual(names(result), ["Camille", "Thomas"], form.rawValue)
            XCTAssertEqual(result.people.first?.region, RawRegion(anchor: .corner, x: 0.3, y: 0.4, w: 0.1, h: 0.15), form.rawValue)
        }
        let nameOnly = try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.microsoft(regions, withRectangle: false)])))
        XCTAssertEqual(names(nameOnly), ["Camille", "Thomas"])
        XCTAssertNil(nameOnly.people.first?.region, "un nom sans rectangle reste un nom, sans zone")
    }

    func testPersonInImageIsAFlatListOfNames() throws {
        let result = try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.personInImage(["Camille", "\u{00C9}lo\u{00EF}se", "  ", ""])])))
        XCTAssertEqual(names(result), ["Camille", "\u{00C9}lo\u{00EF}se"], "les entrées vides sont ignorées")
        XCTAssertEqual(Set(result.people.map(\.schema)), [.iptc])
        XCTAssertEqual(result.people.map(\.isRegion), [false, false])
        XCTAssertNil(extract(PeopleXMP.packet([PeopleXMP.personInImage([])]))?.people.first)
    }

    func testAKeywordIsNeverAPerson() throws {
        let result = try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.keywords(["Camille", "People/Thomas", "Personne: Sophie"])])))
        XCTAssertEqual(result, PeopleExtraction())
    }

    func testAnotherPrefixForTheSameNamespaceIsStillRead() throws {
        for form in PeopleRDFForm.allCases {
            let fragment = PeopleXMP.mwg(regions, form: form, prefix: "regions", areaPrefix: "zone", dimPrefix: "dims")
            XCTAssertEqual(names(extract(PeopleXMP.packet([fragment]))), ["Camille", "Thomas"], form.rawValue)
        }
    }

    // MARK: - Résolution des préfixes (redéfinition dans les éléments imbriqués)

    private let mwg = "http://www.metadataworkinggroup.com/schemas/regions/"
    private let area = "http://ns.adobe.com/xmp/sType/Area#"

    private func faceItem(_ prefix: String, _ name: String) -> String {
        "<rdf:li rdf:parseType=\"Resource\"><\(prefix):Type>Face</\(prefix):Type><\(prefix):Name>\(name)</\(prefix):Name></rdf:li>"
    }

    func testAPrefixBoundToAnotherNamespaceAtTheRootIsReboundToMWGInANestedElement() throws {
        let packet = xmp(
            "<r:Regions xmlns:r=\"\(mwg)\" rdf:parseType=\"Resource\"><r:RegionList><rdf:Bag>\(faceItem("r", "Camille"))</rdf:Bag></r:RegionList></r:Regions>",
            namespaces: " xmlns:r=\"urn:autre-chose\""
        )
        XCTAssertEqual(names(extract(packet)), ["Camille"], "le préfixe `r` désigne l'URI MWG là où il est déclaré en dernier")
    }

    func testAPrefixRedefinedInANestedElementNoLongerMeansMWGThereAndRecoversAfterwards() throws {
        let item = "<rdf:li rdf:parseType=\"Resource\" xmlns:r=\"urn:autre-chose\"><r:Type>Face</r:Type><r:Name>Intrus</r:Name></rdf:li>"
        let packet = xmp(
            "<r:Regions rdf:parseType=\"Resource\"><r:RegionList><rdf:Bag>\(item)\(faceItem("r", "Thomas"))</rdf:Bag></r:RegionList></r:Regions>",
            namespaces: " xmlns:r=\"\(mwg)\""
        )
        let result = try XCTUnwrap(extract(packet))
        XCTAssertEqual(names(result), ["Thomas"], "l'entrée redéfinie n'a ni type ni nom MWG (ignorée) ; la suivante retrouve la portée d'origine")
        XCTAssertEqual(result.people.map(\.ord), [1], "le rang suit l'ordre du fichier")
    }

    func testDefaultNamespaceAndUnboundPrefixes() throws {
        let packet = xmp(
            "<Regions xmlns=\"\(mwg)\" rdf:parseType=\"Resource\"><RegionList><rdf:Bag><rdf:li rdf:parseType=\"Resource\"><Type>Face</Type><Name>Sophie</Name></rdf:li></rdf:Bag></RegionList></Regions>"
        )
        XCTAssertEqual(names(extract(packet)), ["Sophie"], "espace de noms par défaut")
        let unbound = xmp("<ghost:Regions><ghost:RegionList><rdf:Bag><rdf:li><ghost:Name>X</ghost:Name></rdf:li></rdf:Bag></ghost:RegionList></ghost:Regions>")
        XCTAssertEqual(extract(unbound), PeopleExtraction(), "un préfixe jamais déclaré ne désigne aucun espace connu : rien n'est lu")
    }

    func testAnAttributeIsResolvedByItsOwnPrefixNotByTheElementOne() throws {
        let item = "<rdf:li xmlns:z=\"urn:ailleurs\" z:Name=\"Intrus\" r:Type=\"Face\" r:Name=\"Camille\"/>"
        let packet = xmp(
            "<r:Regions rdf:parseType=\"Resource\"><r:RegionList><rdf:Bag>\(item)</rdf:Bag></r:RegionList></r:Regions>",
            namespaces: " xmlns:r=\"\(mwg)\""
        )
        XCTAssertEqual(names(extract(packet)), ["Camille"])
    }

    // MARK: - Types de région, noms vides

    func testOnlyFaceRegionsGiveAPerson() throws {
        let packet = PeopleXMP.packet([PeopleXMP.mwg([
            PeopleRegion(name: "Rex", type: "Pet"), PeopleRegion(name: "Focus", type: "Focus"),
            PeopleRegion(name: "Code", type: "BarCode"), PeopleRegion(name: "Sans type", type: nil),
            PeopleRegion(name: "Inconnu", type: "Mystère"), PeopleRegion(name: "Camille"),
        ])])
        let result = try XCTUnwrap(extract(packet))
        XCTAssertEqual(names(result), ["Camille"], "ni comptés ni signalés")
        XCTAssertFalse(result.regionsNotInterpreted)
    }

    func testAFaceWithoutANameIsKeptAsAnEmptyRegionEntry() throws {
        let result = try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.mwg([PeopleRegion(name: nil), PeopleRegion(name: "")])])))
        XCTAssertEqual(result.people.map(\.value), ["", ""])
        XCTAssertEqual(result.people.map(\.isRegion), [true, true])
    }

    // MARK: - Régions non interprétées, listes vides

    func testAnEmptyRegionListIsNotAFailure() throws {
        let result = try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.mwg([])])))
        XCTAssertEqual(result, PeopleExtraction())
        let microsoft = try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.microsoft([])])))
        XCTAssertEqual(microsoft, PeopleExtraction())
    }

    func testRegionsWithContentButNoRegionRaiseTheLimitation() throws {
        let packet = PeopleXMP.packet([PeopleXMP.opaqueRegions()])
        let result = try XCTUnwrap(extract(packet))
        XCTAssertTrue(result.regionsNotInterpreted)
        XCTAssertEqual(result.people, [])
        let microsoft = xmp(
            "<MP:RegionInfo rdf:parseType=\"Resource\"><MPRI:Regions><MP:Weird>x</MP:Weird></MPRI:Regions></MP:RegionInfo>",
            namespaces: " xmlns:MP=\"http://ns.microsoft.com/photo/1.2/\" xmlns:MPRI=\"http://ns.microsoft.com/photo/1.2/t/RegionInfo#\""
        )
        XCTAssertTrue(try XCTUnwrap(extract(microsoft)).regionsNotInterpreted)
    }

    // MARK: - Limite HEIC et HEIF

    func testUnreliableMWGNamesAreNotInterpretedAndFlagged() throws {
        let packet = PeopleXMP.packet([
            PeopleXMP.mwg(regions),
            PeopleXMP.microsoft([PeopleRegion(name: "Sophie", type: nil)]),
            PeopleXMP.personInImage(["Éloïse"]),
        ])
        let result = try XCTUnwrap(extract(packet, reliable: false))
        XCTAssertTrue(result.mwgNamesUnsupported)
        XCTAssertEqual(names(result), ["Sophie", "Éloïse"], "les noms des autres structures sont conservés ; aucun nom MWG")
        let reliable = try XCTUnwrap(extract(packet, reliable: true))
        XCTAssertFalse(reliable.mwgNamesUnsupported)
        XCTAssertEqual(names(reliable), ["Camille", "Thomas", "Sophie", "Éloïse"])
        // Sans élément de régions MWG, il n'y a rien à signaler.
        XCTAssertFalse(try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.personInImage(["X"])]), reliable: false)).mwgNamesUnsupported)
    }

    // MARK: - Paquets mal formés et bornes

    func testMalformedOrEmptyPacketsInventNothing() {
        let whole = PeopleXMP.packet([PeopleXMP.mwg(regions)])
        XCTAssertNil(extract(Data(whole.prefix(whole.count / 2))), "tronqué")
        XCTAssertNil(extract(Data()), "vide")
        XCTAssertNil(extract(Data("pas du XML".utf8)))
        XCTAssertNil(extract(Data("<a><b></a>".utf8)), "balises croisées")
    }

    func testDepthIsBounded() {
        let deep = String(repeating: "<a>", count: PeopleXMPExtractor.maxDepth + 5) + String(repeating: "</a>", count: PeopleXMPExtractor.maxDepth + 5)
        XCTAssertNil(extract(Data(deep.utf8)))
        let fine = String(repeating: "<a>", count: 10) + String(repeating: "</a>", count: 10)
        XCTAssertEqual(extract(Data(fine.utf8)), PeopleExtraction())
    }

    func testOversizePacketIsRefused() {
        XCTAssertNil(extract(Data(count: PeopleXMPExtractor.maxPacketBytes + 1)))
    }

    // MARK: - Entités externes

    func testExternalEntitiesAreNeverResolved() throws {
        let folder = try TemporaryLibrary(prefix: "culling-people-entity")
        defer { folder.remove() }
        let secret = try KeywordFixtures.write(Data("SECRET-MARQUEUR-ENTITE".utf8), to: "secret.txt", in: folder)
        let packet = Data("""
            <?xml version="1.0"?>
            <!DOCTYPE x:xmpmeta [<!ENTITY fuite SYSTEM "\(secret.absoluteString)">]>
            <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
            <rdf:Description rdf:about="" xmlns:i="\(PeopleXMPExtractor.URI.iptcExt)">\
            <i:PersonInImage><rdf:Bag><rdf:li>&fuite;</rdf:li><rdf:li>Camille</rdf:li></rdf:Bag></i:PersonInImage>\
            </rdf:Description></rdf:RDF></x:xmpmeta>
            """.utf8)
        let result = extract(packet)
        XCTAssertFalse(names(result).joined().contains("SECRET-MARQUEUR-ENTITE"), "le contenu du fichier désigné ne doit jamais apparaître")
        XCTAssertFalse(String(data: packet, encoding: .utf8)!.isEmpty)
    }

    func testTheParserIsConfiguredWithoutNamespaceProcessingAndWithoutExternalEntities() {
        // Sur ce système, l'entité n'est pas chargée même quand le réglage est vrai : le test de comportement
        // ci-dessus ne distingue donc pas les deux réglages. Celui-ci garde le réglage lui-même.
        let parser = PeopleXMPExtractor.makeParser(for: Data("<x/>".utf8))
        XCTAssertFalse(parser.shouldResolveExternalEntities)
        XCTAssertFalse(parser.shouldProcessNamespaces)
        XCTAssertFalse(parser.shouldReportNamespacePrefixes)
    }

    func testInternalEntitiesDoNotExplodeTheReader() {
        // Expansion d'entités internes imbriquées (« milliard de rires ») : l'analyseur de Foundation les borne ;
        // on constate qu'aucun nom n'est inventé et que l'appel rend la main.
        let packet = Data("""
            <?xml version="1.0"?>
            <!DOCTYPE x [<!ENTITY a "aaaaaaaaaa"><!ENTITY b "&a;&a;&a;&a;&a;&a;&a;&a;&a;&a;"><!ENTITY c "&b;&b;&b;&b;&b;&b;&b;&b;&b;&b;"><!ENTITY d "&c;&c;&c;&c;&c;&c;&c;&c;&c;&c;">]>
            <x>&d;</x>
            """.utf8)
        let result = extract(packet)
        XCTAssertTrue(result == nil || result == PeopleExtraction())
    }

    // MARK: - Nombres

    func testNumbersAreReadWithoutLocaleAndBadValuesGiveANilGeometry() throws {
        let badNumber = PeopleXMP.packet([PeopleXMP.mwg([PeopleRegion(name: "Camille", x: .nan)])])
        _ = extract(badNumber)  // `nan` s'écrit « nan » : non numérique pour un lecteur sans locale
        let comma = xmp(
            "<r:Regions rdf:parseType=\"Resource\"><r:RegionList><rdf:Bag><rdf:li rdf:parseType=\"Resource\"><r:Type>Face</r:Type><r:Name>Camille</r:Name><r:Area rdf:parseType=\"Resource\"><s:x>0,5</s:x><s:y>0.5</s:y><s:w>0.2</s:w><s:h>0.2</s:h><s:unit>normalized</s:unit></r:Area></rdf:li></rdf:Bag></r:RegionList></r:Regions>",
            namespaces: " xmlns:r=\"\(mwg)\" xmlns:s=\"\(area)\""
        )
        let region = try XCTUnwrap(extract(comma)?.people.first?.region)
        XCTAssertNil(region.x, "« 0,5 » n'est pas un nombre pour un lecteur sans locale")
        XCTAssertEqual(region.y, 0.5)
        let pixels = xmp(
            "<r:Regions rdf:parseType=\"Resource\"><r:RegionList><rdf:Bag><rdf:li rdf:parseType=\"Resource\"><r:Type>Face</r:Type><r:Name>Camille</r:Name><r:Area rdf:parseType=\"Resource\"><s:x>10</s:x><s:y>10</s:y><s:w>5</s:w><s:h>5</s:h><s:unit>pixel</s:unit></r:Area></rdf:li></rdf:Bag></r:RegionList></r:Regions>",
            namespaces: " xmlns:r=\"\(mwg)\" xmlns:s=\"\(area)\""
        )
        XCTAssertNil(try XCTUnwrap(extract(pixels)?.people.first?.region).x, "seule l'unité « normalized » est connue")
    }

    func testTheContainerIsRecorded() throws {
        let result = try XCTUnwrap(extract(PeopleXMP.packet([PeopleXMP.mwg(regions)]), container: .sidecar))
        XCTAssertEqual(Set(result.people.map(\.container)), [.sidecar])
    }
}
