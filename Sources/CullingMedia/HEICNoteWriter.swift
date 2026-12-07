import CryptoKit
import CullingCore
import Foundation

/// Notes Exif d'un item HEIC : `Rating` (0x4746) et `RatingPercent` (0x4749).
/// Seule une valeur entière déjà présente, de type SHORT ou LONG non signé, tenue dans les quatre octets de l'entrée, est lue ou réécrite.
/// Aucune balise n'est créée. « Sans note » écrit 0. Un négatif n'est jamais stocké par débordement. Les autres octets de l'item restent en place.
enum HEICExifNote {
    struct Slot {
        var tag: Int
        var range: Range<Int>
        var big: Bool
    }

    /// Entiers non signés, tels que les écrit ExifTool (`int16u`). Pas de rejet.
    /// `Rating` : 0 sans note, 1 à 5 étoiles. `RatingPercent` : 0, puis 1, 25, 50, 75, 99.
    /// 65535 et toute autre valeur sont invalides, pas −1.
    static func token(tag: Int, value: Int) -> ExternalRatingToken {
        if tag == 0x4749 {
            switch value {
            case 0: return .zero
            case 1: return .stars(1)
            case 25: return .stars(2)
            case 50: return .stars(3)
            case 75: return .stars(4)
            case 99: return .stars(5)
            default: return .invalid
            }
        }
        switch value {
        case 0: return .zero
        case 1 ... 5: return .stars(value)
        default: return .invalid
        }
    }

    static func slots(_ item: [UInt8]) throws -> [Slot] {
        let b = item
        func refuse(_ detail: String) -> HEICNoteRefusal { HEICNoteRefusal(.exifForm, detail) }
        guard b.count >= 18, Array(b[0..<4]) == [0, 0, 0, 6], Array(b[4..<10]) == Array("Exif".utf8) + [0, 0] else {
            throw refuse("en-tête de l'item Exif non compris")
        }
        let big: Bool
        switch (b[10], b[11]) {
        case (0x4D, 0x4D): big = true
        case (0x49, 0x49): big = false
        default: throw refuse("ordre des octets TIFF non reconnu")
        }
        func u16(_ at: Int) throws -> Int {
            guard at >= 0, at + 2 <= b.count else { throw refuse("lecture hors de l'item") }
            return big ? Int(b[at]) << 8 | Int(b[at + 1]) : Int(b[at + 1]) << 8 | Int(b[at])
        }
        func u32(_ at: Int) throws -> Int {
            guard at >= 0, at + 4 <= b.count else { throw refuse("lecture hors de l'item") }
            return big ? (try u16(at) << 16 | u16(at + 2)) : (try u16(at + 2) << 16 | u16(at))
        }
        guard try u16(12) == 42 else { throw refuse("marque TIFF 42 absente") }
        var queue = [try u32(14)]
        var visited = Set<Int>()
        var found: [Slot] = []
        while !queue.isEmpty {
            let offset = queue.removeFirst()
            guard visited.insert(offset).inserted, visited.count <= 16 else { throw refuse("boucle ou trop d'IFD") }
            let at = 10 + offset
            guard offset >= 8 else { throw refuse("IFD avant l'en-tête") }
            let count = try u16(at)
            guard count > 0, at + 2 + 12 * count + 4 <= b.count else { throw refuse("table d'IFD tronquée") }
            for index in 0..<count {
                let entry = at + 2 + 12 * index
                let tag = try u16(entry)
                if tag == 0x4746 || tag == 0x4749 {
                    let type = try u16(entry + 2)
                    let width = type == 3 ? 2 : type == 4 ? 4 : 0
                    guard width > 0, try u32(entry + 4) == 1 else {
                        throw HEICNoteRefusal(.exifNote, "balise \(String(format: "%04X", tag)) ni SHORT ni LONG de compte 1")
                    }
                    found.append(Slot(tag: tag, range: (entry + 8)..<(entry + 8 + width), big: big))
                }
                if tag == 0x014A { throw refuse("SubIFDs (0x014A) : forme non comprise") }
                if [0x8769, 0x8825, 0xA005].contains(tag) {
                    guard try u16(entry + 2) == 4, try u32(entry + 4) == 1 else { throw refuse("pointeur de sous-IFD non compris") }
                    queue.append(try u32(entry + 8))
                }
            }
            let next = try u32(at + 2 + 12 * count)
            if next != 0 { queue.append(next) }
        }
        return found
    }

    static func value(_ bytes: [UInt8], _ slot: Slot) -> Int {
        var number = 0
        if slot.big {
            for index in slot.range { number = (number << 8) | Int(bytes[index]) }
        } else {
            for index in slot.range.reversed() { number = (number << 8) | Int(bytes[index]) }
        }
        return number
    }

