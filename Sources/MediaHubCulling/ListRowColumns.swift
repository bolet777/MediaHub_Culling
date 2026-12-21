import AppKit
import CullingCore
import CullingMedia

// Slice 102 : colonnes de la liste. Largeurs fixes, posées depuis le bord droit : toutes les lignes ont la même
// largeur, donc chaque colonne commence au même x d'une ligne à l'autre. Le nom prend le reste.

/// Champ effectivement montré par une ligne, après les colonnes choisies et la largeur disponible.
enum ListRowField: CaseIterable {
    case date, settings, format, size, stars
}

enum ListRowMetrics {
    static let pad: CGFloat = 8
    static let thumb: CGFloat = 32
    static let thumbGap: CGFloat = 8
    static let columnGap: CGFloat = 16
    /// Entre les étoiles et la décision : l'écart d'avant la slice 102.
    static let markGap: CGFloat = 8
    static let innerGap: CGFloat = 6
    static let date: CGFloat = 122
    /// Focale, ouverture, vitesse, ISO.
    static let settingWidths: [CGFloat] = [52, 32, 50, 60]
    static let format: CGFloat = 32
    static let size: CGFloat = 54
    static let stars: CGFloat = 72
    /// Sous cette largeur de nom, la ligne masque d'abord le poids, puis les réglages.
    static let nameMinimum: CGFloat = 140

    static var settings: CGFloat {
        settingWidths.reduce(0, +) + innerGap * CGFloat(settingWidths.count - 1)
    }
}

enum ListRowLayout {
    /// Champs montrés à `width` : ceux des colonnes choisies, moins le poids puis les réglages si le nom
    /// descendait sous `nameMinimum`.
    static func fields(visible columns: Set<LibraryListColumn>, width: CGFloat) -> Set<ListRowField> {
        var fields = Set<ListRowField>()
        if columns.contains(.captureDate) { fields.insert(.date) }
        if columns.contains(.settings) { fields.insert(.settings) }
        if columns.contains(.formatSize) { fields.formUnion([.format, .size]) }
        if columns.contains(.stars) { fields.insert(.stars) }
        for dropped in [ListRowField.size, .settings] where nameWidth(fields: fields, width: width) < ListRowMetrics.nameMinimum {
            fields.remove(dropped)
        }
        return fields
    }

    /// Largeur laissée au nom.
    static func nameWidth(fields: Set<ListRowField>, width: CGFloat) -> CGFloat {
        let m = ListRowMetrics.self
        var used = m.pad + m.thumb + m.thumbGap + m.columnGap + m.pad + DecisionMarkView.side
        if fields.contains(.stars) { used += m.markGap + m.stars }
        if fields.contains(.format) {
            used += m.columnGap + m.format + (fields.contains(.size) ? m.innerGap + m.size : 0)
        }
        if fields.contains(.settings) { used += m.columnGap + m.settings }
        if fields.contains(.date) { used += m.columnGap + m.date }
        return width - used
    }
}

/// Textes des métadonnées d'une ligne. Nombres et dates suivent `AppLocale` ; unités dans le catalogue.
enum ListRowText {
    /// Date numérique et heure, telles qu'écrites dans l'image (aucun fuseau appliqué).
    static func captureDate(_ moment: CaptureMoment) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let components = DateComponents(
            year: moment.year, month: moment.month, day: moment.day, hour: moment.hour, minute: moment.minute
        )
        guard let date = calendar.date(from: components) else { return nil }
        // Chiffres sur deux positions : la date et l'heure gardent la même largeur d'une ligne à l'autre.
        let style = Date.FormatStyle(locale: AppLocale.formatting, calendar: calendar, timeZone: .gmt)
            .day(.twoDigits).month(.twoDigits).year(.defaultDigits)
            .hour(.twoDigits(amPM: .abbreviated)).minute(.twoDigits)
        return date.formatted(style)
    }

    static func focalLength(_ millimetres: Double) -> String {
        L10n.text("ListRow.focalLength", decimal(millimetres, digits: millimetres < 10 ? 1 : 0))
    }

    static func aperture(_ fNumber: Double) -> String {
        L10n.text("ListRow.aperture", decimal(fNumber, digits: 1))
    }

    /// Fraction `1/N s` sous la seconde quand 1/t est presque entier ; sinon secondes décimales.
    static func exposure(_ seconds: Double) -> String {
        if seconds < 1 {
            let inverse = 1 / seconds
            let rounded = inverse.rounded()
            if rounded >= 2, abs(inverse - rounded) / rounded < 0.05 {
                return L10n.text("ListRow.exposureFraction", decimal(rounded, digits: 0))
            }
        }
        return L10n.text("ListRow.exposureSeconds", decimal(seconds, digits: 1))
    }

    static func iso(_ value: Int) -> String {
        L10n.text("ListRow.iso", decimal(Double(value), digits: 0))
    }

    /// Extension du fichier, en capitales : un code, pas un texte traduit.
    static func format(_ photo: Photo) -> String {
        photo.fileExtension.uppercased()
    }

    static func size(_ photo: Photo) -> String {
        Format.bytes(photo.byteSize)
    }

    /// Focale, ouverture, vitesse, ISO ; vide pour une valeur absente.
    static func settings(_ details: ShootingDetails) -> [String] {
        [
            details.focalLength.map(focalLength) ?? "",
            details.aperture.map(aperture) ?? "",
            details.exposureTime.map(exposure) ?? "",
            details.iso.map(iso) ?? "",
        ]
    }

    private static func decimal(_ value: Double, digits: Int) -> String {
        value.formatted(
            .number.precision(.fractionLength(0 ... digits)).grouping(.never).locale(AppLocale.formatting)
        )
    }
}

/// Texte atténué d'une colonne : chiffres à chasse fixe, une ligne, tronqué en fin. Les clics traversent.
final class ListMetaLabel: NSTextField {
    init(alignment: NSTextAlignment) {
        super.init(frame: .zero)
        cell = FlushLabelCell(textCell: "")
        isEditable = false
        isSelectable = false
        isBezeled = false
        drawsBackground = false
        font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        textColor = Theme.nsTextTertiary
        self.alignment = alignment
        maximumNumberOfLines = 1
        lineBreakMode = .byTruncatingTail
        if let cell = cell as? NSTextFieldCell {
            cell.wraps = false
            cell.lineBreakMode = .byTruncatingTail
            cell.truncatesLastVisibleLine = true
        }
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
