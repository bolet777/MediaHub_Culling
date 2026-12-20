import Foundation

// Slice 080 : jour civil de prise de vue lu dans l'EXIF. Types purs : aucun fichier, aucune base, ni `Calendar`
// ni fuseau de l'ordinateur (`specs/080-date-prise-de-vue/spec.md`, « Règle de la date »).

/// Jour civil tel qu'écrit dans le fichier, sans fuseau. Toujours un jour qui existe, entre 1800 et 2200.
public struct CaptureDay: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public static let years = 1800 ... 2200

    /// Premier et dernier jour représentables : bornes ouvertes de « avant 2022 », « depuis 2023 » (slice 097).
    public static let earliest = CaptureDay(year: years.lowerBound, month: 1, day: 1)!
    public static let latest = CaptureDay(year: years.upperBound, month: 12, day: 31)!

    public init?(year: Int, month: Int, day: Int) {
        guard Self.years.contains(year), CaptureInstantParser.civilDays(year: year, month: month, day: day) != nil
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Forme rangée dans le catalogue : `AAAA-MM-JJ`. L'ordre du texte est celui des jours.
    public var isoText: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public init?(isoText: String) {
        let parts = isoText.split(separator: "-", omittingEmptySubsequences: false)
        guard isoText.count == 10, parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    public var description: String { isoText }

    public static func < (lhs: CaptureDay, rhs: CaptureDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

/// Champ EXIF d'où vient le jour.
public enum CaptureDaySource: String, Sendable, Equatable {
    case original
    case digitized
}

/// Issue de la lecture de la date d'une photo.
public enum CaptureRead: Sendable, Equatable {
    case dated(CaptureDay, CaptureDaySource)
    /// Fichier lu, aucune date de prise de vue utilisable.
    case undated
    /// Le fichier n'a pas pu être lu.
    case unreadable

    public var day: CaptureDay? {
        if case let .dated(day, _) = self { return day }
        return nil
    }
}

public enum CaptureDayParser {
    /// Jour d'une valeur EXIF `AAAA:MM:JJ HH:MM:SS[...]`. Même validité que `CaptureInstantParser` (calendrier,
    /// heure, décalage), plus la borne d'années de `CaptureDay`. Le jour est celui **écrit**, avant tout décalage.
    public static func day(fromEXIF raw: String) -> CaptureDay? {
        guard CaptureInstantParser.parse(raw) != nil else { return nil }
        let chars = Array(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let year = Int(String(chars[0 ..< 4])), let month = Int(String(chars[5 ..< 7])),
              let day = Int(String(chars[8 ..< 10]))
        else { return nil }
        return CaptureDay(year: year, month: month, day: day)
    }

    /// `DateTimeOriginal`, sinon `DateTimeDigitized` : le premier des deux qui donne un jour valide.
    public static func read(original: String?, digitized: String?) -> CaptureRead {
        if let original, let day = day(fromEXIF: original) { return .dated(day, .original) }
        if let digitized, let day = day(fromEXIF: digitized) { return .dated(day, .digitized) }
        return .undated
    }
}
