import Foundation

/// Note dans un PNG, sans réencodage. Seul le bloc XMP change. Les blocs IDAT et les autres blocs restent.
enum PNGNoteWriter {
    private static let signature = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    private static let xmpKeyword = "XML:com.adobe.xmp"

    static func apply(_ data: Data, stars: Int?) throws -> Data {
        guard data.starts(with: signature) else { throw EcritureFailure.unreadable }
        let chunks = try parse(data)
        if chunks.contains(where: { $0.type == "eXIf" && TIFFNoteProbe.containsRating($0.payload) }) {
            throw EcritureFailure.structure
        }
        let carriers = chunks.enumerated().filter { isXMPCarrier($0.element) }
        if carriers.count > 1 { throw EcritureFailure.structure }
        if let carrier = carriers.first, carrier.element.compressedXMP { throw EcritureFailure.structure }
        let existing = carriers.first?.element.xmpText
        let packet = try NotePacketEditing.applied(existing: existing, stars: stars)
        if packet == existing || (packet.isEmpty && existing == nil) { return data }
        var rebuilt = chunks
        if packet.isEmpty {
            if let index = carriers.first?.offset { rebuilt.remove(at: index) }
        } else if let index = carriers.first?.offset {
            rebuilt[index].payload = xmpPayload(packet, kind: rebuilt[index].type)
        } else {
            guard let at = rebuilt.firstIndex(where: { $0.type == "IDAT" || $0.type == "IEND" }) else {
                throw EcritureFailure.unreadable
            }
            rebuilt.insert(Chunk(type: "iTXt", payload: xmpPayload(packet, kind: "iTXt"), compressedXMP: false, xmpText: packet), at: at)
        }
        return encode(rebuilt)
    }

    /// Remplace ou ajoute le texte XMP sans regarder la note. Les blocs d'image restent.
    static func installKeywordPacket(_ packet: String, in data: Data) throws -> Data {
        guard data.starts(with: signature) else { throw EcritureFailure.unreadable }
        let chunks = try parse(data)
        let carriers = chunks.enumerated().filter { isXMPCarrier($0.element) }
        if carriers.count > 1 || carriers.contains(where: \.element.compressedXMP) {
            throw EcritureFailure.structure
        }
        var rebuilt = chunks
        if let index = carriers.first?.offset {
            rebuilt[index].payload = xmpPayload(packet, kind: rebuilt[index].type)
        } else {
            guard let at = rebuilt.firstIndex(where: { $0.type == "IDAT" || $0.type == "IEND" }) else {
                throw EcritureFailure.unreadable
            }
            rebuilt.insert(
                Chunk(type: "iTXt", payload: xmpPayload(packet, kind: "iTXt"), compressedXMP: false, xmpText: packet),
                at: at
            )
        }
        return encode(rebuilt)
    }

    static func editKeywords(_ data: Data, additions: [KeywordXMP.Addition]) throws -> Data {
        guard data.starts(with: signature) else { throw EcritureFailure.unreadable }
        let chunks = try parse(data)
        let carriers = chunks.enumerated().filter { isXMPCarrier($0.element) }
        if carriers.count > 1 || carriers.contains(where: \.element.compressedXMP) {
            throw EcritureFailure.structure
        }
        let existing = carriers.first?.element.xmpText
        let packet = try KeywordXMP.edit(existing, additions: additions)
        if packet == existing { return data }
        return try installKeywordPacket(packet, in: data)
    }

    /// IDAT identiques, images auxiliaires identiques, métadonnées hors note identiques.
    static func preserved(_ before: Data, _ after: Data) -> (compress: Bool, auxiliary: Bool, foreign: Bool)? {
        guard let left = try? parse(before), let right = try? parse(after) else { return nil }
        let compress = payloads(left, types: ["IDAT"]) == payloads(right, types: ["IDAT"])
        let auxiliary = payloads(left, types: ["fdAT", "acTL", "fcTL"]) == payloads(right, types: ["fdAT", "acTL", "fcTL"])
        let foreign = foreignChunks(left) == foreignChunks(right)
            && normaliserPaquetEtranger(xmpResidue(left)) == normaliserPaquetEtranger(xmpResidue(right))
        return (compress, auxiliary, foreign)
    }

    private struct Chunk {
        var type: String
        var payload: Data
        var compressedXMP: Bool
        var xmpText: String?
    }

    private static func isXMPCarrier(_ chunk: Chunk) -> Bool {
        chunk.xmpText != nil || chunk.compressedXMP
    }

