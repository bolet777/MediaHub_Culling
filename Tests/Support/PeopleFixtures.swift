import CoreGraphics
import Foundation
import ImageIO

// Slice 006, T001 : paquets XMP de référence pour les personnes (régions MWG, régions Microsoft,
// `PersonInImage`), écrits **sous forme de texte**, et fabrication d'images de test qui les portent.
// Tout est synthétique : aucun nom réel, aucune photo, aucun sidecar réel.
//
// Les URI d'espaces de noms sont ceux relus le 2026-12-02 dans le code source d'ExifTool
// (XMP.pm, MWG.pm, Microsoft.pm : `specs/006-people-from-metadata/research.md`, section 3). Ce n'est
// pas la spécification d'origine (le PDF du Metadata Working Group n'a pas pu être consulté).

/// Un visage d'une région MWG ou Microsoft, tel qu'on veut l'écrire.
public struct PeopleRegion {
    public var name: String?
    /// MWG seulement : `Face`, `Pet`, `Focus`, `BarCode`… `nil` : l'attribut n'est pas écrit.
    public var type: String?
    /// MWG : centre ; Microsoft : coin supérieur gauche. Normalisés.
    public var x: Double, y: Double, w: Double, h: Double

    public init(name: String?, type: String? = "Face", x: Double = 0.5, y: Double = 0.5, w: Double = 0.2, h: Double = 0.3) {
        self.name = name
        self.type = type
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }
}

/// Les quatre façons d'écrire une structure RDF que l'extracteur doit lire (`contracts/lecture-personnes.md`, 2.1).
public enum PeopleRDFForm: String, CaseIterable {
    /// Éléments simples ; `rdf:Description` imbriquées partout.
    case nestedDescriptions
    /// `rdf:parseType="Resource"` partout, valeurs en éléments.
    case parseTypeResource
    /// Propriétés en attributs (`mwg-rs:Name="…"`, `stArea:x="…"`).
    case attributes
    /// Nom et type en attributs, zone en éléments imbriqués.
    case mixed
}

public enum PeopleXMP {
    public static let rdf = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    public static let mwgRegions = "http://www.metadataworkinggroup.com/schemas/regions/"
    public static let stArea = "http://ns.adobe.com/xmp/sType/Area#"
    public static let stDim = "http://ns.adobe.com/xap/1.0/sType/Dimensions#"
    public static let mp = "http://ns.microsoft.com/photo/1.2/"
    public static let mpRegionInfo = "http://ns.microsoft.com/photo/1.2/t/RegionInfo#"
    public static let mpRegion = "http://ns.microsoft.com/photo/1.2/t/Region#"
    public static let iptcExt = "http://iptc.org/std/Iptc4xmpExt/2008-02-29/"

    /// Un morceau de paquet : ses déclarations d'espaces de noms et son contenu.
    public struct Fragment {
        public var namespaces: [(prefix: String, uri: String)]
        public var body: String
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func number(_ value: Double) -> String { String(format: "%.4f", value) }

    /// Paquet complet autour de morceaux.
    public static func packet(_ fragments: [Fragment]) -> Data {
        var declared: [String] = []
        var namespaces = ""
        for fragment in fragments {
            for ns in fragment.namespaces where !declared.contains(ns.prefix) {
                declared.append(ns.prefix)
                namespaces += " xmlns:\(ns.prefix)=\"\(ns.uri)\""
            }
        }
        let body = fragments.map(\.body).joined()
        let text = """
        <?xpacket begin="\u{FEFF}" id="W5M0MpCehiHzreSzNTczkc9d"?>
        <x:xmpmeta xmlns:x="adobe:ns:meta/" x:xmptk="synthetic"><rdf:RDF xmlns:rdf="\(rdf)"><rdf:Description rdf:about=""\(namespaces)>\(body)</rdf:Description></rdf:RDF></x:xmpmeta>
        <?xpacket end="w"?>
        """
        return Data(text.utf8)
    }

    // MARK: - MWG

