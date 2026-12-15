import CullingCore
import Foundation

/// Modification injectée pour les essais : avant le remplacement, ou juste après.
enum PickWriteInjection: Equatable {
    case replaceBeforeCommit(Data)
    case replaceAfterCommit(Data)
}

/// Lecture d'en-tête et écriture de `digiKam:PickLabel` dans un JPEG.
/// Le scan compressé n'est pas chargé pour une lecture. Aucun fichier `.xmp` n'est créé.
public enum PickLabelFile {
    public static func isWritable(_ ext: String) -> Bool { PickFormats.isWritable(ext) }

    /// Parcourt les segments jusqu'au scan, sans le lire.
    public static func readHeader(at url: URL) -> (kind: PickReadKind, bytesInspected: Int) {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return (.unreadable, 0)
        }
        defer { try? handle.close() }
        return readHeader(handle)
    }

    public struct Fingerprint: Equatable, Sendable {
        public var size: Int
        public var mtime: TimeInterval

        public init(size: Int, mtime: TimeInterval) {
            self.size = size
            self.mtime = mtime
        }

        /// Une milliseconde : la date du catalogue et celle du fichier viennent parfois de deux lectures.
        public func matches(_ other: Fingerprint) -> Bool {
            size == other.size && abs(mtime - other.mtime) < 0.001
        }
    }

    /// Taille et date de contenu, les mêmes que la découverte.
    public static func fingerprint(of url: URL) -> Fingerprint? {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
              let size = values.fileSize, let modified = values.contentModificationDate
        else { return nil }
        return Fingerprint(size: size, mtime: modified.timeIntervalSince1970)
    }

    /// `nil` : la relecture confirme la valeur. Sinon un code d'échec.
    /// Une modification externe n'est pas recouverte par la sauvegarde.
    public static func write(
        at url: URL, label: PickFileLabel, backupDirectory: URL, fingerprint: Fingerprint
    ) -> String? {
        write(at: url, label: label, backupDirectory: backupDirectory, fingerprint: fingerprint, injection: nil)
    }

    static func write(
        at url: URL, label: PickFileLabel, backupDirectory: URL, fingerprint: Fingerprint,
        injection: PickWriteInjection?
    ) -> String? {
        guard label.isExplicitDecision else { return "preservation" }
        guard isWritable(url.pathExtension) else { return "formatRefused" }
        guard identityMatches(fingerprint, url: url) else { return "externalChange" }
        guard backupIsOutside(backupDirectory, photo: url) else { return "access" }
        guard let original = try? Data(contentsOf: url) else { return "unreadable" }
        guard original.count == fingerprint.size else { return "externalChange" }
        let number: Int
        switch label {
        case .none: number = 0
        case .reject: number = 1
        case .review: number = 2
        case .keep: number = 3
        case .absent, .invalid: return "preservation"
        }
        let edited: Data
        do { edited = try PickJPEG.prepare(original, label: number) }
        catch { return "preservation" }
        guard PickJPEG.scan(original) == PickJPEG.scan(edited),
              PickJPEG.withoutStandardXMP(original) == PickJPEG.withoutStandardXMP(edited)
        else { return "preservation" }
        let backup = backupDirectory.appendingPathComponent("\(UUID().uuidString).octets")
        do {
            try FileManager.default.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
            try original.write(to: backup, options: .atomic)
        } catch { return "access" }
        guard let again = try? Data(contentsOf: url), again == original, identityMatches(fingerprint, url: url) else {
            try? FileManager.default.removeItem(at: backup)
            return "externalChange"
        }
        if case let .replaceBeforeCommit(foreign)? = injection {
            try? foreign.write(to: url, options: .atomic)
        }
        guard let committed = try? Data(contentsOf: url), committed == original else {
            try? FileManager.default.removeItem(at: backup)
            return "externalChange"
        }
        guard replace(url, with: edited) else {
            try? FileManager.default.removeItem(at: backup)
            return "access"
        }
        if case let .replaceAfterCommit(foreign)? = injection {
            try? foreign.write(to: url, options: .atomic)
        }
        guard let written = try? Data(contentsOf: url) else {
            _ = restore(url, from: backup, expected: edited)
            return "unreadable"
        }
        guard written == edited else {
            try? FileManager.default.removeItem(at: backup)
            return "externalChange"
        }
        guard readHeader(at: url).kind == .label(label),
              PickJPEG.scan(written) == PickJPEG.scan(original)
        else {
            if restore(url, from: backup, expected: edited) {
                try? FileManager.default.removeItem(at: backup)
            }
            let now = try? Data(contentsOf: url)
            if now != edited, now != original { return "externalChange" }
            return "preservation"
        }
        try? FileManager.default.removeItem(at: backup)
        return nil
    }

    /// La date de contenu ou la date d'attribut suffit : les essais et le catalogue n'utilisent pas toujours la même.
    private static func identityMatches(_ fingerprint: Fingerprint, url: URL) -> Bool {
        if let current = Self.fingerprint(of: url), current.matches(fingerprint) { return true }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber,
              let modified = attributes[.modificationDate] as? Date
        else { return false }
        return Fingerprint(size: size.intValue, mtime: modified.timeIntervalSince1970).matches(fingerprint)
    }

    private static func backupIsOutside(_ directory: URL, photo: URL) -> Bool {
        let folder = photo.deletingLastPathComponent().standardizedFileURL.path
        let backup = directory.standardizedFileURL.path
        return backup != folder && !backup.hasPrefix(folder + "/")
    }

    private static func replace(_ url: URL, with data: Data) -> Bool {
        let temporary = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).culling-tmp")
        do {
            try data.write(to: temporary, options: .atomic)
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
            return true
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            return false
        }
    }

    private static func restore(_ url: URL, from backup: URL, expected: Data) -> Bool {
        guard let saved = try? Data(contentsOf: backup),
              let current = try? Data(contentsOf: url), current == expected
        else { return false }
        return replace(url, with: saved)
    }

    private static func readHeader(_ handle: FileHandle) -> (kind: PickReadKind, bytesInspected: Int) {
        var inspected = 0
        func take(_ count: Int) -> Data? {
            guard inspected + count <= PickJPEG.headerBudget else { return nil }
            guard let data = try? handle.read(upToCount: count), data.count == count else { return nil }
            inspected += count
            return data
        }
        guard let soi = take(2), soi == Data([0xFF, 0xD8]) else { return (.unreadable, inspected) }
        var packets: [String] = []
        var extended = false
        while inspected < PickJPEG.headerBudget {
            guard let lead = take(1), lead[0] == 0xFF else { return (.unreadable, inspected) }
            var kind = UInt8(0xFF)
            while kind == 0xFF {
                guard let next = take(1) else { return (.unreadable, inspected) }
                kind = next[0]
            }
            if kind == 0xDA || kind == 0xD9 { break }
            if kind == 0x01 || (0xD0...0xD7).contains(kind) { continue }
            guard let lengthBytes = take(2) else { return (.unreadable, inspected) }
            let length = Int(lengthBytes[0]) << 8 | Int(lengthBytes[1])
            guard length >= 2, let payload = take(length - 2) else { return (.unreadable, inspected) }
            if payload.starts(with: PickJPEG.xmpHeader) {
                guard let text = String(data: payload.dropFirst(PickJPEG.xmpHeader.count), encoding: .utf8) else {
                    return (.unreadable, inspected)
                }
                packets.append(text)
            } else if payload.starts(with: PickJPEG.extendedHeader) {
                extended = true
            }
        }
        if extended || packets.count > 1 { return (.unsupported, inspected) }
        return (.label(PickLabelXMP.read(packets.first)), inspected)
    }
}

