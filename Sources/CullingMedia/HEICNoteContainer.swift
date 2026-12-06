import Foundation

// Tranche 023, famille « HEIC à carte de gain, XMP sans marge ».
// Ce fichier lit un conteneur HEIF sans rien écrire. `RatingFileWrite` l'utilise pour la 022 (file, sauvegarde,
// journal, reprise, restauration). Voir `specs/023-heic-file-rating/gain-map-slice.md`.

/// Motif de refus, avec un message français. Un refus est décidé avant tout octet écrit.
struct HEICNoteRefusal: Error, Equatable, Sendable {
    enum Code: String, Sendable, CaseIterable {
        case notHEIF, tooLarge, brands, structure, topLevel, metaChildren, locations, itemInfo, primary, itemTypes
        case properties, depth, groups, xmpAttachment, xmpShared, xmpForm, xmpNote, exifForm, exifNote, discordant, ambiguous
        case overflow, verification
    }

    var code: Code
    var detail: String

    init(_ code: Code, _ detail: String) {
        self.code = code
        self.detail = detail
    }

    /// Structure non comprise : refus de structure, fichier intact. Une note Exif ou discordante bloque aussi
    /// avant l'écriture. Le dépassement et l'autocontrôle restent une vérification échouée.
    var echec: EcritureFailure {
        switch code {
        case .notHEIF: return .formatRefused
        case .overflow, .verification: return .preservation
        case .exifNote, .discordant, .xmpNote: return .structure
        default: return .structure
        }
    }

    var message: String {
        switch code {
        case .notHEIF: return "Ce fichier n'est pas un HEIC."
        case .tooLarge: return "Fichier trop volumineux pour une écriture vérifiée."
        case .brands: return "Type de HEIC non pris en charge."
        case .structure, .topLevel, .metaChildren, .locations, .itemInfo: return "Structure du conteneur non comprise."
        case .primary, .itemTypes, .properties, .groups: return "Ce HEIC contient des éléments qui ne sont pas pris en charge."
        case .depth: return "Couleur au-delà de 8 bits non prise en charge."
        case .xmpAttachment: return "Le XMP de l'image principale n'est pas unique."
        case .xmpShared: return "Le XMP de l'image principale est partagé avec une image qui n'en est pas une vue alternative."
        case .xmpForm: return "Le XMP a une forme non comprise."
        case .xmpNote: return "Une note du fichier est écrite sous une forme non comprise."
        case .exifForm: return "L'Exif a une forme non comprise."
        case .exifNote: return "La note Exif n'est pas une valeur modifiable sur place. Rien n'a été écrit."
        case .discordant: return "Les notes du fichier se contredisent. Rien n'a été écrit."
        case .ambiguous: return "Le rattachement de cette note à l'image principale est ambigu. Rien n'a été écrit."
        case .overflow: return "Le fichier est trop grand pour cette écriture."
        case .verification: return "La vérification prévue a échoué avant l'écriture. Rien n'a été écrit."
        }
    }
}

struct HEICBox: Equatable {
    var type: String
    var start: Int
    var headerSize: Int
    var end: Int
    var payload: Range<Int> { (start + headerSize)..<end }
    var size: Int { end - start }
}

/// Curseur de lecture, borné. Toute lecture hors limites refuse, jamais de plantage.
struct HEICCursor {
    let bytes: [UInt8]
    var at: Int
    let end: Int

    init(_ bytes: [UInt8], _ range: Range<Int>) {
        self.bytes = bytes
        self.at = range.lowerBound
        self.end = range.upperBound
    }

    var remaining: Int { end - at }

    mutating func take(_ width: Int) throws -> Int {
        guard width >= 0, width <= 8, at >= 0, at + width <= end, end <= bytes.count else {
            throw HEICNoteRefusal(.structure, "lecture hors limites")
        }
        var value: UInt64 = 0
        for index in 0..<width { value = (value << 8) | UInt64(bytes[at + index]) }
        at += width
        guard value < (1 << 62) else { throw HEICNoteRefusal(.structure, "entier trop grand") }
        return Int(value)
    }

