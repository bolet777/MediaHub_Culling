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

    /// Clé catalogue `DecisionChoice.<cas>.title` (traduction dans l’application).
    public var localizationKey: String {
        switch self {
        case .keep: return "DecisionChoice.keep.title"
        case .maybe: return "DecisionChoice.maybe.title"
        case .reject: return "DecisionChoice.reject.title"
        case .undecided: return "DecisionChoice.undecided.title"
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
/// - **Date** (slice 081) : jour de prise de vue dans un intervalle, bornes incluses ; une photo sans jour n'y est jamais.
/// - **Lieu** (slice 087) : position à un rayon au plus d'un centre ; une photo sans position n'y est jamais. Critère de
///   la barre seulement : aucune règle de collection ne l'écrit (`isSavable` faux).
public struct FilterCriteria: Equatable, Sendable {
    public var decisions: Set<DecisionChoice>
    public var stars: NoteFilterChoice?
    public var keyword: [String]?
    public var name: String
    public var formats: Set<FileFormat>
    public var captureDays: CaptureDayRange?
    public var nearby: NearbyArea?

    /// Longueur maximale du texte du nom, en caractères Unicode.
    public static let maxNameLength = 200

    public init(
        decisions: Set<DecisionChoice> = [], stars: NoteFilterChoice? = nil, keyword: [String]? = nil,
        name: String = "", formats: Set<FileFormat> = [], captureDays: CaptureDayRange? = nil,
        nearby: NearbyArea? = nil
    ) {
        self.decisions = decisions
        self.stars = stars
        self.keyword = keyword
        self.name = name
        self.formats = formats
        self.captureDays = captureDays
        self.nearby = nearby
    }

    public var isEmpty: Bool {
        decisions.isEmpty && stars == nil && keyword == nil && name.isEmpty && formats.isEmpty && captureDays == nil
            && nearby == nil
    }

    /// Clé du mot-clé (celle du filtre par mot-clé), `nil` sans mot-clé.
    public var keywordPathKey: String? {
        keyword.map { KeywordNormalization.key(of: $0) }
    }

    /// Critères enregistrables : au moins un, un mot-clé utilisable, un nom normalisé, pas de lieu (slice 087).
    public var isSavable: Bool {
        guard !isEmpty, nearby == nil else { return false }
        if let keyword, !CollectionRule.isUsable(keyword) { return false }
        return name == Self.normalizedName(name)
    }

    /// Seul le mot-clé est posé : la règle est exactement celle de la version 1.
    public var isKeywordOnly: Bool {
        keyword != nil && decisions.isEmpty && stars == nil && name.isEmpty && formats.isEmpty && captureDays == nil
            && nearby == nil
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

    /// La photo satisfait **tous** les critères posés. `note` n'est appelée que si les étoiles sont filtrées,
    /// `captureDate` que si une date l'est, `position` que si un lieu l'est (slice 087). Slice 083 : un mois de dossier
    /// n'entre que s'il est couvert en entier.
    public func matches(
        photo: Photo, decision: PhotoDecision?, hasKeyword: Bool, note: () -> DisplayedNote,
        captureDate: () -> PhotoCaptureDate?, position: () -> GPSPosition? = { nil }
    ) -> Bool {
        if !decisions.isEmpty, !decisions.contains(DecisionChoice(decision)) { return false }
        if let stars, !stars.matches(note()) { return false }
        if keyword != nil, !hasKeyword { return false }
        if !name.isEmpty, !Self.fileName(of: photo).lowercased().contains(name.lowercased()) { return false }
        if !formats.isEmpty {
            guard let format = FileFormat(extension: photo.fileExtension), formats.contains(format) else { return false }
        }
        if let captureDays {
            guard let date = captureDate(), captureDays.admits(date) else { return false }
        }
        if let nearby {
            guard let position = position(), nearby.admits(position) else { return false }
        }
        return true
    }

    private static func fileName(of photo: Photo) -> Substring {
        let path = photo.relativePath
        guard let slash = path.lastIndex(of: "/") else { return Substring(path) }
        return path[path.index(after: slash)...]
    }

    /// Clé du libellé d’étoiles (`FilterCriteria.starsTitle.*`) ou `nil` sans filtre d’étoiles.
    public var starsLocalizationKey: String? {
        stars.map { Self.starsLocalizationKey($0) }
    }

    public static func starsLocalizationKey(_ choice: NoteFilterChoice) -> String {
        switch choice {
        case .unrated: return "FilterCriteria.starsTitle.unrated"
        case let .atLeast(stars):
            return stars == 1 ? "FilterCriteria.starsTitle.atLeastOne" : "FilterCriteria.starsTitle.atLeastMany"
        case .review: return "FilterCriteria.starsTitle.review"
        }
    }
}

/// Ce qu'il faut savoir d'une bibliothèque pour évaluer des critères en mémoire : les photos et les
/// quatre sources de la note affichée et de la décision, et les jours de prise de vue (slice 081, lus
/// seulement si une règle porte une date). Partagé par l'interface et par le catalogue (nombre d'une
/// collection), pour qu'ils ne divergent jamais.
public struct FilterContext: Sendable {
    public var photos: [Photo]
    public var decisions: [Int64: PhotoDecision]
    public var ratings: [Int64: PhotoRating]
    public var ratingClears: [Int64: String]
    public var fileRatings: [Int64: FileRatingRead]
    /// Jours EXIF et mois de dossier (slice 083).
    public var captureDays: CaptureDaySnapshot

    public init(
        photos: [Photo], decisions: [Int64: PhotoDecision], ratings: [Int64: PhotoRating],
        ratingClears: [Int64: String], fileRatings: [Int64: FileRatingRead],
        captureDays: CaptureDaySnapshot = CaptureDaySnapshot()
    ) {
        self.photos = photos
        self.decisions = decisions
        self.ratings = ratings
        self.ratingClears = ratingClears
        self.fileRatings = fileRatings
        self.captureDays = captureDays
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
                note: { displayedNote(for: photo.id) }, captureDate: { captureDays.date(of: photo.id) }
            )
        }
    }
}
