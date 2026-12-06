import CullingCore
import Foundation
import ImageIO

/// Lit les mots-clés d'une image et d'un sidecar XMP. **Lecture seule** : rien
/// n'est créé, modifié ni supprimé (`contracts/lecture-mots-cles.md`).
public protocol KeywordMetadataReading: Sendable {
    func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult
    func readSidecar(at url: URL) -> SidecarKeywordResult
    /// Mots-clés **et** personnes d'une image en **une** ouverture du fichier (slice 006). Les doubles qui ne lisent
    /// pas les personnes gardent l'implémentation par défaut : `people == nil`, la photo reste « à lire » pour elles.
    func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?)
    /// Mots-clés et personnes d'un sidecar, lus **une** fois.
    func readSidecarWithPeople(at url: URL) -> (keywords: SidecarKeywordResult, people: PeopleExtraction?)
    /// Note d'un sidecar déjà retenu. `nil` : ce lecteur ne l'évalue pas.
    func readSidecarRating(at url: URL) -> ExternalRatingToken?
}

extension KeywordMetadataReading {
    public func readSidecarRating(at url: URL) -> ExternalRatingToken? { nil }
}

extension KeywordMetadataReading {
    public func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
        (readImage(at: url, fileExtension: fileExtension), nil)
    }

    public func readSidecarWithPeople(at url: URL) -> (keywords: SidecarKeywordResult, people: PeopleExtraction?) {
        (readSidecar(at: url), nil)
    }
}

public struct ImageKeywordResult: Sendable, Equatable {
    public var status: ImageMetadataStatus
    public var keywords: [RawKeyword]
    /// Ce qu'ImageIO déclare de l'image. S'ils sont vrais tous les deux, un bloc
    /// IPTC existe qu'ImageIO a pu masquer derrière le XMP (`research.md`, 1 bis) :
    /// voir `iptcPossiblyUnread`.
    public var hasXMP: Bool
    public var hasIPTC: Bool
    /// Note embarquée lue en même temps que les mots-clés. `nil` : ce résultat ne l'a pas évaluée.
    public var rating: ExternalRatingToken?

    /// Vrai quand l'image porte un XMP **et** un bloc IPTC : ImageIO ne rend alors
    /// que le XMP, et d'éventuels mots-clés propres à l'IPTC ne sont pas lus
    /// (décision du 2026-12-01 : avertir, ne pas lire l'IPTC en binaire ; lecture
    /// complète différée, `research.md`, 1 ter). Volontairement prudent : on ne
    /// sait pas si le bloc IPTC porte d'autres mots-clés, d'où « potentiellement ».
    /// Jamais vrai pour une image non lue ou d'un format non pris en charge.
    public var iptcPossiblyUnread: Bool { status == .read && hasXMP && hasIPTC }

    public init(
        status: ImageMetadataStatus, keywords: [RawKeyword] = [], hasXMP: Bool = false, hasIPTC: Bool = false,
        rating: ExternalRatingToken? = nil
    ) {
        self.status = status
        self.keywords = keywords
        self.hasXMP = hasXMP
        self.hasIPTC = hasIPTC
        self.rating = rating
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
        readImageWithPeople(at: url, fileExtension: fileExtension).keywords
    }

    /// Formats d'image dont ImageIO ne rend pas le nom des régions MWG (essai T002 : HEIC, et HEIF par une fixture adaptée).
    static func isHEIFFamily(extension ext: String, typeIdentifier: String?) -> Bool {
        ["heic", "heif"].contains(ext) || (typeIdentifier.map { $0 == "public.heic" || $0 == "public.heif" } ?? false)
    }

    /// Note convenue des items Exif et XMP d'un HEIC pris en charge. Nil si le conteneur n'est pas de cette famille :
    /// la lecture ImageIO reste alors celle du fichier. Un conteneur compris dont la note ne se lit pas est illisible,
    /// plutôt qu'une valeur choisie par ImageIO.
    static func agreedHEICRating(at url: URL, ext: String, typeIdentifier: String?) -> ExternalRatingToken? {
        guard isHEIFFamily(extension: ext, typeIdentifier: typeIdentifier) else { return nil }
        guard let data = try? Data(contentsOf: url), data.count <= HEICContainer.maxBytes else { return nil }
        do { return try HEICNoteWriter.readAgreed(data) }
        catch { return (try? HEICContainer.parse(data)) == nil ? nil : .unreadable }
    }

