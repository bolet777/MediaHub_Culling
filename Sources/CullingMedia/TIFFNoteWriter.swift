import Foundation

/// Présence de `Rating` ou `RatingPercent` dans un TIFF. Un fichier qui en porte n'est pas modifié.
enum TIFFNoteProbe {
    static func containsRating(_ data: Data) -> Bool {
        guard let cursor = TIFFCursor(data) else { return true }
        return (try? walk(cursor, offset: cursor.ifd0, seen: [])) ?? true
    }

    private static func walk(_ cursor: TIFFCursor, offset: Int, seen: Set<Int>) throws -> Bool {
        var seen = seen
        guard seen.insert(offset).inserted, seen.count <= 16 else { throw EcritureFailure.structure }
        guard let count = cursor.u16(offset), count <= 512 else { throw EcritureFailure.structure }
        for entry in 0 ..< Int(count) {
            let place = offset + 2 + entry * 12
            guard let tag = cursor.u16(place), let type = cursor.u16(place + 2), let number = cursor.u32(place + 4) else {
                throw EcritureFailure.structure
            }
            if tag == 0x4746 || tag == 0x4749 { return true }
            if tag == 0x8769, type == 4, number == 1, let child = cursor.u32(place + 8) {
                if try walk(cursor, offset: Int(child), seen: seen) { return true }
            }
        }
        return false
    }
}

/// Note dans un TIFF classique. Les bandes d'image gardent leur place. BigTIFF est refusé.
enum TIFFNoteWriter {
    static func apply(_ data: Data, stars: Int?) throws -> Data {
        let file = try TIFFFile(data)
        if file.big || TIFFNoteProbe.containsRating(data) { throw EcritureFailure.structure }
        let existing = try file.xmpText()
        let packet = try NotePacketEditing.applied(existing: existing, stars: stars)
        if packet == existing || (packet.isEmpty && existing == nil) { return data }
        if packet.isEmpty, existing != nil { return try file.removingXMP() }
        let stored = Data(packet.utf8) + Data([0])
        return try file.installing(stored)
    }

    /// Remplace le texte XMP sans regarder la note. BigTIFF est refusé.
    static func installKeywordPacket(_ packet: String, in data: Data) throws -> Data {
        let file = try TIFFFile(data)
        if file.big { throw EcritureFailure.structure }
        if packet == (try file.xmpText()) { return data }
        let stored = Data(packet.utf8) + Data([0])
        return try file.installing(stored)
    }

    static func editKeywords(_ data: Data, additions: [KeywordXMP.Addition]) throws -> Data {
        let file = try TIFFFile(data)
        if file.big { throw EcritureFailure.structure }
        let existing = try file.xmpText()
        let packet = try KeywordXMP.edit(existing, additions: additions)
        if packet == existing { return data }
        return try installKeywordPacket(packet, in: data)
    }

    /// Toutes les balises autres que l'XMP, et les octets qu'elles désignent, sont les mêmes.
    static func preserved(_ before: Data, _ after: Data) -> Bool {
        guard let left = try? TIFFFile(before), let right = try? TIFFFile(after), !left.big, !right.big else { return false }
        guard left.little == right.little else { return false }
        let kept = left.entries.filter { $0.tag != 700 }
        let afterKept = right.entries.filter { $0.tag != 700 }
        guard kept.map(\.identity) == afterKept.map(\.identity) else { return false }
        for entry in kept where !entry.inline {
            guard let a = left.bytes(entry), let b = right.bytes(entry), a == b else { return false }
        }
        return true
    }
}

private struct TIFFCursor {
    let data: Data
    let little: Bool
    var ifd0: Int

    init?(_ data: Data) {
        guard data.count >= 8 else { return nil }
        let order = data.prefix(2)
        if order == Data("II".utf8) { little = true }
        else if order == Data("MM".utf8) { little = false }
        else { return nil }
        self.data = data
        ifd0 = 0
        guard u16(2) == 42, let start = u32(4), start >= 8 else { return nil }
        ifd0 = Int(start)
    }

    func u16(_ offset: Int) -> UInt16? {
        guard offset >= 0, offset + 2 <= data.count else { return nil }
        let a = UInt16(data[offset])
        let b = UInt16(data[offset + 1])
        return little ? a | (b << 8) : (a << 8) | b
    }

    func u32(_ offset: Int) -> UInt32? {
        guard let low = u16(offset), let high = u16(offset + 2) else { return nil }
        return little ? UInt32(low) | (UInt32(high) << 16) : (UInt32(low) << 16) | UInt32(high)
    }
}

private struct TIFFEntry: Equatable {
    var tag: UInt16
    var type: UInt16
    var count: UInt32
    var value: UInt32
    var inline: Bool