    static func tokens(_ item: [UInt8]) throws -> [ExternalRatingToken] {
        try slots(item).map { token(tag: $0.tag, value: value(item, $0)) }
    }

    /// Même item, aux octets des valeurs de note près.
    static func equivalent(_ left: [UInt8], _ right: [UInt8]) -> Bool {
        guard let a = try? neutral(left), let b = try? neutral(right) else { return false }
        return a == b
    }

    private static func neutral(_ item: [UInt8]) throws -> [UInt8] {
        var copy = item
        for slot in try slots(item) {
            for index in slot.range { copy[index] = 0 }
        }
        return copy
    }

    /// Réécrit les balises déjà présentes. La longueur ne change pas. `ranges` sont des positions dans le fichier d'origine.
    static func rewrite(_ data: Data, stars: Int?) throws -> (data: [UInt8], ranges: [Range<Int>], changed: Bool) {
        let container = try HEICContainer.parse(data)
        var bytes = container.bytes
        var ranges: [Range<Int>] = []
        var changed = false
        for item in container.items where item.type == "Exif" && HEICNoteWriter.scope(of: item.id, in: container) == .primary {
            guard let span = absoluteRange(container, item.id) else { throw HEICNoteRefusal(.exifForm, "item Exif illisible") }
            var payload = Array(bytes[span])
            let found = try slots(payload)
            var itemChanged = false
            for slot in found {
                let number: Int
                if let stars { number = slot.tag == 0x4746 ? stars : HEICNoteXMP.percent(stars) }
                else { number = 0 }
                if value(payload, slot) == number { continue }
                try write(&payload, slot, number)
                ranges.append((span.lowerBound + slot.range.lowerBound)..<(span.lowerBound + slot.range.upperBound))
                itemChanged = true
            }
            if itemChanged {
                bytes.replaceSubrange(span, with: payload)
                changed = true
            }
        }
        return (bytes, ranges, changed)
    }

    private static func write(_ bytes: inout [UInt8], _ slot: Slot, _ number: Int) throws {
        guard number >= 0 else {
            throw HEICNoteRefusal(.exifNote, "refus d'écrire \(number) dans un entier Exif non signé")
        }
        let stored = number
        for (offset, index) in slot.range.enumerated() {
            let shift = slot.big ? (slot.range.count - 1 - offset) * 8 : offset * 8
            bytes[index] = UInt8((stored >> shift) & 0xFF)
        }
    }

    static func absoluteRange(_ container: HEICContainer, _ id: Int) -> Range<Int>? {
        guard let location = container.location(of: id) else { return nil }
        if location.method == 0 { return location.range }
        guard location.method == 1, let idat = container.idat else { return nil }
        let start = idat.payload.lowerBound + location.offset
        return start..<(start + location.length)
    }
}

/// Écriture de la note dans un HEIC de la famille « carte de gain, XMP sans marge » (et dans les formes plus simples
/// que le même contrôle admet). Trois chemins, jamais d'ImageIO, jamais de réencodage :
/// - `inPlace` : l'item XMP garde sa longueur (marge, ou remplacement d'un chiffre) ;
/// - `relocated` : l'item XMP grandit, ses nouveaux octets sont ajoutés à la fin de `mdat`, l'entrée `iloc` pointe vers eux,
///   l'ancienne place est mise à zéro. Aucun autre item ne bouge ;
/// - `created` : l'image principale n'a pas de XMP. Un item est créé (`infe`, `cdsc`, entrée `iloc`), `meta` grandit,
///   tous les décalages `iloc` de `mdat` augmentent de la même valeur.
/// Tout est calculé en mémoire. Un refus ou un autocontrôle qui échoue ne laisse rien à écrire.
enum HEICNoteWriter {
    enum Path: String, Sendable { case unchanged, inPlace, relocated, created }

    struct Output {
        var data: [UInt8]
        var path: Path
        /// Item XMP écrit (créé pour `created`).
        var target: Int?
        /// Octets insérés, en positions d'avant écriture.
        var insertions: [(at: Int, length: Int)] = []
        /// Octets d'avant écriture qui ont le droit de changer : champs de taille, de compte, de décalage, ancienne place du XMP, valeurs de note.
        var patched: [Range<Int>] = []
        /// Anciennes places d'items XMP déplacés, en coordonnées du fichier produit. Elles doivent être à zéro.
        var cleared: [Range<Int>] = []
        /// Octets ajoutés à la fin du fichier.
        var appended = 0
    }

    // MARK: Admission