    public func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
        let ext = fileExtension.lowercased()
        // GIF et WebP : le XMP intégré n'est pas lu (décision conservée) ; leurs sidecars le sont.
        if ext == "gif" || ext == "webp" {
            return (ImageKeywordResult(status: .unsupported, rating: .unsupported), PeopleExtraction())
        }
        guard ImageDecoder.isReadable(url),
              let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return (ImageKeywordResult(status: .unreadable, rating: .unreadable), PeopleExtraction()) }
        let typeIdentifier = CGImageSourceGetType(source) as String?
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else {
            let rating = Self.agreedHEICRating(at: url, ext: ext, typeIdentifier: typeIdentifier) ?? .absent
            return (ImageKeywordResult(status: .read, rating: rating), PeopleExtraction())
        }
        let extracted = Self.extract(from: metadata, container: .image, mapIPTC: true)
        var rating = RatingMetadata.token(in: metadata)
        if let agreed = Self.agreedHEICRating(at: url, ext: ext, typeIdentifier: typeIdentifier) { rating = agreed }
        let result = ImageKeywordResult(
            status: .read, keywords: extracted.keywords, hasXMP: extracted.hasXMP, hasIPTC: extracted.hasIPTC,
            rating: rating
        )
        // Une seule voie pour les personnes d'une image : le paquet re-sérialisé par ImageIO, lu par le même
        // extracteur que celui des sidecars (`research.md`, 3.3). Un paquet que l'extracteur refuse ne conclut pas
        // « aucune personne » : la lecture est déclarée potentiellement incomplète.
        let reliable = !Self.isHEIFFamily(extension: ext, typeIdentifier: typeIdentifier)
        let people: PeopleExtraction
        if let packet = CGImageMetadataCreateXMPData(metadata, nil) as Data?,
           let extraction = PeopleXMPExtractor.extract(from: packet, container: .image, mwgNamesReliable: reliable) {
            people = extraction
        } else {
            people = PeopleExtraction(regionsNotInterpreted: true)
        }
        return (result, people)
    }

    // MARK: - Sidecar

    public func readSidecar(at url: URL) -> SidecarKeywordResult {
        readSidecarWithPeople(at: url).keywords
    }

    /// Le fichier est lu **une** fois : ses octets, validés en entier, servent aux mots-clés (ImageIO) et aux
    /// personnes (extracteur pur).
    public func readSidecarWithPeople(at url: URL) -> (keywords: SidecarKeywordResult, people: PeopleExtraction?) {
        let data: Data
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0 else { return (.unreadable("fichier vide"), nil) }
            guard size <= Self.maxSidecarBytes else { return (.unreadable("fichier trop volumineux"), nil) }
            data = try Data(contentsOf: url)
        } catch {
            return (.unreadable("lecture impossible"), nil)
        }
        guard !data.isEmpty else { return (.unreadable("fichier vide"), nil) }
        // ImageIO tire un résultat partiel d'un sidecar tronqué (`research.md`,
        // section 1) : le XML doit d'abord être bien formé EN ENTIER.
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else { return (.unreadable("XML mal formé ou tronqué"), nil) }
        guard let metadata = CGImageMetadataCreateFromXMPData(data as CFData) else {
            return (.unreadable("métadonnées XMP illisibles"), nil)
        }
        let keywords = Self.extract(from: metadata, container: .sidecar, mapIPTC: false).keywords
        // Un paquet que l'extracteur refuse (trop profond) ne conclut pas « aucune personne ».
        let people = PeopleXMPExtractor.extract(from: data, container: .sidecar)
            ?? PeopleExtraction(regionsNotInterpreted: true)
        return (.ok(keywords), people)
    }

    public func readSidecarRating(at url: URL) -> ExternalRatingToken? {
        guard let data = try? Data(contentsOf: url), !data.isEmpty, data.count <= Self.maxSidecarBytes,
              let metadata = CGImageMetadataCreateFromXMPData(data as CFData) else { return .unreadable }
        return RatingMetadata.token(in: metadata)
    }

    // MARK: - Extraction

    private static let namespaces: [String: KeywordField] = [
        "http://purl.org/dc/elements/1.1/|subject": .dcSubject,
        "http://ns.adobe.com/lightroom/1.0/|hierarchicalSubject": .hierarchicalSubject,
        "http://www.digikam.org/ns/1.0/|TagsList": .digiKamTagsList,
        "\(espaceMicrosoftPhoto)|LastKeywordXMP": .microsoftLastKeyword,
        "\(espaceMicrosoftPhoto)/|LastKeywordXMP": .microsoftLastKeyword,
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
