import CullingCore
import SwiftUI

/// Textes de l'arbre des périodes, de la barre de la vue et de la grille vide
/// (`specs/007-year-month-navigation/contracts/periodes-barre-laterale.md`). Purs, donc testables sans fenêtre.
///
/// Vocabulaire : « période », « dossiers », « sans mois », « hors structure ». **Jamais** « prise le », « daté de »
/// ni « date de la photo » : une période est celle des **dossiers**, pas celle de la prise de vue.
enum PeriodText {
    static var outsideTitle: String { L10n.text("PeriodText.outsideTitle") }
    static var withoutMonthTitle: String { L10n.text("PeriodText.withoutMonthTitle") }
    static var leave: String { L10n.text("PeriodText.leave") }
    static var emptyTitle: String { L10n.text("PeriodText.emptyTitle") }
    static var treeHelp: String { L10n.text("PeriodText.treeHelp") }
    static var catalogHelp: String { L10n.text("PeriodText.catalogHelp") }

    /// Les mois, de janvier à décembre, selon la locale de formatage.
    static var monthNames: [String] {
        let formatter = DateFormatter()
        formatter.locale = AppLocale.formatting
        formatter.calendar = Calendar(identifier: .gregorian)
        return formatter.standaloneMonthSymbols.map { $0.prefix(1).uppercased(with: AppLocale.formatting) + $0.dropFirst() }
    }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(AppLocale.formatting))
    }

    /// Le nom du dossier d'année : quatre chiffres (« 0001 », « 2024 »), sans séparateur de milliers.
    static func yearText(_ year: Int) -> String { String(format: "%04d", year) }

    /// Le nom du dossier de mois : deux chiffres.
    static func folderText(month: Int) -> String { String(format: "%02d", month) }

    static func monthName(_ month: Int) -> String {
        guard PeriodRules.monthRange.contains(month) else { return folderText(month: month) }
        return monthNames[month - 1]
    }

    /// Nombre à droite de la ligne ; « 6… » tant qu'il peut changer.
    static func count(_ count: Int, provisional: Bool) -> String { number(count) + (provisional ? "…" : "") }

    private static func photos(_ count: Int, provisional: Bool) -> String {
        provisional ? L10n.text("PeriodText.provisionalCount") : Format.photoCount(count)
    }

    // MARK: - Accessibilité des lignes

    /// « Bibliothèque X, 29 photos, arbre des périodes déplié » (ou « replié »).
    static func libraryLabel(name: String, count: Int, collapsed: Bool, provisional: Bool) -> String {
        if collapsed { return L10n.text("PeriodText.libraryLabel.collapsed", name, photos(count, provisional: provisional)) }
        return L10n.text("PeriodText.libraryLabel.expanded", name, photos(count, provisional: provisional))
    }

    static func libraryChevronLabel(collapsed: Bool) -> String {
        collapsed ? L10n.text("PeriodText.deplierArbrePeriodes") : L10n.text("PeriodText.replierArbrePeriodes")
    }

    /// « 2024, 11 photos, repliée » ou « dépliée », « sélectionnée » si c'est la vue.
    static func yearLabel(year: Int, count: Int, expanded: Bool, selected: Bool, provisional: Bool) -> String {
        if expanded && selected { return L10n.text("PeriodText.yearLabel.expandedSelected", yearText(year), photos(count, provisional: provisional)) }
        if expanded { return L10n.text("PeriodText.yearLabel.expanded", yearText(year), photos(count, provisional: provisional)) }
        if selected { return L10n.text("PeriodText.yearLabel.collapsedSelected", yearText(year), photos(count, provisional: provisional)) }
        return L10n.text("PeriodText.yearLabel.collapsed", yearText(year), photos(count, provisional: provisional))
    }

    static func yearChevronLabel(year: Int, expanded: Bool) -> String {
        if expanded { return L10n.text("PeriodText.yearChevronLabel.collapse", yearText(year)) }
        return L10n.text("PeriodText.yearChevronLabel.expand", yearText(year))
    }

    /// « Mars 2024, 8 photos », « sélectionnée » si c'est la vue.
    static func monthLabel(year: Int, month: Int, count: Int, selected: Bool, provisional: Bool) -> String {
        if selected { return L10n.text("PeriodText.monthLabel.selected", monthName(month), yearText(year), photos(count, provisional: provisional)) }
        return L10n.text("PeriodText.monthLabel.normal", monthName(month), yearText(year), photos(count, provisional: provisional))
    }

    /// « 2024, sans mois, 2 photos ».
    static func withoutMonthLabel(year: Int, count: Int, selected: Bool, provisional: Bool) -> String {
        if selected { return L10n.text("PeriodText.withoutMonthLabel.selected", yearText(year), photos(count, provisional: provisional)) }
        return L10n.text("PeriodText.withoutMonthLabel.normal", yearText(year), photos(count, provisional: provisional))
    }

    /// « Hors structure, 5 photos ».
    static func outsideLabel(count: Int, selected: Bool, provisional: Bool) -> String {
        if selected { return L10n.text("PeriodText.outsideLabel.selected", photos(count, provisional: provisional)) }
        return L10n.text("PeriodText.outsideLabel.normal", photos(count, provisional: provisional))
    }

    // MARK: - Barre de la vue

    /// La période en toutes lettres, pour la barre et l'annonce : « mars 2024 », « 2024 », « 2024, sans mois »,
    /// « hors structure ».
    static func name(_ selection: PeriodSelection) -> String {
        switch selection {
        case let .month(year, month): return L10n.text("PeriodText.name.month", monthName(month).lowercased(with: AppLocale.formatting), yearText(year))
        case let .year(year): return yearText(year)
        case let .yearWithoutMonth(year): return L10n.text("PeriodText.name.withoutMonth", yearText(year))
        case .outside: return L10n.text("PeriodText.name.outside")
        }
    }

    /// « Période (dossiers) : mars 2024 · 8 photos sur 29 » (+ mention de lecture en cours).
    static func bar(_ selection: PeriodSelection, shown: Int, total: Int, partial: Bool) -> String {
        return partial
            ? L10n.text("PeriodText.bar.partial", name(selection), Format.photoCount(shown), number(total))
            : L10n.text("PeriodText.bar", name(selection), Format.photoCount(shown), number(total))
    }

    /// Ce que la période contient, et ce qu'elle n'utilise pas.
    static func tooltip(_ selection: PeriodSelection) -> String {
        switch selection {
        case let .month(year, month):
            return L10n.text("PeriodText.tooltip.month", yearText(year), folderText(month: month))
        case let .year(year):
            return L10n.text("PeriodText.tooltip.year", yearText(year))
        case let .yearWithoutMonth(year):
            return L10n.text("PeriodText.tooltip.withoutMonth", yearText(year))
        case .outside:
            return L10n.text("PeriodText.tooltip.outside")
        }
    }

    static func barAccessibility(_ selection: PeriodSelection, shown: Int, total: Int, partial: Bool) -> String {
        L10n.text("PeriodText.barAccessibility", bar(selection, shown: shown, total: total, partial: partial), tooltip(selection))
    }

    /// « Période mars 2024. 8 photos sur 29. »
    static func announcement(_ selection: PeriodSelection, shown: Int, total: Int) -> String {
        L10n.text("PeriodText.announcement", name(selection), Format.photoCount(shown), number(total))
    }

    static func leftAnnouncement(total: Int) -> String { L10n.text("PeriodText.leftAnnouncement", Format.photoCount(total)) }
}

