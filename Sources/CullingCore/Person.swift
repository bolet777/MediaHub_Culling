import Foundation

// Slice 006 : personnes issues des métadonnées (`specs/006-people-from-metadata/`).
// Types purs : aucune base, aucun fichier, aucun ImageIO. Une « personne » est **un nom inscrit dans les
// fichiers**, jamais une identité : la forme de comparaison réunit des noms identiques, rien de plus.

public enum PersonSchema: String, Sendable, Equatable, CaseIterable {
    /// Régions du Metadata Working Group (`mwg-rs:Regions`).
    case mwg
    /// Régions Microsoft Photo (`MP:RegionInfo`).
    case mp
    /// IPTC Extension `PersonInImage` : des noms à plat, sans zone.
    case iptc
}

/// Repère de `x`, `y` d'une zone : centre (MWG) ou coin supérieur gauche (Microsoft).
public enum PersonAnchor: Sendable, Equatable {
    case center
    case corner
}

/// Zone telle que lue, **gardée en mémoire le temps de la lire** : elle ne sert qu'à décider `valid` ou
/// `invalid`. Aucune géométrie n'est rangée dans le catalogue (aucun usage dans cette slice).
public struct RawRegion: Sendable, Equatable {
    public var anchor: PersonAnchor
    /// `nil` : valeur absente ou non numérique.
    public var x: Double?
    public var y: Double?
    public var w: Double?
    public var h: Double?

    public init(anchor: PersonAnchor, x: Double?, y: Double?, w: Double?, h: Double?) {
        self.anchor = anchor
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }
}

/// Un nom lu dans un paquet XMP, avant nettoyage.
public struct RawPerson: Sendable, Equatable {
    public var container: KeywordContainer
    public var schema: PersonSchema
    /// Rang de l'entrée dans ce schéma, dans l'ordre du paquet.
    public var ord: Int
    /// Valeur brute ; vide quand la zone de visage n'a pas de nom.
    public var value: String
    /// Vrai pour une zone de visage (MWG `Face`, entrée Microsoft) : une valeur vide est alors un « visage sans nom ».
    public var isRegion: Bool
    public var region: RawRegion?

    public init(
        container: KeywordContainer, schema: PersonSchema, ord: Int, value: String, isRegion: Bool, region: RawRegion? = nil
    ) {
        self.container = container
        self.schema = schema
        self.ord = ord
        self.value = value
        self.isRegion = isRegion
        self.region = region
    }
}

/// Ce que la lecture d'un ou plusieurs paquets a rapporté pour les personnes d'une photo.
public struct PeopleExtraction: Sendable, Equatable {
    public var people: [RawPerson]
    /// L'élément des régions (MWG ou Microsoft) a du contenu, mais aucune région n'en est sortie :
    /// la lecture est **potentiellement incomplète**, jamais « aucune personne ».
    public var regionsNotInterpreted: Bool
    /// Les régions MWG d'une image HEIC ou HEIF sont présentes, mais ImageIO n'en rend pas le nom (essai T002,
    /// `research.md` 3.1) : les noms MWG de **cette image** ne sont pas pris en charge.
    public var mwgNamesUnsupported: Bool

    public init(people: [RawPerson] = [], regionsNotInterpreted: Bool = false, mwgNamesUnsupported: Bool = false) {
        self.people = people
        self.regionsNotInterpreted = regionsNotInterpreted
        self.mwgNamesUnsupported = mwgNamesUnsupported
    }

    /// Réunit les lectures de plusieurs sources d'une même photo (image, sidecar).
    public mutating func formUnion(_ other: PeopleExtraction) {
        people.append(contentsOf: other.people)
        regionsNotInterpreted = regionsNotInterpreted || other.regionsNotInterpreted
        mwgNamesUnsupported = mwgNamesUnsupported || other.mwgNamesUnsupported
    }
}

// MARK: - Consolidation

public enum PersonRegionState: String, Sendable, Equatable {
    /// Zone lisible (géométrie valide). La géométrie elle-même n'est pas conservée.
    case valid
    /// Zone présente, géométrie invalide : le nom est conservé.
    case invalid
    /// Nom seul, sans zone.
    case none
}

/// Une ligne de `src_person`.
public struct ConsolidatedPerson: Sendable, Equatable {
    public var container: KeywordContainer
    public var schema: PersonSchema
    public var ord: Int
    public var nameKey: String
    public var displayName: String
    public var region: PersonRegionState
}

public struct PeopleConsolidation: Sendable, Equatable {
    public var people: [ConsolidatedPerson]
    public var unnamedFaces: Int
    public var invalidRegions: Int
    public var regionsNotInterpreted: Bool
    public var mwgNamesUnsupported: Bool
}

public enum PeopleConsolidator {
    /// Au-delà, un nom est ignoré (comme un mot-clé démesuré).
    public static let maxNameLength = 200
    /// Tolérance sur les bords de la zone (arrondis des outils d'écriture).
    public static let epsilon = 0.001