    /// Items XMP qui décrivent l'image principale. Chacun peut aussi décrire une vue alternative (`altr`).
    /// Un rattachement vers une autre image refuse. Plusieurs items restent distincts : ils ne sont ni fusionnés ni refusés.
    static func primaryXMPs(_ container: HEICContainer) throws -> [HEICContainer.Item] {
        let xmps = container.items.filter { $0.type == "mime" && $0.contentType == "application/rdf+xml" }
        var attached: [HEICContainer.Item] = []
        for xmp in xmps {
            let targets = container.references.filter { $0.type == "cdsc" && $0.from == xmp.id }.flatMap(\.to)
            if targets.contains(container.primary) { attached.append(xmp) }
        }
        let mates = Set(container.altr.filter { $0.contains(container.primary) }.flatMap { $0 })
        for xmp in attached {
            let targets = Set(container.references.filter { $0.type == "cdsc" && $0.from == xmp.id }.flatMap(\.to))
            let strangers = targets.subtracting([container.primary]).subtracting(mates)
            guard strangers.isEmpty else {
                throw HEICNoteRefusal(.xmpShared, "l'item XMP vise aussi \(strangers.count) image(s) hors du groupe de l'image principale")
            }
        }
        return attached
    }

    /// Un item XMP de l'image principale, ancre du premier passage et d'une création s'il n'y en a aucun.
    /// Ce n'est pas un choix : chaque item qui décrit l'image principale est écrit.
    static func xmpTarget(_ container: HEICContainer) throws -> HEICContainer.Item? {
        try primaryXMPs(container).first
    }

    /// Rattachement d'un item à l'image `pitm`, d'après `cdsc` seulement.
    enum MetadataScope: Equatable { case primary, auxiliary, unlinked, ambiguous }

    static func scope(of itemID: Int, in container: HEICContainer) -> MetadataScope {
        let targets = container.references.filter { $0.type == "cdsc" && $0.from == itemID }.flatMap(\.to)
        if targets.isEmpty { return .unlinked }
        let mates = Set(container.altr.filter { $0.contains(container.primary) }.flatMap { $0 })
        let set = Set(targets)
        if set.contains(container.primary) {
            let strangers = set.subtracting([container.primary]).subtracting(mates)
            return strangers.isEmpty ? .primary : .ambiguous
        }
        return .auxiliary
    }

    /// Une note dont on ne peut pas dire si elle décrit l'image principale refuse, avant toute écriture.
    private static func refuseAmbiguous(_ container: HEICContainer) throws {
        for item in container.items {
            let metadata = item.type == "Exif" || (item.type == "mime" && item.contentType == "application/rdf+xml")
            guard metadata else { continue }
            switch scope(of: item.id, in: container) {
            case .primary, .auxiliary:
                continue
            case .ambiguous:
                throw HEICNoteRefusal(.ambiguous, "item \(item.id) : cdsc vers l'image principale et une image hors de son groupe")
            case .unlinked:
                if try carriesNote(container, item) {
                    throw HEICNoteRefusal(.ambiguous, "item \(item.id) : note sans référence cdsc")
                }
            }
        }
    }

    private static func carriesNote(_ container: HEICContainer, _ item: HEICContainer.Item) throws -> Bool {
        guard let payload = container.payload(of: item.id) else { return false }
        let bytes = Array(payload)
        if item.type == "Exif" {
            do { return try !HEICExifNote.slots(bytes).isEmpty }
            catch let refusal as HEICNoteRefusal where refusal.code == .exifNote {
                throw HEICNoteRefusal(.ambiguous, "note Exif sans rattachement cdsc")
            } catch { return false }
        }
        return try ratingFields(bytes) != nil
    }

    /// Note lue dans l'XMP de l'image principale : `.absent` s'il n'y a pas d'XMP pour elle.
    static func readNote(_ data: Data) throws -> ExternalRatingToken {
        let container = try HEICContainer.parse(data)
        guard let xmp = try xmpTarget(container), let range = container.mdatRange(of: xmp.id) else { return .absent }
        return try HEICNoteXMP.readToken(Array(container.bytes[range]))
    }