    mutating func skip(_ count: Int) throws {
        guard count >= 0, at + count <= end else { throw HEICNoteRefusal(.structure, "saut hors limites") }
        at += count
    }

    mutating func fourcc() throws -> String {
        guard at + 4 <= end, end <= bytes.count else { throw HEICNoteRefusal(.structure, "code de type tronqué") }
        let slice = bytes[at..<(at + 4)]
        at += 4
        if slice.allSatisfy({ $0 >= 32 && $0 < 127 }) { return String(decoding: slice, as: UTF8.self) }
        return slice.map { String(format: "%02x", $0) }.joined()
    }

    mutating func cString() throws -> String {
        guard let stop = (at..<end).first(where: { bytes[$0] == 0 }) else { throw HEICNoteRefusal(.structure, "chaîne non terminée") }
        let text = String(decoding: bytes[at..<stop], as: UTF8.self)
        at = stop + 1
        return text
    }
}

enum HEICBoxes {
    /// Les boîtes d'une plage, qui la recouvrent exactement. Une boîte tronquée ou qui déborde refuse.
    static func read(_ bytes: [UInt8], in range: Range<Int>) throws -> [HEICBox] {
        var out: [HEICBox] = []
        var at = range.lowerBound
        while at < range.upperBound {
            var cursor = HEICCursor(bytes, at..<range.upperBound)
            let size32 = try cursor.take(4)
            let type = try cursor.fourcc()
            var header = 8
            var size = size32
            if size32 == 1 {
                size = try cursor.take(8)
                header = 16
            } else if size32 == 0 {
                size = range.upperBound - at
            }
            guard size >= header, at + size <= range.upperBound else { throw HEICNoteRefusal(.structure, "boîte \(type) tronquée ou qui déborde") }
            out.append(HEICBox(type: type, start: at, headerSize: header, end: at + size))
            at += size
        }
        return out
    }

    /// Octets du champ taille d'une boîte. Une boîte à taille ouverte (0) ne se met pas à jour : refus.
    static func sizeField(_ bytes: [UInt8], _ box: HEICBox) throws -> Range<Int> {
        var cursor = HEICCursor(bytes, box.start..<box.end)
        let size32 = try cursor.take(4)
        if size32 == 0 { throw HEICNoteRefusal(.structure, "boîte \(box.type) à taille ouverte") }
        return box.headerSize == 16 ? (box.start + 8)..<(box.start + 16) : box.start..<(box.start + 4)
    }
}

enum HEICBytes {
    static func get(_ bytes: [UInt8], _ range: Range<Int>) -> Int {
        var value = 0
        for index in range { value = (value << 8) | Int(bytes[index]) }
        return value
    }

    static func put(_ bytes: inout [UInt8], _ range: Range<Int>, _ value: Int) {
        let width = range.count
        for (index, position) in range.enumerated() { bytes[position] = UInt8((value >> (8 * (width - 1 - index))) & 0xFF) }
    }

    static func be(_ value: Int, width: Int) -> [UInt8] {
        (0..<width).map { UInt8((value >> (8 * (width - 1 - $0))) & 0xFF) }
    }
}

/// Lecture structurée d'un HEIC. Les formes non prouvées refusent, aucune n'est devinée.
struct HEICContainer {
    struct Item: Equatable {
        var id: Int
        var type: String
        var contentType: String?
        var box: HEICBox
        var version: Int
    }

    struct Location: Equatable {
        var id: Int
        var method: Int
        var offset: Int
        var length: Int
        var entryStart: Int
        var offsetAt: Int
        var lengthAt: Int
        /// Plage absolue dans le fichier. Pour la méthode 1, relative au début de `idat`, d'où sa résolution à part.
        var range: Range<Int> { offset..<(offset + length) }
    }

    struct Reference: Equatable {
        var type: String
        var from: Int
        var to: [Int]
        var box: HEICBox
    }

    static let maxBytes = 64 * 1024 * 1024
    static let allowedBrands: Set<String> = ["heic", "mif1", "miaf", "MiHB", "MiHE", "MiPr", "tmap"]
    static let allowedProperties: Set<String> = ["ispe", "pixi", "hvcC", "colr", "irot", "auxC", "clli"]