enum PickJPEG {
    static let headerBudget = 2 * 1024 * 1024
    static let xmpHeader = Data("http://ns.adobe.com/xap/1.0/\0".utf8)
    static let extendedHeader = Data("http://ns.adobe.com/xmp/extension/\0".utf8)

    enum Failure: Error { case unusable }

    static func prepare(_ data: Data, label: Int) throws -> Data {
        let split = try split(data)
        if split.extended || split.packets.count > 1 { throw Failure.unusable }
        let edited = try PickLabelXMP.write(split.packets.first, label: label)
        let segment = try xmpSegment(edited)
        var out = Data()
        var inserted = false
        for part in split.parts {
            if part.isXMP {
                if !inserted {
                    out.append(segment)
                    inserted = true
                }
                continue
            }
            out.append(part.bytes)
            if !inserted, part.bytes == Data([0xFF, 0xD8]) {
                out.append(segment)
                inserted = true
            }
        }
        guard inserted else { throw Failure.unusable }
        out.append(split.tail)
        return out
    }

    static func scan(_ data: Data) -> Data? {
        guard let index = marker(0xDA, in: data) else { return nil }
        return data.subdata(in: index..<data.endIndex)
    }

    /// En-tête sans les paquets XMP standards, puis le scan. Sert à vérifier que rien d'autre n'a bougé.
    static func withoutStandardXMP(_ data: Data) -> Data? {
        guard let split = try? split(data), !split.extended, split.packets.count <= 1 else { return nil }
        var out = Data()
        for part in split.parts where !part.isXMP { out.append(part.bytes) }
        out.append(split.tail)
        return out
    }