    /// Note commune des métadonnées qui décrivent l'image principale. Une note d'image auxiliaire est ignorée.
    /// L'absence et le zéro explicite disent tous deux « sans note ».
    /// Deux niveaux différents, ou un paquet déjà contradictoire, restent `.contradictory` : rien n'est choisi.
    static func readAgreed(_ data: Data) throws -> ExternalRatingToken {
        let container = try HEICContainer.parse(data)
        _ = try primaryXMPs(container)
        try refuseAmbiguous(container)
        var tokens: [ExternalRatingToken] = []
        for item in container.items where item.type == "Exif" && scope(of: item.id, in: container) == .primary {
            guard let payload = container.payload(of: item.id) else { throw HEICNoteRefusal(.exifForm, "item Exif illisible") }
            tokens += try HEICExifNote.tokens(Array(payload))
        }
        for item in container.items where item.type == "mime" && item.contentType == "application/rdf+xml" && scope(of: item.id, in: container) == .primary {
            guard let payload = container.payload(of: item.id) else { throw HEICNoteRefusal(.xmpForm, "item XMP illisible") }
            let bytes = Array(payload)
            let token: ExternalRatingToken
            do { token = HEICNoteXMP.token(try HEICNoteXMP.rdfRoot(bytes).fields) }
            catch {
                let text = String(decoding: bytes, as: UTF8.self)
                if text.contains(":Rating") || text.contains(":rating") || text.contains(":RatingPercent") { throw error }
                continue
            }
            if token != .absent { tokens.append(token) }
        }
        return Self.fold(tokens)
    }

    static func fold(_ tokens: [ExternalRatingToken]) -> ExternalRatingToken {
        if tokens.contains(where: { $0 == .invalid || $0 == .unreadable || $0 == .unsupported }) { return .invalid }
        if tokens.contains(.contradictory) { return .contradictory }
        var levels = Set<Int>()
        for token in tokens {
            switch token {
            case .absent: break
            case .zero: levels.insert(0)
            case .rejected: levels.insert(-1)
            case let .stars(value): levels.insert(value)
            default: return .invalid
            }
        }
        if levels.count > 1 { return .contradictory }
        if levels.isEmpty { return .absent }
        if levels == [0] { return .zero }
        if levels == [-1] { return .rejected }
        if let stars = levels.first, (1 ... 5).contains(stars) { return .stars(stars) }
        return .invalid
    }

    // MARK: Écriture

    /// Ajoute des mots-clés dans les XMP de l'image principale. Les items auxiliaires ne sont pas ouverts.
    static func applyKeywords(_ data: Data, additions: [KeywordXMP.Addition]) throws -> Data {
        let container = try HEICContainer.parse(data)
        let targets = try primaryXMPs(container)
        try refuseAmbiguous(container)
        guard !targets.isEmpty else {
            throw HEICNoteRefusal(.xmpForm, "pas de XMP d'image principale")
        }
        var bytes = container.bytes
        for xmp in targets {
            let current = try HEICContainer.parse(Data(bytes))
            guard scope(of: xmp.id, in: current) == .primary else { continue }
            guard let range = current.mdatRange(of: xmp.id), let location = current.location(of: xmp.id) else {
                throw HEICNoteRefusal(.xmpForm, "l'item XMP n'est pas dans mdat")
            }
            let item = Array(bytes[range])
            guard let text = String(bytes: item, encoding: .utf8) else {
                throw HEICNoteRefusal(.xmpForm, "XMP illisible")
            }
            let editedText: String
            do {
                editedText = try KeywordXMP.edit(text, additions: additions)
            } catch {
                throw HEICNoteRefusal(.xmpForm, "champs de mots-clés non compris")
            }
            let edited = Array(editedText.utf8)
            if edited == item { continue }
            if edited.count == item.count {
                bytes.replaceSubrange(range, with: edited)
                continue
            }
            guard edited.count > item.count else { throw HEICNoteRefusal(.xmpForm, "paquet plus court") }
            for index in range { bytes[index] = 0 }
            let newOffset = bytes.count
            guard newOffset + edited.count < 1 << 32 else { throw HEICNoteRefusal(.overflow, "décalage au-delà de 4 Gio") }
            bytes.append(contentsOf: edited)
            HEICBytes.put(&bytes, location.offsetAt..<(location.offsetAt + 4), newOffset)
            HEICBytes.put(&bytes, location.lengthAt..<(location.lengthAt + 4), edited.count)
            _ = try patchMdatSize(&bytes, current.mdat, grow: edited.count, shift: 0)
        }
        return Data(bytes)
    }

    static func apply(_ data: Data, stars: Int?) throws -> Output {
        if let stars, !(1...5).contains(stars) { throw HEICNoteRefusal(.xmpNote, "note hors de 1 à 5") }
        let admitted = try HEICContainer.parse(data)
        _ = try primaryXMPs(admitted)
        try refuseAmbiguous(admitted)
        let exif = try HEICExifNote.rewrite(data, stars: stars)
        var output = try applyPrimaryXMP(Data(exif.data), stars: stars)
        output.patched.append(contentsOf: exif.ranges)
        if exif.changed, output.path == .unchanged { output.path = .inPlace }
        try editRemainingRatings(&output, stars: stars, originalCount: data.count)
        return output
    }