    /// Régions du Metadata Working Group. `prefix` : le préfixe écrit dans le fichier (l'extracteur doit
    /// lire par URI : `mwg-rs` n'est pas garanti).
    public static func mwg(
        _ regions: [PeopleRegion], form: PeopleRDFForm = .parseTypeResource, prefix: String = "mwg-rs",
        areaPrefix: String = "stArea", dimPrefix: String = "stDim", applied: (w: Int, h: Int)? = (4000, 3000)
    ) -> Fragment {
        let p = prefix, a = areaPrefix, d = dimPrefix
        func area(_ r: PeopleRegion) -> String {
            switch form {
            case .nestedDescriptions:
                return "<\(p):Area><rdf:Description><\(a):x>\(number(r.x))</\(a):x><\(a):y>\(number(r.y))</\(a):y><\(a):w>\(number(r.w))</\(a):w><\(a):h>\(number(r.h))</\(a):h><\(a):unit>normalized</\(a):unit></rdf:Description></\(p):Area>"
            case .parseTypeResource, .mixed:
                return "<\(p):Area rdf:parseType=\"Resource\"><\(a):x>\(number(r.x))</\(a):x><\(a):y>\(number(r.y))</\(a):y><\(a):w>\(number(r.w))</\(a):w><\(a):h>\(number(r.h))</\(a):h><\(a):unit>normalized</\(a):unit></\(p):Area>"
            case .attributes:
                return "<\(p):Area \(a):x=\"\(number(r.x))\" \(a):y=\"\(number(r.y))\" \(a):w=\"\(number(r.w))\" \(a):h=\"\(number(r.h))\" \(a):unit=\"normalized\"/>"
            }
        }
        func item(_ r: PeopleRegion) -> String {
            let nameAttr = r.name.map { " \(p):Name=\"\(escape($0))\"" } ?? ""
            let typeAttr = r.type.map { " \(p):Type=\"\(escape($0))\"" } ?? ""
            let nameEl = r.name.map { "<\(p):Name>\(escape($0))</\(p):Name>" } ?? ""
            let typeEl = r.type.map { "<\(p):Type>\(escape($0))</\(p):Type>" } ?? ""
            switch form {
            case .nestedDescriptions:
                return "<rdf:li><rdf:Description>\(area(r))\(typeEl)\(nameEl)</rdf:Description></rdf:li>"
            case .parseTypeResource:
                return "<rdf:li rdf:parseType=\"Resource\">\(area(r))\(typeEl)\(nameEl)</rdf:li>"
            case .attributes:
                return "<rdf:li><rdf:Description\(typeAttr)\(nameAttr)>\(area(r))</rdf:Description></rdf:li>"
            case .mixed:
                return "<rdf:li><rdf:Description\(typeAttr)\(nameAttr)>\(area(r))</rdf:Description></rdf:li>"
            }
        }
        let list = "<\(p):RegionList><rdf:Bag>\(regions.map(item).joined())</rdf:Bag></\(p):RegionList>"
        let dims: String
        if let applied {
            switch form {
            case .nestedDescriptions:
                dims = "<\(p):AppliedToDimensions><rdf:Description><\(d):w>\(applied.w)</\(d):w><\(d):h>\(applied.h)</\(d):h><\(d):unit>pixel</\(d):unit></rdf:Description></\(p):AppliedToDimensions>"
            case .parseTypeResource, .mixed:
                dims = "<\(p):AppliedToDimensions rdf:parseType=\"Resource\"><\(d):w>\(applied.w)</\(d):w><\(d):h>\(applied.h)</\(d):h><\(d):unit>pixel</\(d):unit></\(p):AppliedToDimensions>"
            case .attributes:
                dims = "<\(p):AppliedToDimensions \(d):w=\"\(applied.w)\" \(d):h=\"\(applied.h)\" \(d):unit=\"pixel\"/>"
            }
        } else {
            dims = ""
        }
        let inner = dims + list
        let body: String
        switch form {
        case .nestedDescriptions: body = "<\(p):Regions><rdf:Description>\(inner)</rdf:Description></\(p):Regions>"
        default: body = "<\(p):Regions rdf:parseType=\"Resource\">\(inner)</\(p):Regions>"
        }
        return Fragment(
            namespaces: [(p, mwgRegions), (a, stArea), (d, stDim)], body: body
        )
    }

    // MARK: - Microsoft

