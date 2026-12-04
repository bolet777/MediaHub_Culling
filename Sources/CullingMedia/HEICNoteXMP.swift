import CryptoKit
import CullingCore
import Foundation

/// Lecture et édition d'un item XMP de HEIC, avec ou sans `xpacket`, avec ou sans marge.
/// Une édition peut allonger l'item : l'appelant le déplace alors, voir `HEICNoteWriter`.
/// Tout ce qui n'est pas compris refuse. Le lecteur XML est minimal : ni commentaire, ni CDATA, ni DOCTYPE.
enum HEICNoteXMP {
    enum Role: String, CaseIterable { case xmp, microsoft, acdsee }

    static let xapURI = "http://ns.adobe.com/xap/1.0"
    static let microsoftURI = "http://ns.microsoft.com/photo/1.0"
    static let acdseeURI = "http://ns.acdsee.com/iptc/1.0"
    static let rdfURI = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"

    final class Node {
        var qname: String
        var prefix: String?
        var local: String
        var uri: String
        var attrs: [(name: String, value: String)] = []
        var scope: [String: String] = [:]
        var children: [Node] = []
        var text: [UInt8] = []
        var openStart = 0, openEnd = 0, closeStart = 0, closeEnd = 0
        var selfClosing = false
        init(qname: String, prefix: String?, local: String, uri: String) {
            self.qname = qname
            self.prefix = prefix
            self.local = local
            self.uri = uri
        }
    }

    private static func isSpace(_ byte: UInt8) -> Bool { byte == 0x20 || byte == 0x0A || byte == 0x0D || byte == 0x09 }
    private static func starts(_ bytes: [UInt8], _ at: Int, _ text: String) -> Bool {
        let needle = Array(text.utf8)
        return at >= 0 && at + needle.count <= bytes.count && Array(bytes[at..<(at + needle.count)]) == needle
    }
    private static func string(_ bytes: ArraySlice<UInt8>) -> String { String(decoding: bytes, as: UTF8.self) }
    private static func strip(_ uri: String) -> String { uri.hasSuffix("/") ? String(uri.dropLast()) : uri }
    private static func refuse(_ code: HEICNoteRefusal.Code, _ detail: String) -> HEICNoteRefusal { HEICNoteRefusal(code, detail) }

    // MARK: Forme de l'item

    struct Frame {
        /// Contenu XML, de `<x:xmpmeta` à `</x:xmpmeta>` (et le blanc de marge qui suit, pour la forme sans `xpacket`).
        var inner: Range<Int>
        /// Position où l'on insère ou retire des espaces de marge.
        var marginAt: Int
        /// Nombre d'espaces de marge disponibles juste avant `marginAt`.
        var margin: Int
    }

    private static let endTags = [Array("<?xpacket end=\"w\"?>".utf8), Array("<?xpacket end='w'?>".utf8)]

    /// Deux formes : un `xpacket` complet (un NUL final toléré), ou le XML nu qui commence par `<x:xmpmeta`.
    static func frame(_ item: [UInt8]) throws -> Frame {
        if starts(item, 0, "<?xpacket begin=") {
            let tail = item.last == 0 ? 1 : 0
            guard let beginEnd = (0..<(item.count - 1)).first(where: { item[$0] == 0x3F && item[$0 + 1] == 0x3E }) else {
                throw refuse(.xmpForm, "xpacket begin non terminé")
            }
            guard let endTag = endTags.first(where: { item.count - tail >= $0.count && Array(item[(item.count - tail - $0.count)..<(item.count - tail)]) == $0 }) else {
                throw refuse(.xmpForm, "le paquet ne finit pas par xpacket end")
            }
            let marks = (0..<max(0, item.count - 8)).filter { starts(item, $0, "<?xpacket") }
            guard marks.count == 2 else { throw refuse(.xmpForm, "plusieurs paquets xpacket") }
            let endStart = item.count - tail - endTag.count
            var at = endStart
            if at > 0, item[at - 1] == 0x0A {
                at -= 1
                if at > 0, item[at - 1] == 0x0D { at -= 1 }
            }
            var run = 0
            while at - run - 1 >= 0, item[at - run - 1] == 0x20 { run += 1 }
            return Frame(inner: (beginEnd + 2)..<endStart, marginAt: at, margin: run)
        }
        guard starts(item, 0, "<x:xmpmeta") else { throw refuse(.xmpForm, "ni xpacket, ni <x:xmpmeta en tête") }
        var run = 0
        while item.count - run - 1 >= 0, item[item.count - run - 1] == 0x20 { run += 1 }
        return Frame(inner: 0..<item.count, marginAt: item.count, margin: run)
    }

    // MARK: Lecteur XML