    /// Item XMP porteur de la note de l'image principale. Les autres items qui ont déjà des champs de note sont traités ensuite.
    private static func applyPrimaryXMP(_ data: Data, stars: Int?) throws -> Output {
        let container = try HEICContainer.parse(data)
        let bytes = container.bytes
        guard let xmp = try xmpTarget(container) else {
            guard let stars else { return Output(data: bytes, path: .unchanged, target: nil) }
            return try create(container, stars: stars)
        }
        guard let range = container.mdatRange(of: xmp.id), let location = container.location(of: xmp.id) else {
            throw HEICNoteRefusal(.xmpForm, "l'item XMP n'est pas dans mdat")
        }
        let item = Array(bytes[range])
        let edited = try HEICNoteXMP.edit(item, rating: stars)
        if edited == item { return Output(data: bytes, path: .unchanged, target: xmp.id) }
        var out = bytes
        if edited.count == item.count {
            out.replaceSubrange(range, with: edited)
            return Output(data: out, path: .inPlace, target: xmp.id, patched: [range])
        }
        precondition(edited.count > item.count)
        for index in range { out[index] = 0 }
        let newOffset = out.count
        guard newOffset + edited.count < 1 << 32 else { throw HEICNoteRefusal(.overflow, "décalage au-delà de 4 Gio") }
        out.append(contentsOf: edited)
        HEICBytes.put(&out, location.offsetAt..<(location.offsetAt + 4), newOffset)
        HEICBytes.put(&out, location.lengthAt..<(location.lengthAt + 4), edited.count)
        let sizeField = try patchMdatSize(&out, container.mdat, grow: edited.count, shift: 0)
        return Output(
            data: out, path: .relocated, target: xmp.id,
            patched: [range, location.offsetAt..<(location.offsetAt + 4), location.lengthAt..<(location.lengthAt + 4)] + sizeField,
            cleared: [range], appended: edited.count
        )
    }

    /// Met à jour chaque autre item XMP qui décrit l'image principale. N'ajoute ni Microsoft ni ACDSee. Ne fusionne pas les paquets.
    /// Un item qui décrit une autre image n'est pas ouvert.
    private static func editRemainingRatings(_ output: inout Output, stars: Int?, originalCount: Int) throws {
        var done: Set<Int> = []
        if let target = output.target { done.insert(target) }
        for _ in 0..<8 {
            let container = try HEICContainer.parse(Data(output.data))
            var pending: HEICContainer.Item?
            for item in container.items where item.type == "mime" && item.contentType == "application/rdf+xml" && !done.contains(item.id) {
                guard scope(of: item.id, in: container) == .primary else { continue }
                pending = item
                break
            }
            guard let item = pending else { return }
            done.insert(item.id)
            guard let range = HEICExifNote.absoluteRange(container, item.id),
                  let location = container.location(of: item.id), location.method == 0 else {
                throw HEICNoteRefusal(.xmpForm, "item XMP porteur d'une note hors de mdat")
            }
            let payload = Array(output.data[range])
            let edited = try HEICNoteXMP.edit(payload, rating: stars)
            if edited == payload { continue }
            if edited.count == payload.count {
                output.data.replaceSubrange(range, with: edited)
                guard let original = originalRange(range, insertions: output.insertions), original.upperBound <= originalCount else {
                    throw HEICNoteRefusal(.verification, "zone XMP non reportée sur le fichier d'origine")
                }
                output.patched.append(original)
                if output.path == .unchanged { output.path = .inPlace }
                continue
            }
            precondition(edited.count > payload.count)
            for index in range { output.data[index] = 0 }
            let newOffset = output.data.count
            guard newOffset + edited.count < 1 << 32 else { throw HEICNoteRefusal(.overflow, "décalage au-delà de 4 Gio") }
            output.data.append(contentsOf: edited)
            HEICBytes.put(&output.data, location.offsetAt..<(location.offsetAt + 4), newOffset)
            HEICBytes.put(&output.data, location.lengthAt..<(location.lengthAt + 4), edited.count)
            var local = [range, location.offsetAt..<(location.offsetAt + 4), location.lengthAt..<(location.lengthAt + 4)]
            local += try patchMdatSize(&output.data, container.mdat, grow: edited.count, shift: 0)
            for patch in local {
                guard let original = originalRange(patch, insertions: output.insertions), original.upperBound <= originalCount else {
                    throw HEICNoteRefusal(.verification, "déplacement XMP non reporté sur le fichier d'origine")
                }
                output.patched.append(original)
            }
            output.cleared.append(range)
            output.appended += edited.count
            output.path = .relocated
        }
        throw HEICNoteRefusal(.xmpForm, "trop d'items XMP portent une note")
    }