    public static func microsoft(_ regions: [PeopleRegion], form: PeopleRDFForm = .parseTypeResource, withRectangle: Bool = true) -> Fragment {
        func rect(_ r: PeopleRegion) -> String { "\(number(r.x)), \(number(r.y)), \(number(r.w)), \(number(r.h))" }
        func item(_ r: PeopleRegion) -> String {
            let name = r.name.map { escape($0) }
            switch form {
            case .nestedDescriptions:
                return "<rdf:li><rdf:Description>"
                    + (withRectangle ? "<MPReg:Rectangle>\(rect(r))</MPReg:Rectangle>" : "")
                    + (name.map { "<MPReg:PersonDisplayName>\($0)</MPReg:PersonDisplayName>" } ?? "")
                    + "</rdf:Description></rdf:li>"
            case .parseTypeResource:
                return "<rdf:li rdf:parseType=\"Resource\">"
                    + (withRectangle ? "<MPReg:Rectangle>\(rect(r))</MPReg:Rectangle>" : "")
                    + (name.map { "<MPReg:PersonDisplayName>\($0)</MPReg:PersonDisplayName>" } ?? "")
                    + "</rdf:li>"
            case .attributes, .mixed:
                return "<rdf:li><rdf:Description"
                    + (withRectangle ? " MPReg:Rectangle=\"\(rect(r))\"" : "")
                    + (name.map { " MPReg:PersonDisplayName=\"\($0)\"" } ?? "")
                    + "/></rdf:li>"
            }
        }
        let list = "<MPRI:Regions><rdf:Bag>\(regions.map(item).joined())</rdf:Bag></MPRI:Regions>"
        let body: String
        switch form {
        case .nestedDescriptions: body = "<MP:RegionInfo><rdf:Description>\(list)</rdf:Description></MP:RegionInfo>"
        default: body = "<MP:RegionInfo rdf:parseType=\"Resource\">\(list)</MP:RegionInfo>"
        }
        return Fragment(namespaces: [("MP", mp), ("MPRI", mpRegionInfo), ("MPReg", mpRegion)], body: body)
    }

    // MARK: - IPTC Extension

    public static func personInImage(_ names: [String]) -> Fragment {
        let items = names.map { "<rdf:li>\(escape($0))</rdf:li>" }.joined()
        return Fragment(
            namespaces: [("Iptc4xmpExt", iptcExt)],
            body: "<Iptc4xmpExt:PersonInImage><rdf:Bag>\(items)</rdf:Bag></Iptc4xmpExt:PersonInImage>"
        )
    }

    // MARK: - Mots-clés (pour P09 : un mot-clé n'est pas une personne)

    public static func keywords(_ values: [String]) -> Fragment {
        let items = values.map { "<rdf:li>\(escape($0))</rdf:li>" }.joined()
        return Fragment(
            namespaces: [("dc", "http://purl.org/dc/elements/1.1/")],
            body: "<dc:subject><rdf:Bag>\(items)</rdf:Bag></dc:subject>"
        )
    }
}

// MARK: - Images qui portent un paquet

public enum PeopleImages {
    public enum Format: String, CaseIterable {
        case jpeg, tiff, heic, png

        public var typeIdentifier: String {
            switch self {
            case .jpeg: return "public.jpeg"
            case .tiff: return "public.tiff"
            case .heic: return "public.heic"
            case .png: return "public.png"
            }
        }

        public var fileExtension: String { self == .jpeg ? "jpg" : (self == .tiff ? "tif" : rawValue) }
    }

    public enum WriteOutcome: Equatable {
        case written(Data)
        /// `CGImageMetadataCreateFromXMPData` a refusé le paquet : aucune image n'a pu être fabriquée par cette voie.
        case packetRejectedByImageIO
        case encoderFailed
    }

    private static func segment(_ marker: UInt8, _ payload: Data) -> Data {
        var out = Data([0xFF, marker])
        let length = UInt16(payload.count + 2)
        out.append(UInt8(length >> 8))
        out.append(UInt8(length & 0xFF))
        out.append(payload)
        return out
    }