    var bytes: [UInt8]
    var major = ""
    var compatible: [String] = []
    var top: [HEICBox] = []
    var meta = HEICBox(type: "", start: 0, headerSize: 8, end: 0)
    var children: [HEICBox] = []
    var mdat = HEICBox(type: "", start: 0, headerSize: 8, end: 0)
    var iinf = HEICBox(type: "", start: 0, headerSize: 8, end: 0)
    var iinfVersion = 0
    var iloc = HEICBox(type: "", start: 0, headerSize: 8, end: 0)
    var ilocCountAt = 0
    var ilocVersion = 1
    var iref: HEICBox?
    var irefVersion = 0
    var idat: HEICBox?
    var items: [Item] = []
    var locations: [Location] = []
    var references: [Reference] = []
    var primary = 0
    var altr: [[Int]] = []
    var propertyTypes: [String] = []

    func location(of id: Int) -> Location? { locations.first { $0.id == id } }
    func item(_ id: Int) -> Item? { items.first { $0.id == id } }

    /// Plage absolue d'un item dont les octets sont dans `mdat` (méthode 0).
    func mdatRange(of id: Int) -> Range<Int>? {
        guard let location = location(of: id), location.method == 0 else { return nil }
        return location.range
    }

    /// Octets d'un item, quelle que soit la méthode de construction.
    func payload(of id: Int) -> ArraySlice<UInt8>? {
        guard let location = location(of: id) else { return nil }
        if location.method == 0 { return bytes[location.range] }
        guard let idat else { return nil }
        let start = idat.payload.lowerBound + location.offset
        return bytes[start..<(start + location.length)]
    }

    static func parse(_ data: Data) throws -> HEICContainer {
        guard data.count <= maxBytes else { throw HEICNoteRefusal(.tooLarge, "\(data.count) octets") }
        let bytes = [UInt8](data)
        guard bytes.count >= 16, Array(bytes[4..<8]) == Array("ftyp".utf8) else { throw HEICNoteRefusal(.notHEIF, "pas de boîte ftyp en tête") }
        var container = HEICContainer(bytes: bytes)
        container.top = try HEICBoxes.read(bytes, in: 0..<bytes.count)
        guard container.top.map(\.type) == ["ftyp", "meta", "mdat"] else {
            throw HEICNoteRefusal(.topLevel, "boîtes de premier niveau \(container.top.map(\.type))")
        }
        guard let mdat = container.top.last, mdat.end == bytes.count else { throw HEICNoteRefusal(.topLevel, "mdat n'est pas le dernier cadre") }
        container.mdat = mdat
        container.meta = container.top[1]
        try container.readBrands(container.top[0])
        guard container.meta.payload.count >= 4 else { throw HEICNoteRefusal(.structure, "meta trop courte") }
        container.children = try HEICBoxes.read(bytes, in: (container.meta.payload.lowerBound + 4)..<container.meta.payload.upperBound)
        try container.checkChildren()
        try container.readItems()
        try container.readLocations()
        try container.readReferences()
        try container.readPrimaryAndGroups()
        try container.readProperties()
        try container.checkLocations()
        return container
    }

    private func child(_ type: String) -> HEICBox? { children.first { $0.type == type } }

    private mutating func readBrands(_ ftyp: HEICBox) throws {
        var cursor = HEICCursor(bytes, ftyp.payload)
        major = try cursor.fourcc()
        try cursor.skip(4)
        guard cursor.remaining % 4 == 0 else { throw HEICNoteRefusal(.brands, "liste de marques tronquée") }
        while cursor.remaining > 0 { compatible.append(try cursor.fourcc()) }
        guard major == "heic", Set(compatible).isSubset(of: Self.allowedBrands) else {
            throw HEICNoteRefusal(.brands, "majeure \(major), compatibles \(compatible)")
        }
    }

    private func checkChildren() throws {
        let allowed: Set<String> = ["hdlr", "dinf", "pitm", "iinf", "iref", "iprp", "grpl", "idat", "iloc"]
        let types = children.map(\.type)
        guard Set(types).isSubset(of: allowed), Set(types).count == types.count else {
            throw HEICNoteRefusal(.metaChildren, "enfants de meta \(types)")
        }
        for required in ["pitm", "iinf", "iloc", "iref", "iprp"] where !types.contains(required) {
            throw HEICNoteRefusal(.metaChildren, "\(required) absente")
        }
    }

