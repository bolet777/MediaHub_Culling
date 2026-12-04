import CryptoKit
import CullingCore
import CoreGraphics
import Foundation
import ImageIO
@testable import CullingMedia
import XCTest

/// Chaîne d'écriture de la note pour la famille « HEIC à carte de gain, XMP sans marge », sur spécimens synthétiques.
/// Les spécimens sont des conteneurs fabriqués octet par octet à la forme observée sur 49 fichiers (relevé D2) :
/// `ftyp meta mdat`, `iloc` v1, grille principale dans `idat`, vignette, carte de gain (`tmap`, `auxl`, groupe `altr`),
/// XMP de la carte de gain à part. Leurs charges utiles ne sont pas décodables. Les spécimens ImageIO, eux, le sont.
/// Aucun fichier réel. Aucune écriture hors d'un dossier temporaire. Les essais avec ExifTool sont opt-in :
/// `CULLING_HEIC_FAMILY=1`.
final class HEICGainMapFamilyTests: XCTestCase {
    // MARK: Fabrication

    enum MainXMP {
        /// XML nu, sans `xpacket`, sans marge, sans `xmlns:xmp`, comme observé. Visé aussi par `extra`.
        case bare(rating: Int?)
        /// `xpacket` avec marge, trois champs de note (xmp, Microsoft, ACDSee) si `rating` est donné.
        case packet(rating: Int?, margin: Int)
        case none
    }

    enum ExifKind { case none, noNote, rating(Int) }
    enum Extra { case none, tmap, thumbnail }

    struct Spec {
        var main = MainXMP.bare(rating: nil)
        var extra = Extra.tmap
        var gainMap = true
        var gainXMP = true
        var exif = ExifKind.noNote
        var brands = ["mif1", "MiHB", "MiHE", "MiPr", "miaf", "heic", "tmap"]
        var depth = 8
        var secondMainXMP = false
        var mdatLast = true
        var altrWithPrimary = true
    }

    static func box(_ type: String, _ payload: [UInt8]) -> [UInt8] { HEICBytes.be(payload.count + 8, width: 4) + Array(type.utf8) + payload }
    static func full(_ type: String, _ version: Int, _ payload: [UInt8]) -> [UInt8] { box(type, [UInt8(version), 0, 0, 0] + payload) }
    static func be(_ value: Int, _ width: Int) -> [UInt8] { HEICBytes.be(value, width: width) }

    static func exifItem(_ kind: ExifKind) -> [UInt8] {
        var entries: [(tag: Int, type: Int, count: Int, value: [UInt8])] = [
            (0x010F, 2, 8, Array("TestCam\0".utf8)), (0x0112, 3, 1, be(1, 2) + [0, 0]),
        ]
        if case .rating(let stars) = kind { entries.append((0x4746, 3, 1, be(stars, 2) + [0, 0])) }
        entries.sort { $0.tag < $1.tag }
        let dataStart = 8 + 2 + 12 * entries.count + 4
        var table = be(entries.count, 2)
        var data: [UInt8] = []
        for entry in entries {
            table += be(entry.tag, 2) + be(entry.type, 2) + be(entry.count, 4)
            if entry.value.count <= 4 { table += entry.value + [UInt8](repeating: 0, count: 4 - entry.value.count) }
            else { table += be(dataStart + data.count, 4); data += entry.value }
        }
        table += be(0, 4)
        return [0, 0, 0, 6] + Array("Exif".utf8) + [0, 0] + Array("MM".utf8) + be(42, 2) + be(8, 4) + table + data
    }

    static let gainXMPText = """
    <x:xmpmeta xmlns:x="adobe:ns:meta/" x:xmptk="XMP Core 6.0.0"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"><rdf:Description rdf:about="" xmlns:HDRGainMap="http://ns.apple.com/HDRGainMap/1.0/" HDRGainMap:HDRGainMapVersion="65536"/></rdf:RDF></x:xmpmeta>
    """

