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
