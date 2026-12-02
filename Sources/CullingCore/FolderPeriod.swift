import Foundation

// Slice 007 : navigation par années et mois. Types **purs** : aucune lecture de fichier, aucune base, aucune date de
// prise de vue (`specs/007-year-month-navigation/data-model.md`). Tout se déduit du **chemin relatif** de chaque
// photo, que le catalogue connaît déjà ; rien n'est stocké.
//
// Vocabulaire : une **période** est celle des noms de **dossiers** `AAAA` et `AAAA/MM` en tête du chemin. Ce n'est
// jamais la date de prise de vue : une photo rangée dans `2024/03/` est de mars 2024 pour cette fonction, même si
// elle a été prise en 2019. Le classement se fait par le **nom** du dossier, pas par la vraisemblance d'une date :
// un dossier `1080` ou `2160` est une année.
//
// L'utilisateur choisit le dossier **parent** qui contient les années. L'année n'est jamais déduite du nom de la
// racine de la bibliothèque : un dossier choisi au niveau d'une année (`…/2024` avec `01`, `02`…) donne des photos
// « hors structure ».

/// Où une photo se range, d'après son seul chemin relatif. Toute photo a **exactement un** classement.
public enum Placement: Hashable, Sendable {
    /// Année reconnue **et** dossier suivant reconnu comme mois : `2024/03/a.jpg`, `2024/03/x/y/b.jpg`.
    case month(year: Int, month: Int)
    /// Année reconnue ; photo directement dans le dossier d'année, ou dossier suivant qui n'est pas un mois :
    /// `2024/a.jpg`, `2024/13/b.jpg`, `2024/Divers/c.jpg`.
    case yearOnly(year: Int)
    /// Tout le reste, photos à la racine comprises : `a.jpg`, `0000/b.jpg`, `Archive/2021/05/c.jpg`.
    case outside
}

/// Les règles de forme, **à un seul endroit** : changer une borne ou une forme ne touche rien d'autre.
public enum PeriodRules {
    /// Une année est exactement quatre chiffres ASCII, de `0001` à `9999`. Aucune borne historique : `0000` n'est
    /// pas une année, et rien d'autre n'est écarté (`1080`, `2160` en sont).
    public static let yearRange: ClosedRange<Int> = 1 ... 9999

    /// Le mois est une valeur de 1 à 12 écrite sur exactement deux chiffres ASCII.
    public static let monthRange: ClosedRange<Int> = 1 ... 12

    /// Valeur des octets `start ..< end` s'ils sont exactement `count` chiffres ASCII, sinon `nil`. Les chiffres d'autres
    /// écritures (pleine chasse, arabo-indiens…) ne sont pas ASCII : leurs octets UTF-8 sont hors de `0x30 ... 0x39`,
    /// ils sont refusés. Non générique à dessein : appelée une fois par photo à chaque reconstruction de l'arbre.
    private static func asciiNumber(_ bytes: UnsafeBufferPointer<UInt8>, _ start: Int, _ end: Int, digits count: Int) -> Int? {
        guard end - start == count else { return nil }
        var value = 0
        for index in start ..< end {
            let byte = bytes[index]
            guard byte >= 0x30, byte <= 0x39 else { return nil }
            value = value * 10 + Int(byte - 0x30)
        }
        return value
    }

    private static func year(_ bytes: UnsafeBufferPointer<UInt8>, _ start: Int, _ end: Int) -> Int? {
        guard let value = asciiNumber(bytes, start, end, digits: 4), yearRange.contains(value) else { return nil }
        return value
    }

    private static func month(_ bytes: UnsafeBufferPointer<UInt8>, _ start: Int, _ end: Int) -> Int? {
        guard let value = asciiNumber(bytes, start, end, digits: 2), monthRange.contains(value) else { return nil }
        return value
    }

    /// Année d'un nom de dossier **entier**, ou `nil`.
    public static func parseYear(_ segment: String) -> Int? {
        Array(segment.utf8).withUnsafeBufferPointer { year($0, 0, $0.count) }
    }

    /// Mois d'un nom de dossier **entier**, ou `nil`.
    public static func parseMonth(_ segment: String) -> Int? {
        Array(segment.utf8).withUnsafeBufferPointer { month($0, 0, $0.count) }
    }

    /// Classement d'un chemin relatif (`/` comme séparateur, sans barre initiale).
    ///
    /// Le **dernier** segment est le fichier : il n'est jamais un nom de dossier. Le premier dossier est l'année, le
    /// deuxième le mois. Un chemin qui contient un segment vide (`//`, barre initiale ou finale) n'est pas un chemin
    /// relatif du catalogue : il est « hors structure ». Une seule passe sur les octets, sans allocation : la fonction
    /// est appelée une fois par photo à chaque reconstruction de l'arbre.
    public static func placement(ofRelativePath path: String) -> Placement {
        if let placement = path.utf8.withContiguousStorageIfAvailable({ placement(ofBytes: $0) }) { return placement }
        return Array(path.utf8).withUnsafeBufferPointer { placement(ofBytes: $0) }
    }