    /// Une image du format demandé qui porte le paquet. JPEG : segment APP1 assemblé octet par octet
    /// (aucune dépendance à la capacité d'ImageIO d'écrire une structure). Autres formats : par ImageIO.
    public static func image(_ format: Format, packet: Data, orientation: Int? = nil) throws -> WriteOutcome {
        let cgImage = try TemporaryLibrary.makeImage(width: 64, height: 48, shade: 0.5)
        if format == .jpeg {
            let base = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(base, format.typeIdentifier as CFString, 1, nil) else { return .encoderFailed }
            var properties: [CFString: Any] = [:]
            if let orientation { properties[kCGImagePropertyOrientation] = orientation }
            CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { return .encoderFailed }
            let data = base as Data
            var out = Data(data.prefix(2))
            out.append(segment(0xE1, Data("http://ns.adobe.com/xap/1.0/\0".utf8) + packet))
            out.append(data.dropFirst(2))
            return .written(out)
        }
        guard let metadata = CGImageMetadataCreateFromXMPData(packet as CFData) else { return .packetRejectedByImageIO }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, format.typeIdentifier as CFString, 1, nil) else { return .encoderFailed }
        var options: [CFString: Any] = [:]
        if let orientation { options[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImageAndMetadata(destination, cgImage, metadata, options.isEmpty ? nil : options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return .encoderFailed }
        return .written(data as Data)
    }

    // MARK: Paquet « étranger » substitué dans un fichier écrit par ImageIO

    public enum PatchOutcome: Equatable {
        case written(Data)
        case placeholderRejected
        case xmpNotFound
        case placeholderTooSmall(needed: Int, available: Int)
    }

    private static func range(of needle: String, in data: Data, from start: Int = 0) -> Range<Int>? {
        let bytes = Data(needle.utf8)
        guard let found = data.range(of: bytes, in: (data.startIndex + start)..<data.endIndex) else { return nil }
        return found
    }

    private static let crcTable: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 { value = (value & 1) != 0 ? (0xEDB88320 ^ (value >> 1)) : (value >> 1) }
        return value
    }

    private static func crc32(_ bytes: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in bytes { crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }

    /// Une image dont le paquet XMP n'est PAS passé par le sérialiseur d'ImageIO : on écrit d'abord une image
    /// porteuse d'un paquet « réservation » volumineux, puis on remplace ses octets, sur place, par le paquet
    /// voulu, complété d'espaces (le remplissage normal d'un paquet XMP). La taille du fichier ne change pas :
    /// décalages TIFF et tailles d'items HEIC restent valables. Pour PNG, la somme de contrôle du bloc est
    /// recalculée. Reproduit la lecture d'un fichier produit par un autre outil, ce qu'une écriture par
    /// ImageIO ne permet pas de distinguer d'une perte à l'écriture.
    public static func foreignImage(_ format: Format, packet: Data) throws -> PatchOutcome {
        precondition(format != .jpeg, "JPEG est déjà assemblé octet par octet")
        let placeholder = PeopleXMP.packet([PeopleXMP.keywords([String(repeating: "x", count: 24_000)])])
        let outcome = try image(format, packet: placeholder)
        guard case let .written(original) = outcome else { return .placeholderRejected }
        var data = original
        guard let start = range(of: "<x:xmpmeta", in: data),
              let tail = range(of: "</x:xmpmeta>", in: data, from: start.lowerBound - data.startIndex) else { return .xmpNotFound }
        let region = start.lowerBound..<tail.upperBound
        guard let mineStart = range(of: "<x:xmpmeta", in: packet),
              let mineEnd = range(of: "</x:xmpmeta>", in: packet) else { return .xmpNotFound }
        var replacement = Data(packet[mineStart.lowerBound..<mineEnd.upperBound])
        guard replacement.count <= region.count else { return .placeholderTooSmall(needed: replacement.count, available: region.count) }
        replacement.append(Data(repeating: 0x20, count: region.count - replacement.count))
        data.replaceSubrange(region, with: replacement)
        if format == .png { try fixPNGChecksum(&data, containing: region) }
        return .written(data)
    }

    private static func fixPNGChecksum(_ data: inout Data, containing region: Range<Int>) throws {
        var offset = 8
        while offset + 12 <= data.count {
            let length = data[offset..<offset + 4].reduce(0) { ($0 << 8) | Int($1) }
            let body = (offset + 8)..<(offset + 8 + length)
            if body.contains(region.lowerBound) {
                let crc = crc32(data[(offset + 4)..<body.upperBound])
                let bytes = [UInt8(crc >> 24), UInt8((crc >> 16) & 0xFF), UInt8((crc >> 8) & 0xFF), UInt8(crc & 0xFF)]
                data.replaceSubrange(body.upperBound..<(body.upperBound + 4), with: bytes)
                return
            }
            offset = body.upperBound + 4
        }
        throw CocoaError(.fileReadCorruptFile)
    }
}
