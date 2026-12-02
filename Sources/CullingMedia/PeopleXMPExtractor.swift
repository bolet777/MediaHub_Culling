import CullingCore
import Foundation

/// Extracteur **pur** des noms de personnes d'un paquet XMP (`specs/006-people-from-metadata/contracts/lecture-personnes.md`).
/// Ni ImageIO, ni fichier, ni réseau : des octets en entrée, une `PeopleExtraction` en sortie.
///
/// - Lecture **par URI d'espace de noms**, jamais par préfixe. `XMLParser` ne donne pas l'URI d'un attribut
///   (essai T003) : l'analyse se fait donc sans traitement d'espaces de noms et la table préfixe → URI,
///   **redéfinissable dans les éléments imbriqués**, est tenue ici.
/// - Entités externes **jamais** résolues ; taille et profondeur bornées.
/// - N'invente rien : un paquet mal formé rend `nil` ; un élément de régions qui a du contenu mais dont aucune
///   région n'est sortie lève `regionsNotInterpreted`.
public enum PeopleXMPExtractor {
    public enum URI {
        public static let rdf = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
        public static let mwgRegions = "http://www.metadataworkinggroup.com/schemas/regions/"
        public static let stArea = "http://ns.adobe.com/xmp/sType/Area#"
        public static let mpRegionInfo = "http://ns.microsoft.com/photo/1.2/"
        public static let mpRegions = "http://ns.microsoft.com/photo/1.2/t/RegionInfo#"
        public static let mpRegion = "http://ns.microsoft.com/photo/1.2/t/Region#"
        public static let iptcExt = "http://iptc.org/std/Iptc4xmpExt/2008-02-29/"
    }

    /// Au-delà, un paquet n'est pas lu (même borne que les sidecars).
    public static let maxPacketBytes = 32 * 1024 * 1024
    public static let maxDepth = 64

    /// `mwgNamesReliable == false` (image HEIC ou HEIF) : les régions MWG ne sont pas interprétées, car ImageIO n'en
    /// rend pas le nom ; si l'élément des régions est présent, `mwgNamesUnsupported` est levé.
    /// Rend `nil` quand le paquet est trop gros, trop profond ou mal formé.
    public static func extract(
        from packet: Data, container: KeywordContainer, mwgNamesReliable: Bool = true
    ) -> PeopleExtraction? {
        guard !packet.isEmpty, packet.count <= maxPacketBytes else { return nil }
        let parser = makeParser(for: packet)
        let delegate = Delegate(container: container)
        parser.delegate = delegate
        guard parser.parse(), !delegate.aborted else { return nil }
        return delegate.result(mwgNamesReliable: mwgNamesReliable)
    }

    /// Le seul endroit où l'analyseur est réglé (testé tel quel) : pas de traitement d'espaces de noms (l'extracteur
    /// tient sa table de préfixes) et **jamais** de résolution d'entités externes. Sur ce système, Foundation ne
    /// charge pas non plus l'entité quand le réglage est vrai (sonde jetable) : le réglage est donc une ceinture
    /// de sécurité que seul un test du réglage lui-même peut garder.
    static func makeParser(for packet: Data) -> XMLParser {
        let parser = XMLParser(data: packet)
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        return parser
    }

    // MARK: - Analyse

    private struct Item {
        var schema: PersonSchema
        var depth: Int
        var name: String?
        var type: String?
        var area: [String: String] = [:]
        var rectangle: String?
        var hasArea = false
        var text = ""
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        let container: KeywordContainer
        var aborted = false

        private var prefixes: [String: String] = [:]
        private var scopes: [[(prefix: String, previous: String?)]] = []
        private var stack: [(uri: String, local: String)] = []

        private var item: Item?
        private var capture: String?
        private var captured = ""

        private var mwg: [RawPerson] = []
        private var mp: [RawPerson] = []
        private var iptc: [RawPerson] = []
        private var ord: [PersonSchema: Int] = [:]

        private(set) var mwgRegionsSeen = false
        private var mwgItems = 0
        private var mwgListInnerElements = 0
        private var mpItems = 0
        private var mpListInnerElements = 0

        init(container: KeywordContainer) { self.container = container }