    private static func placement(ofBytes bytes: UnsafeBufferPointer<UInt8>) -> Placement {
        let slash: UInt8 = 0x2F
        guard !bytes.isEmpty else { return .outside }
        var firstSlash = -1
        var secondSlash = -1
        var slashes = 0
        var previous = slash // le début compte comme « après une barre » : une barre initiale est un segment vide
        for index in 0 ..< bytes.count {
            let byte = bytes[index]
            if byte == slash {
                if previous == slash { return .outside }
                slashes += 1
                if slashes == 1 { firstSlash = index } else if slashes == 2 { secondSlash = index }
            }
            previous = byte
        }
        // Barre finale (segment vide), ou aucun dossier : le chemin n'est que le nom d'un fichier.
        guard previous != slash, slashes >= 1, let placedYear = year(bytes, 0, firstSlash) else { return .outside }
        // Le deuxième segment n'est un dossier que s'il n'est pas le dernier : il faut une deuxième barre.
        if slashes >= 2, let placedMonth = month(bytes, firstSlash + 1, secondSlash) {
            return .month(year: placedYear, month: placedMonth)
        }
        return .yearOnly(year: placedYear)
    }
}

/// Ce que la vue d'une période montre.
public enum PeriodSelection: Hashable, Sendable {
    /// Une année : ses mois **et** « Sans mois » de cette année.
    case year(Int)
    case month(year: Int, month: Int)
    /// « Sans mois » d'une année : photos directement dans `AAAA`, ou dans un sous-dossier qui n'est pas un mois.
    case yearWithoutMonth(Int)
    /// « Hors structure ».
    case outside

    /// La photo classée `placement` appartient-elle à cette période ? `nil` (photo inconnue de l'index) : non.
    public func contains(_ placement: Placement?) -> Bool {
        guard let placement else { return false }
        switch (self, placement) {
        case let (.year(year), .month(placedYear, _)): return year == placedYear
        case let (.year(year), .yearOnly(placedYear)): return year == placedYear
        case let (.month(year, month), .month(placedYear, placedMonth)): return year == placedYear && month == placedMonth
        case let (.yearWithoutMonth(year), .yearOnly(placedYear)): return year == placedYear
        case (.outside, .outside): return true
        default: return false
        }
    }
}

public struct MonthNode: Hashable, Sendable {
    public let month: Int
    public let count: Int

    public init(month: Int, count: Int) {
        self.month = month
        self.count = count
    }
}

public struct YearNode: Hashable, Sendable {
    public let year: Int
    /// Croissants, de 1 à 12, **seulement ceux qui ont au moins une photo**.
    public let months: [MonthNode]
    /// « Sans mois » : photos de l'année qui ne sont pas rangées dans un mois reconnu.
    public let withoutMonthCount: Int
    /// Mois + « Sans mois ».
    public var count: Int { months.reduce(withoutMonthCount) { $0 + $1.count } }

    public init(year: Int, months: [MonthNode], withoutMonthCount: Int) {
        self.year = year
        self.months = months
        self.withoutMonthCount = withoutMonthCount
    }
}

/// L'arbre des périodes **et** le classement de chaque photo, recalculés depuis une liste de photos. Valeur pure :
/// reconstruire depuis la même liste donne la même valeur, dans n'importe quel ordre de la liste.
public struct PeriodIndex: Equatable, Sendable {
    /// Par `Photo.id` : sert à filtrer la grille en O(n) sans réanalyser les chemins.
    public let placements: [Int64: Placement]
    /// Années de la plus **récente** à la plus ancienne (`yearOrder`). Aucune année sans photo.
    public let years: [YearNode]
    /// Photos « hors structure ».
    public let outsideCount: Int
    /// Nombre de photos indexées : égal au nombre de photos de la liste.
    public let total: Int

    /// Sans année reconnue, aucun arbre n'est montré.
    public var hasRecognizedYear: Bool { !years.isEmpty }

    public static let empty = PeriodIndex(placements: [:], years: [], outsideCount: 0, total: 0)

    /// **Seule** fonction de tri des années : la plus récente d'abord. Les mois, eux, vont de janvier à décembre.
    public static func yearOrder(_ left: Int, _ right: Int) -> Bool { left > right }

    public static func build(from photos: [Photo]) -> PeriodIndex {
        var placements: [Int64: Placement] = [:]
        placements.reserveCapacity(photos.count)
        var monthCounts: [Int: [Int: Int]] = [:]
        var withoutMonth: [Int: Int] = [:]
        var outside = 0
        for photo in photos {
            let placement = PeriodRules.placement(ofRelativePath: photo.relativePath)
            placements[photo.id] = placement
            switch placement {
            case let .month(year, month): monthCounts[year, default: [:]][month, default: 0] += 1
            case let .yearOnly(year): withoutMonth[year, default: 0] += 1
            case .outside: outside += 1
            }
        }
        let years = Set(monthCounts.keys).union(withoutMonth.keys).sorted(by: yearOrder).map { year in
            YearNode(
                year: year,
                months: (monthCounts[year] ?? [:]).sorted { $0.key < $1.key }.map { MonthNode(month: $0.key, count: $0.value) },
                withoutMonthCount: withoutMonth[year] ?? 0
            )
        }
        return PeriodIndex(placements: placements, years: years, outsideCount: outside, total: photos.count)
    }

    /// Les photos de la période, **dans l'ordre de la liste** (ordre de la bibliothèque).
    public func photos(in selection: PeriodSelection, of photos: [Photo]) -> [Photo] {
        photos.filter { selection.contains(placements[$0.id]) }
    }

    /// Nombre de photos d'une période d'après l'arbre (jamais 0 pour une ligne montrée).
    public func count(of selection: PeriodSelection) -> Int {
        switch selection {
        case let .year(year): return years.first { $0.year == year }?.count ?? 0
        case let .month(year, month): return years.first { $0.year == year }?.months.first { $0.month == month }?.count ?? 0
        case let .yearWithoutMonth(year): return years.first { $0.year == year }?.withoutMonthCount ?? 0
        case .outside: return outsideCount
        }
    }
}
