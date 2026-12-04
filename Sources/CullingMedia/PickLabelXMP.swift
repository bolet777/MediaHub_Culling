import CullingCore
import Foundation

/// Lit et réécrit uniquement `digiKam:PickLabel`. Les autres textes, y compris les notes, restent.
enum PickLabelXMP {
    static let digikamURI = "http://www.digikam.org/ns/1.0/"
    static let rdfURI = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"

    enum Failure: Error { case unusable }

    static func read(_ packet: String?) -> PickFileLabel {
        guard let packet, !packet.isEmpty else { return .absent }
        let analysis = Parser(text: packet).run()
        if analysis.unusable { return .invalid }
        if analysis.values.isEmpty {
            return analysis.mentionsPick ? .invalid : .absent
        }
        let first = analysis.values[0]
        return analysis.values.allSatisfy { $0 == first } ? first : .invalid
    }

    /// `label` est `0`…`3`. Un paquet illisible n'est pas réécrit.
    static func write(_ packet: String?, label: Int) throws -> String {
        precondition((0...3).contains(label))
        guard let packet, !packet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return minimal(label)
        }
        let before = Parser(text: packet).run()
        if before.unusable || (before.values.isEmpty && before.mentionsPick) {
            throw Failure.unusable
        }
        let edited: String
        if before.ranges.isEmpty {
            guard let site = before.description else { throw Failure.unusable }
            edited = insert(label, into: packet, site: site)
        } else {
            var text = packet
            for range in before.ranges.sorted(by: { $0.lowerBound > $1.lowerBound }) {
                text.replaceSubrange(range, with: String(label))
            }
            edited = text
        }
        if Parser(text: edited).run().ratingMarks != before.ratingMarks {
            throw Failure.unusable
        }
        return edited
    }

    private static func minimal(_ label: Int) -> String {
        """
        <?xpacket begin="" id="W5M0MpCehiHzreSzNTczkc9d"?>\
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
        <rdf:Description rdf:about="" xmlns:digiKam="http://www.digikam.org/ns/1.0/">\
        <digiKam:PickLabel>\(label)</digiKam:PickLabel></rdf:Description></rdf:RDF></x:xmpmeta>\
        <?xpacket end="w"?>
        """
    }

    private static func insert(_ label: Int, into packet: String, site: DescriptionSite) -> String {
        let (prefix, declare) = prefixForDigikam(site.scope)
        let name = prefix.isEmpty ? "PickLabel" : "\(prefix):PickLabel"
        let element = "<\(name)>\(label)</\(name)>"
        let declaration = declare ? " xmlns:\(prefix)=\"http://www.digikam.org/ns/1.0/\"" : ""
        var text = packet
        if site.selfClosing {
            text.replaceSubrange(site.closer, with: "\(declaration)>\(element)</\(site.qualifiedName)>")
        } else {
            text.replaceSubrange(site.closer, with: "\(declaration)>\(element)")
        }
        return text
    }

    private static func prefixForDigikam(_ scope: Scope) -> (name: String, declare: Bool) {
        if let found = scope.prefixes.first(where: { sameURI($0.value, digikamURI) }) {
            return (found.key, false)
        }
        var name = "digiKam"
        var number = 2
        while scope.prefixes[name] != nil {
            name = "digiKam\(number)"
            number += 1
        }
        return (name, true)
    }

    static func sameURI(_ left: String, _ right: String) -> Bool {
        func norm(_ value: String) -> String {
            value.hasSuffix("/") ? String(value.dropLast()) : value
        }
        return norm(left) == norm(right)
    }
}

private struct Scope {
    var prefixes: [String: String] = [:]

    func resolved(_ name: String) -> (local: String, uri: String?) {
        if let colon = name.firstIndex(of: ":") {
            let prefix = String(name[..<colon])
            let local = String(name[name.index(after: colon)...])
            return (local, prefixes[prefix])
        }
        return (name, prefixes[""])
    }
}

private struct DescriptionSite {
    var qualifiedName: String
    var closer: Range<String.Index>
    var selfClosing: Bool
    var scope: Scope
}

private struct Analysis {
    var values: [PickFileLabel] = []
    var ranges: [Range<String.Index>] = []
    var ratingMarks: [String] = []
    var unusable = false
    var mentionsPick = false
    var description: DescriptionSite?
}

private struct Frame {
    enum Kind { case plain, pick, rating(String, String?) }
    var scope: Scope
    var kind: Kind
    var content: String.Index
}

private struct Parser {
    var text: String

    func run() -> Analysis {
        var parser = self
        return parser.parse()
    }