    /// Nil si l'item n'a aucun champ de note. Une note présente mais illisible refuse.
    private static func ratingFields(_ payload: [UInt8]) throws -> [HEICNoteXMP.Role: HEICNoteXMP.Node]? {
        do {
            let fields = try HEICNoteXMP.rdfRoot(payload).fields
            return fields.isEmpty ? nil : fields
        } catch {
            let text = String(decoding: payload, as: UTF8.self)
            if text.contains(":Rating") || text.contains(":rating") || text.contains(":RatingPercent") { throw error }
            return nil
        }
    }

    private static func originalRange(_ range: Range<Int>, insertions: [(at: Int, length: Int)]) -> Range<Int>? {
        guard !range.isEmpty, let start = originalIndex(range.lowerBound, insertions: insertions),
              let last = originalIndex(range.upperBound - 1, insertions: insertions),
              last + 1 - start == range.count else { return nil }
        return start..<(last + 1)
    }

    private static func originalIndex(_ position: Int, insertions: [(at: Int, length: Int)]) -> Int? {
        var shift = 0
        for insertion in insertions.sorted(by: { $0.at < $1.at }) {
            let mapped = insertion.at + shift
            if position < mapped { return position - shift }
            if position < mapped + insertion.length { return nil }
            shift += insertion.length
        }
        return position - shift
    }

    /// Met à jour la taille de `mdat`. Taille ouverte (0) : rien à faire. `shift` : position de `mdat` déjà déplacée.
    private static func patchMdatSize(_ out: inout [UInt8], _ mdat: HEICBox, grow: Int, shift: Int) throws -> [Range<Int>] {
        var cursor = HEICCursor(out, (mdat.start + shift)..<(mdat.start + shift + 8))
        let size32 = try cursor.take(4)
        if size32 == 0 { return [] }
        let field: Range<Int> = size32 == 1 ? (mdat.start + shift + 8)..<(mdat.start + shift + 16) : (mdat.start + shift)..<(mdat.start + shift + 4)
        let old = HEICBytes.get(out, field)
        if size32 != 1, old + grow >= 1 << 32 { throw HEICNoteRefusal(.overflow, "taille de mdat au-delà de 4 Gio") }
        HEICBytes.put(&out, field, old + grow)
        return [size32 == 1 ? (mdat.start + 8)..<(mdat.start + 16) : mdat.start..<(mdat.start + 4)]
    }

