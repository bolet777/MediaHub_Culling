import Foundation

// Slice 024 : filtres combinables. Types purs (aucun accès base ni fichier). Les catégories
// se combinent par ET ; dans une catégorie à plusieurs valeurs (décisions, formats), les
// valeurs se combinent par OU (`specs/024-combinable-filters/spec.md`).

/// Un des quatre états de décision d'un filtre. « Sans décision » n'est pas une valeur du
/// catalogue (absence de ligne) : le filtre le nomme, lui.
public enum DecisionChoice: String, CaseIterable, Sendable, Hashable {
    case keep
    case maybe
    case reject
    case undecided = "none"

    public init(_ decision: PhotoDecision?) {
        switch decision {
        case .keep: self = .keep
        case .maybe: self = .maybe
        case .reject: self = .reject
        case nil: self = .undecided
        }
    }

    public var title: String {
        switch self {
        case .keep: return "Conserver"
        case .maybe: return "À revoir"
        case .reject: return "Rejeter"
        case .undecided: return "Sans décision"
        }
    }
}

/// Famille de format de fichier, déduite de l'extension (`jpg` et `jpeg` sont un seul format).
public enum FileFormat: String, CaseIterable, Sendable, Hashable {
    case jpeg
    case heic
    case png
    case tiff
    case gif
    case webp
    case dng

    public init?(extension ext: String) {
        switch ext.lowercased() {
        case "jpg", "jpeg": self = .jpeg
        case "heic", "heif": self = .heic
        case "png": self = .png
        case "tif", "tiff": self = .tiff
        case "gif": self = .gif
        case "webp": self = .webp
        case "dng": self = .dng
        default: return nil
        }
    }

    public var title: String {
        switch self {
        case .jpeg: return "JPEG"
        case .heic: return "HEIC"
        case .png: return "PNG"
        case .tiff: return "TIFF"
        case .gif: return "GIF"
        case .webp: return "WebP"
        case .dng: return "DNG"
        }
    }
}

/// Les critères combinables de la barre de filtres, et la règle d'une collection intelligente.
///
/// - **Décisions** : une ou plusieurs valeurs, OU entre elles.
/// - **Étoiles** : un choix du filtre déjà livré (`NoteFilterChoice`), évalué sur la note **affichée**.
/// - **Mot-clé** : un chemin, descendants compris (comme le filtre par mot-clé).
/// - **Nom** : le texte est contenu dans le nom du fichier (avec son extension), casse ignorée.
/// - **Format** : un ou plusieurs formats, OU entre eux.
public struct FilterCriteria: Equatable, Sendable {
    public var decisions: Set<DecisionChoice>
    public var stars: NoteFilterChoice?
    public var keyword: [String]?
    public var name: String
    public var formats: Set<FileFormat>

    /// Longueur maximale du texte du nom, en caractères Unicode.
    public static let maxNameLength = 200

    public init(
        decisions: Set<DecisionChoice> = [], stars: NoteFilterChoice? = nil, keyword: [String]? = nil,
        name: String = "", formats: Set<FileFormat> = []
    ) {
        self.decisions = decisions
        self.stars = stars
        self.keyword = keyword
        self.name = name
        self.formats = formats
    }

    public var isEmpty: Bool {
        decisions.isEmpty && stars == nil && keyword == nil && name.isEmpty && formats.isEmpty
    }

    /// Clé du mot-clé (celle du filtre par mot-clé), `nil` sans mot-clé.
    public var keywordPathKey: String? {
        keyword.map { KeywordNormalization.key(of: $0) }
    }

    /// Critères enregistrables : au moins un, un mot-clé utilisable, un nom normalisé.
    public var isSavable: Bool {
        guard !isEmpty else { return false }
        if let keyword, !CollectionRule.isUsable(keyword) { return false }
        return name == Self.normalizedName(name)
    }

    /// Seul le mot-clé est posé : la règle est exactement celle de la version 1.
    public var isKeywordOnly: Bool {
        keyword != nil && decisions.isEmpty && stars == nil && name.isEmpty && formats.isEmpty
    }