        func result(mwgNamesReliable: Bool) -> PeopleExtraction {
            var out = PeopleExtraction()
            if mwgNamesReliable {
                out.people += mwg
                if mwgItems == 0 && mwgListInnerElements > 0 { out.regionsNotInterpreted = true }
            } else if mwgRegionsSeen {
                out.mwgNamesUnsupported = true
            }
            out.people += mp
            if mpItems == 0 && mpListInnerElements > 0 { out.regionsNotInterpreted = true }
            out.people += iptc
            return out
        }

        // MARK: Noms

        private func resolve(_ qualified: String, isAttribute: Bool) -> (uri: String, local: String)? {
            let parts = qualified.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            if parts.count == 2 {
                guard let uri = prefixes[parts[0]] else { return nil }
                return (uri, parts[1])
            }
            if isAttribute { return nil }  // un attribut sans préfixe n'a pas d'espace de noms
            return (prefixes[""] ?? "", qualified)
        }

        private func inside(_ uri: String, _ local: String) -> Bool {
            stack.contains { $0.uri == uri && $0.local == local }
        }

        // MARK: XMLParserDelegate

        func parser(
            _ parser: XMLParser, didStartElement qualified: String, namespaceURI: String?,
            qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
        ) {
            var scope: [(prefix: String, previous: String?)] = []
            for (key, value) in attributeDict {
                if key == "xmlns" {
                    scope.append(("", prefixes[""]))
                    prefixes[""] = value
                } else if key.hasPrefix("xmlns:") {
                    let prefix = String(key.dropFirst(6))
                    scope.append((prefix, prefixes[prefix]))
                    prefixes[prefix] = value
                }
            }
            scopes.append(scope)
            let name = resolve(qualified, isAttribute: false) ?? ("", qualified)
            stack.append((name.uri, name.local))
            if stack.count > PeopleXMPExtractor.maxDepth {
                aborted = true
                parser.abortParsing()
                return
            }

            if name.uri == URI.mwgRegions && name.local == "Regions" { mwgRegionsSeen = true }
            countInnerElements(name)

            if item == nil, name.uri == URI.rdf, name.local == "li" {
                if inside(URI.mwgRegions, "RegionList") {
                    item = Item(schema: .mwg, depth: stack.count)
                } else if inside(URI.mpRegions, "Regions") {
                    item = Item(schema: .mp, depth: stack.count)
                } else if inside(URI.iptcExt, "PersonInImage") {
                    item = Item(schema: .iptc, depth: stack.count)
                    capture = "iptc"
                    captured = ""
                }
            }
            guard item != nil else { return }

            for (key, value) in attributeDict {
                guard let attribute = resolve(key, isAttribute: true) else { continue }
                set(uri: attribute.uri, local: attribute.local, value: value)
            }
            if let key = captureKey(for: name) {
                capture = key
                captured = ""
            }
            if item?.schema == .mwg, name.uri == URI.mwgRegions, name.local == "Area" { item?.hasArea = true }
        }

        /// Éléments **à l'intérieur** de la liste des régions, sans compter son enveloppe `rdf:Seq`, `Bag` ou `Alt`.
        private func countInnerElements(_ name: (uri: String, local: String)) {
            let wrapper = name.uri == URI.rdf && ["Seq", "Bag", "Alt"].contains(name.local)
            if inside(URI.mwgRegions, "RegionList"), !(name.uri == URI.mwgRegions && name.local == "RegionList"), !wrapper {
                mwgListInnerElements += 1
            }
            if inside(URI.mpRegions, "Regions"), !(name.uri == URI.mpRegions && name.local == "Regions"), !wrapper {
                mpListInnerElements += 1
            }
        }

        private func captureKey(for name: (uri: String, local: String)) -> String? {
            guard let schema = item?.schema else { return nil }
            switch (schema, name.uri, name.local) {
            case (.mwg, URI.mwgRegions, "Name"), (.mwg, URI.mwgRegions, "Type"): return name.local
            case (.mwg, URI.stArea, "x"), (.mwg, URI.stArea, "y"), (.mwg, URI.stArea, "w"),
                 (.mwg, URI.stArea, "h"), (.mwg, URI.stArea, "unit"): return "area:" + name.local
            case (.mp, URI.mpRegion, "PersonDisplayName"), (.mp, URI.mpRegion, "Rectangle"): return name.local
            default: return nil
            }
        }

