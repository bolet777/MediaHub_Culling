import CullingCore
import SwiftUI

// Slice 081 : sous-partie « Date » du panneau « Filtres », textes de date, conversion jour ↔ `Date`
// (`specs/081-filtre-date/spec.md`, FR-003 à FR-006, FR-013). `FilterBar.swift` n'en reçoit que l'appel.

/// Conversion entre un jour civil et la `Date` d'un sélecteur. Calendrier grégorien en **UTC fixe**, jamais le fuseau
/// de l'ordinateur : un jour ne glisse jamais d'une case.
enum CaptureDayCalendar {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }()

    static let timeZone = TimeZone(secondsFromGMT: 0)!

    static func date(_ day: CaptureDay) -> Date {
        // Un jour valide existe toujours dans le calendrier grégorien.
        calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day))!
    }

    static func day(_ date: Date) -> CaptureDay? {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return CaptureDay(year: year, month: month, day: day)
    }

    /// Bornes du sélecteur : celles de `CaptureDay`.
    static let range: ClosedRange<Date> = {
        let first = CaptureDay(year: CaptureDay.years.lowerBound, month: 1, day: 1)!
        let last = CaptureDay(year: CaptureDay.years.upperBound, month: 12, day: 31)!
        return date(first) ... date(last)
    }()

    /// Le jour civil d'aujourd'hui pour la personne (fuseau de l'ordinateur) : seul repli quand la vue n'a aucune
    /// photo datée.
    static func today(now: Date = Date(), timeZone: TimeZone = .current) -> CaptureDay {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = timeZone
        let parts = local.dateComponents([.year, .month, .day], from: now)
        return CaptureDay(year: parts.year ?? 2000, month: parts.month ?? 1, day: parts.day ?? 1)
            ?? CaptureDay(year: 2000, month: 1, day: 1)!
    }
}

/// Textes du filtre de date. Dates formatées par `AppLocale`, en UTC fixe ; nombres et pluriels par `L10n`.
enum FilterDateText {
    static var section: String { L10n.text("FilterDateText.section") }
    static var from: String { L10n.text("FilterDateText.from") }
    static var to: String { L10n.text("FilterDateText.to") }
    static var choose: String { L10n.text("FilterDateText.choose") }
    static var otherSectionEmpty: String { L10n.text("FilterDateText.otherSectionEmpty") }

    static func clear(_ bound: String) -> String { L10n.text("FilterDateText.clear", bound) }
    static func choose(_ bound: String) -> String { L10n.text("FilterDateText.chooseBound", bound) }

    /// « 17 mars 2024 » ; « Mar 17, 2024 ».
    static func day(_ day: CaptureDay) -> String {
        CaptureDayCalendar.date(day).formatted(dayStyle)
    }

    /// « 2024 », sans séparateur de milliers.
    static func year(_ day: CaptureDay) -> String {
        CaptureDayCalendar.date(day).formatted(
            Date.FormatStyle(locale: AppLocale.formatting, calendar: CaptureDayCalendar.calendar,
                             timeZone: CaptureDayCalendar.timeZone).year()
        )
    }

    /// Un jour, ou un intervalle en forme courte : « 28 juil. – 9 août 2024 ». Slice 097 (décision Q4), quelle
    /// que soit l'origine de la date : années entières « 2024 », « 2022 – 2025 » ; bornes ouvertes (premier ou
    /// dernier jour représentable) « jusqu'en 2021 », « depuis 2023 », « jusqu'au 9 août 2024 »,
    /// « depuis le 28 juil. 2024 ».
    static func title(_ range: CaptureDayRange) -> String {
        if range.isSingleDay { return day(range.from) }
        let startsYear = range.from.month == 1 && range.from.day == 1
        let endsYear = range.to.month == 12 && range.to.day == 31
        switch (range.from == .earliest, range.to == .latest) {
        case (true, false):
            return endsYear
                ? L10n.text("FilterDateText.untilYear", year(range.to))
                : L10n.text("FilterDateText.untilDay", day(range.to))
        case (false, true):
            return startsYear
                ? L10n.text("FilterDateText.sinceYear", year(range.from))
                : L10n.text("FilterDateText.sinceDay", day(range.from))
        default:
            break
        }
        if startsYear, endsYear {
            if range.from.year == range.to.year { return year(range.from) }
            return L10n.text("FilterDateText.yearSpan", year(range.from), year(range.to))
        }
        let style = Date.IntervalFormatStyle(
            date: .abbreviated, time: .omitted, locale: AppLocale.formatting,
            calendar: CaptureDayCalendar.calendar, timeZone: CaptureDayCalendar.timeZone
        )
        return (CaptureDayCalendar.date(range.from) ..< CaptureDayCalendar.date(range.to)).formatted(style)
    }