    /// Nettoie, ne découpe jamais (un nom est une chaîne à plat), valide la géométrie, ne dédoublonne
    /// rien : la provenance reste complète, le dédoublonnage se fait à la lecture.
    public static func consolidate(_ extraction: PeopleExtraction) -> PeopleConsolidation {
        var rows: [ConsolidatedPerson] = []
        var unnamed = 0
        var invalid = 0
        for raw in extraction.people {
            let cleaned = KeywordNormalization.clean(raw.value)
            guard !cleaned.isEmpty, cleaned.count <= maxNameLength else {
                if raw.isRegion { unnamed += 1 }
                continue
            }
            let state: PersonRegionState
            if raw.schema == .iptc || raw.region == nil {
                state = .none
            } else {
                state = isValid(raw.region!) ? .valid : .invalid
                if state == .invalid { invalid += 1 }
            }
            rows.append(ConsolidatedPerson(
                container: raw.container, schema: raw.schema, ord: raw.ord,
                nameKey: KeywordNormalization.comparisonForm(cleaned), displayName: cleaned, region: state
            ))
        }
        let limited = extraction.regionsNotInterpreted || extraction.mwgNamesUnsupported
        return PeopleConsolidation(
            people: rows,
            // Une lecture limitée ne conclut jamais « visages sans nom » : le nom manque peut-être à cause de la limite.
            unnamedFaces: limited ? 0 : unnamed,
            invalidRegions: invalid,
            regionsNotInterpreted: extraction.regionsNotInterpreted,
            mwgNamesUnsupported: extraction.mwgNamesUnsupported
        )
    }

    static func isValid(_ region: RawRegion) -> Bool {
        guard let x = region.x, let y = region.y, let w = region.w, let h = region.h,
              [x, y, w, h].allSatisfy(\.isFinite), w > 0, h > 0 else { return false }
        let e = epsilon
        switch region.anchor {
        case .center:
            return x - w / 2 >= -e && x + w / 2 <= 1 + e && y - h / 2 >= -e && y + h / 2 <= 1 + e
        case .corner:
            return x >= -e && x + w <= 1 + e && y >= -e && y + h <= 1 + e
        }
    }
}

// MARK: - Ce que la personne lit

/// Un nom de la photo (une forme de comparaison), avec sa provenance.
public struct PhotoPerson: Sendable, Equatable, Identifiable {
    public var nameKey: String
    /// Orthographe de **cette photo** (la plus fréquente parmi ses lignes, puis l'ordre binaire).
    public var displayName: String
    public var sources: KeywordSources
    /// Une zone de visage accompagne ce nom (valide ou non) ; sinon « nom seul ».
    public var hasZone: Bool
    /// Schémas dont vient le nom, dans l'ordre mwg, mp, iptc.
    public var schemas: [PersonSchema]

    public var id: String { nameKey }

    public init(nameKey: String, displayName: String, sources: KeywordSources, hasZone: Bool, schemas: [PersonSchema]) {
        self.nameKey = nameKey
        self.displayName = displayName
        self.sources = sources
        self.hasZone = hasZone
        self.schemas = schemas
    }
}

/// Pourquoi la lecture des noms d'une photo est potentiellement incomplète.
public enum PeopleLimitReason: Sendable, Equatable {
    /// Régions présentes que l'extracteur n'a pas su interpréter.
    case regionsNotInterpreted
    /// Image HEIC ou HEIF : les noms des régions MWG ne sont pas pris en charge.
    case mwgNamesUnsupported
}

public enum PeopleNotice: Sendable, Equatable {
    case sidecarUnreadable(String)
    case imageUnreadable
    /// GIF ou WebP : seul le sidecar est lu.
    case imageFormatUnsupported
    /// « Lecture des noms de personnes potentiellement incomplète » : jamais « aucune personne », jamais « visages sans nom ».
    case namesPotentiallyIncomplete(PeopleLimitReason)
}

public enum PeopleReadingState: Sendable, Equatable {
    /// Pas encore lue : lecture à venir ou en cours.
    case pending
    case withPeople
    /// Lue, sans aucun nom retenu. Quand `isPotentiallyIncomplete`, on dit « Aucune personne **lue** ».
    case noPerson
    /// Non lue : image illisible, format sans lecture embarquée et sans nom de sidecar, sidecar illisible.
    case unread
}

public struct PhotoPeopleInfo: Sendable, Equatable {
    public var state: PeopleReadingState
    /// Noms triés, casse ignorée, une entrée par forme de comparaison.
    public var people: [PhotoPerson]
    public var unnamedFaces: Int
    public var invalidRegions: Int
    public var notices: [PeopleNotice]

    public var isPotentiallyIncomplete: Bool {
        notices.contains { if case .namesPotentiallyIncomplete = $0 { return true } else { return false } }
    }

