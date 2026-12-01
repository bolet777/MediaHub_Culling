import CullingCore
import Foundation
import ImageIO

/// Lit les mots-clés d'une image et d'un sidecar XMP. **Lecture seule** : rien
/// n'est créé, modifié ni supprimé (`contracts/lecture-mots-cles.md`).
public protocol KeywordMetadataReading: Sendable {
    func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult
    func readSidecar(at url: URL) -> SidecarKeywordResult
}

public struct ImageKeywordResult: Sendable, Equatable {
    public var status: ImageMetadataStatus
    public var keywords: [RawKeyword]
    /// Ce qu'ImageIO déclare de l'image. S'ils sont vrais tous les deux, un bloc
    /// IPTC existe qu'ImageIO a pu masquer derrière le XMP (`research.md`, 1 bis) :
    /// voir `iptcPossiblyUnread`.
    public var hasXMP: Bool
    public var hasIPTC: Bool

    /// Vrai quand l'image porte un XMP **et** un bloc IPTC : ImageIO ne rend alors
    /// que le XMP, et d'éventuels mots-clés propres à l'IPTC ne sont pas lus
    /// (décision du 2026-12-01 : avertir, ne pas lire l'IPTC en binaire ; lecture
    /// complète différée, `research.md`, 1 ter). Volontairement prudent : on ne
    /// sait pas si le bloc IPTC porte d'autres mots-clés, d'où « potentiellement ».
    /// Jamais vrai pour une image non lue ou d'un format non pris en charge.
    public var iptcPossiblyUnread: Bool { status == .read && hasXMP && hasIPTC }

    public init(status: ImageMetadataStatus, keywords: [RawKeyword] = [], hasXMP: Bool = false, hasIPTC: Bool = false) {
        self.status = status
        self.keywords = keywords
        self.hasXMP = hasXMP
        self.hasIPTC = hasIPTC
    }
}

public enum SidecarKeywordResult: Sendable, Equatable {
    /// Bien formé en entier et analysé ; peut ne contenir aucun mot-clé.
    case ok([RawKeyword])
    /// Mal formé, tronqué, vide, trop gros ou illisible : aucune valeur n'est retenue.
    case unreadable(String)
}

public struct MetadataReader: KeywordMetadataReading {
    /// Au-delà, un « sidecar » n'est pas un sidecar XMP : il est refusé plutôt que chargé.
    static let maxSidecarBytes = 32 * 1024 * 1024

    public init() {}

    // MARK: - Image