        private func set(uri: String, local: String, value: String) {
            guard let schema = item?.schema else { return }
            switch (schema, uri, local) {
            case (.mwg, URI.mwgRegions, "Name"), (.mp, URI.mpRegion, "PersonDisplayName"): item?.name = value
            case (.mwg, URI.mwgRegions, "Type"): item?.type = value
            case (.mwg, URI.stArea, "x"), (.mwg, URI.stArea, "y"), (.mwg, URI.stArea, "w"),
                 (.mwg, URI.stArea, "h"), (.mwg, URI.stArea, "unit"):
                item?.area[local] = value
                item?.hasArea = true
            case (.mp, URI.mpRegion, "Rectangle"): item?.rectangle = value
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if capture != nil { captured.append(string) }
        }

        func parser(
            _ parser: XMLParser, didEndElement qualified: String, namespaceURI: String?, qualifiedName qName: String?
        ) {
            guard !aborted, !stack.isEmpty else { return }
            if let key = capture, var current = item {
                let text = captured.trimmingCharacters(in: .whitespacesAndNewlines)
                switch (current.schema, key) {
                case (.mwg, "Name"), (.mp, "PersonDisplayName"):
                    if current.name == nil || !text.isEmpty { current.name = text }
                case (.mwg, "Type"): current.type = text
                case (.mp, "Rectangle"): current.rectangle = text
                case (.mwg, _) where key.hasPrefix("area:"): current.area[String(key.dropFirst(5))] = text; current.hasArea = true
                case (.iptc, "iptc"): current.text = captured
                default: break
                }
                item = current
                // La capture d'une valeur d'`rdf:li` IPTC dure jusqu'à la fin de l'`li` ; les autres, jusqu'à leur élément.
                if key != "iptc" { capture = nil }
            }
            if let current = item, stack.count == current.depth {
                finish(current)
                item = nil
                capture = nil
            }
            stack.removeLast()
            for mapping in scopes.removeLast().reversed() { prefixes[mapping.prefix] = mapping.previous }
        }

        // MARK: Fin d'une entrée

        private func nextOrd(_ schema: PersonSchema) -> Int {
            let value = ord[schema, default: 0]
            ord[schema] = value + 1
            return value
        }

        private func finish(_ item: Item) {
            switch item.schema {
            case .mwg:
                mwgItems += 1
                let index = nextOrd(.mwg)
                // Seules les régions de type visage sont des personnes ; les autres ne sont ni comptées ni signalées.
                guard item.type == "Face" else { return }
                var region: RawRegion?
                if item.hasArea {
                    func number(_ key: String) -> Double? { item.area[key].flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } }
                    // Seule l'unité « normalized » est connue : toute autre rend la zone invalide.
                    let normalized = item.area["unit"].map { $0.trimmingCharacters(in: .whitespaces) == "normalized" } ?? true
                    region = RawRegion(
                        anchor: .center,
                        x: normalized ? number("x") : nil, y: normalized ? number("y") : nil,
                        w: normalized ? number("w") : nil, h: normalized ? number("h") : nil
                    )
                }
                mwg.append(RawPerson(
                    container: container, schema: .mwg, ord: index, value: item.name ?? "", isRegion: true, region: region
                ))
            case .mp:
                mpItems += 1
                let index = nextOrd(.mp)
                var region: RawRegion?
                if let rectangle = item.rectangle {
                    let parts = rectangle.split(separator: ",", omittingEmptySubsequences: false)
                        .map { Double($0.trimmingCharacters(in: .whitespaces)) }
                    region = RawRegion(
                        anchor: .corner,
                        x: parts.count == 4 ? parts[0] : nil, y: parts.count == 4 ? parts[1] : nil,
                        w: parts.count == 4 ? parts[2] : nil, h: parts.count == 4 ? parts[3] : nil
                    )
                }
                mp.append(RawPerson(
                    container: container, schema: .mp, ord: index, value: item.name ?? "", isRegion: true, region: region
                ))
            case .iptc:
                let index = nextOrd(.iptc)
                let value = item.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty else { return }
                iptc.append(RawPerson(container: container, schema: .iptc, ord: index, value: value, isRegion: false))
            }
        }
    }
}