    /// Texte de recherche normalisé : espaces de bord retirés, forme NFC, au plus `maxNameLength`
    /// caractères Unicode. Casse conservée (l'affichage la montre) ; la comparaison l'ignore.
    public static func normalizedName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard trimmed.unicodeScalars.count > maxNameLength else { return trimmed }
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: trimmed.unicodeScalars.prefix(maxNameLength))
        return String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// La photo satisfait **tous** les critères posés. `note` n'est appelée que si les étoiles sont filtrées.
    public func matches(
        photo: Photo, decision: PhotoDecision?, hasKeyword: Bool, note: () -> DisplayedNote
    ) -> Bool {
        if !decisions.isEmpty, !decisions.contains(DecisionChoice(decision)) { return false }
        if let stars, !stars.matches(note()) { return false }
        if keyword != nil, !hasKeyword { return false }
        if !name.isEmpty, !Self.fileName(of: photo).lowercased().contains(name.lowercased()) { return false }
        if !formats.isEmpty {
            guard let format = FileFormat(extension: photo.fileExtension), formats.contains(format) else { return false }
        }
        return true
    }

    private static func fileName(of photo: Photo) -> Substring {
        let path = photo.relativePath
        guard let slash = path.lastIndex(of: "/") else { return Substring(path) }
        return path[path.index(after: slash)...]
    }

    // MARK: - Texte

    /// « Décisions : Conserver, À revoir · Étoiles : Au moins 4 étoiles · Mot-clé : Lieux › Architecture ·
    /// Nom : « tour » · Format : HEIC, JPEG ». Ordre fixe ; seulement les critères posés.
    public var summary: String {
        var parts: [String] = []
        if !decisions.isEmpty {
            parts.append("Décisions : " + DecisionChoice.allCases.filter(decisions.contains).map(\.title).joined(separator: ", "))
        }
        if let stars { parts.append("Étoiles : " + Self.starsTitle(stars)) }
        if let keyword { parts.append("Mot-clé : " + keyword.joined(separator: " › ")) }
        if !name.isEmpty { parts.append("Nom : « \(name) »") }
        if !formats.isEmpty {
            parts.append("Format : " + FileFormat.allCases.filter(formats.contains).map(\.title).joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }

    public static func starsTitle(_ choice: NoteFilterChoice) -> String {
        switch choice {
        case .unrated: return "Sans note"
        case let .atLeast(stars): return stars == 1 ? "Au moins 1 étoile" : "Au moins \(stars) étoiles"
        case .review: return "À vérifier"
        }
    }
}

/// Ce qu'il faut savoir d'une bibliothèque pour évaluer des critères en mémoire : les photos et les
/// quatre sources de la note affichée et de la décision. Partagé par l'interface et par le catalogue
/// (nombre d'une collection), pour qu'ils ne divergent jamais.
public struct FilterContext: Sendable {
    public var photos: [Photo]
    public var decisions: [Int64: PhotoDecision]
    public var ratings: [Int64: PhotoRating]
    public var ratingClears: [Int64: String]
    public var fileRatings: [Int64: FileRatingRead]

    public init(
        photos: [Photo], decisions: [Int64: PhotoDecision], ratings: [Int64: PhotoRating],
        ratingClears: [Int64: String], fileRatings: [Int64: FileRatingRead]
    ) {
        self.photos = photos
        self.decisions = decisions
        self.ratings = ratings
        self.ratingClears = ratingClears
        self.fileRatings = fileRatings
    }

    public func displayedNote(for photoID: Int64) -> DisplayedNote {
        let external = fileRatings[photoID].map(ExternalRatingRules.external(from:)) ?? .none
        return ExternalRatingRules.display(
            stars: ratings[photoID], clearIdentity: ratingClears[photoID], external: external
        )
    }

    /// Photos qui satisfont les critères, dans l'ordre de `photos`. `keywordIDs` : photos du mot-clé
    /// (ignoré sans critère de mot-clé).
    public func matching(_ criteria: FilterCriteria, keywordIDs: Set<Int64>) -> [Photo] {
        photos.filter { photo in
            criteria.matches(
                photo: photo, decision: decisions[photo.id], hasKeyword: keywordIDs.contains(photo.id),
                note: { displayedNote(for: photo.id) }
            )
        }
    }
}