    static func parse(_ b: [UInt8], from: Int, to: Int) throws -> Node {
        let root = Node(qname: "", prefix: nil, local: "", uri: "")
        var stack = [root]
        var i = from
        while i < to {
            if b[i] != 0x3C { stack[stack.count - 1].text.append(b[i]); i += 1; continue }
            guard i + 1 < to else { throw refuse(.xmpForm, "balise tronquée") }
            if starts(b, i, "<!") { throw refuse(.xmpForm, "commentaire, CDATA ou DOCTYPE dans le paquet") }
            if starts(b, i, "<?") { throw refuse(.xmpForm, "instruction de traitement dans le paquet") }
            if b[i + 1] == 0x2F {
                guard let close = b[i..<to].firstIndex(of: 0x3E) else { throw refuse(.xmpForm, "balise fermante tronquée") }
                let name = string(b[(i + 2)..<close]).trimmingCharacters(in: .whitespaces)
                guard stack.count > 1, stack[stack.count - 1].qname == name else { throw refuse(.xmpForm, "balises mal imbriquées") }
                let node = stack.removeLast()
                node.closeStart = i
                node.closeEnd = close + 1
                i = close + 1
                continue
            }
            var j = i + 1
            while j < to, !isSpace(b[j]), b[j] != 0x3E, b[j] != 0x2F { j += 1 }
            let qname = string(b[(i + 1)..<j])
            guard !qname.isEmpty else { throw refuse(.xmpForm, "nom d'élément vide") }
            var attrs: [(name: String, value: String)] = []
            var selfClosing = false
            while true {
                while j < to, isSpace(b[j]) { j += 1 }
                guard j < to else { throw refuse(.xmpForm, "balise ouvrante tronquée") }
                if b[j] == 0x3E { j += 1; break }
                if b[j] == 0x2F, j + 1 < to, b[j + 1] == 0x3E { selfClosing = true; j += 2; break }
                var k = j
                while k < to, b[k] != 0x3D, !isSpace(b[k]) { k += 1 }
                let name = string(b[j..<k])
                while k < to, isSpace(b[k]) { k += 1 }
                guard k < to, b[k] == 0x3D else { throw refuse(.xmpForm, "attribut sans valeur") }
                k += 1
                while k < to, isSpace(b[k]) { k += 1 }
                guard k < to, b[k] == 0x22 || b[k] == 0x27 else { throw refuse(.xmpForm, "attribut sans guillemet") }
                let quote = b[k]
                guard let end = b[(k + 1)..<to].firstIndex(of: quote) else { throw refuse(.xmpForm, "valeur d'attribut tronquée") }
                attrs.append((name, string(b[(k + 1)..<end])))
                j = end + 1
            }
            let parts = qname.split(separator: ":", maxSplits: 1).map(String.init)
            let prefix = parts.count == 2 ? parts[0] : nil
            let local = parts.count == 2 ? parts[1] : parts[0]
            var scope = stack[stack.count - 1].scope
            for attr in attrs {
                if attr.name == "xmlns" { scope[""] = attr.value }
                else if attr.name.hasPrefix("xmlns:") { scope[String(attr.name.dropFirst(6))] = attr.value }
            }
            if let prefix, scope[prefix] == nil { throw refuse(.xmpForm, "préfixe \(prefix) non déclaré") }
            let node = Node(qname: qname, prefix: prefix, local: local, uri: scope[prefix ?? ""] ?? "")
            node.attrs = attrs
            node.scope = scope
            node.selfClosing = selfClosing
            node.openStart = i
            node.openEnd = j
            stack[stack.count - 1].children.append(node)
            if selfClosing { node.closeStart = j; node.closeEnd = j } else { stack.append(node) }
            i = j
        }
        guard stack.count == 1 else { throw refuse(.xmpForm, "élément non fermé") }
        return root
    }

    private static func walk(_ node: Node, _ visit: (Node) -> Void) {
        visit(node)
        for child in node.children { walk(child, visit) }
    }

    static func role(of node: Node) -> Role? {
        guard node.local.lowercased() == "rating" else { return nil }
        switch strip(node.uri) {
        case xapURI: return .xmp
        case microsoftURI: return .microsoft
        case acdseeURI: return .acdsee
        default: return nil
        }
    }