    var identity: String { "\(tag)-\(type)-\(count)-\(value)" }
}

private struct TIFFFile {
    var data: Data
    var little: Bool
    var big: Bool
    var ifd0: Int
    var entries: [TIFFEntry]
    var next: UInt32

    init(_ data: Data) throws {
        self.data = data
        guard data.count >= 8 else { throw EcritureFailure.unreadable }
        let order = data.prefix(2)
        if order == Data("II".utf8) { little = true }
        else if order == Data("MM".utf8) { little = false }
        else { throw EcritureFailure.unreadable }
        big = false
        ifd0 = 0
        entries = []
        next = 0
        let magic = read16(2)
        if magic == 43 { big = true; ifd0 = 0; entries = []; next = 0; return }
        guard magic == 42 else { throw EcritureFailure.unreadable }
        big = false
        ifd0 = Int(read32(4))
        guard ifd0 >= 8, ifd0 + 2 <= data.count else { throw EcritureFailure.structure }
        let count = Int(read16(ifd0))
        guard count <= 512, ifd0 + 2 + count * 12 + 4 <= data.count else { throw EcritureFailure.structure }
        var parsed: [TIFFEntry] = []
        for index in 0 ..< count {
            let place = ifd0 + 2 + index * 12
            let tag = read16(place)
            let type = read16(place + 2)
            let number = read32(place + 4)
            let raw = read32(place + 8)
            let unit = TIFFFile.unit(type)
            guard unit > 0, number <= 64 * 1024 * 1024 else { throw EcritureFailure.structure }
            let bytes = Int(number) * unit
            let inline = bytes <= 4
            if !inline {
                guard Int(raw) >= 8, Int(raw) + bytes <= data.count else { throw EcritureFailure.structure }
            }
            parsed.append(TIFFEntry(tag: tag, type: type, count: number, value: raw, inline: inline))
        }
        if parsed.map(\.tag) != parsed.map(\.tag).sorted() { throw EcritureFailure.structure }
        entries = parsed
        next = read32(ifd0 + 2 + count * 12)
    }

    func xmpText() throws -> String? {
        let found = entries.filter { $0.tag == 700 }
        if found.count > 1 { throw EcritureFailure.structure }
        guard let entry = found.first else { return nil }
        guard [1, 2, 7].contains(entry.type) else { throw EcritureFailure.structure }
        guard let bytes = payload(entry) else { throw EcritureFailure.structure }
        let trimmed = bytes.last == 0 ? bytes.dropLast() : bytes[...]
        guard let text = String(data: Data(trimmed), encoding: .utf8) else { throw EcritureFailure.unreadable }
        return text
    }

    func installing(_ xmp: Data) throws -> Data {
        if let index = entries.firstIndex(where: { $0.tag == 700 }) {
            return try replacing(index: index, with: xmp)
        }
        return try appendingEntry(xmp)
    }

    func removingXMP() throws -> Data {
        guard let index = entries.firstIndex(where: { $0.tag == 700 }) else { return data }
        var kept = entries
        kept.remove(at: index)
        return try rewriteIFD(kept, xmp: nil)
    }

    func bytes(_ entry: TIFFEntry) -> Data? { payload(entry) }

    private func replacing(index: Int, with xmp: Data) throws -> Data {
        let entry = entries[index]
        guard [1, 2, 7].contains(entry.type) else { throw EcritureFailure.structure }
        if !entry.inline, Int(entry.count) >= xmp.count {
            var stored = xmp
            if stored.last == 0 { stored.removeLast() }
            let room = Int(entry.count)
            guard stored.count < room else { throw EcritureFailure.structure }
            stored.append(Data(repeating: 0x20, count: room - stored.count - 1))
            stored.append(0)
            var out = data
            let start = Int(entry.value)
            out.replaceSubrange(start ..< start + room, with: stored)
            return out
        }
        var updated = entries
        var out = data
        if out.count % 2 == 1 { out.append(0) }
        let offset = UInt32(out.count)
        out.append(xmp)
        updated[index].type = 1
        updated[index].count = UInt32(xmp.count)
        updated[index].value = offset
        updated[index].inline = false
        return try TIFFFile.writeEntries(updated, next: next, into: out, ifd0: ifd0, little: little)
    }

    private func appendingEntry(_ xmp: Data) throws -> Data {
        var kept = entries
        var out = data
        if out.count % 2 == 1 { out.append(0) }
        let offset = UInt32(out.count)
        out.append(xmp)
        kept.append(TIFFEntry(tag: 700, type: 1, count: UInt32(xmp.count), value: offset, inline: false))
        kept.sort { $0.tag < $1.tag }
        return try rewriteIFD(kept, xmp: nil, base: out)
    }

