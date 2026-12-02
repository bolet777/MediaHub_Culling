import CullingTestSupport
import Foundation
import ImageIO
import XCTest

// Slice 006, T002 et T003 : ESSAI BORNÉ, aucun code de production.
//
// T002 : ce qu'ImageIO expose des structures XMP imbriquées d'une image, par format et par voie.
//        Ces tests ENREGISTRENT ce que fait le système (lignes « PROBE| » sur la sortie standard) ;
//        ils n'échouent pas sur un constat défavorable : le constat est le résultat.
// T003 : un `XMLParser`, avec résolution des espaces de noms faite par nous, lu PAR URI, sait-il lire les quatre sérialisations RDF ?
//        Le « prototype » ci-dessous est JETABLE : l'extracteur de production sera écrit à T011.
//
// Données : paquets XMP synthétiques (`PeopleFixtures.swift`), images fabriquées dans un dossier
// temporaire supprimé en fin de test. Aucune bibliothèque, image ni sidecar réels.

final class PeopleImageIOProbeTests: XCTestCase {
    private var folder: TemporaryLibrary!

    override func setUpWithError() throws { folder = try TemporaryLibrary(prefix: "culling-people-probe") }
    override func tearDown() { folder.remove() }

    // MARK: - Paquets d'essai

    private let regions = [
        PeopleRegion(name: "Camille", x: 0.30, y: 0.40, w: 0.10, h: 0.15),
        PeopleRegion(name: "Thomas", x: 0.70, y: 0.45, w: 0.10, h: 0.15),
    ]

    private struct Case {
        let id: String
        let packet: Data
        /// Chemins de lecture à essayer (syntaxe ImageIO) pour retrouver un nom.
        let paths: [String]
        let expectedName: String
    }

    private func cases() -> [Case] {
        var out: [Case] = []
        for form in PeopleRDFForm.allCases {
            out.append(Case(
                id: "mwg-\(form.rawValue)",
                packet: PeopleXMP.packet([PeopleXMP.mwg(regions, form: form)]),
                paths: [
                    "mwg-rs:Regions.RegionList[0].Name",
                    "mwg-rs:Regions.RegionList[1].Name",
                ],
                expectedName: "Camille"
            ))
        }
        out.append(Case(
            id: "mp-parseType",
            packet: PeopleXMP.packet([PeopleXMP.microsoft(regions)]),
            paths: [
                "MP:RegionInfo.Regions[0].PersonDisplayName",
                "MP:RegionInfo.Regions[1].PersonDisplayName",
            ],
            expectedName: "Camille"
        ))
        out.append(Case(
            id: "iptc-personInImage",
            packet: PeopleXMP.packet([PeopleXMP.personInImage(["Camille", "Thomas"])]),
            paths: ["Iptc4xmpExt:PersonInImage[0]", "iptcExt:PersonInImage[0]", "Iptc4xmpExt:PersonInImage[1]"],
            expectedName: "Camille"
        ))
        return out
    }

    // MARK: - T002 : ImageIO, par format et par voie

    private func describe(_ tag: CGImageMetadataTag) -> String {
        let name = (CGImageMetadataTagCopyName(tag) as String?) ?? "?"
        let prefix = (CGImageMetadataTagCopyPrefix(tag) as String?) ?? "?"
        let type = CGImageMetadataTagGetType(tag)
        let kind: String
        switch type {
        case .string: kind = "string"
        case .structure: kind = "struct"
        case .arrayUnordered: kind = "bag"
        case .arrayOrdered: kind = "seq"
        case .alternateArray: kind = "alt"
        case .alternateText: kind = "alttext"
        default: kind = "default"
        }
        return "\(prefix):\(name)(\(kind))"
    }

    private func stringValues(of tag: CGImageMetadataTag) -> [String] {
        guard let value = CGImageMetadataTagCopyValue(tag) else { return [] }
        if let text = value as? String { return [text] }
        if let list = value as? [CGImageMetadataTag] { return list.flatMap { stringValues(of: $0) } }
        if let dictionary = value as? [String: Any] {
            return dictionary.values.flatMap { item -> [String] in
                if CFGetTypeID(item as CFTypeRef) == CGImageMetadataTagGetTypeID() { return stringValues(of: item as! CGImageMetadataTag) }
                if let text = item as? String { return [text] }
                return []
            }
        }
        return []
    }