    /// Résumé de « Autres filtres » : la date et les formats posés.
    static func otherSummary(range: CaptureDayRange?, formats: Set<FileFormat>) -> String {
        var parts: [String] = []
        if let range { parts.append(title(range)) }
        if !formats.isEmpty { parts.append(FilterBarText.formatsSummary(formats)) }
        return parts.isEmpty ? otherSectionEmpty : parts.joined(separator: " · ")
    }

    /// « 312 photos sans date de prise de vue, exclues (dont 58 852 pas encore lues) », puis, slice 083, sur une
    /// ligne à part et seulement s'il y en a : « 12 photos datées d'après le dossier, mois incomplet, exclues ».
    /// `nil` sans photo exclue.
    static func exclusion(undated: Int, unread: Int, folderPartial: Int = 0) -> String? {
        var lines: [String] = []
        if undated > 0 {
            let excluded = L10n.plural("FilterDateText.excluded", count: undated, arguments: L10n.number(undated))
            if unread > 0 {
                let pending = L10n.plural("FilterDateText.unread", count: unread, arguments: L10n.number(unread))
                lines.append(L10n.text("FilterDateText.excludedWithUnread", excluded, pending))
            } else {
                lines.append(excluded)
            }
        }
        if folderPartial > 0 {
            lines.append(L10n.plural(
                "FilterDateText.folderPartial", count: folderPartial, arguments: L10n.number(folderPartial)
            ))
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    /// Slice 083 : « mars 2015 » ; « March 2015 ». Mois d'un dossier, jamais un jour.
    static func month(_ month: FolderMonth) -> String {
        CaptureDayCalendar.date(month.firstDay).formatted(
            Date.FormatStyle(locale: AppLocale.formatting, calendar: CaptureDayCalendar.calendar,
                             timeZone: CaptureDayCalendar.timeZone).month(.wide).year()
        )
    }

    private static var dayStyle: Date.FormatStyle {
        Date.FormatStyle(
            date: .abbreviated, time: .omitted, locale: AppLocale.formatting,
            calendar: CaptureDayCalendar.calendar, timeZone: CaptureDayCalendar.timeZone
        )
    }
}

/// « Date » dans « Autres filtres », au-dessus de « Format » : « Du » et « Au », vides par défaut.
struct FilterDateSection: View {
    @ObservedObject var model: AppModel
    let draft: FilterDraft

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(FilterDateText.section)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .padding(.horizontal, 10)
                .accessibilityAddTraits(.isHeader)
            bound(
                FilterDateText.from, day: draft.captureFrom, marker: "filter-date-from",
                opening: { model.captureDayOpening.first }, set: model.setDraftCaptureFrom
            )
            bound(
                FilterDateText.to, day: draft.captureTo, marker: "filter-date-to",
                opening: { model.captureDayOpening.last }, set: model.setDraftCaptureTo
            )
            if let exclusion = model.captureDayExclusionText {
                Text(exclusion)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .background(LayoutMarker(name: "filter-date-exclusion", label: exclusion))
            }
            Divider().padding(.vertical, 4)
        }
        .background(LayoutMarker(name: "filter-date-section", label: FilterDateText.section))
        .onAppear { model.requestCaptureDaysForPanel() }
    }

    private func bound(
        _ title: String, day: CaptureDay?, marker: String,
        opening: @escaping () -> CaptureDay, set: @escaping (CaptureDay?) -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 28, alignment: .leading)
                .accessibilityHidden(true)
            if let day {
                DatePicker(
                    title,
                    selection: Binding(
                        get: { CaptureDayCalendar.date(day) },
                        set: { date in CaptureDayCalendar.day(date).map(set) }
                    ),
                    in: CaptureDayCalendar.range,
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.field)
                .environment(\.calendar, CaptureDayCalendar.calendar)
                .environment(\.timeZone, CaptureDayCalendar.timeZone)
                .environment(\.locale, AppLocale.formatting)
                .accessibilityLabel(title)
                Button { set(nil) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(FilterDateText.clear(title))
                .help(FilterDateText.clear(title))
            } else {
                Button(FilterDateText.choose) { set(opening()) }
                    .buttonStyle(QuietButtonStyle())
                    .focusable(false)
                    .background(LayoutMarker(name: "\(marker)-choose", label: FilterDateText.choose(title)))
                    .accessibilityLabel(FilterDateText.choose(title))
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
        .background(LayoutMarker(
            name: marker, label: title, value: day.map(FilterDateText.day) ?? ""
        ))
    }
}