    public func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult {
        let ext = fileExtension.lowercased()
        // GIF et WebP : les mots-clés intégrés ne sont pas lus (décision conservée).
        if ext == "gif" || ext == "webp" { return ImageKeywordResult(status: .unsupported) }
        guard ImageDecoder.isReadable(url),
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return ImageKeywordResult(status: .unreadable) }
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else {
            return ImageKeywordResult(status: .read)
        }
        let extracted = Self.extract(from: metadata, container: .image, mapIPTC: true)
        return ImageKeywordResult(
            status: .read, keywords: extracted.keywords, hasXMP: extracted.hasXMP, hasIPTC: extracted.hasIPTC
        )
    }

    // MARK: - Sidecar

    public func readSidecar(at url: URL) -> SidecarKeywordResult {
        let data: Data
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0 else { return .unreadable("fichier vide") }
            guard size <= Self.maxSidecarBytes else { return .unreadable("fichier trop volumineux") }
            data = try Data(contentsOf: url)
        } catch {
            return .unreadable("lecture impossible")
        }
        guard !data.isEmpty else { return .unreadable("fichier vide") }
        // ImageIO tire un résultat partiel d'un sidecar tronqué (`research.md`,
        // section 1) : le XML doit d'abord être bien formé EN ENTIER.
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else { return .unreadable("XML mal formé ou tronqué") }
        guard let metadata = CGImageMetadataCreateFromXMPData(data as CFData) else {
            return .unreadable("métadonnées XMP illisibles")
        }
        return .ok(Self.extract(from: metadata, container: .sidecar, mapIPTC: false).keywords)
    }

    // MARK: - Extraction

    private static let namespaces: [String: KeywordField] = [
        "http://purl.org/dc/elements/1.1/|subject": .dcSubject,
        "http://ns.adobe.com/lightroom/1.0/|hierarchicalSubject": .hierarchicalSubject,
        "http://www.digikam.org/ns/1.0/|TagsList": .digiKamTagsList,
        "http://ns.microsoft.com/photo/1.0/|LastKeywordXMP": .microsoftLastKeyword,
    ]

    private static func field(namespace: String?, prefix: String?, name: String) -> KeywordField? {
        if let namespace, let field = namespaces["\(namespace)|\(name)"] { return field }
        // Repli sur le préfixe écrit dans le fichier.
        switch ("\(prefix ?? ""):\(name)") {
        case "dc:subject": return .dcSubject
        case "lr:hierarchicalSubject": return .hierarchicalSubject
        case "digiKam:TagsList": return .digiKamTagsList
        case "MicrosoftPhoto:LastKeywordXMP": return .microsoftLastKeyword
        default: return nil
        }
    }

    /// Valeurs d'un champ : `bag` et `seq` (liste de balises), ou valeur simple.
    private static func strings(of tag: CGImageMetadataTag) -> [String] {
        guard let value = CGImageMetadataTagCopyValue(tag) else { return [] }
        if let text = value as? String { return [text] }
        if let list = value as? [CGImageMetadataTag] {
            return list.compactMap { CGImageMetadataTagCopyValue($0) as? String }
        }
        if let list = value as? [String] { return list }
        return []
    }

    private static func flag(_ path: String, in metadata: CGImageMetadata) -> Bool {
        guard let value = CGImageMetadataCopyStringValueWithPath(metadata, nil, path as CFString) as String? else { return false }
        return ["true", "1", "yes"].contains(value.lowercased())
    }

    static func extract(
        from metadata: CGImageMetadata, container: KeywordContainer, mapIPTC: Bool
    ) -> (keywords: [RawKeyword], hasXMP: Bool, hasIPTC: Bool) {
        // Les drapeaux `iio:hasXMP` et `iio:hasIIM` ne sont pas dans la liste des
        // balises : ils ne se lisent que par leur chemin (`research.md`, 1 bis).
        let hasXMP = Self.flag("iio:hasXMP", in: metadata)
        let hasIPTC = Self.flag("iio:hasIIM", in: metadata)
        var found: [(field: KeywordField, values: [String])] = []
        let tags = (CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag]) ?? []
        for tag in tags {
            let name = (CGImageMetadataTagCopyName(tag) as String?) ?? ""
            let prefix = CGImageMetadataTagCopyPrefix(tag) as String?
            if prefix == "iio" { continue }
            let namespace = CGImageMetadataTagCopyNamespace(tag) as String?
            guard let field = field(namespace: namespace, prefix: prefix, name: name) else { continue }
            found.append((field, strings(of: tag)))
        }

        var keywords: [RawKeyword] = []
        for (field, values) in found {
            // Sans XMP, ImageIO rend l'IPTC dans `dc:subject` (`research.md`, 1 bis).
            let effective: KeywordField = (mapIPTC && field == .dcSubject && !hasXMP) ? .iptcKeywords : field
            for (ord, value) in values.enumerated() {
                keywords.append(RawKeyword(container: container, field: effective, ord: ord, value: value))
            }
        }
        // Ordre stable, indépendant de celui de l'énumération d'ImageIO.
        keywords.sort {
            ($0.field.rawValue, $0.ord) < ($1.field.rawValue, $1.ord)
        }
        return (keywords, hasXMP, hasIPTC)
    }
}
