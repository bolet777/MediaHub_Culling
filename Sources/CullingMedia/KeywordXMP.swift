import CullingCore
import Foundation

public enum KeywordXMPRefusal: Error, Equatable {
    case notAList
    case absorbed
    case hierarchyMissing
}

/// Ajoute des mots-clés dans un paquet XMP déjà compris. N'enlève aucun `rdf:li` existant.
public enum KeywordXMP {
    public struct Addition: Equatable, Sendable {
        public var components: [String]
        public init(components: [String]) { self.components = components }
    }

    static func edit(_ packet: String?, additions: [Addition]) throws -> String {
        var text = packet ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            text = emptyPacket()
        }
        for addition in additions {
            let components = addition.components.filter { !KeywordNormalization.clean($0).isEmpty }
            guard !components.isEmpty else { continue }
            if components.count == 1 {
                let name = KeywordNormalization.clean(components[0])
                let hierarchical = hierarchicalPaths(in: text)
                if KeywordAbsorption.flatWouldMerge(name: name, hierarchicalPaths: hierarchical) {
                    throw KeywordXMPRefusal.absorbed
                }
                text = try appendFlat(name, to: text)
            } else {
                text = try appendHierarchical(components, to: text)
            }
        }
        return text
    }

    private static func emptyPacket() -> String {
        """
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
        <rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/"></rdf:Description>\
        </rdf:RDF></x:xmpmeta>
        """
    }

    private static func appendFlat(_ name: String, to packet: String) throws -> String {
        if let block = element("dc:subject", in: packet) {
            guard let list = listKind(in: block.body) else { throw KeywordXMPRefusal.notAList }
            if contains(name, in: block.body) { return packet }
            let item = "<rdf:li>\(escape(name))</rdf:li>"
            let updated = block.body.replacingOccurrences(of: "</rdf:\(list)>", with: item + "</rdf:\(list)>")
            return replacing(block, with: updated, in: packet)
        }
        let element = "<dc:subject><rdf:Bag><rdf:li>\(escape(name))</rdf:li></rdf:Bag></dc:subject>"
        return try insert(element, xmlns: ("dc", "http://purl.org/dc/elements/1.1/"), into: packet)
    }

    private static func appendHierarchical(_ components: [String], to packet: String) throws -> String {
        let fields: [(name: String, separator: String)] = [
            ("lr:hierarchicalSubject", "|"),
            ("digiKam:TagsList", "/"),
            ("MicrosoftPhoto:LastKeywordXMP", "/"),
        ]
        var text = packet
        var wrote = false
        for field in fields {
            guard let block = element(field.name, in: text) else { continue }
            guard let list = listKind(in: block.body) else { throw KeywordXMPRefusal.notAList }
            let value = components.map(KeywordNormalization.clean).joined(separator: field.separator)
            if contains(value, in: block.body) {
                wrote = true
                continue
            }
            let item = "<rdf:li>\(escape(value))</rdf:li>"
            let updated = block.body.replacingOccurrences(of: "</rdf:\(list)>", with: item + "</rdf:\(list)>")
            text = replacing(block, with: updated, in: text)
            wrote = true
        }
        if !wrote { throw KeywordXMPRefusal.hierarchyMissing }
        return text
    }

    private static func hierarchicalPaths(in packet: String) -> [[String]] {
        var paths: [[String]] = []
        let fields: [(String, Character)] = [
            ("lr:hierarchicalSubject", "|"),
            ("digiKam:TagsList", "/"),
            ("MicrosoftPhoto:LastKeywordXMP", "/"),
        ]
        for field in fields {
            guard let block = element(field.0, in: packet) else { continue }
            for value in listValues(in: block.body) {
                let parts = value.split(separator: field.1, omittingEmptySubsequences: false).map(String.init)
                if parts.allSatisfy({ !$0.isEmpty }) { paths.append(parts) }
            }
        }
        return paths
    }

    private struct Block {
        var full: Range<String.Index>
        var body: String
    }

    private static func element(_ name: String, in packet: String) -> Block? {
        let open = "<\(name)>"
        let close = "</\(name)>"
        guard let start = packet.range(of: open), let end = packet.range(of: close, range: start.upperBound..<packet.endIndex) else {
            return nil
        }
        return Block(full: start.lowerBound..<end.upperBound, body: String(packet[start.upperBound..<end.lowerBound]))
    }

    private static func listKind(in body: String) -> String? {
        for kind in ["Bag", "Seq", "Alt"] where body.contains("<rdf:\(kind)>") && body.contains("</rdf:\(kind)>") {
            return kind
        }
        return nil
    }

    private static func listValues(in body: String) -> [String] {
        var values: [String] = []
        var rest = body[body.startIndex...]
        while let open = rest.range(of: "<rdf:li>") {
            guard let close = rest.range(of: "</rdf:li>", range: open.upperBound..<rest.endIndex) else { break }
            let value = String(rest[open.upperBound..<close.lowerBound])
            if value.contains("<") { return [] }
            values.append(unescape(value))
            rest = rest[close.upperBound...]
        }
        return values
    }

    private static func contains(_ name: String, in body: String) -> Bool {
        let needle = KeywordNormalization.comparisonForm(name)
        return listValues(in: body).contains { KeywordNormalization.comparisonForm($0) == needle }
    }

    private static func replacing(_ block: Block, with body: String, in packet: String) -> String {
        let name = packet[block.full].drop(while: { $0 != "<" })
        guard let openEnd = packet[block.full].firstIndex(of: ">") else { return packet }
        let open = packet[block.full.lowerBound...openEnd]
        let closeName = String(open.dropFirst().prefix(while: { $0 != ">" && $0 != " " }))
        var text = packet
        text.replaceSubrange(block.full, with: "\(open)\(body)</\(closeName)>")
        _ = name
        return text
    }

    private static func insert(_ element: String, xmlns: (String, String), into packet: String) throws -> String {
        guard let close = packet.range(of: "</rdf:Description>") else { throw KeywordXMPRefusal.notAList }
        var text = packet
        if !text.contains("xmlns:\(xmlns.0)=") {
            guard let description = text.range(of: "<rdf:Description") else { throw KeywordXMPRefusal.notAList }
            let at = description.upperBound
            text.insert(contentsOf: " xmlns:\(xmlns.0)=\"\(xmlns.1)\"", at: at)
        }
        guard let close = text.range(of: "</rdf:Description>") else { throw KeywordXMPRefusal.notAList }
        text.insert(contentsOf: element, at: close.lowerBound)
        return text
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func unescape(_ text: String) -> String {
        text.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }
}