    private static func parse(_ data: Data) throws -> [Chunk] {
        var chunks: [Chunk] = []
        var index = signature.count
        while index + 12 <= data.count {
            let length = int32(data, index)
            let typeData = data.subdata(in: index + 4 ..< index + 8)
            guard let type = String(data: typeData, encoding: .ascii), length >= 0,
                  index + 12 + length <= data.count else { throw EcritureFailure.unreadable }
            let payload = data.subdata(in: index + 8 ..< index + 8 + length)
            let declared = int32(data, index + 8 + length)
            let expected = Int(crc32(typeData + payload))
            guard declared == expected else { throw EcritureFailure.unreadable }
            let inspected = inspect(type: type, payload: payload)
            chunks.append(Chunk(type: type, payload: payload, compressedXMP: inspected.compressed, xmpText: inspected.text))
            index += 12 + length
            if type == "IEND" {
                guard index == data.count else { throw EcritureFailure.structure }
                return chunks
            }
        }
        throw EcritureFailure.unreadable
    }

    private static func inspect(type: String, payload: Data) -> (compressed: Bool, text: String?) {
        switch type {
        case "iTXt":
            return inspectITXt(payload)
        case "tEXt":
            guard let text = uncompressedText(payload), text.keyword == xmpKeyword else { return (false, nil) }
            return (false, text.body)
        case "zTXt":
            guard let zero = payload.firstIndex(of: 0) else { return (false, nil) }
            let keyword = String(data: payload.prefix(upTo: zero), encoding: .isoLatin1)
            return (keyword == xmpKeyword, nil)
        default:
            return (false, nil)
        }
    }

    private static func inspectITXt(_ payload: Data) -> (compressed: Bool, text: String?) {
        guard let zero = payload.firstIndex(of: 0) else { return (false, nil) }
        let keyword = String(data: payload.prefix(upTo: zero), encoding: .isoLatin1)
        guard keyword == xmpKeyword else { return (false, nil) }
        var index = payload.index(after: zero)
        guard index < payload.endIndex else { return (true, nil) }
        let flag = payload[index]
        index = payload.index(index, offsetBy: 1)
        guard index < payload.endIndex else { return (true, nil) }
        index = payload.index(after: index)
        guard flag == 0 else { return (true, nil) }
        guard let language = payload[index...].firstIndex(of: 0),
              let translated = payload[payload.index(after: language)...].firstIndex(of: 0) else { return (true, nil) }
        let body = payload[payload.index(after: translated)...]
        guard let text = String(data: body, encoding: .utf8) else { return (true, nil) }
        return (false, text)
    }

    private static func uncompressedText(_ payload: Data) -> (keyword: String, body: String)? {
        guard let zero = payload.firstIndex(of: 0),
              let keyword = String(data: payload.prefix(upTo: zero), encoding: .isoLatin1),
              let body = String(data: payload[payload.index(after: zero)...], encoding: .isoLatin1) else { return nil }
        return (keyword, body)
    }

    private static func xmpPayload(_ packet: String, kind: String) -> Data {
        if kind == "tEXt" {
            var payload = Data(xmpKeyword.utf8)
            payload.append(0)
            payload.append(Data(packet.utf8))
            return payload
        }
        var payload = Data(xmpKeyword.utf8)
        payload.append(0)
        payload.append(0)
        payload.append(0)
        payload.append(0)
        payload.append(0)
        payload.append(Data(packet.utf8))
        return payload
    }

    private static func encode(_ chunks: [Chunk]) -> Data {
        var out = signature
        for chunk in chunks {
            var length = UInt32(chunk.payload.count).bigEndian
            let type = Data(chunk.type.utf8)
            out.append(Data(bytes: &length, count: 4))
            out.append(type)
            out.append(chunk.payload)
            var crc = crc32(type + chunk.payload).bigEndian
            out.append(Data(bytes: &crc, count: 4))
        }
        return out
    }

    private static func payloads(_ chunks: [Chunk], types: [String]) -> [Data] {
        chunks.filter { types.contains($0.type) }.map(\.payload)
    }

    private static func foreignChunks(_ chunks: [Chunk]) -> [Data] {
        chunks.compactMap { chunk -> Data? in
            if ["IDAT", "fdAT", "acTL", "fcTL"].contains(chunk.type) || isXMPCarrier(chunk) { return nil }
            var material = Data(chunk.type.utf8)
            material.append(chunk.payload)
            return material
        }
    }

    private static func xmpResidue(_ chunks: [Chunk]) -> String {
        chunks.compactMap(\.xmpText).map(NotePacketEditing.withoutRating).joined()
    }

    private static func int32(_ data: Data, _ offset: Int) -> Int {
        guard offset + 4 <= data.count else { return -1 }
        return data[offset ..< offset + 4].reduce(0) { ($0 << 8) | Int($1) }
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0 ..< 8 {
                if crc & 1 == 1 { crc = (crc >> 1) ^ 0xEDB8_8320 } else { crc >>= 1 }
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}