    private static func create(_ container: HEICContainer, stars: Int) throws -> Output {
        guard let iref = container.iref else { throw HEICNoteRefusal(.structure, "iref absente : rattachement impossible") }
        let bytes = container.bytes
        let newID = (container.items.map(\.id).max() ?? 0) + 1
        let infeVersion = container.items.map(\.version).max() ?? 2
        guard infeVersion == 3 || newID <= 0xFFFF else { throw HEICNoteRefusal(.overflow, "identifiant d'item au-delà de 65535") }
        let idWidth = infeVersion == 2 ? 2 : 4
        let refWidth = container.irefVersion == 0 ? 2 : 4
        guard refWidth == 4 || (newID <= 0xFFFF && container.primary <= 0xFFFF) else { throw HEICNoteRefusal(.overflow, "identifiant d'item au-delà de 65535") }
        let mime = Array("application/rdf+xml".utf8) + [0]
        var infe: [UInt8] = Array("infe".utf8) + [UInt8(infeVersion), 0, 0, 0] + HEICBytes.be(newID, width: idWidth) + [0, 0]
        infe += Array("mime".utf8) + [0] + mime
        infe = HEICBytes.be(infe.count + 4, width: 4) + infe
        var cdsc: [UInt8] = Array("cdsc".utf8) + HEICBytes.be(newID, width: refWidth) + HEICBytes.be(1, width: 2) + HEICBytes.be(container.primary, width: refWidth)
        cdsc = HEICBytes.be(cdsc.count + 4, width: 4) + cdsc
        let item = HEICNoteXMP.newItem(rating: stars)
        let entryLength = container.ilocVersion == 1 ? 16 : 14
        let growth = infe.count + cdsc.count + entryLength
        let newOffset = bytes.count + growth
        guard newOffset + item.count < 1 << 32 else { throw HEICNoteRefusal(.overflow, "décalage au-delà de 4 Gio") }
        var entry = HEICBytes.be(newID, width: 2) + (container.ilocVersion == 1 ? HEICBytes.be(0, width: 2) : [])
        entry += HEICBytes.be(0, width: 2) + HEICBytes.be(1, width: 2)
        entry += HEICBytes.be(newOffset, width: 4) + HEICBytes.be(item.count, width: 4)

        let insertions: [(at: Int, bytes: [UInt8])] = [
            (container.iinf.end, infe), (iref.end, cdsc), (container.iloc.end, entry),
        ].sorted { $0.at < $1.at }
        guard Set(insertions.map(\.at)).count == 3 else { throw HEICNoteRefusal(.structure, "boîtes iinf, iref et iloc contiguës sans ordre exploitable") }
        func mapped(_ position: Int) -> Int { position + insertions.filter { $0.at <= position }.reduce(0) { $0 + $1.bytes.count } }

        var out: [UInt8] = []
        out.reserveCapacity(bytes.count + growth + item.count)
        var cursor = 0
        for insertion in insertions {
            out += bytes[cursor..<insertion.at]
            out += insertion.bytes
            cursor = insertion.at
        }
        out += bytes[cursor...]
        out += item

        var patched: [Range<Int>] = []
        func bump(_ field: Range<Int>, by delta: Int) {
            let target = mapped(field.lowerBound)..<(mapped(field.lowerBound) + field.count)
            HEICBytes.put(&out, target, HEICBytes.get(out, target) + delta)
            patched.append(field)
        }
        bump(try HEICBoxes.sizeField(bytes, container.meta), by: growth)
        bump(try HEICBoxes.sizeField(bytes, container.iinf), by: infe.count)
        bump(try HEICBoxes.sizeField(bytes, iref), by: cdsc.count)
        bump(try HEICBoxes.sizeField(bytes, container.iloc), by: entryLength)
        let iinfCount = (container.iinf.payload.lowerBound + 4)..<(container.iinf.payload.lowerBound + 4 + (container.iinfVersion == 0 ? 2 : 4))
        if container.iinfVersion == 0, HEICBytes.get(bytes, iinfCount) >= 0xFFFF { throw HEICNoteRefusal(.overflow, "compteur iinf plein") }
        bump(iinfCount, by: 1)
        bump(container.ilocCountAt..<(container.ilocCountAt + 2), by: 1)
        for location in container.locations where location.method == 0 {
            bump(location.offsetAt..<(location.offsetAt + 4), by: growth)
        }
        let mdatField = try patchMdatSize(&out, container.mdat, grow: item.count, shift: growth)
        return Output(
            data: out, path: .created, target: newID,
            insertions: insertions.map { ($0.at, $0.bytes.count) },
            patched: patched + mdatField, appended: item.count
        )
    }

    // MARK: Vérification

