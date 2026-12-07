import Foundation

// États de lecture des mots-clés d'une photo et ce que la lecture rapporte
// (`specs/003-photo-keywords/contracts/lecture-mots-cles.md`, sections 3, 7 et 8).

/// Ce que ImageIO a pu faire des métadonnées intégrées à l'image.
public enum ImageMetadataStatus: String, Sendable, Equatable {
    /// Image ouverte, métadonnées lues (avec ou sans mot-clé).
    case read
    /// GIF ou WebP : les mots-clés intégrés ne sont pas lus (décision de la slice).
    case unsupported
    /// L'image ne s'ouvre pas.
    case unreadable
}

public enum SidecarNaming: String, Sendable, Equatable {
    /// `nom.ext.xmp`, rattaché à la photo exacte.
    case full
    /// `nom.xmp`, rattaché à la seule photo du dossier de ce nom de base.
    case basename
}

public enum SidecarState: String, Sendable, Equatable {
    case ok
    case unreadable
    case ambiguous
    case superseded
}

/// Rôle d'un sidecar candidat, avant sa lecture.
public enum SidecarRole: String, Sendable, Equatable {
    /// Rattaché et retenu : il sera lu (`ok` ou `unreadable` ensuite).
    case retained
    /// `nom.xmp` alors que plusieurs photos du dossier portent ce nom de base.
    case ambiguous
    /// Un autre sidecar de la même photo est plus récent.
    case superseded
}

/// Un sidecar rattaché à une photo tel que la découverte l'a vu.
public struct SidecarObservation: Sendable, Equatable {
    public var relativePath: String
    public var naming: SidecarNaming
    public var size: Int64
    public var mtime: Double
    public var role: SidecarRole

    public init(relativePath: String, naming: SidecarNaming, size: Int64, mtime: Double, role: SidecarRole) {
        self.relativePath = relativePath
        self.naming = naming
        self.size = size
        self.mtime = mtime
        self.role = role
    }

    public var fileName: String { (relativePath as NSString).lastPathComponent }
}

/// Un sidecar rattaché, après lecture (`src_sidecar`).
public struct SidecarRecord: Sendable, Equatable {
    public var relativePath: String
    public var naming: SidecarNaming
    public var size: Int64
    public var mtime: Double
    public var state: SidecarState

    public init(relativePath: String, naming: SidecarNaming, size: Int64, mtime: Double, state: SidecarState) {
        self.relativePath = relativePath
        self.naming = naming
        self.size = size
        self.mtime = mtime
        self.state = state
    }

    public var fileName: String { (relativePath as NSString).lastPathComponent }
}

/// Résultat de la lecture d'une photo, prêt à être rangé en une transaction.
public struct PhotoKeywordRead: Sendable, Equatable {
    /// Taille et date de l'image **relevées avant la lecture**.
    public var imageSize: Int64
    public var imageMTime: Double
    public var imageStatus: ImageMetadataStatus
    public var sidecars: [SidecarRecord]
    /// Valeurs de l'image (si `read`) et du sidecar retenu `ok`, et de rien d'autre.
    public var keywords: [RawKeyword]
    /// L'image porte un XMP et un bloc IPTC, et les mots-clés IPTC ne sont pas lus :
    /// la lecture est **potentiellement incomplète**. Sans effet pour une image non lue.
    public var iptcNotRead: Bool
    /// Noms de personnes lus (slice 006). `nil` : l'appelant ne lit pas les personnes ; rien n'est alors
    /// rangé pour elles et la photo reste « à lire » pour ses personnes.
    public var people: PeopleExtraction?
    /// Note lue dans l'image et le sidecar retenu. `nil` : cette lecture ne porte pas de note
    /// (un ancien appelant). Elle n'efface pas une note de fichier déjà rangée.
    public var fileRating: FileRatingRead?
    /// Instant où la lecture de cette photo a **commencé** (avant l'ouverture du
    /// moindre fichier). Sert à refuser l'écriture d'une lecture plus ancienne que
    /// celle que le catalogue contient déjà (`Catalog.writeKeywordRead`).
    public var readAt: Date