    private struct Part {
        var bytes: Data
        var isXMP: Bool
    }

    private struct Split {
        var parts: [Part]
        var packets: [String]
        var extended: Bool
        var tail: Data
    }

    private static func split(_ data: Data) throws -> Split {
        guard data.starts(with: Data([0xFF, 0xD8])) else { throw Failure.unusable }
        var parts: [Part] = [Part(bytes: Data([0xFF, 0xD8]), isXMP: false)]
        var packets: [String] = []
        var extended = false
        var index = 2
        while index < data.count {
            let start = index
            guard data[index] == 0xFF else { throw Failure.unusable }
            var cursor = index
            while cursor < data.count, data[cursor] == 0xFF { cursor += 1 }
            guard cursor < data.count else { throw Failure.unusable }
            let kind = data[cursor]
            let headerEnd = cursor + 1
            if kind == 0xDA || kind == 0xD9 {
                return Split(
                    parts: parts, packets: packets, extended: extended,
                    tail: data.subdata(in: start..<data.endIndex)
                )
            }
            if kind == 0x01 || (0xD0...0xD7).contains(kind) {
                parts.append(Part(bytes: data.subdata(in: start..<headerEnd), isXMP: false))
                index = headerEnd
                continue
            }
            guard headerEnd + 2 <= data.count else { throw Failure.unusable }
            let length = Int(data[headerEnd]) << 8 | Int(data[headerEnd + 1])
            guard length >= 2, headerEnd + length <= data.count else { throw Failure.unusable }
            let end = headerEnd + length
            let payload = data.subdata(in: (headerEnd + 2)..<end)
            let bytes = data.subdata(in: start..<end)
            if payload.starts(with: xmpHeader) {
                guard let text = String(data: payload.dropFirst(xmpHeader.count), encoding: .utf8) else {
                    throw Failure.unusable
                }
                packets.append(text)
                parts.append(Part(bytes: bytes, isXMP: true))
            } else {
                if payload.starts(with: extendedHeader) { extended = true }
                parts.append(Part(bytes: bytes, isXMP: false))
            }
            index = end
        }
        throw Failure.unusable
    }

    private static func xmpSegment(_ packet: String) throws -> Data {
        let payload = xmpHeader + Data(packet.utf8)
        let declared = payload.count + 2
        guard declared <= Int(UInt16.max) else { throw Failure.unusable }
        var segment = Data([0xFF, 0xE1])
        segment.append(UInt8(declared >> 8))
        segment.append(UInt8(declared & 0xFF))
        segment.append(payload)
        return segment
    }

    private static func marker(_ kind: UInt8, in data: Data) -> Int? {
        var index = 2
        guard data.starts(with: Data([0xFF, 0xD8])) else { return nil }
        while index < data.count {
            let start = index
            guard data[index] == 0xFF else { return nil }
            var cursor = index
            while cursor < data.count, data[cursor] == 0xFF { cursor += 1 }
            guard cursor < data.count else { return nil }
            let found = data[cursor]
            let headerEnd = cursor + 1
            if found == kind { return start }
            if found == 0x01 || (0xD0...0xD7).contains(found) {
                index = headerEnd
                continue
            }
            guard headerEnd + 2 <= data.count else { return nil }
            let length = Int(data[headerEnd]) << 8 | Int(data[headerEnd + 1])
            guard length >= 2 else { return nil }
            index = headerEnd + length
        }
        return nil
    }
}