// MARK: - Barre latérale

// Règle de disposition (régression de la slice 003) : aucun `.fixedSize(horizontal: false, vertical: true)` ;
// chaque ligne tient sur une seule ligne, tronquée au milieu si nécessaire ; l'indentation ne pousse jamais le
// nombre hors de la barre ; le chevron et le texte sont deux zones de clic distinctes.

/// Largeur de la zone du chevron, et cran d'indentation : les mois s'alignent sous le texte de l'année.
enum PeriodMetrics {
    static let chevronWidth: CGFloat = SidebarMetrics.chevronWidth
    /// Marge à gauche du chevron d'une année.
    static let chevronInset: CGFloat = 10
    /// Où commence la zone du texte d'une année (après son chevron).
    static let yearIndent: CGFloat = chevronInset + chevronWidth
    /// Les mois et « Sans mois » sont un cran à droite du texte de l'année.
    static let monthIndent: CGFloat = yearIndent + 14
}

/// L'arbre des périodes de la bibliothèque affichée, immédiatement sous sa ligne. Ne s'affiche que s'il existe
/// (`AppModel.hasPeriodTree`) et n'est pas replié : l'appelant en décide.
struct PeriodTreeView: View {
    @ObservedObject var model: AppModel
    /// Bibliothèque absente ou inaccessible : les nombres sont ceux du catalogue.
    let fromCatalog: Bool

    var body: some View {
        let provisional = model.arePeriodCountsProvisional
        VStack(alignment: .leading, spacing: 2) {
            ForEach(model.periodIndex.years, id: \.year) { node in
                YearRowView(
                    node: node,
                    expanded: model.isYearExpanded(node.year),
                    selection: model.activePeriod,
                    provisional: provisional,
                    fromCatalog: fromCatalog,
                    toggle: { model.toggleYear(node.year) },
                    select: { model.selectPeriod($0) }
                )
            }
            if model.periodIndex.outsideCount > 0 {
                PeriodRowButton(
                    title: PeriodText.outsideTitle,
                    count: model.periodIndex.outsideCount,
                    indent: PeriodMetrics.chevronInset,
                    selected: model.activePeriod == .outside,
                    provisional: provisional,
                    help: helpText(.outside),
                    label: PeriodText.outsideLabel(
                        count: model.periodIndex.outsideCount, selected: model.activePeriod == .outside, provisional: provisional
                    ),
                    action: { model.selectPeriod(.outside) }
                )
            }
        }
    }