    private mutating func parse() -> Analysis {
        var analysis = Analysis()
        analysis.mentionsPick = text.contains("PickLabel")
        var index = text.startIndex
        var stack: [Frame] = []
        var scope = Scope()
        while index < text.endIndex {
            guard text[index] == "<" else {
                index = text.index(after: index)
                continue
            }
            if text[index...].hasPrefix("<?") {
                guard let end = text.range(of: "?>", range: index..<text.endIndex) else {
                    analysis.unusable = true
                    return analysis
                }
                index = end.upperBound
                continue
            }
            if text[index...].hasPrefix("<!--") {
                guard let end = text.range(of: "-->", range: index..<text.endIndex) else {
                    analysis.unusable = true
                    return analysis
                }
                index = end.upperBound
                continue
            }
            if text[index...].hasPrefix("<![CDATA[") {
                if case .pick = stack.last?.kind { analysis.unusable = true }
                guard let end = text.range(of: "]]>", range: index..<text.endIndex) else {
                    analysis.unusable = true
                    return analysis
                }
                index = end.upperBound
                continue
            }
            if text[index...].hasPrefix("</") {
                let nameStart = text.index(index, offsetBy: 2)
                guard let nameEnd = scanName(from: nameStart),
                      let gt = text[nameEnd...].firstIndex(of: ">") else {
                    analysis.unusable = true
                    return analysis
                }
                if let frame = stack.popLast() {
                    let value = String(text[frame.content..<index])
                    switch frame.kind {
                    case .pick:
                        if value.contains("<") { analysis.unusable = true }
                        analysis.values.append(PickFileLabel.parsed(value))
                        analysis.ranges.append(frame.content..<index)
                    case let .rating(local, uri):
                        analysis.ratingMarks.append("\(uri ?? "")|\(local)|\(value)")
                    case .plain:
                        break
                    }
                } else {
                    analysis.unusable = true
                    return analysis
                }
                scope = stack.last?.scope ?? Scope()
                index = text.index(after: gt)
                continue
            }
            guard let nameEnd = scanName(from: text.index(after: index)) else {
                analysis.unusable = true
                return analysis
            }
            let name = String(text[text.index(after: index)..<nameEnd])
            var cursor = nameEnd
            var attributes: [(name: String, value: Range<String.Index>)] = []
            var declarations: [(prefix: String, uri: String)] = []
            while true {
                cursor = skipSpaces(cursor)
                if cursor >= text.endIndex { analysis.unusable = true; return analysis }
                if text[cursor] == ">" || text[cursor] == "/" { break }
                guard let attrEnd = scanName(from: cursor) else { analysis.unusable = true; return analysis }
                let attrName = String(text[cursor..<attrEnd])
                var eq = skipSpaces(attrEnd)
                guard eq < text.endIndex, text[eq] == "=" else { analysis.unusable = true; return analysis }
                eq = skipSpaces(text.index(after: eq))
                guard eq < text.endIndex, text[eq] == "\"" || text[eq] == "'" else {
                    analysis.unusable = true
                    return analysis
                }
                let quote = text[eq]
                let valueStart = text.index(after: eq)
                guard let valueEnd = text[valueStart...].firstIndex(of: quote) else {
                    analysis.unusable = true
                    return analysis
                }
                let raw = String(text[valueStart..<valueEnd])
                if attrName == "xmlns" { declarations.append(("", raw)) }
                else if attrName.hasPrefix("xmlns:") { declarations.append((String(attrName.dropFirst(6)), raw)) }
                else { attributes.append((attrName, valueStart..<valueEnd)) }
                cursor = text.index(after: valueEnd)
            }
            cursor = skipSpaces(cursor)
            let selfClosing = cursor < text.endIndex && text[cursor] == "/"
            let slash = cursor
            if selfClosing { cursor = text.index(after: cursor) }
            guard cursor < text.endIndex, text[cursor] == ">" else { analysis.unusable = true; return analysis }
            var next = scope
            for declaration in declarations { next.prefixes[declaration.prefix] = declaration.uri }
            let element = next.resolved(name)
            if analysis.description == nil, element.local == "Description",
               PickLabelXMP.sameURI(element.uri ?? "", PickLabelXMP.rdfURI) {
                let end = text.index(after: cursor)
                let closer = selfClosing ? slash..<end : cursor..<end
                analysis.description = DescriptionSite(
                    qualifiedName: name, closer: closer, selfClosing: selfClosing, scope: next
                )
            }
            for attribute in attributes {
                let attr = next.resolved(attribute.name)
                if isRating(attr.local) {
                    analysis.ratingMarks.append("\(attr.uri ?? "")|\(attr.local)|\(String(text[attribute.value]))")
                } else if attr.local == "PickLabel",
                          PickLabelXMP.sameURI(attr.uri ?? "", PickLabelXMP.digikamURI) {
                    analysis.values.append(PickFileLabel.parsed(String(text[attribute.value])))
                    analysis.ranges.append(attribute.value)
                }
            }
            if element.local == "PickLabel", PickLabelXMP.sameURI(element.uri ?? "", PickLabelXMP.digikamURI) {
                if selfClosing {
                    analysis.values.append(.invalid)
                } else {
                    stack.append(Frame(scope: next, kind: .pick, content: text.index(after: cursor)))
                }
            } else if isRating(element.local), !selfClosing {
                stack.append(Frame(
                    scope: next, kind: .rating(element.local, element.uri), content: text.index(after: cursor)
                ))
            } else if !selfClosing {
                stack.append(Frame(scope: next, kind: .plain, content: text.index(after: cursor)))
            }
            scope = next
            index = text.index(after: cursor)
        }
        if !stack.isEmpty { analysis.unusable = true }
        return analysis
    }

    private func isRating(_ local: String) -> Bool {
        local == "Rating" || local == "RatingPercent" || local == "rating"
    }

    private func scanName(from index: String.Index) -> String.Index? {
        var cursor = index
        guard cursor < text.endIndex else { return nil }
        while cursor < text.endIndex {
            let character = text[cursor]
            if character == " " || character == "\n" || character == "\r" || character == "\t"
                || character == "=" || character == ">" || character == "/" { break }
            cursor = text.index(after: cursor)
        }
        return cursor == index ? nil : cursor
    }

    private func skipSpaces(_ index: String.Index) -> String.Index {
        var cursor = index
        while cursor < text.endIndex {
            let character = text[cursor]
            if character != " " && character != "\n" && character != "\r" && character != "\t" { break }
            cursor = text.index(after: cursor)
        }
        return cursor
    }
}