    func testT002ImageIOExposureOfNestedPeopleStructures() throws {
        var rows: [String] = []
        for format in PeopleImages.Format.allCases {
            for item in cases() {
              for route in ["written", "foreign"] {
                if format == .jpeg && route == "foreign" { continue }  // JPEG : déjà assemblé octet par octet
                var cells = ["PROBE", format.rawValue, route, item.id]
                let fileData: Data
                if route == "foreign" {
                    let patched = try PeopleImages.foreignImage(format, packet: item.packet)
                    guard case let .written(data) = patched else {
                        cells.append("write=\(patched)")
                        rows.append(cells.joined(separator: "|"))
                        continue
                    }
                    fileData = data
                } else {
                    let outcome = try PeopleImages.image(format, packet: item.packet)
                    guard case let .written(data) = outcome else {
                        cells.append("write=\(outcome == .packetRejectedByImageIO ? "packet-rejected-by-ImageIO" : "encoder-failed")")
                        rows.append(cells.joined(separator: "|"))
                        continue
                    }
                    fileData = data
                }
                let url = try KeywordFixtures.write(fileData, to: "probe-\(format.rawValue)-\(route)-\(item.id).\(format.fileExtension)", in: folder)
                cells.append("write=ok")
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else {
                    cells.append("metadata=none")
                    rows.append(cells.joined(separator: "|"))
                    continue
                }
                // (b) balises de premier niveau
                let top = (CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag]) ?? []
                let interesting = top.map(describe).filter {
                    $0.contains("Regions") || $0.contains("RegionInfo") || $0.contains("PersonInImage")
                }
                cells.append("top=\(interesting.isEmpty ? "-" : interesting.joined(separator: ","))")
                // (b') énumération récursive : une valeur de chaîne contient-elle le nom attendu ?
                var recursiveHit = false
                var recursivePaths = 0
                CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, [kCGImageMetadataEnumerateRecursively: true] as CFDictionary) { path, tag in
                    let pathText = path as String
                    if pathText.contains("Region") || pathText.contains("PersonInImage") {
                        recursivePaths += 1
                        if self.stringValues(of: tag).contains(item.expectedName) { recursiveHit = true }
                    }
                    return true
                }
                cells.append("recursive=\(recursiveHit ? "name-found" : "no-name")(\(recursivePaths) paths)")
                // (b'') valeur de la balise de premier niveau, lue en profondeur
                let deepHit = top.contains { tag in
                    let text = describe(tag)
                    let isPeopleTag = text.contains("Regions") || text.contains("RegionInfo") || text.contains("PersonInImage")
                    return isPeopleTag && stringValues(of: tag).contains(item.expectedName)
                }
                cells.append("topValue=\(deepHit ? "name-found" : "no-name")")
                // (c) accès par chemin
                var pathHits: [String] = []
                for path in item.paths {
                    if let value = CGImageMetadataCopyStringValueWithPath(metadata, nil, path as CFString) as String? {
                        pathHits.append("\(path)=\(value)")
                    }
                }
                cells.append("path=\(pathHits.isEmpty ? "none" : pathHits.joined(separator: ";"))")
                // (d) re-sérialisation
                if let serialized = CGImageMetadataCreateXMPData(metadata, nil) as Data?,
                   let text = String(data: serialized, encoding: .utf8) {
                    let hasStructure = text.contains("Regions") || text.contains("RegionInfo") || text.contains("PersonInImage")
                    cells.append("serialized=\(text.contains(item.expectedName) ? "name-found" : "no-name")/\(hasStructure ? "structure-kept" : "structure-lost")")
                } else {
                    cells.append("serialized=none")
                }
                rows.append(cells.joined(separator: "|"))
              }
            }
        }
        rows.forEach { print($0) }
        XCTAssertEqual(rows.count, (PeopleImages.Format.allCases.count * 2 - 1) * cases().count)
    }

    /// Diagnostic ciblé : pourquoi le HEIC « perd » les noms MWG alors que la structure est gardée ?
    func testT002HEICMWGDiagnostic() throws {
        for item in cases() where item.id == "mwg-nestedDescriptions" || item.id == "mwg-attributes" {
            guard case let .written(data) = try PeopleImages.image(.heic, packet: item.packet) else { continue }
            let url = try KeywordFixtures.write(data, to: "diag-\(item.id).heic", in: folder)
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else { continue }
            var lines: [String] = []
            CGImageMetadataEnumerateTagsUsingBlock(metadata, nil, [kCGImageMetadataEnumerateRecursively: true] as CFDictionary) { path, tag in
                if (path as String).contains("Region") {
                    lines.append("  \(path as String) = \(self.describe(tag)) \(self.stringValues(of: tag))")
                }
                return true
            }
            print("DIAG|heic|\(item.id)|\n" + lines.joined(separator: "\n"))
            if let serialized = CGImageMetadataCreateXMPData(metadata, nil) as Data?, let text = String(data: serialized, encoding: .utf8) {
                print("DIAGXMP|heic|\(item.id)|\(text.filter { !$0.isNewline })")
            }
        }
    }

    /// T004 : la voie « re-sérialisation » (`CGImageMetadataCreateXMPData`) redonne un paquet que le MÊME
    /// extracteur lit-il que pour un sidecar ? Un seul chemin d'interprétation pour image et sidecar.
    func testT004ReserializedPacketIsReadByTheSamePrototype() throws {
        var rows: [String] = []
        for format in PeopleImages.Format.allCases {
            for item in cases() {
                guard case let .written(data) = try PeopleImages.image(format, packet: item.packet) else { continue }
                let url = try KeywordFixtures.write(data, to: "t004-\(format.rawValue)-\(item.id).\(format.fileExtension)", in: folder)
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
                      let serialized = CGImageMetadataCreateXMPData(metadata, nil) as Data? else { continue }
                let result = parse(serialized)
                let names = result.found.compactMap(\.name)
                rows.append("PROBE4|\(format.rawValue)|\(item.id)|wellFormed=\(result.wellFormed)|names=\(names.joined(separator: ","))|regionsSeen=\(result.regions)")
                let expected = item.id.hasPrefix("iptc") ? ["Camille", "Thomas"] : ["Camille", "Thomas"]
                if format == .heic && item.id.hasPrefix("mwg") {
                    XCTAssertTrue(names.isEmpty, "HEIC + MWG : les noms sont perdus par ImageIO, le paquet re-sérialisé ne les contient pas")
                    XCTAssertTrue(result.regions, "…mais l'élément Regions est vu : état « zones non lues », pas « aucune personne »")
                } else {
                    XCTAssertEqual(names, expected, "\(format.rawValue) \(item.id)")
                }
            }
        }
        rows.forEach { print($0) }
    }

    /// HEIF : aucun encodeur `public.heif` sur ce système (essai : l'écriture échoue). Fixture ADAPTÉE : un HEIC
    /// (paquet substitué sur place) dont la marque principale `ftyp` est remplacée par `mif1` (marque HEIF générique)
    /// et dont l'extension est `.heif`. C'est le même conteneur, les mêmes octets XMP ; ce n'est PAS un HEIF
    /// produit par un autre encodeur (Android, AVIF, etc.), non essayé.
    func testT002HEIFAdaptedFixture() throws {
        for item in cases() {
            guard case let .written(heic) = try PeopleImages.foreignImage(.heic, packet: item.packet) else { continue }
            var data = heic
            guard let ftyp = data.range(of: Data("ftyp".utf8)) else { XCTFail("ftyp absent"); continue }
            data.replaceSubrange(ftyp.upperBound..<(ftyp.upperBound + 4), with: Data("mif1".utf8))
            let url = try KeywordFixtures.write(data, to: "heif-\(item.id).heif", in: folder)
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else {
                print("PROBEHEIF|\(item.id)|metadata=none")
                continue
            }
            let top = (CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag]) ?? []
            let found = top.contains { stringValues(of: $0).contains(item.expectedName) }
            let type = (CGImageSourceGetType(source) as String?) ?? "?"
            print("PROBEHEIF|\(item.id)|type=\(type)|name=\(found ? "found" : "lost")|regionsTag=\(top.contains { describe($0).contains("Regions") })")
        }
    }

    // MARK: - T003 : XMLParser par URI (prototype JETABLE)

    private struct Found: Equatable {
        var schema: String
        var name: String?
        var type: String?
        var rect: [String: String]
    }

    private final class ProbeParser: NSObject, XMLParserDelegate {
        var found: [Found] = []
        var regionsElementSeen = false
        var regionInfoElementSeen = false
        private var stack: [(uri: String, local: String)] = []
        private var item: Found?
        private var itemSchema: String?
        private var text: String?
        private var textKey: String?
        /// CONSTAT (essai) : sur ce système, `XMLParser` n'appelle PAS `didStartMappingPrefix` et ne donne
        /// pas l'URI des ATTRIBUTS (clés = noms qualifiés). On tient donc nous-mêmes la table préfixe → URI,
        /// à partir des attributs `xmlns` (analyseur SANS traitement d'espaces de noms, qui les expose).
        private var prefixes: [String: String] = [:]
        private var scopes: [[(prefix: String, previous: String?)]] = []

        private func resolve(_ qualified: String, isAttribute: Bool) -> (uri: String, local: String)? {
            let parts = qualified.split(separator: ":", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                guard let uri = prefixes[parts[0]] else { return nil }
                return (uri, parts[1])
            }
            if isAttribute { return nil }
            return (prefixes[""] ?? "", qualified)
        }

        private func inside(_ uri: String, _ local: String) -> Bool { stack.contains { $0.uri == uri && $0.local == local } }

        func parser(_ parser: XMLParser, didStartElement qualifiedElement: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            var scope: [(prefix: String, previous: String?)] = []
            for (key, value) in attributeDict {
                if key == "xmlns" { scope.append(("", prefixes[""])); prefixes[""] = value }
                else if key.hasPrefix("xmlns:") {
                    let prefix = String(key.dropFirst(6))
                    scope.append((prefix, prefixes[prefix]))
                    prefixes[prefix] = value
                }
            }
            scopes.append(scope)
            let resolved = resolve(qualifiedElement, isAttribute: false)
            let uri = resolved?.uri ?? ""
            let elementName = resolved?.local ?? qualifiedElement
            stack.append((uri, elementName))
            if uri == PeopleXMP.mwgRegions && elementName == "Regions" { regionsElementSeen = true }
            if uri == PeopleXMP.mp && elementName == "RegionInfo" { regionInfoElementSeen = true }
            let isListItem = uri == PeopleXMP.rdf && elementName == "li"
            if isListItem && item == nil {
                if inside(PeopleXMP.mwgRegions, "RegionList") { item = Found(schema: "mwg", name: nil, type: nil, rect: [:]); itemSchema = "mwg" }
                else if inside(PeopleXMP.mpRegionInfo, "Regions") { item = Found(schema: "mp", name: nil, type: nil, rect: [:]); itemSchema = "mp" }
                else if inside(PeopleXMP.iptcExt, "PersonInImage") { item = Found(schema: "iptc", name: nil, type: nil, rect: [:]); itemSchema = "iptc"; text = ""; textKey = "iptc" }
            }
            guard item != nil else { return }
            // Attributs : les propriétés peuvent être des attributs de li, de rdf:Description ou d'un élément vide.
            for (qualified, value) in attributeDict {
                guard let attribute = resolve(qualified, isAttribute: true) else { continue }
                switch (itemSchema, attribute.uri, attribute.local) {
                case ("mwg", PeopleXMP.mwgRegions, "Name"), ("mp", PeopleXMP.mpRegion, "PersonDisplayName"): item?.name = value
                case ("mwg", PeopleXMP.mwgRegions, "Type"): item?.type = value
                case ("mwg", PeopleXMP.stArea, "x"), ("mwg", PeopleXMP.stArea, "y"), ("mwg", PeopleXMP.stArea, "w"),
                     ("mwg", PeopleXMP.stArea, "h"), ("mwg", PeopleXMP.stArea, "unit"): item?.rect[attribute.local] = value
                case ("mp", PeopleXMP.mpRegion, "Rectangle"): item?.rect["rect"] = value
                default: break
                }
            }
            switch (itemSchema, uri, elementName) {
            case ("mwg", PeopleXMP.mwgRegions, "Name"), ("mwg", PeopleXMP.mwgRegions, "Type"),
                 ("mp", PeopleXMP.mpRegion, "PersonDisplayName"), ("mp", PeopleXMP.mpRegion, "Rectangle"),
                 ("mwg", PeopleXMP.stArea, "x"), ("mwg", PeopleXMP.stArea, "y"), ("mwg", PeopleXMP.stArea, "w"),
                 ("mwg", PeopleXMP.stArea, "h"), ("mwg", PeopleXMP.stArea, "unit"):
                text = ""
                textKey = elementName
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { text?.append(string) }

        func parser(_ parser: XMLParser, didEndElement qualifiedElement: String, namespaceURI: String?, qualifiedName qName: String?) {
            let resolved = resolve(qualifiedElement, isAttribute: false)
            let uri = resolved?.uri ?? ""
            let elementName = resolved?.local ?? qualifiedElement
            defer {
                stack.removeLast()
                for mapping in scopes.removeLast().reversed() { prefixes[mapping.prefix] = mapping.previous }
            }
            if let key = textKey, key == elementName || key == "iptc", let value = text {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                switch (itemSchema, key) {
                case ("mwg", "Name"), ("mp", "PersonDisplayName"), ("iptc", "iptc"): item?.name = trimmed
                case ("mwg", "Type"): item?.type = trimmed
                case ("mp", "Rectangle"): item?.rect["rect"] = trimmed
                case ("mwg", _): item?.rect[key] = trimmed
                default: break
                }
                if key != "iptc" || (uri == PeopleXMP.rdf && elementName == "li") { text = nil; textKey = nil }
            }
            if uri == PeopleXMP.rdf && elementName == "li", let finished = item {
                found.append(finished)
                item = nil
                itemSchema = nil
            }
        }
    }

    private func parse(_ packet: Data) -> (found: [Found], wellFormed: Bool, regions: Bool, regionInfo: Bool) {
        let parser = XMLParser(data: packet)
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        let delegate = ProbeParser()
        parser.delegate = delegate
        let ok = parser.parse()
        return (delegate.found, ok, delegate.regionsElementSeen, delegate.regionInfoElementSeen)
    }

    func testT003XMLParserByNamespaceReadsTheFourRDFForms() {
        for form in PeopleRDFForm.allCases {
            let result = parse(PeopleXMP.packet([PeopleXMP.mwg(regions, form: form)]))
            XCTAssertTrue(result.wellFormed, "\(form)")
            XCTAssertEqual(result.found.map(\.name), ["Camille", "Thomas"], "MWG \(form.rawValue)")
            XCTAssertEqual(result.found.map(\.type), ["Face", "Face"], "MWG \(form.rawValue)")
            XCTAssertEqual(result.found.first?.rect["x"], "0.3000", "MWG \(form.rawValue) : x de la zone")
            XCTAssertEqual(result.found.first?.rect["unit"], "normalized", "MWG \(form.rawValue) : unité")
        }
    }

    func testT003XMLParserByNamespaceReadsMicrosoftInEveryForm() {
        for form in PeopleRDFForm.allCases {
            let result = parse(PeopleXMP.packet([PeopleXMP.microsoft(regions, form: form)]))
            XCTAssertEqual(result.found.map(\.name), ["Camille", "Thomas"], "MP \(form.rawValue)")
            XCTAssertEqual(result.found.first?.rect["rect"], "0.3000, 0.4000, 0.1000, 0.1500", "MP \(form.rawValue)")
        }
        let nameOnly = parse(PeopleXMP.packet([PeopleXMP.microsoft(regions, withRectangle: false)]))
        XCTAssertEqual(nameOnly.found.map(\.name), ["Camille", "Thomas"])
        XCTAssertNil(nameOnly.found.first?.rect["rect"], "un nom sans rectangle reste un nom")
    }

    func testT003PersonInImageIsAFlatBagOfStrings() {
        let result = parse(PeopleXMP.packet([PeopleXMP.personInImage(["Camille", "Éloïse"])]))
        XCTAssertEqual(result.found.map(\.name), ["Camille", "Éloïse"])
        XCTAssertEqual(Set(result.found.map(\.schema)), ["iptc"])
    }

    func testT003AnotherPrefixForTheSameNamespaceIsStillRead() {
        for form in PeopleRDFForm.allCases {
            let fragment = PeopleXMP.mwg(regions, form: form, prefix: "regions", areaPrefix: "area", dimPrefix: "dim")
            let result = parse(PeopleXMP.packet([fragment]))
            XCTAssertEqual(result.found.map(\.name), ["Camille", "Thomas"], "autre préfixe, \(form.rawValue)")
        }
    }

    func testT003KeywordsAreNeverPeople() {
        let result = parse(PeopleXMP.packet([PeopleXMP.keywords(["Camille", "People/Thomas"])]))
        XCTAssertTrue(result.found.isEmpty)
        XCTAssertFalse(result.regions)
    }

    func testT003MalformedAndEmptyCasesInventNothing() {
        // XML tronqué : refusé par l'analyseur, rien d'inventé.
        let whole = PeopleXMP.packet([PeopleXMP.mwg(regions)])
        let truncated = Data(whole.prefix(whole.count / 2))
        let broken = parse(truncated)
        XCTAssertFalse(broken.wellFormed, "un paquet tronqué n'est pas bien formé")
        // Liste vide : élément présent, aucune région, ce n'est pas la même chose qu'un échec d'interprétation.
        let empty = parse(PeopleXMP.packet([PeopleXMP.mwg([])]))
        XCTAssertTrue(empty.wellFormed)
        XCTAssertTrue(empty.regions)
        XCTAssertTrue(empty.found.isEmpty)
        // Région sans nom : l'élément est lu, le nom est absent.
        let unnamed = parse(PeopleXMP.packet([PeopleXMP.mwg([PeopleRegion(name: nil)], form: .attributes)]))
        XCTAssertEqual(unnamed.found.count, 1)
        XCTAssertNil(unnamed.found.first?.name)
        // Région de type animal : le type est lu, c'est à la consolidation de l'ignorer.
        let pet = parse(PeopleXMP.packet([PeopleXMP.mwg([PeopleRegion(name: "Rex", type: "Pet")])]))
        XCTAssertEqual(pet.found.first?.type, "Pet")
    }
}
