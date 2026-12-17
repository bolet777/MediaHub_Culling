import Foundation

// Slice 083 : date approximative d'après le dossier `AAAA/MM`, pour une photo lue sans date EXIF. Types purs : la
// date se **calcule** depuis le chemin relatif, rien n'est stocké (décision Q1, `specs/083-repli-dossier/spec.md`).
// La source reste distincte de l'EXIF (principe IV) : un `FolderMonth` n'est jamais un `CaptureDay`.

/// Mois d'un dossier `AAAA/MM` en tête du chemin relatif, règle de forme de la slice 007 (`PeriodRules`).
public struct FolderMonth: Hashable, Sendable, CustomStringConvertible {
    /// Horloge d'appareil remise à zéro : ces dossiers ne datent rien (décision de l'auteur).
    public static let ignoredYear = 1970

    public let year: Int
    public let month: Int

    init?(year: Int, month: Int) {
        guard year != Self.ignoredYear, CaptureDay(year: year, month: month, day: 1) != nil else { return nil }
        self.year = year
        self.month = month
    }

    /// Mois du dossier d'une photo, ou `nil` : pas de dossier `AAAA/MM` en tête, ou année 1970.
    public static func of(relativePath: String) -> FolderMonth? {
        guard case let .month(year, month) = PeriodRules.placement(ofRelativePath: relativePath) else { return nil }
        return FolderMonth(year: year, month: month)
    }

    public var firstDay: CaptureDay { CaptureDay(year: year, month: month, day: 1)! }

    public var lastDay: CaptureDay {
        for day in stride(from: 31, through: 28, by: -1) {
            if let last = CaptureDay(year: year, month: month, day: day) { return last }
        }
        return firstDay
    }

    public var description: String { String(format: "%04d-%02d", year, month) }
}

/// Date d'une photo pour le filtre et l'affichage : le jour EXIF, sinon le mois de son dossier.
public enum PhotoCaptureDate: Hashable, Sendable {
    case day(CaptureDay)
    case folderMonth(FolderMonth)
}

extension CaptureDayRange {
    /// Le mois **entier** est dans l'intervalle (décision Q2) : aucun faux positif.
    public func covers(_ month: FolderMonth) -> Bool {
        from <= month.firstDay && month.lastDay <= to
    }

    /// Un jour EXIF est dans l'intervalle ; un mois de dossier y est en entier.
    public func admits(_ date: PhotoCaptureDate) -> Bool {
        switch date {
        case let .day(day): return contains(day)
        case let .folderMonth(month): return covers(month)
        }
    }
}