    /// Autocontrôle indépendant de la voie d'écriture : budget d'octets, puis structure relue.
    /// Retourne les écarts, vide si tout est conforme. Rien ne dit que la relecture est indépendante de l'analyseur :
    /// c'est le même. Le budget d'octets, lui, ne dépend d'aucune interprétation.
    static func verify(before: Data, output: Output, stars: Int?) -> [String] {
        var failures: [String] = []
        let old = [UInt8](before)
        let new = output.data
        let inserted = output.insertions.reduce(0) { $0 + $1.length }
        if new.count != old.count + inserted + output.appended { failures.append("longueur \(new.count), attendue \(old.count + inserted + output.appended)") }

        // Budget d'octets : tout octet d'avant hors des zones prévues se retrouve à sa place, décalé des insertions.
        func mapped(_ position: Int) -> Int { position + output.insertions.filter { $0.at <= position }.reduce(0) { $0 + $1.length } }
        var allowed = IndexSet()
        for range in output.patched where !range.isEmpty { allowed.insert(integersIn: range) }
        var outside = 0
        for index in 0..<old.count where !allowed.contains(index) {
            let place = mapped(index)
            if place >= new.count || new[place] != old[index] { outside += 1 }
        }
        if outside > 0 { failures.append("\(outside) octet(s) modifiés hors des zones prévues") }
        if output.path == .relocated, output.cleared.isEmpty { failures.append("l'ancienne place du XMP n'est pas à zéro") }
        for cleared in output.cleared where cleared.upperBound > new.count || !new[cleared].allSatisfy({ $0 == 0 }) {
            failures.append("l'ancienne place du XMP n'est pas à zéro")
        }
        if output.path == .unchanged, new != old { failures.append("fichier modifié alors qu'aucune écriture n'était due") }

        // Structure relue.
        guard let a = try? HEICContainer.parse(before), let b = try? HEICContainer.parse(Data(new)) else {
            return failures + ["le fichier écrit ne se relit pas comme un HEIC admis"]
        }
        if a.major != b.major || a.compatible != b.compatible { failures.append("marques ftyp modifiées") }
        if a.primary != b.primary { failures.append("image principale changée") }
        if a.top.map(\.type) != b.top.map(\.type) { failures.append("boîtes de premier niveau changées") }
        for (left, right) in zip(a.children, b.children) {
            if left.type != right.type { failures.append("ordre des boîtes de meta changé"); break }
            if !["iinf", "iref", "iloc"].contains(left.type), Array(old[left.start..<left.end]) != Array(new[right.start..<right.end]) {
                failures.append("boîte \(left.type) modifiée")
            }
        }
        let extra = output.path == .created ? 1 : 0
        if b.items.count != a.items.count + extra { failures.append("nombre d'items \(b.items.count), attendu \(a.items.count + extra)") }
        for item in a.items {
            guard let other = b.item(item.id), other.type == item.type, other.contentType == item.contentType,
                  Array(old[item.box.start..<item.box.end]) == Array(new[other.box.start..<other.box.end]) else {
                failures.append("item \(item.id) : déclaration modifiée"); continue
            }
            guard let before = a.location(of: item.id), let after = b.location(of: item.id), before.method == after.method else {
                failures.append("item \(item.id) : emplacement modifié"); continue
            }
            if item.id == output.target { continue }
            let beforePayload = a.payload(of: item.id).map(Array.init)
            let afterPayload = b.payload(of: item.id).map(Array.init)
            if item.type == "Exif" {
                if scope(of: item.id, in: a) == .primary {
                    let same = beforePayload.map { left in afterPayload.map { HEICExifNote.equivalent(left, $0) } ?? false } ?? false
                    if !same || before.length != after.length { failures.append("item \(item.id) : octets modifiés") }
                } else if beforePayload != afterPayload || before.length != after.length {
                    failures.append("item \(item.id) : octets modifiés")
                }
                continue
            }
            if item.type == "mime", item.contentType == "application/rdf+xml" {
                let same = scope(of: item.id, in: a) == .primary
                    ? (beforePayload == afterPayload || Self.sameSemantics(beforePayload, afterPayload))
                    : beforePayload == afterPayload
                if !same { failures.append("item \(item.id) : octets modifiés") }
                continue
            }
            let same = beforePayload == afterPayload
            if !same || before.length != after.length { failures.append("item \(item.id) : octets modifiés") }
            if before.method == 1 && before.offset != after.offset { failures.append("item \(item.id) : décalage idat modifié") }
        }
        for reference in a.references where !b.references.contains(where: { $0.type == reference.type && $0.from == reference.from && $0.to == reference.to }) {
            failures.append("référence \(reference.type) \(reference.from) perdue")
        }
        if b.references.count != a.references.count + extra { failures.append("nombre de références changé") }
        if a.altr != b.altr { failures.append("groupes altr changés") }
        if a.propertyTypes != b.propertyTypes { failures.append("propriétés changées") }

        // Note écrite, et XMP hors note identique.
        let expected: ExternalRatingToken = stars.map { .stars($0) } ?? .absent
        do {
            let found = try xmpTarget(b)?.id
            guard let target = output.target ?? found, let range = b.mdatRange(of: target) else {
                if expected != .absent { failures.append("aucun XMP pour l'image principale après écriture") }
                return failures
            }
            let written = Array(b.bytes[range])
            let token = try HEICNoteXMP.readToken(written)
            if token != expected { failures.append("note relue \(token.code), attendue \(expected.code)") }
            if output.path != .created, let beforeRange = a.mdatRange(of: target) {
                if try HEICNoteXMP.semantic(Array(a.bytes[beforeRange])) != HEICNoteXMP.semantic(written) { failures.append("propriétés XMP hors note modifiées") }
            }
        } catch let refusal as HEICNoteRefusal {
            failures.append("relecture du XMP : \(refusal.detail)")
        } catch {
            failures.append("relecture du XMP : \(error)")
        }
        for item in b.items where item.type == "Exif" && scope(of: item.id, in: a) == .primary {
            guard let payload = b.payload(of: item.id) else { failures.append("item Exif \(item.id) illisible"); continue }
            do {
                for token in try HEICExifNote.tokens(Array(payload)) {
                    if let stars {
                        if token != .stars(stars) { failures.append("note Exif \(token.code), attendue \(stars)") }
                    } else if token != .zero {
                        failures.append("note Exif \(token.code), attendue zéro")
                    }
                }
            } catch {
                failures.append("relecture Exif : \(error)")
            }
        }
        return failures
    }

    private static func sameSemantics(_ left: [UInt8]?, _ right: [UInt8]?) -> Bool {
        guard let left, let right, let one = try? HEICNoteXMP.semantic(left), let two = try? HEICNoteXMP.semantic(right) else { return false }
        return one == two
    }
}