    private func helpText(_ selection: PeriodSelection) -> String {
        PeriodText.tooltip(selection) + (fromCatalog ? " " + PeriodText.catalogHelp : "")
    }
}

/// Une année : chevron (plie ses mois) et texte (choisit l'année), puis ses mois et « Sans mois ».
private struct YearRowView: View {
    let node: YearNode
    let expanded: Bool
    let selection: PeriodSelection?
    let provisional: Bool
    let fromCatalog: Bool
    let toggle: () -> Void
    let select: (PeriodSelection) -> Void

    var body: some View {
        let yearSelected = selection == .year(node.year)
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                Button(action: toggle) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: PeriodMetrics.chevronWidth, height: SidebarMetrics.yearChevronHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(PeriodText.yearChevronLabel(year: node.year, expanded: expanded))
                .help(PeriodText.yearChevronLabel(year: node.year, expanded: expanded))
                .background(LayoutMarker(name: "sidebar-year-chevron", label: PeriodText.yearText(node.year)))
                .padding(.leading, PeriodMetrics.chevronInset)

                PeriodRowButton(
                    title: PeriodText.yearText(node.year),
                    count: node.count,
                    indent: 0,
                    selected: yearSelected,
                    provisional: provisional,
                    help: help(.year(node.year)),
                    label: PeriodText.yearLabel(
                        year: node.year, count: node.count, expanded: expanded, selected: yearSelected, provisional: provisional
                    ),
                    action: { select(.year(node.year)) }
                )
            }
            if expanded {
                ForEach(node.months, id: \.month) { month in
                    let monthSelection = PeriodSelection.month(year: node.year, month: month.month)
                    PeriodRowButton(
                        title: PeriodText.monthName(month.month),
                        count: month.count,
                        indent: PeriodMetrics.monthIndent,
                        selected: selection == monthSelection,
                        provisional: provisional,
                        help: help(monthSelection),
                        label: PeriodText.monthLabel(
                            year: node.year, month: month.month, count: month.count,
                            selected: selection == monthSelection, provisional: provisional
                        ),
                        action: { select(monthSelection) }
                    )
                }
                if node.withoutMonthCount > 0 {
                    let withoutSelection = PeriodSelection.yearWithoutMonth(node.year)
                    PeriodRowButton(
                        title: PeriodText.withoutMonthTitle,
                        count: node.withoutMonthCount,
                        indent: PeriodMetrics.monthIndent,
                        selected: selection == withoutSelection,
                        provisional: provisional,
                        help: help(withoutSelection),
                        label: PeriodText.withoutMonthLabel(
                            year: node.year, count: node.withoutMonthCount,
                            selected: selection == withoutSelection, provisional: provisional
                        ),
                        action: { select(withoutSelection) }
                    )
                }
            }
        }
    }

    private func help(_ selection: PeriodSelection) -> String {
        PeriodText.tooltip(selection) + (fromCatalog ? " " + PeriodText.catalogHelp : "")
    }
}

/// Une ligne de l'arbre : texte tronqué au milieu, nombre à droite à chasse fixe, fond « sélectionné » quand
/// c'est la vue affichée.
private struct PeriodRowButton: View {
    let title: String
    let count: Int
    let indent: CGFloat
    let selected: Bool
    let provisional: Bool
    let help: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: SidebarMetrics.iconGap) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .background(LayoutMarker(name: "sidebar-name", label: title))
                Spacer(minLength: 4)
                SidebarCount(text: PeriodText.count(count, provisional: provisional))
            }
            .padding(.horizontal, SidebarMetrics.rowTrailing)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 7).fill(selected ? Theme.selectedRow : Color.clear))
            .contentShape(Rectangle())
            .background(LayoutMarker(name: "sidebar-period-row", label: title, value: selected ? "selected" : ""))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .padding(.leading, indent)
        .help(help)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : [.isButton])
    }
}

// MARK: - Barre de la vue d'une période

/// « Période (dossiers) : mars 2024 · 8 photos sur 29 » et « Toute la bibliothèque », même disposition que la
/// barre d'une personne ou d'une collection.
struct PeriodBar: View {
    @ObservedObject var model: AppModel
    let selection: PeriodSelection

    var body: some View {
        let partial = model.arePeriodCountsProvisional
        let text = PeriodText.bar(
            selection, shown: model.displayedPhotoCount, total: model.libraryPhotoCount, partial: partial
        )
        HStack(spacing: 8) {
            Text(text)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .help(PeriodText.tooltip(selection))
                .accessibilityLabel(PeriodText.barAccessibility(
                    selection, shown: model.displayedPhotoCount, total: model.libraryPhotoCount, partial: partial
                ))
            Button { model.leavePeriod() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).accessibilityHidden(true)
                    Text(PeriodText.leave)
                }
            }
            .buttonStyle(QuietButtonStyle())
            .focusable(false)
            .accessibilityLabel(L10n.text("PeriodBar.quitterPeriodeRevenirTouteBibliotheque"))
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 3)
        .background(Theme.selectedRow.opacity(0.6), in: RoundedRectangle(cornerRadius: 9))
    }
}