    /// Champs de note. Toute forme non prise en charge refuse : attribut, `RatingPercent`, URI inconnue, doublon.
    static func fields(_ root: Node) throws -> [Role: Node] {
        var found: [Role: Node] = [:]
        var failure: HEICNoteRefusal?
        walk(root) { node in
            guard failure == nil else { return }
            for attr in node.attrs {
                let local = attr.name.split(separator: ":").last.map(String.init)?.lowercased() ?? ""
                if local == "rating" || local == "ratingpercent" { failure = refuse(.xmpNote, "note sous forme d'attribut") }
            }
            let local = node.local.lowercased()
            guard local == "rating" || local == "ratingpercent" else { return }
            guard local == "rating", let role = role(of: node) else {
                failure = refuse(.xmpNote, "champ \(node.local) d'un espace de noms non reconnu ou RatingPercent")
                return
            }
            guard node.children.isEmpty, !node.selfClosing, Int(value(node)) != nil else {
                failure = refuse(.xmpNote, "champ \(role.rawValue) non numérique ou structuré")
                return
            }
            if found[role] != nil { failure = refuse(.xmpNote, "champ \(role.rawValue) en double"); return }
            found[role] = node
        }
        if let failure { throw failure }
        return found
    }

    static func value(_ node: Node) -> String { string(node.text[...]).trimmingCharacters(in: .whitespacesAndNewlines) }

    static func token(_ fields: [Role: Node]) -> ExternalRatingToken {
        ExternalRatingRules.token(xmp: fields[.xmp].map(value), microsoft: fields[.microsoft].map(value), acdsee: fields[.acdsee].map(value))
    }

    static func percent(_ stars: Int) -> Int { [1: 1, 2: 25, 3: 50, 4: 75, 5: 99][stars] ?? 0 }

    /// Racine : un seul `x:xmpmeta` qui contient un seul `rdf:RDF`. Du blanc seulement ailleurs.
    static func rdfRoot(_ item: [UInt8]) throws -> (frame: Frame, rdf: Node, fields: [Role: Node]) {
        let framing = try frame(item)
        let root = try parse(item, from: framing.inner.lowerBound, to: framing.inner.upperBound)
        guard root.text.allSatisfy(isSpace) else { throw refuse(.xmpForm, "texte hors de x:xmpmeta") }
        guard root.children.count == 1, let meta = root.children.first, meta.local == "xmpmeta", meta.uri == "adobe:ns:meta/" else {
            throw refuse(.xmpForm, "un seul x:xmpmeta attendu")
        }
        guard meta.text.allSatisfy(isSpace), meta.children.count == 1, let rdf = meta.children.first, rdf.local == "RDF", rdf.uri == rdfURI else {
            throw refuse(.xmpForm, "un seul rdf:RDF attendu")
        }
        guard rdf.text.allSatisfy(isSpace) else { throw refuse(.xmpForm, "texte hors des descriptions") }
        for description in rdf.children where !(description.local == "Description" && description.uri == rdfURI) {
            throw refuse(.xmpForm, "élément \(description.qname) hors rdf:Description")
        }
        guard Set(rdf.children.map(aboutValue)).count <= 1 else { throw refuse(.xmpForm, "rdf:about divergents") }
        return (framing, rdf, try fields(rdf))
    }

    private static func aboutValue(_ description: Node) -> String {
        description.attrs.first(where: { $0.name.hasSuffix(":about") })?.value ?? ""
    }

    /// La note lue : absente, ou des étoiles. Une contradiction ou une forme non comprise refuse.
    static func readToken(_ item: [UInt8]) throws -> ExternalRatingToken {
        let parsed = try rdfRoot(item)
        let token = token(parsed.fields)
        switch token {
        case .absent, .stars: return token
        case .contradictory: throw refuse(.discordant, "xmp, Microsoft et ACDSee diffèrent")
        default: throw refuse(.xmpNote, "état des champs de note : \(token.code)")
        }
    }