    private mutating func readItems() throws {
        iinf = child("iinf")!
        var cursor = HEICCursor(bytes, iinf.payload)
        iinfVersion = try cursor.take(1)
        try cursor.skip(3)
        guard iinfVersion <= 1 else { throw HEICNoteRefusal(.itemInfo, "iinf version \(iinfVersion)") }
        let count = try cursor.take(iinfVersion == 0 ? 2 : 4)
        let boxes = try HEICBoxes.read(bytes, in: cursor.at..<iinf.payload.upperBound)
        guard boxes.count == count, boxes.allSatisfy({ $0.type == "infe" }) else { throw HEICNoteRefusal(.itemInfo, "nombre d'infe incohérent") }
        for box in boxes {
            var c = HEICCursor(bytes, box.payload)
            let version = try c.take(1)
            try c.skip(3)
            guard version == 2 || version == 3 else { throw HEICNoteRefusal(.itemInfo, "infe version \(version)") }
            let id = try c.take(version == 2 ? 2 : 4)
            _ = try c.take(2)
            let type = try c.fourcc()
            _ = try c.cString()
            var contentType: String?
            if type == "mime" {
                contentType = try c.cString()
                if c.remaining > 0 { _ = try c.cString() }
                guard c.remaining == 0 else { throw HEICNoteRefusal(.itemInfo, "infe mime : octets en trop") }
            }
            items.append(Item(id: id, type: type, contentType: contentType, box: box, version: version))
        }
        guard Set(items.map(\.id)).count == items.count else { throw HEICNoteRefusal(.itemInfo, "identifiants d'items en double") }
    }

    private mutating func readLocations() throws {
        iloc = child("iloc")!
        var c = HEICCursor(bytes, iloc.payload)
        let version = try c.take(1)
        try c.skip(3)
        guard version == 0 || version == 1 else { throw HEICNoteRefusal(.locations, "iloc version \(version)") }
        ilocVersion = version
        let sizes = try c.take(1)
        let more = try c.take(1)
        guard sizes == 0x44, more == 0x00 else { throw HEICNoteRefusal(.locations, "tailles iloc non prises en charge") }
        ilocCountAt = c.at
        let count = try c.take(2)
        for _ in 0..<count {
            let entryStart = c.at
            let id = try c.take(2)
            let method = version == 1 ? try c.take(2) & 0x0F : 0
            guard try c.take(2) == 0, try c.take(2) == 1 else { throw HEICNoteRefusal(.locations, "item \(id) : référence de données ou étendues multiples") }
            let offsetAt = c.at
            let offset = try c.take(4)
            let lengthAt = c.at
            let length = try c.take(4)
            locations.append(Location(id: id, method: method, offset: offset, length: length, entryStart: entryStart, offsetAt: offsetAt, lengthAt: lengthAt))
        }
        guard c.remaining == 0 else { throw HEICNoteRefusal(.locations, "octets en trop dans iloc") }
        guard Set(locations.map(\.id)).count == locations.count else { throw HEICNoteRefusal(.locations, "item en double dans iloc") }
        idat = child("idat")
    }

    private mutating func readReferences() throws {
        guard let box = child("iref") else { return }
        iref = box
        var cursor = HEICCursor(bytes, box.payload)
        irefVersion = try cursor.take(1)
        try cursor.skip(3)
        guard irefVersion <= 1 else { throw HEICNoteRefusal(.structure, "iref version \(irefVersion)") }
        let width = irefVersion == 0 ? 2 : 4
        for sub in try HEICBoxes.read(bytes, in: cursor.at..<box.payload.upperBound) {
            var c = HEICCursor(bytes, sub.payload)
            let from = try c.take(width)
            let count = try c.take(2)
            var to: [Int] = []
            for _ in 0..<count { to.append(try c.take(width)) }
            guard c.remaining == 0 else { throw HEICNoteRefusal(.structure, "référence \(sub.type) : octets en trop") }
            references.append(Reference(type: sub.type, from: from, to: to, box: sub))
        }
    }