    public static let pending = PhotoPeopleInfo(state: .pending, people: [], unnamedFaces: 0, invalidRegions: 0, notices: [])

    public init(state: PeopleReadingState, people: [PhotoPerson], unnamedFaces: Int, invalidRegions: Int, notices: [PeopleNotice]) {
        self.state = state
        self.people = people
        self.unnamedFaces = unnamedFaces
        self.invalidRegions = invalidRegions
        self.notices = notices
    }

    /// Décide l'état d'après ce qui a été lu. Pure : ni base, ni fichier.
    public static func resolve(
        imageStatus: ImageMetadataStatus,
        sidecars: [SidecarRecord],
        rows: [ConsolidatedPerson],
        unnamedFaces: Int,
        invalidRegions: Int,
        regionsNotInterpreted: Bool,
        mwgNamesUnsupported: Bool
    ) -> PhotoPeopleInfo {
        var notices: [PeopleNotice] = []
        for sidecar in sidecars.sorted(by: { $0.relativePath < $1.relativePath }) where sidecar.state == .unreadable {
            notices.append(.sidecarUnreadable(sidecar.fileName))
        }
        switch imageStatus {
        case .read: break
        case .unsupported: notices.append(.imageFormatUnsupported)
        case .unreadable: notices.append(.imageUnreadable)
        }
        if regionsNotInterpreted { notices.append(.namesPotentiallyIncomplete(.regionsNotInterpreted)) }
        if mwgNamesUnsupported { notices.append(.namesPotentiallyIncomplete(.mwgNamesUnsupported)) }

        let people = group(rows)
        let state: PeopleReadingState
        if !people.isEmpty {
            state = .withPeople
        } else if imageStatus == .read && !sidecars.contains(where: { $0.state == .unreadable }) {
            state = .noPerson
        } else {
            state = .unread
        }
        return PhotoPeopleInfo(
            state: state, people: people, unnamedFaces: unnamedFaces, invalidRegions: invalidRegions, notices: notices
        )
    }

    private static func group(_ rows: [ConsolidatedPerson]) -> [PhotoPerson] {
        var byKey: [String: [ConsolidatedPerson]] = [:]
        for row in rows { byKey[row.nameKey, default: []].append(row) }
        let people = byKey.map { key, group -> PhotoPerson in
            var sources: KeywordSources = []
            for row in group { sources.formUnion(KeywordSources(container: row.container)) }
            var variants: [[String]: Int] = [:]
            for row in group { variants[[row.displayName], default: 0] += 1 }
            let schemas = PersonSchema.allCases.filter { schema in group.contains { $0.schema == schema } }
            return PhotoPerson(
                nameKey: key, displayName: KeywordConsolidator.preferred(variants)[0], sources: sources,
                hasZone: group.contains { $0.region != .none }, schemas: schemas
            )
        }
        return people.sorted {
            if AppLocaleSorting.personDisplayNameAscending($0.displayName, $1.displayName) { return true }
            if AppLocaleSorting.personDisplayNameAscending($1.displayName, $0.displayName) { return false }
            return $0.nameKey < $1.nameKey
        }
    }
}

/// Une personne de la liste de la bibliothèque (orthographe la plus fréquente).
public struct LibraryPerson: Sendable, Equatable, Identifiable {
    public var nameKey: String
    public var displayName: String
    /// Nombre de **photos** de la bibliothèque qui portent ce nom, chacune une fois.
    public var photoCount: Int

    public var id: String { nameKey }

    public init(nameKey: String, displayName: String, photoCount: Int) {
        self.nameKey = nameKey
        self.displayName = displayName
        self.photoCount = photoCount
    }

    /// Nombre de photos décroissant, puis nom (casse ignorée, accents conservés).
    public static func sort(_ people: [LibraryPerson]) -> [LibraryPerson] {
        people.sorted {
            if $0.photoCount != $1.photoCount { return $0.photoCount > $1.photoCount }
            if AppLocaleSorting.personDisplayNameAscending($0.displayName, $1.displayName) { return true }
            if AppLocaleSorting.personDisplayNameAscending($1.displayName, $0.displayName) { return false }
            return $0.nameKey < $1.nameKey
        }
    }
}

/// Limites de lecture des personnes dans une bibliothèque.
public struct PeopleReadLimits: Sendable, Equatable {
    /// Photos lues sans aucun nom dont une source n'a pas pu être lue (image illisible, GIF ou WebP sans nom de sidecar, sidecar illisible).
    public var photosUnread: Int
    /// Photos dont la lecture des noms est potentiellement incomplète (régions non interprétées, MWG HEIC/HEIF).
    public var photosPotentiallyIncomplete: Int

    public init(photosUnread: Int = 0, photosPotentiallyIncomplete: Int = 0) {
        self.photosUnread = photosUnread
        self.photosPotentiallyIncomplete = photosPotentiallyIncomplete
    }

    public static let none = PeopleReadLimits()
}