    private func rewriteIFD(_ entries: [TIFFEntry], xmp: Data?, base: Data? = nil) throws -> Data {
        var out = base ?? data
        if out.count % 2 == 1 { out.append(0) }
        let origin = out.count
        return try TIFFFile.writeEntries(entries, next: next, into: out, ifd0: origin, little: little, relocate: true)
    }

    private static func writeEntries(
        _ entries: [TIFFEntry], next: UInt32, into data: Data, ifd0: Int, little: Bool, relocate: Bool = false
    ) throws -> Data {
        var out = data
        let origin = relocate ? out.count : ifd0
        if relocate {
            if out.count % 2 == 1 { out.append(0) }
        }
        let start = relocate ? out.count : ifd0
        var table = Data()
        table.append(contentsOf: TIFFFile.bytes16(UInt16(entries.count), little: little))
        for entry in entries {
            table.append(contentsOf: bytes16(entry.tag, little: little))
            table.append(contentsOf: bytes16(entry.type, little: little))
            table.append(contentsOf: bytes32(entry.count, little: little))
            table.append(contentsOf: bytes32(entry.value, little: little))
        }
        table.append(contentsOf: bytes32(next, little: little))
        if relocate {
            out.append(table)
            var header = out
            header.replaceSubrange(4 ..< 8, with: Data(bytes32(UInt32(start), little: little)))
            return header
        }
        guard start + table.count <= out.count else { throw EcritureFailure.structure }
        out.replaceSubrange(start ..< start + table.count, with: table)
        _ = origin
        return out
    }

    private func payload(_ entry: TIFFEntry) -> Data? {
        let unit = TIFFFile.unit(entry.type)
        let bytes = Int(entry.count) * unit
        if entry.inline {
            var raw = TIFFFile.bytes32(entry.value, little: little)
            if bytes < 4 { raw = Array(raw.prefix(bytes)) }
            return Data(raw)
        }
        let start = Int(entry.value)
        guard start + bytes <= data.count else { return nil }
        return data.subdata(in: start ..< start + bytes)
    }

    private func read16(_ offset: Int) -> UInt16 {
        let a = UInt16(data[offset])
        let b = UInt16(data[offset + 1])
        return little ? a | (b << 8) : (a << 8) | b
    }

    private func read32(_ offset: Int) -> UInt32 {
        let low = UInt32(read16(offset))
        let high = UInt32(read16(offset + 2))
        return little ? low | (high << 16) : (low << 16) | high
    }

    private static func unit(_ type: UInt16) -> Int {
        switch type {
        case 1, 2, 6, 7: return 1
        case 3, 8: return 2
        case 4, 9, 11: return 4
        case 5, 10, 12: return 8
        default: return 0
        }
    }

    private static func bytes16(_ value: UInt16, little: Bool) -> [UInt8] {
        let lo = UInt8(value & 0xFF)
        let hi = UInt8(value >> 8)
        return little ? [lo, hi] : [hi, lo]
    }

    private static func bytes32(_ value: UInt32, little: Bool) -> [UInt8] {
        let bytes = [
            UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF), UInt8((value >> 16) & 0xFF), UInt8((value >> 24) & 0xFF),
        ]
        return little ? bytes : bytes.reversed()
    }
}

/// Applique la note à un paquet XMP déjà parsé par l'éditeur JPEG. Un champ discordant ou EXIF bloque.
enum NotePacketEditing {
    static func applied(existing: String?, stars: Int?) throws -> String {
        guard let valeur = ValeurEcrite(etoiles: stars) else { throw EcritureFailure.unreadable }
        let editable: PaquetEditable
        if let existing {
            let champs = try champsDeNote(existing)
            func discordant(_ role: ChampNote.Role) -> Bool {
                Set(champs.filter { $0.role == role }.map(\.valeur)).count > 1
            }
            if champs.contains(where: { $0.role == .bloque }) || discordant(.xmp) || discordant(.microsoft) || discordant(.acdsee) {
                throw EcritureFailure.structure
            }
            editable = PaquetEditable(
                texte: existing,
                xmp: champs.first { $0.role == .xmp }?.valeur,
                microsoft: champs.first { $0.role == .microsoft }?.valeur,
                acdsee: champs.first { $0.role == .acdsee }?.valeur,
                bloque: false,
                indexSegment: nil
            )
        } else {
            editable = PaquetEditable(texte: nil, xmp: nil, microsoft: nil, acdsee: nil, bloque: false, indexSegment: nil)
        }
        return try editable.enAppliquant(valeur)
    }

    static func withoutRating(_ text: String) -> String {
        retirerChampsDeNote(text)
    }
}