    /// Propriétés hors note : empreinte sémantique, indépendante de la mise en forme.
    static func semantic(_ item: [UInt8]) throws -> String {
        let parsed = try rdfRoot(item)
        var triples: [String] = []
        func canonical(_ node: Node) -> String {
            let attrs = node.attrs.filter { !$0.name.hasPrefix("xmlns") }.map { attr -> String in
                let parts = attr.name.split(separator: ":", maxSplits: 1).map(String.init)
                let uri = parts.count == 2 ? (node.scope[parts[0]] ?? "?") : ""
                return "\(uri)|\(parts.last ?? "")=\(attr.value)"
            }.sorted()
            let text = string(node.text[...]).split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\r" || $0 == "\t" }).joined(separator: " ")
            return "{\(node.uri)}\(node.local)[\(attrs.joined(separator: ","))](\(node.children.map(canonical).joined(separator: ";"))|\(text))"
        }
        for description in parsed.rdf.children {
            let about = aboutValue(description)
            for attr in description.attrs where !attr.name.hasPrefix("xmlns") && !attr.name.hasSuffix(":about") {
                let parts = attr.name.split(separator: ":", maxSplits: 1).map(String.init)
                triples.append("\(about)|attr|\(parts.count == 2 ? (description.scope[parts[0]] ?? "?") : "")|\(parts.last ?? "")=\(attr.value)")
            }
            for child in description.children where role(of: child) == nil {
                triples.append("\(about)|\(canonical(child))")
            }
        }
        triples.sort()
        let digest = SHA256.hash(data: Data(triples.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
        return "\(triples.count) propriétés \(digest.prefix(16))"
    }

    // MARK: Édition

    /// XMP minimal pour un fichier qui n'en porte pas pour l'image principale.
    static func newItem(rating: Int) -> [UInt8] {
        Array("""
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
        <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/"><xmp:Rating>\(rating)</xmp:Rating></rdf:Description>\
        </rdf:RDF></x:xmpmeta>
        """.utf8)
    }

    /// Le nouvel item. Plus court que l'ancien, il est complété par des espaces de marge : jamais plus court.
    /// Plus long, il consomme d'abord la marge, puis grandit du reste. L'appelant voit la différence de longueur.
    static func edit(_ item: [UInt8], rating: Int?) throws -> [UInt8] {
        if let rating, !(1...5).contains(rating) { throw refuse(.xmpNote, "note hors de 1 à 5") }
        let parsed = try rdfRoot(item)
        switch token(parsed.fields) {
        case .absent, .stars: break
        case .contradictory: throw refuse(.discordant, "xmp, Microsoft et ACDSee diffèrent")
        default: throw refuse(.xmpNote, "état initial des champs de note")
        }
        let blanks: Set<UInt8> = [0x20, 0x0A, 0x0D, 0x09]
        var edits: [(range: Range<Int>, text: [UInt8])] = []
        if let rating {
            let wanted: [Role: Int] = [.xmp: rating, .microsoft: percent(rating), .acdsee: rating]
            for (role, node) in parsed.fields { edits.append((node.openEnd..<node.closeStart, Array("\(wanted[role]!)".utf8))) }
            if parsed.fields[.xmp] == nil {
                let carrier = parsed.rdf.children.first { description in
                    !description.selfClosing && description.scope.contains(where: { strip($0.value) == xapURI && !$0.key.isEmpty })
                }
                if let carrier, let prefix = carrier.scope.first(where: { strip($0.value) == xapURI && !$0.key.isEmpty })?.key {
                    var at = carrier.closeStart
                    while at > carrier.openEnd, blanks.contains(item[at - 1]) { at -= 1 }
                    edits.append((at..<at, Array("<\(prefix):Rating>\(rating)</\(prefix):Rating>".utf8)))
                } else {
                    let rdfPrefix = parsed.rdf.prefix.map { "\($0):" } ?? ""
                    var at = parsed.rdf.closeStart
                    while at > parsed.rdf.openEnd, blanks.contains(item[at - 1]) { at -= 1 }
                    let block = "<\(rdfPrefix)Description \(rdfPrefix)about=\"\" xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\"><xmp:Rating>\(rating)</xmp:Rating></\(rdfPrefix)Description>"
                    edits.append((at..<at, Array(block.utf8)))
                }
            }
        } else {
            for (_, node) in parsed.fields {
                var start = node.openStart
                while start > 0, blanks.contains(item[start - 1]) { start -= 1 }
                edits.append((start..<node.closeEnd, []))
            }
        }
        var out = item
        for edit in edits.sorted(by: { $0.range.lowerBound > $1.range.lowerBound }) { out.replaceSubrange(edit.range, with: edit.text) }
        let delta = out.count - item.count
        if delta != 0 {
            let framing = try frame(out)
            if delta < 0 {
                out.insert(contentsOf: [UInt8](repeating: 0x20, count: -delta), at: framing.marginAt)
            } else {
                let take = min(delta, framing.margin)
                if take > 0 { out.removeSubrange((framing.marginAt - take)..<framing.marginAt) }
            }
        }
        // Autocontrôle : forme, XML bien formé, champs attendus, propriétés hors note identiques.
        let check = try rdfRoot(out)
        let inner = Data(out[check.frame.inner])
        let xml = XMLParser(data: inner)
        xml.shouldProcessNamespaces = true
        guard xml.parse() else { throw refuse(.verification, "résultat non bien formé") }
        let expected: ExternalRatingToken = rating.map { .stars($0) } ?? .absent
        guard token(check.fields) == expected else { throw refuse(.verification, "autocontrôle : champs \(token(check.fields).code), attendu \(expected.code)") }
        guard try semantic(out) == semantic(item) else { throw refuse(.verification, "autocontrôle : propriétés hors note modifiées") }
        return out
    }
}