    private mutating func readPrimaryAndGroups() throws {
        let pitm = child("pitm")!
        var c = HEICCursor(bytes, pitm.payload)
        let version = try c.take(1)
        try c.skip(3)
        guard version <= 1 else { throw HEICNoteRefusal(.primary, "pitm version \(version)") }
        primary = try c.take(version == 0 ? 2 : 4)
        guard let item = item(primary), item.type == "grid" || item.type == "hvc1" else {
            throw HEICNoteRefusal(.primary, "image principale absente ou d'un type non pris en charge")
        }
        guard let grpl = child("grpl") else { return }
        for group in try HEICBoxes.read(bytes, in: grpl.payload) {
            guard group.type == "altr" else { throw HEICNoteRefusal(.groups, "groupe \(group.type)") }
            var g = HEICCursor(bytes, group.payload)
            try g.skip(4)
            _ = try g.take(4)
            let count = try g.take(4)
            var ids: [Int] = []
            for _ in 0..<count { ids.append(try g.take(4)) }
            guard g.remaining == 0 else { throw HEICNoteRefusal(.groups, "groupe altr : octets en trop") }
            altr.append(ids)
        }
    }

    private mutating func readProperties() throws {
        let iprp = child("iprp")!
        let parts = try HEICBoxes.read(bytes, in: iprp.payload)
        guard Set(parts.map(\.type)).isSubset(of: ["ipco", "ipma"]), parts.filter({ $0.type == "ipco" }).count == 1 else {
            throw HEICNoteRefusal(.properties, "iprp \(parts.map(\.type))")
        }
        let ipco = parts.first { $0.type == "ipco" }!
        for property in try HEICBoxes.read(bytes, in: ipco.payload) {
            propertyTypes.append(property.type)
            if property.type == "hvcC" {
                guard property.payload.count > 18 else { throw HEICNoteRefusal(.properties, "hvcC trop courte") }
                let base = property.payload.lowerBound
                let luma = Int(bytes[base + 17] & 0x07) + 8
                let chroma = Int(bytes[base + 18] & 0x07) + 8
                guard luma == 8, chroma == 8 else { throw HEICNoteRefusal(.depth, "profondeur \(luma)/\(chroma)") }
            }
        }
        guard Set(propertyTypes).isSubset(of: Self.allowedProperties) else {
            throw HEICNoteRefusal(.properties, "propriétés \(Set(propertyTypes).subtracting(Self.allowedProperties).sorted())")
        }
    }

    private func checkLocations() throws {
        guard Set(locations.map(\.id)) == Set(items.map(\.id)) else { throw HEICNoteRefusal(.locations, "items et iloc ne correspondent pas") }
        var spans: [Range<Int>] = []
        for location in locations {
            switch location.method {
            case 0:
                guard location.length > 0, location.offset >= mdat.payload.lowerBound, location.offset + location.length <= mdat.payload.upperBound else {
                    throw HEICNoteRefusal(.locations, "item \(location.id) hors de mdat")
                }
                spans.append(location.range)
            case 1:
                guard let idat, location.offset + location.length <= idat.payload.count else { throw HEICNoteRefusal(.locations, "item \(location.id) hors de idat") }
            default:
                throw HEICNoteRefusal(.locations, "méthode de construction \(location.method)")
            }
        }
        let sorted = spans.sorted { $0.lowerBound < $1.lowerBound }
        for (left, right) in zip(sorted, sorted.dropFirst()) where left.upperBound > right.lowerBound {
            throw HEICNoteRefusal(.locations, "étendues d'items qui se chevauchent")
        }
        let types = Set(items.map(\.type))
        guard types.isSubset(of: ["hvc1", "grid", "Exif", "mime", "tmap"]) else {
            throw HEICNoteRefusal(.itemTypes, "types d'items \(types.subtracting(["hvc1", "grid", "Exif", "mime", "tmap"]).sorted())")
        }
        for item in items where item.type == "mime" && item.contentType != "application/rdf+xml" {
            throw HEICNoteRefusal(.itemTypes, "item mime d'un autre type")
        }
    }
}