    static func mainXMPBytes(_ main: MainXMP) -> [UInt8]? {
        switch main {
        case .none: return nil
        case .bare(let rating):
            let note = rating.map { "<xmp:Rating>\($0)</xmp:Rating>" } ?? ""
            let carrier = rating == nil
                ? "<rdf:Description rdf:about=\"\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>Photo test</dc:title></rdf:Description>"
                : "<rdf:Description rdf:about=\"\" xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\">\(note)<dc:title>Photo test</dc:title></rdf:Description>"
            return Array("<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">\(carrier)</rdf:RDF></x:xmpmeta>".utf8)
        case .packet(let rating, let margin):
            var fields = ""
            if let rating {
                fields = "<xmp:Rating>\(rating)</xmp:Rating><MicrosoftPhoto:Rating>\(HEICNoteXMP.percent(rating))</MicrosoftPhoto:Rating><acdsee:rating>\(rating)</acdsee:rating>"
            }
            let text = "<?xpacket begin=\"\" id=\"W5M0MpCehiHzreSzNTczkc9d\"?>\n<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description rdf:about=\"\" xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\" xmlns:MicrosoftPhoto=\"http://ns.microsoft.com/photo/1.0\" xmlns:acdsee=\"http://ns.acdsee.com/iptc/1.0/\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\">\(fields)<dc:title>Photo test</dc:title></rdf:Description></rdf:RDF></x:xmpmeta>"
            return Array((text + String(repeating: " ", count: margin) + "\n<?xpacket end=\"w\"?>").utf8)
        }
    }

    /// Fabrique le conteneur. Ordre des items dans `mdat` : Exif, XMP, tmap, puis les images.
    static func build(_ spec: Spec) -> Data {
        struct Item { var id: Int; var type: String; var contentType: String?; var method: Int; var payload: [UInt8] }
        var items: [Item] = []
        var refs: [(type: String, from: Int, to: [Int])] = []
        var nextID = 1
        func add(_ type: String, contentType: String? = nil, method: Int = 0, _ payload: [UInt8]) -> Int {
            defer { nextID += 1 }
            items.append(Item(id: nextID, type: type, contentType: contentType, method: method, payload: payload))
            return nextID
        }
        func fake(_ seed: Int, _ count: Int) -> [UInt8] { (0..<count).map { UInt8(truncatingIfNeeded: ($0 &* 31) ^ (seed &* 17) ^ 0x5A) } }
        func gridDescriptor(rows: Int, cols: Int) -> [UInt8] { [0, 0, UInt8(rows - 1), UInt8(cols - 1)] + be(cols * 32, 2) + be(rows * 32, 2) }

        let grid = add("grid", method: 1, gridDescriptor(rows: 2, cols: 2))
        let tiles = (0..<4).map { add("hvc1", fake($0, 90 + $0 * 7)) }
        refs.append(("dimg", grid, tiles))
        let thumb = add("hvc1", fake(9, 60))
        refs.append(("thmb", thumb, [grid]))
        var gainGrid = 0, tmap = 0
        if spec.gainMap {
            gainGrid = add("grid", method: 1, gridDescriptor(rows: 1, cols: 2))
            let gainTiles = (10..<12).map { add("hvc1", fake($0, 50)) }
            refs.append(("dimg", gainGrid, gainTiles))
            refs.append(("auxl", gainGrid, [grid]))
            tmap = add("tmap", fake(20, 24))
            refs.append(("dimg", tmap, [grid, gainGrid]))
        }
        var cdscMain: [Int] = [grid]
        switch spec.extra {
        case .none: break
        case .tmap: if spec.gainMap { cdscMain.append(tmap) }
        case .thumbnail: cdscMain.append(thumb)
        }
        if case .none = spec.exif {} else {
            let exif = add("Exif", exifItem(spec.exif))
            refs.append(("cdsc", exif, spec.gainMap ? [grid, tmap] : [grid]))
        }
        if let bytes = mainXMPBytes(spec.main) {
            let xmp = add("mime", contentType: "application/rdf+xml", bytes)
            refs.append(("cdsc", xmp, cdscMain))
            if spec.secondMainXMP {
                let second = add("mime", contentType: "application/rdf+xml", bytes)
                refs.append(("cdsc", second, [grid]))
            }
        }
        if spec.gainMap, spec.gainXMP {
            let xmp = add("mime", contentType: "application/rdf+xml", Array(gainXMPText.utf8))
            refs.append(("cdsc", xmp, [gainGrid]))
        }

        // Boîtes de meta.
        let hdlr = full("hdlr", 0, be(0, 4) + Array("pict".utf8) + [UInt8](repeating: 0, count: 12) + [0])
        let dinf = box("dinf", full("dref", 0, be(1, 4) + full("url ", 0, []).enumerated().map { $0.offset == 11 ? 1 : $0.element }))
        let pitm = full("pitm", 0, be(grid, 2))
        var infes: [UInt8] = []
        for item in items {
            var payload = be(item.id, 2) + be(0, 2) + Array(item.type.utf8) + [0]
            if let contentType = item.contentType { payload += Array(contentType.utf8) + [0] }
            infes += full("infe", 2, payload)
        }
        let iinf = full("iinf", 0, be(items.count, 2) + infes)
        var irefBody: [UInt8] = []
        for ref in refs { irefBody += box(ref.type, be(ref.from, 2) + be(ref.to.count, 2) + ref.to.flatMap { be($0, 2) }) }
        let iref = full("iref", 0, irefBody)
        let depthByte = UInt8(0xF8 | (spec.depth - 8))
        var hvcC = [UInt8](repeating: 0, count: 23)
        hvcC[0] = 1; hvcC[17] = depthByte; hvcC[18] = depthByte
        var props: [[UInt8]] = [
            full("ispe", 0, be(64, 4) + be(64, 4)), box("hvcC", hvcC), box("colr", Array("nclx".utf8) + be(2, 2) + be(2, 2) + be(2, 2) + [0x80]),
            box("irot", [0]), full("pixi", 0, [3, 8, 8, 8]),
        ]
        if spec.gainMap {
            props.append(full("auxC", 0, Array("urn:com:apple:photo:2020:aux:hdrgainmap".utf8) + [0]))
            props.append(box("clli", be(0, 4)))
        }
        let ipco = box("ipco", props.flatMap { $0 })
        var ipmaBody = be(items.filter { $0.type == "hvc1" || $0.type == "grid" }.count, 4)
        for item in items where item.type == "hvc1" || item.type == "grid" { ipmaBody += be(item.id, 2) + [2, 1, 2] }
        let iprp = box("iprp", ipco + full("ipma", 0, ipmaBody))
        var grpl: [UInt8] = []
        if spec.gainMap {
            let members = spec.altrWithPrimary ? [tmap, grid] : [tmap]
            grpl = box("grpl", full("altr", 0, be(100, 4) + be(members.count, 4) + members.flatMap { be($0, 4) }))
        }
        let idatItems = items.filter { $0.method == 1 }
        let idat = box("idat", idatItems.flatMap(\.payload))
        let mdatItems = items.filter { $0.method == 0 }.sorted {
            func rank(_ type: String) -> Int { type == "Exif" ? 0 : type == "mime" ? 1 : type == "tmap" ? 2 : 3 }
            return (rank($0.type), $0.id) < (rank($1.type), $1.id)
        }
        let ftyp = box("ftyp", Array("heic".utf8) + be(0, 4) + spec.brands.flatMap { Array($0.utf8) })

        func ilocBox(_ offsets: [Int: Int]) -> [UInt8] {
            var body: [UInt8] = [0x44, 0x00] + be(items.count, 2)
            var idatCursor = 0
            for item in items {
                body += be(item.id, 2)
                if item.method == 1 {
                    body += be(1, 2) + be(0, 2) + be(1, 2) + be(idatCursor, 4) + be(item.payload.count, 4)
                    idatCursor += item.payload.count
                } else {
                    body += be(0, 2) + be(0, 2) + be(1, 2) + be(offsets[item.id] ?? 0, 4) + be(item.payload.count, 4)
                }
            }
            return full("iloc", 1, body)
        }
        func metaBox(_ offsets: [Int: Int]) -> [UInt8] {
            full("meta", 0, hdlr + dinf + pitm + iinf + iref + iprp + grpl + idat + ilocBox(offsets))
        }
        let mdatStart = ftyp.count + metaBox([:]).count + 16
        var offsets: [Int: Int] = [:]
        var payload: [UInt8] = []
        for item in mdatItems { offsets[item.id] = mdatStart + payload.count; payload += item.payload }
        let mdat = HEICBytes.be(1, width: 4) + Array("mdat".utf8) + HEICBytes.be(16 + payload.count, width: 8) + payload
        return Data(ftyp + metaBox(offsets) + mdat)
    }

    // MARK: Contrôles communs

    private func digests(_ data: Data) throws -> [Int: String] {
        let container = try HEICContainer.parse(data)
        var out: [Int: String] = [:]
        for item in container.items { out[item.id] = container.payload(of: item.id).map { SHA256.hash(data: Data($0)).map { String(format: "%02x", $0) }.joined() } }
        return out
    }

    /// Une opération : écrit, contrôle, relit. Retourne le nouveau fichier.
    @discardableResult
    private func step(_ data: Data, _ stars: Int?, expect path: HEICNoteWriter.Path, file: StaticString = #filePath, line: UInt = #line) throws -> Data {
        let output = try HEICNoteWriter.apply(data, stars: stars)
        XCTAssertEqual(output.path, path, "chemin pour \(String(describing: stars))", file: file, line: line)
        let failures = HEICNoteWriter.verify(before: data, output: output, stars: stars)
        XCTAssertEqual(failures, [], file: file, line: line)
        let result = Data(output.data)
        XCTAssertEqual(try HEICNoteWriter.readNote(result), stars.map { .stars($0) } ?? .absent, file: file, line: line)
        // Les octets compressés, auxiliaires, HDR et les autres XMP gardent leur empreinte, item par item.
        let before = try digests(data)
        let after = try digests(result)
        for (id, digest) in before where id != output.target { XCTAssertEqual(after[id], digest, "item \(id)", file: file, line: line) }
        return result
    }

    // MARK: Essais

    func testSharedBareXMPGrowsOnceThenStaysInPlace() throws {
        var data = Self.build(Spec(main: .bare(rating: nil)))
        XCTAssertEqual(try HEICNoteWriter.readNote(data), .absent)
        let original = data
        data = try step(data, 3, expect: .relocated)
        XCTAssertEqual(data.count, original.count + (try HEICNoteWriter.apply(original, stars: 3)).appended)
        let grown = data.count
        data = try step(data, 5, expect: .inPlace)
        data = try step(data, 2, expect: .inPlace)
        data = try step(data, nil, expect: .inPlace)
        data = try step(data, 4, expect: .inPlace)
        data = try step(data, nil, expect: .inPlace)
        XCTAssertEqual(data.count, grown, "après la première croissance, la longueur ne change plus")
        data = try step(data, nil, expect: .unchanged)
    }

    func testBareXMPWithoutNoteKeepsItsOtherPropertiesAndTheGainMapXMP() throws {
        let start = Self.build(Spec(main: .bare(rating: nil)))
        let after = try step(start, 4, expect: .relocated)
        let a = try HEICContainer.parse(start), b = try HEICContainer.parse(after)
        let gainBefore = a.items.last { $0.type == "mime" }!, gainAfter = b.items.last { $0.type == "mime" }!
        XCTAssertEqual(Array(a.bytes[a.mdatRange(of: gainBefore.id)!]), Array(b.bytes[b.mdatRange(of: gainAfter.id)!]))
        XCTAssertEqual(a.altr, b.altr)
        XCTAssertEqual(a.references.map(\.type), b.references.map(\.type))
        XCTAssertTrue(b.compatible.contains("tmap"))
    }

    func testNoMainXMPCreatesTheItemAndShiftsEveryOffsetByTheSameAmount() throws {
        let start = Self.build(Spec(main: .none))
        XCTAssertEqual(try HEICNoteWriter.readNote(start), .absent)
        let created = try step(start, 3, expect: .created)
        let a = try HEICContainer.parse(start), b = try HEICContainer.parse(created)
        let shifts = Set(a.locations.filter { $0.method == 0 }.map { old in b.location(of: old.id)!.offset - old.offset })
        XCTAssertEqual(shifts.count, 1, "un seul décalage commun à tous les items de mdat")
        XCTAssertEqual(b.items.count, a.items.count + 1)
        XCTAssertEqual(b.references.filter { $0.type == "cdsc" }.count, a.references.filter { $0.type == "cdsc" }.count + 1)
        XCTAssertEqual(b.meta.size - a.meta.size, shifts.first!, "meta grandit de ce décalage")
        var data = created
        data = try step(data, 5, expect: .inPlace)
        data = try step(data, nil, expect: .inPlace)
        data = try step(data, 2, expect: .inPlace)
        data = try step(data, nil, expect: .inPlace)
        // Effacer sur un fichier qui n'a pas de XMP : rien à faire.
        try step(start, nil, expect: .unchanged)
    }

    func testPacketWithMarginKeepsTheThreeFieldsConcordantAndNeverMoves() throws {
        var data = Self.build(Spec(main: .packet(rating: 3, margin: 2000)))
        XCTAssertEqual(try HEICNoteWriter.readNote(data), .stars(3))
        let length = data.count
        for stars in [5, 2] as [Int?] { data = try step(data, stars, expect: .inPlace) }
        data = try step(data, nil, expect: .inPlace)
        data = try step(data, 4, expect: .inPlace)
        XCTAssertEqual(data.count, length)
        let container = try HEICContainer.parse(data)
        let xmp = container.items.first { $0.type == "mime" }!
        let text = String(decoding: container.bytes[container.mdatRange(of: xmp.id)!], as: UTF8.self)
        XCTAssertTrue(text.contains("<xmp:Rating>4</xmp:Rating>"))
    }

    func testPacketWithoutRoomGrowsAndStaysAWellFormedPacket() throws {
        let start = Self.build(Spec(main: .packet(rating: nil, margin: 0)))
        let after = try step(start, 3, expect: .relocated)
        let container = try HEICContainer.parse(after)
        let xmp = container.items.first { $0.type == "mime" }!
        let bytes = Array(container.bytes[container.mdatRange(of: xmp.id)!])
        XCTAssertNoThrow(try HEICNoteXMP.rdfRoot(bytes))
    }

    func testRefusals() throws {
        func refusal(_ data: Data, stars: Int? = 3) -> HEICNoteRefusal.Code? {
            do { _ = try HEICNoteWriter.apply(data, stars: stars); return nil } catch let error as HEICNoteRefusal { return error.code } catch { return .verification }
        }
        XCTAssertEqual(refusal(Self.build(Spec(exif: .rating(3)))), .exifNote)
        XCTAssertEqual(refusal(Self.build(Spec(main: .packet(rating: 3, margin: 100), exif: .rating(3)))), .exifNote, "même concordant, cette tranche refuse")
        XCTAssertEqual(refusal(Self.build(Spec(secondMainXMP: true))), .xmpAttachment)
        XCTAssertEqual(refusal(Self.build(Spec(extra: .thumbnail))), .xmpShared)
        XCTAssertEqual(refusal(Self.build(Spec(altrWithPrimary: false))), .xmpShared)
        XCTAssertEqual(refusal(Self.build(Spec(brands: ["mif1", "heix"]))), .brands)
        XCTAssertEqual(refusal(Self.build(Spec(depth: 10))), .depth)
        XCTAssertNil(refusal(Self.build(Spec(extra: .none))), "un XMP seulement sur l'image principale est admis")
        XCTAssertEqual(refusal(Data([0xFF, 0xD8, 0xFF, 0xE0] + [UInt8](repeating: 0, count: 64))), .notHEIF)
        var discordant = Self.build(Spec(main: .packet(rating: 3, margin: 100)))
        let text = Data("<MicrosoftPhoto:Rating>50<".utf8)
        let range = discordant.range(of: text)!
        discordant.replaceSubrange(range, with: Data("<MicrosoftPhoto:Rating>99<".utf8))
        XCTAssertEqual(refusal(discordant), .discordant)
        // mdat qui n'est pas le dernier cadre : un octet de plus après lui.
        XCTAssertEqual(refusal(Self.build(Spec()) + Data([0])), .structure)
        XCTAssertEqual(refusal(Self.build(Spec(main: .bare(rating: nil))), stars: 9), .xmpNote)
        // Chaque refus a un message.
        for code in HEICNoteRefusal.Code.allCases { XCTAssertFalse(HEICNoteRefusal(code, "").message.isEmpty) }
    }

    func testTruncationsAndByteMutationsNeverCrashNorAdmitSilently() throws {
        let data = Self.build(Spec(main: .bare(rating: nil)))
        for cut in stride(from: 0, to: data.count, by: max(1, data.count / 300)) {
            let slice = Data(data.prefix(cut))
            do { let output = try HEICNoteWriter.apply(slice, stars: 3); XCTFail("troncature à \(cut) admise : \(output.path)") }
            catch is HEICNoteRefusal {} catch { XCTFail("erreur inattendue \(error)") }
        }
        var admitted = 0, refused = 0
        for position in stride(from: 0, to: data.count, by: 3) {
            var mutated = data
            mutated[position] ^= 0xFF
            do {
                let output = try HEICNoteWriter.apply(mutated, stars: 3)
                admitted += 1
                // Un fichier admis doit passer le contrôle : la mutation ne peut pas faire écrire hors des zones prévues.
                XCTAssertEqual(HEICNoteWriter.verify(before: mutated, output: output, stars: 3), [], "mutation à \(position)")
            } catch is HEICNoteRefusal { refused += 1 } catch { XCTFail("erreur inattendue \(error)") }
        }
        XCTAssertGreaterThan(refused, 0)
        print("mutations d'un octet : \(admitted) admises, \(refused) refusées")
    }

    func testInjectedFaultsAreCaught() throws {
        let start = Self.build(Spec(main: .bare(rating: nil)))
        let output = try HEICNoteWriter.apply(start, stars: 3)
        XCTAssertEqual(HEICNoteWriter.verify(before: start, output: output, stars: 3), [])
        let container = try HEICContainer.parse(Data(output.data))
        let tile = container.items.first { $0.type == "hvc1" }!
        let iprp = container.children.first { $0.type == "iprp" }!
        let gain = container.items.last { $0.type == "mime" }!
        let faults: [(String, (inout [UInt8]) -> Void)] = [
            ("octet d'une tuile", { $0[container.mdatRange(of: tile.id)!.lowerBound] ^= 1 }),
            ("propriété iprp", { $0[iprp.payload.lowerBound + 12] ^= 1 }),
            ("XMP de la carte de gain", { $0[container.mdatRange(of: gain.id)!.lowerBound + 3] ^= 1 }),
            ("décalage iloc d'une tuile", { $0[container.location(of: tile.id)!.offsetAt + 3] ^= 1 }),
            ("ancienne place du XMP non mise à zéro", { $0[output.patched[0].lowerBound] = 0x41 }),
            ("marque ftyp", { $0[24] ^= 1 }),
            ("troncature", { $0.removeLast() }),
        ]
        for (name, fault) in faults {
            var broken = output
            fault(&broken.data)
            XCTAssertNotEqual(HEICNoteWriter.verify(before: start, output: broken, stars: 3), [], "faute non détectée : \(name)")
        }
        // Une mauvaise note relue est détectée aussi.
        XCTAssertNotEqual(HEICNoteWriter.verify(before: start, output: output, stars: 4), [])
        // Même pour le chemin « créé ».
        let bare = Self.build(Spec(main: .none))
        var created = try HEICNoteWriter.apply(bare, stars: 3)
        XCTAssertEqual(HEICNoteWriter.verify(before: bare, output: created, stars: 3), [])
        let cc = try HEICContainer.parse(Data(created.data))
        created.data[cc.location(of: cc.items.first { $0.type == "hvc1" }!.id)!.offsetAt + 3] ^= 1
        XCTAssertNotEqual(HEICNoteWriter.verify(before: bare, output: created, stars: 3), [], "décalage altéré après création")
    }

    // MARK: ExifTool et ImageIO, opt-in

    private let exiftool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")

    private func exifTags(_ url: URL) throws -> [String: Any] {
        let process = Process()
        process.executableURL = exiftool
        process.arguments = ["-j", "-G3:1", "-a", "-ee", "-n", url.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try process.run()
        let out = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let json = try JSONSerialization.jsonObject(with: out) as? [[String: Any]]
        return json?.first ?? [:]
    }

    private func noteTags(_ tags: [String: Any]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in tags where key.lowercased().hasSuffix("rating") || key.lowercased().hasSuffix("ratingpercent") { out[key] = "\(value)" }
        return out
    }

    /// Balises ExifTool autres que la note et que ce que la longueur ou la place des items fait varier.
    private func stableTags(_ tags: [String: Any]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in tags {
            let lower = key.lowercased()
            if lower.hasSuffix("rating") || lower.hasSuffix("ratingpercent") { continue }
            if ["sourcefile", "filesize", "filemodifydate", "fileaccessdate", "fileinodechangedate", "filepermissions", "filename", "directory", "mediadatasize", "mediadataoffset", "warning"].contains(where: { lower.hasSuffix($0) }) { continue }
            out[key] = "\(value)"
        }
        return out
    }

    func testExifToolAgreesOnEveryStepOfTheSyntheticFamily() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["CULLING_HEIC_FAMILY"] == "1", "Ignoré sans CULLING_HEIC_FAMILY=1 (ExifTool 13.36 requis)")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("culling-023-family-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        var report: [String] = []
        let cases: [(String, Spec)] = [
            ("partagé-nu", Spec(main: .bare(rating: nil))), ("sans-xmp", Spec(main: .none)),
            ("xpacket", Spec(main: .packet(rating: 3, margin: 1500))),
        ]
        for (name, spec) in cases {
            var data = Self.build(spec)
            let url = root.appendingPathComponent("\(name).heic")
            try data.write(to: url)
            let baseline = stableTags(try exifTags(url))
            XCTAssertFalse(baseline.isEmpty, "ExifTool doit lire le spécimen \(name)")
            var steps = 0
            var secondaries = true // l'effacement retire les trois champs, une nouvelle pose ne recrée que xmp:Rating
            for stars in [3, 5, 2, nil, 4, nil] as [Int?] {
                let output = try HEICNoteWriter.apply(data, stars: stars)
                data = Data(output.data)
                try data.write(to: url)
                let tags = try exifTags(url)
                let notes = noteTags(tags)
                if let stars {
                    XCTAssertEqual(notes["XMP-xmp:Rating"], "\(stars)", "\(name) \(steps)")
                    if case .packet = spec.main, secondaries {
                        XCTAssertEqual(notes["XMP-microsoft:RatingPercent"], "\(HEICNoteXMP.percent(stars))")
                        XCTAssertEqual(notes["XMP-acdsee:Rating"], "\(stars)")
                    }
                } else {
                    secondaries = false
                    XCTAssertTrue(notes.isEmpty, "\(name) \(steps) : \(notes)")
                }
                XCTAssertNil(notes.keys.first { $0.contains("IFD0") }, "aucun champ Exif de note n'est créé")
                XCTAssertEqual(stableTags(tags), baseline, "\(name) \(steps) : balises hors note")
                XCTAssertNil(tags["ExifTool:Warning"], "avertissement ExifTool : \(tags["ExifTool:Warning"] ?? "")")
                steps += 1
            }
            report.append("\(name) : \(steps) étapes, \(baseline.count) balises hors note identiques à chaque étape, \(data.count) octets")
        }
        print(report.joined(separator: "\n"))
    }

    // MARK: Spécimens ImageIO, décodables

    private func imageIOHEIC(withXMP: Bool, gainMap: Bool) throws -> Data? {
        let width = 160, height = 120
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        for y in 0..<height {
            context.setFillColor(red: CGFloat(y) / CGFloat(height), green: 0.4, blue: 1 - CGFloat(y) / CGFloat(height), alpha: 1)
            context.fill(CGRect(x: 0, y: y, width: width, height: 1))
        }
        guard let image = context.makeImage() else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.heic" as CFString, 1, nil) else { return nil }
        if withXMP {
            let packet = "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\"><rdf:Description rdf:about=\"\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>Spécimen</dc:title></rdf:Description></rdf:RDF></x:xmpmeta>"
            guard let metadata = CGImageMetadataCreateFromXMPData(Data(packet.utf8) as CFData) else { return nil }
            CGImageDestinationAddImageAndMetadata(destination, image, metadata, [kCGImagePropertyOrientation: 1] as CFDictionary)
        } else {
            CGImageDestinationAddImage(destination, image, nil)
        }
        if gainMap {
            let gainWidth = 80, gainHeight = 60
            let pixels = Data((0..<(gainWidth * gainHeight)).map { UInt8(truncatingIfNeeded: $0 / gainWidth * 3) })
            let gainMetadata = CGImageMetadataCreateMutable()
            guard CGImageMetadataRegisterNamespaceForPrefix(gainMetadata, "http://ns.apple.com/HDRGainMap/1.0/" as CFString, "HDRGainMap" as CFString, nil),
                  let tag = CGImageMetadataTagCreate("http://ns.apple.com/HDRGainMap/1.0/" as CFString, "HDRGainMap" as CFString, "HDRGainMapVersion" as CFString, .string, "65536" as CFTypeRef),
                  CGImageMetadataSetTagWithPath(gainMetadata, nil, "HDRGainMap:HDRGainMapVersion" as CFString, tag) else { return nil }
            let info: [CFString: Any] = [
                kCGImageAuxiliaryDataInfoData: pixels as CFData,
                kCGImageAuxiliaryDataInfoDataDescription: ["Width": gainWidth, "Height": gainHeight, "BytesPerRow": gainWidth, "PixelFormat": 0x4C303038] as [String: Any],
                kCGImageAuxiliaryDataInfoMetadata: gainMetadata,
            ]
            CGImageDestinationAddAuxiliaryDataInfo(destination, kCGImageAuxiliaryDataTypeHDRGainMap, info as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    /// Octets décodés de la carte de gain, lus par ImageIO. `nil` si le fichier n'en porte pas.
    private func gainMapBytes(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeHDRGainMap) as? [CFString: Any],
              let bytes = info[kCGImageAuxiliaryDataInfoData] as? Data else { return nil }
        return bytes
    }

    private func bitmap(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.data.map { Data(bytes: $0, count: image.width * image.height * 4) }
    }

    /// Spécimens produits par l'encodeur système. Chaque spécimen est soit admis (alors toute la chaîne est vérifiée,
    /// pixels décodés compris), soit refusé proprement avec une raison nommée, sans que l'écriture soit tentée.
    /// Le bilan est imprimé : il dit si l'encodeur système produit la famille ou seulement des formes voisines.
    func testImageIOSpecimensAreAdmittedWrittenAndStillDecode() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["CULLING_HEIC_FAMILY"] == "1", "Ignoré sans CULLING_HEIC_FAMILY=1 (ExifTool 13.36 requis)")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("culling-023-family-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        var report: [String] = []
        for (name, withXMP, gainMap) in [("simple", false, false), ("simple-xmp", true, false), ("gain", false, true), ("gain-xmp", true, true)] {
            guard var data = try imageIOHEIC(withXMP: withXMP, gainMap: gainMap) else { report.append("\(name) : encodeur indisponible"); continue }
            let url = root.appendingPathComponent("\(name).heic")
            do { _ = try HEICContainer.parse(data) } catch let refusal as HEICNoteRefusal {
                XCTAssertThrowsError(try HEICNoteWriter.apply(data, stars: 3), "\(name) : un refus d'admission doit refuser l'écriture")
                report.append("\(name) : refusé à l'admission (\(refusal.code)) \(refusal.detail)")
                continue
            }
            let pixels = bitmap(data)
            XCTAssertNotNil(pixels, "\(name)")
            let gainBefore = gainMapBytes(data)
            if gainMap { XCTAssertNotNil(gainBefore, "\(name) : l'encodeur doit produire une carte de gain lisible") }
            var paths: [String] = []
            for stars in [3, 5, nil, 2, nil] as [Int?] {
                let output = try HEICNoteWriter.apply(data, stars: stars)
                paths.append("\(output.path)")
                XCTAssertEqual(HEICNoteWriter.verify(before: data, output: output, stars: stars), [], "\(name) \(String(describing: stars))")
                data = Data(output.data)
                try data.write(to: url)
                XCTAssertEqual(bitmap(data), pixels, "\(name) : pixels décodés identiques")
                XCTAssertEqual(gainMapBytes(data), gainBefore, "\(name) : carte de gain décodée identique")
                let app = MetadataReader().readImage(at: url, fileExtension: "heic").rating
                XCTAssertEqual(app, stars.map { .stars($0) } ?? .absent, "\(name) : lecteur de l'application")
                let notes = noteTags(try exifTags(url))
                if let stars { XCTAssertEqual(notes["XMP-xmp:Rating"], "\(stars)", "\(name) : ExifTool") } else { XCTAssertTrue(notes.isEmpty, "\(name) : \(notes)") }
            }
            report.append("\(name) : admis, carte de gain \(gainBefore.map { "\($0.count) octets" } ?? "absente"), 5 étapes décodables, chemins \(paths.joined(separator: ","))")
        }
        print("Bilan spécimens ImageIO\n" + report.joined(separator: "\n"))
    }
}
