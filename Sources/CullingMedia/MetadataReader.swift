import CullingCore
import Foundation
import ImageIO

/// Lit les mots-clés d'une image. **Lecture seule** : rien n'est créé, modifié ni supprimé
/// (`contracts/lecture-mots-cles.md`). Slice 074 : aucun `.xmp` n'est lu.
public protocol KeywordMetadataReading: Sendable {
    func readImage(at url: URL, fileExtension: String) -> ImageKeywordResult
    /// Mots-clés **et** personnes d'une image en **une** ouverture du fichier (slice 006). Les doubles qui ne lisent
    /// pas les personnes gardent l'implémentation par défaut : `people == nil`, la photo reste « à lire » pour elles.
    func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?)
}

extension KeywordMetadataReading {
    public func readImageWithPeople(at url: URL, fileExtension: String) -> (keywords: ImageKeywordResult, people: PeopleExtraction?) {
        (readImage(at: url, fileExtension: fileExtension), nil)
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
    /// Jour de prise de vue lu dans l'EXIF de la même ouverture (slice 080). `nil` : ce résultat ne l'a pas évalué.
    public var capture: CaptureRead?
    /// Position GPS lue dans les mêmes propriétés (slice 085). `nil` : ce résultat ne l'a pas évaluée.
    public var location: LocationRead?

    /// Vrai quand l'image porte un XMP **et** un bloc IPTC : ImageIO ne rend alors
    /// que le XMP, et d'éventuels mots-clés propres à l'IPTC ne sont pas lus
    /// (décision du 2026-12-01 : avertir, ne pas lire l'IPTC en binaire ; lecture
    /// complète différée, `research.md`, 1 ter). Volontairement prudent : on ne
    /// sait pas si le bloc IPTC porte d'autres mots-clés, d'où « potentiellement ».
    /// Jamais vrai pour une image non lue ou d'un format non pris en charge.
    public var iptcPossiblyUnread: Bool { status == .read && hasXMP && hasIPTC }

    public init(
        status: ImageMetadataStatus, keywords: [RawKeyword] = [], hasXMP: Bool = false, hasIPTC: Bool = false,
        rating: ExternalRatingToken? = nil, capture: CaptureRead? = nil, location: LocationRead? = nil
    ) {
        self.capture = capture
        self.location = location
        self.status = status
        self.keywords = keywords
        self.hasXMP = hasXMP
        self.hasIPTC = hasIPTC
        self.rating = rating
    }
}

public struct MetadataReader: KeywordMetadataReading {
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
        // GIF et WebP : le XMP intégré n'est pas lu (décision conservée) ; un `.xmp` voisin non plus (074).
        // Leur date EXIF et leur position, elles, sont lues (slices 080 Q-A, 085) : une ouverture limitée aux propriétés.
        if ext == "gif" || ext == "webp" {
            let facts = Self.openSource(url).map(Self.propertyFacts(in:))
            return (ImageKeywordResult(
                status: .unsupported, rating: .unsupported,
                capture: facts?.capture ?? .unreadable, location: facts?.location ?? .unreadable
            ), PeopleExtraction())
        }
        guard ImageDecoder.isReadable(url), let source = Self.openSource(url) else {
            return (ImageKeywordResult(
                status: .unreadable, rating: .unreadable, capture: .unreadable, location: .unreadable
            ), PeopleExtraction())
        }
        let typeIdentifier = CGImageSourceGetType(source) as String?
        let (capture, location) = Self.propertyFacts(in: source)
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) else {
            let rating = Self.agreedHEICRating(at: url, ext: ext, typeIdentifier: typeIdentifier) ?? .absent
            return (ImageKeywordResult(status: .read, rating: rating, capture: capture, location: location), PeopleExtraction())
        }
        let extracted = Self.extract(from: metadata, mapIPTC: true)
        var rating = RatingMetadata.token(in: metadata)
        if let agreed = Self.agreedHEICRating(at: url, ext: ext, typeIdentifier: typeIdentifier) { rating = agreed }
        let result = ImageKeywordResult(
            status: .read, keywords: extracted.keywords, hasXMP: extracted.hasXMP, hasIPTC: extracted.hasIPTC,
            rating: rating, capture: capture, location: location
        )
        // Une seule voie pour les personnes d'une image : le paquet re-sérialisé par ImageIO, lu par
        // l'extracteur de paquets XMP (`research.md`, 3.3). Un paquet que l'extracteur refuse ne conclut pas
        // « aucune personne » : la lecture est déclarée potentiellement incomplète.
        let reliable = !Self.isHEIFFamily(extension: ext, typeIdentifier: typeIdentifier)
        let people: PeopleExtraction
        if let packet = CGImageMetadataCreateXMPData(metadata, nil) as Data?,
           let extraction = PeopleXMPExtractor.extract(from: packet, mwgNamesReliable: reliable) {
            people = extraction
        } else {
            people = PeopleExtraction(regionsNotInterpreted: true)
        }
        return (result, people)
    }

    private static func openSource(_ url: URL) -> CGImageSource? {
        CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
    }

    /// Date (080) et position (085) d'**un** appel aux propriétés de l'image : aucune ouverture de plus.
    static func propertyFacts(in source: CGImageSource) -> (capture: CaptureRead, location: LocationRead) {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        return (capture(in: properties), GPSMetadata.verdict(in: properties).read)
    }

    /// Jour de prise de vue de l'EXIF rendu par ImageIO (slice 080). Ni `TIFF DateTime`, ni XMP, ni date du fichier.
    static func capture(in properties: [CFString: Any]?) -> CaptureRead {
        let exif = properties?[kCGImagePropertyExifDictionary] as? [CFString: Any]
        return CaptureDayParser.read(
            original: exif?[kCGImagePropertyExifDateTimeOriginal] as? String,
            digitized: exif?[kCGImagePropertyExifDateTimeDigitized] as? String
        )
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
        from metadata: CGImageMetadata, mapIPTC: Bool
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
                keywords.append(RawKeyword(field: effective, ord: ord, value: value))
            }
        }
        // Ordre stable, indépendant de celui de l'énumération d'ImageIO.
        keywords.sort {
            ($0.field.rawValue, $0.ord) < ($1.field.rawValue, $1.ord)
        }
        return (keywords, hasXMP, hasIPTC)
    }
}