    public init(
        imageSize: Int64, imageMTime: Double, imageStatus: ImageMetadataStatus,
        sidecars: [SidecarRecord], keywords: [RawKeyword], iptcNotRead: Bool = false,
        people: PeopleExtraction? = nil, fileRating: FileRatingRead? = nil, readAt: Date = Date()
    ) {
        self.iptcNotRead = iptcNotRead
        self.people = people
        self.fileRating = fileRating
        self.imageSize = imageSize
        self.imageMTime = imageMTime
        self.imageStatus = imageStatus
        self.sidecars = sidecars
        self.keywords = keywords
        self.readAt = readAt
    }
}

// MARK: - Ce que la personne lit

/// Un mot-clé de la photo, avec sa provenance.
public struct PhotoKeyword: Sendable, Equatable, Identifiable {
    public var pathKey: String
    public var components: [String]
    public var sources: KeywordSources
    /// Association choisie dans Culling. Une pastille reste unique.
    public var addedInCulling: Bool
    /// État d'écriture de cette association. Absent pour un mot-clé seulement lu.
    public var writeRelation: SuiviRelation?

    public var id: String { pathKey }
    /// « Lieux › Architecture ».
    public var displayText: String { components.joined(separator: " › ") }

    public init(
        pathKey: String, components: [String], sources: KeywordSources,
        addedInCulling: Bool = false, writeRelation: SuiviRelation? = nil
    ) {
        self.pathKey = pathKey
        self.components = components
        self.sources = sources
        self.addedInCulling = addedInCulling
        self.writeRelation = writeRelation
    }
}

/// Fait à montrer à côté des mots-clés : jamais une perte silencieuse.
public enum KeywordNotice: Sendable, Equatable {
    /// Sidecar rattaché mal formé, tronqué, vide ou illisible : aucun de ses mots-clés n'est retenu.
    case sidecarUnreadable(String)
    /// `nom.xmp` non rattaché : plusieurs photos du dossier portent ce nom.
    case sidecarAmbiguous(String)
    /// Un autre sidecar, plus récent, est retenu.
    case sidecarSuperseded(String)
    /// L'image n'a pas pu être lue : ses mots-clés éventuels ne sont pas affichés.
    case imageUnreadable
    /// GIF ou WebP : mots-clés intégrés non lus.
    case imageFormatUnsupported
    /// L'image porte un XMP et un bloc IPTC ; les mots-clés IPTC ne sont pas lus.
    /// Ce n'est **pas** une provenance : les mots-clés effectivement lus gardent la leur.
    case iptcNotRead
}

/// État de lecture d'une photo (FR-009). `unread` et `noKeyword` ne se confondent jamais.
public enum KeywordReadingState: Sendable, Equatable {
    /// Pas encore lue : lecture à venir ou en cours.
    case pending
    case withKeywords
    /// Lue, sans aucun mot-clé : « Aucun mot-clé ».
    case noKeyword
    /// Non lue : image illisible, format non pris en charge, ou sidecar illisible.
    case unread
}

public struct PhotoKeywordInfo: Sendable, Equatable {
    public var state: KeywordReadingState
    /// Mots-clés lus (sans les ancêtres), triés, casse ignorée.
    public var keywords: [PhotoKeyword]
    public var notices: [KeywordNotice]
    public var anomalies: Int

    /// La lecture de cette photo est potentiellement incomplète (IPTC non lu).
    /// Une photo sans mot-clé lu n'est alors pas « sans mot-clé » sans réserve.
    public var isPotentiallyIncomplete: Bool { notices.contains(.iptcNotRead) }

    public static let pending = PhotoKeywordInfo(state: .pending, keywords: [], notices: [], anomalies: 0)

    public init(state: KeywordReadingState, keywords: [PhotoKeyword], notices: [KeywordNotice], anomalies: Int) {
        self.state = state
        self.keywords = keywords
        self.notices = notices
        self.anomalies = anomalies
    }

    /// Décide l'état d'après ce qui a été lu (`contracts/lecture-mots-cles.md`,
    /// section 8). Aucune lecture, aucune base : fonction pure.
    public static func resolve(
        imageStatus: ImageMetadataStatus,
        sidecars: [SidecarRecord],
        keywords: [PhotoKeyword],
        anomalies: Int,
        iptcNotRead: Bool = false
    ) -> PhotoKeywordInfo {
        var notices: [KeywordNotice] = []
        for sidecar in sidecars.sorted(by: { $0.relativePath < $1.relativePath }) {
            switch sidecar.state {
            case .ok: break
            case .unreadable: notices.append(.sidecarUnreadable(sidecar.fileName))
            case .ambiguous: notices.append(.sidecarAmbiguous(sidecar.fileName))
            case .superseded: notices.append(.sidecarSuperseded(sidecar.fileName))
            }
        }
        switch imageStatus {
        case .read: break
        case .unsupported: notices.append(.imageFormatUnsupported)
        case .unreadable: notices.append(.imageUnreadable)
        }
        if iptcNotRead, imageStatus == .read { notices.append(.iptcNotRead) }
        let sorted = keywords.sorted {
            let lhs = $0.components.map { $0.lowercased() }, rhs = $1.components.map { $0.lowercased() }
            return lhs.lexicographicallyPrecedes(rhs) || (lhs == rhs && $0.pathKey < $1.pathKey)
        }
        let state: KeywordReadingState
        if !sorted.isEmpty {
            state = .withKeywords
        } else if imageStatus == .read && !sidecars.contains(where: { $0.state == .unreadable }) {
            state = .noKeyword
        } else {
            state = .unread
        }
        return PhotoKeywordInfo(state: state, keywords: sorted, notices: notices, anomalies: anomalies)
    }
}

/// Un mot-clé de la liste de la bibliothèque (orthographe la plus fréquente).
public struct LibraryKeyword: Sendable, Equatable, Identifiable {
    public var pathKey: String
    public var components: [String]
    /// Nombre de photos qui le portent, descendants compris.
    public var photoCount: Int

    public var id: String { pathKey }
    public var depth: Int { components.count }
    public var displayText: String { components.joined(separator: " › ") }

    public init(pathKey: String, components: [String], photoCount: Int) {
        self.pathKey = pathKey
        self.components = components
        self.photoCount = photoCount
    }
}

/// Limites de lecture connues dans une bibliothèque. Aujourd'hui une seule : des
/// images avec XMP **et** IPTC dont les mots-clés IPTC ne sont pas lus.
public struct KeywordReadLimits: Sendable, Equatable {
    /// Photos lues dont l'IPTC n'est pas lu (XMP et IPTC présents).
    public var photosWithIPTCNotRead: Int

    public init(photosWithIPTCNotRead: Int = 0) {
        self.photosWithIPTCNotRead = photosWithIPTCNotRead
    }

    public static let none = KeywordReadLimits()

    /// Vrai quand un résultat de recherche par mot-clé peut omettre des photos.
    public var isPotentiallyIncomplete: Bool { photosWithIPTCNotRead > 0 }
}

/// Recherche dans la liste des mots-clés (`contracts/filtre-mots-cles.md`,
/// section 2). Pure : elle ne touche ni au catalogue ni à la grille.
public enum KeywordListSearch {
    /// Les chemins dont **un composant** contient le texte. Casse et variantes
    /// Unicode (NFC) ignorées, **accents conservés** : « ete » ne trouve pas
    /// « Été ». Un texte vide ou fait d'espaces rend toute la liste. L'ordre de
    /// la liste est conservé.
    public static func filter(_ keywords: [LibraryKeyword], by query: String) -> [LibraryKeyword] {
        let needle = KeywordNormalization.comparisonForm(query)
        guard !needle.isEmpty else { return keywords }
        return keywords.filter { keyword in
            keyword.pathKey
                .components(separatedBy: KeywordNormalization.componentSeparator)
                .contains { $0.contains(needle) }
        }
    }

    /// Vrai quand la recherche est active (texte non vide une fois nettoyé).
    public static func isSearching(_ query: String) -> Bool {
        !KeywordNormalization.comparisonForm(query).isEmpty
    }
}
