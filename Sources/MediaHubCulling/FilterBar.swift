import AppKit
import CullingCore
import CullingMedia
import SwiftUI

// Slice 024 : filtres combinables (`specs/024-combinable-filters/spec.md`). Les critères se combinent par ET ;
// ils s'appliquent dans la vue courante et ne la quittent jamais.
//
// Slice 026 : l'en-tête est compact (nom et compteur, puis recherche et « Filtres »). Les contrôles de critères
// (Décision, Étoiles, Mots-clés, Autres filtres) sont dans le panneau « Filtrer les photos », qui travaille sur un
// brouillon et ne change rien tant qu'on n'appuie pas sur « Appliquer »
// (`specs/026-compact-filter-header/contracts/en-tete.md`). Les pastilles et la recherche restent immédiates.
// Slice 034 : « Trier » et « Affichage » suivent « Filtres ». Le sens et le mode sont une préférence d'interface.

/// Textes de la barre. Purs, donc testables sans fenêtre.
enum FilterBarText {
    static var decisions: String { L10n.text("FilterBarText.decisions") }
    static var stars: String { L10n.text("FilterBarText.stars") }
    static var keywords: String { L10n.text("FilterBarText.keywords") }
    static var more: String { L10n.text("FilterBarText.more") }
    static var searchPlaceholder: String { L10n.text("FilterBarText.searchPlaceholder") }
    static var clearAll: String { L10n.text("FilterBarText.clearAll") }
    static var save: String { L10n.text("FilterBarText.save") }
    static var removeStars: String { L10n.text("FilterBarText.removeStars") }
    static var formatSection: String { L10n.text("FilterBarText.formatSection") }
    static var noResult: String { L10n.text("FilterBarText.noResult") }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(AppLocale.formatting))
    }

    /// « 42 photos sur 3 336 ».
    static func count(shown: Int, total: Int) -> String {
        L10n.text("FilterBarText.sur", Format.photoCount(shown), number(total))
    }

    /// Sans couple : le compteur déjà livré. Avec au moins un couple : prises de vue et fichiers.
    static func headerCount(
        entries: Int, filesInResult: Int, libraryFiles: Int, couplePresent: Bool, filtersEmpty: Bool
    ) -> String {
        guard couplePresent else {
            return filtersEmpty ? Format.photoCount(libraryFiles) : count(shown: entries, total: libraryFiles)
        }
        return captureCount(
            entries: entries, files: filesInResult, total: libraryFiles == filesInResult ? nil : libraryFiles
        )
    }

    static func captureCount(entries: Int, files: Int) -> String {
        captureCount(entries: entries, files: files, total: nil)
    }

    private static func captureCount(entries: Int, files: Int, total: Int?) -> String {
        let entriesLabel = number(entries)
        let filesLabel = number(files)
        let totalLabel = total.map(number)
        switch (entries > 1, files > 1) {
        case (false, false):
            if let totalLabel { return L10n.text("FilterBarText.captureCount.singleEntrySingleFileInLibrary", entriesLabel, filesLabel, totalLabel) }
            return L10n.text("FilterBarText.captureCount.singleEntrySingleFile", entriesLabel, filesLabel)
        case (false, true):
            if let totalLabel { return L10n.text("FilterBarText.captureCount.singleEntryManyFilesInLibrary", entriesLabel, filesLabel, totalLabel) }
            return L10n.text("FilterBarText.captureCount.singleEntryManyFiles", entriesLabel, filesLabel)
        case (true, false):
            if let totalLabel { return L10n.text("FilterBarText.captureCount.manyEntriesSingleFileInLibrary", entriesLabel, filesLabel, totalLabel) }
            return L10n.text("FilterBarText.captureCount.manyEntriesSingleFile", entriesLabel, filesLabel)
        case (true, true):
            if let totalLabel { return L10n.text("FilterBarText.captureCount.manyEntriesManyFilesInLibrary", entriesLabel, filesLabel, totalLabel) }
            return L10n.text("FilterBarText.captureCount.manyEntriesManyFiles", entriesLabel, filesLabel)
        }
    }

    /// Texte d'une chip : le critère, sans fioriture.
    static func chipTitle(_ chip: AppModel.FilterChip, filters: FilterCriteria) -> String {
        switch chip {
        case let .decision(choice): return CoreModelL10n.decisionChoiceTitle(choice)
        case .stars: return filters.stars.map(CoreModelL10n.filterStarsTitle) ?? ""
        case .keyword: return (filters.keyword ?? []).joined(separator: " › ")
        case .name: return L10n.text("FilterBarText.nom", filters.name)
        case let .format(format): return format.title
        case .captureDays: return filters.captureDays.map(FilterDateText.title) ?? ""
        case .nearby: return filters.nearby.map(NearbyFilterText.chipTitle) ?? ""
        case .content, .similarPhoto: return ""
        }
    }

    static func chipLabel(_ chip: AppModel.FilterChip, filters: FilterCriteria) -> String {
        switch chip {
        case .content, .similarPhoto:
            return ""
        default:
            return L10n.text("FilterBarText.retirerFiltre", chipTitle(chip, filters: filters))
        }
    }

    /// Annonce vocale quand les filtres changent.
    static func announcement(filters: FilterCriteria, shown: Int, total: Int) -> String {
        if filters.isEmpty { return L10n.text("FilterBarText.filtresRetires", Format.photoCount(total)) }
        return L10n.text("FilterBarText.filtres", CoreModelL10n.filterCriteriaSummary(filters), count(shown: shown, total: total))
    }

    static func decisionLabel(_ choice: DecisionChoice, selected: Bool) -> String {
        selected ? L10n.text("FilterBarText.coche", CoreModelL10n.decisionChoiceTitle(choice)) : CoreModelL10n.decisionChoiceTitle(choice)
    }

    // MARK: Slice 026

    static var filtersButton: String { L10n.text("FilterBarText.filtersButton") }
    static var panelTitle: String { L10n.text("FilterBarText.panelTitle") }
    static var apply: String { L10n.text("FilterBarText.apply") }
    static var close: String { L10n.text("FilterBarText.close") }
    static var otherFilters: String { L10n.text("FilterBarText.otherFilters") }
    static var saveShort: String { L10n.text("FilterBarText.saveShort") }
    static var saveAccessibility: String { L10n.text("FilterBarText.saveAccessibility") }
    static var decisionSection: String { L10n.text("FilterBarText.decisionSection") }
    static var starsSection: String { L10n.text("FilterBarText.starsSection") }
    static var keywordsSection: String { L10n.text("FilterBarText.keywordsSection") }
    static var allDecisions: String { L10n.text("FilterBarText.allDecisions") }
    static var allStars: String { L10n.text("FilterBarText.allStars") }
    static var allKeywords: String { L10n.text("FilterBarText.allKeywords") }
    static var noFormat: String { L10n.text("FilterBarText.noFormat") }
    static var removeKeyword: String { L10n.text("FilterBarText.removeKeyword") }
    static var savePromptTitle: String { L10n.text("FilterBarText.savePromptTitle") }
    static var applyThenSave: String { L10n.text("FilterBarText.applyThenSave") }
    static var saveApplied: String { L10n.text("FilterBarText.saveApplied") }
    static var cancel: String { L10n.text("FilterBarText.cancel") }

    /// Valeur lue sur « Filtres » : le nombre de conditions appliquées, jamais le brouillon.
    static func badgeValue(_ count: Int) -> String {
        if count == 0 { return L10n.text("FilterBarText.badgeValue.zero") }
        return L10n.plural("FilterBarText.badgeValue", count: count, arguments: L10n.number(count))
    }

    /// Titre d'une section du panneau : ce que le brouillon contient, ou le libellé d'absence (qui n'est pas une valeur).
    static func decisionSummary(_ decisions: Set<DecisionChoice>) -> String {
        decisions.isEmpty ? allDecisions : DecisionChoice.allCases.filter(decisions.contains).map(CoreModelL10n.decisionChoiceTitle).joined(separator: ", ")
    }

    static func starsSummary(_ choice: NoteFilterChoice?) -> String {
        choice.map(CoreModelL10n.filterStarsTitle) ?? allStars
    }

    static func keywordSummary(_ keyword: [String]?) -> String {
        keyword.map { $0.joined(separator: " › ") } ?? allKeywords
    }

    static func formatsSummary(_ formats: Set<FileFormat>) -> String {
        FileFormat.allCases.filter(formats.contains).map(\.title).joined(separator: ", ")
    }

    /// Mention lue par VoiceOver sur une section qui porte un critère : l'état n'est pas que la couleur.
    static func sectionValue(summary: String, active: Bool, expanded: Bool) -> String {
        switch (active, expanded) {
        case (true, true): return L10n.text("FilterBarText.sectionValue.activeExpanded", summary)
        case (true, false): return L10n.text("FilterBarText.sectionValue.activeCollapsed", summary)
        case (false, true): return L10n.text("FilterBarText.sectionValue.expanded", summary)
        case (false, false): return L10n.text("FilterBarText.sectionValue.collapsed", summary)
        }
    }
}


// MARK: - Disposition

/// Clé de disposition : l'élément s'étire jusqu'au bout de sa rangée (la recherche).
private struct FlowGrows: LayoutValueKey {
    static let defaultValue = false
}

extension View {
    /// Dans un `FlowLayout`, étire cet élément sur la place restante de sa rangée.
    func flowGrows() -> some View { layoutValue(key: FlowGrows.self, value: true) }
}

/// Rangée qui passe à la ligne quand la largeur manque : à 1 020 pt de fenêtre, la colonne centrale n'a
/// guère plus de 430 pt et les contrôles ne tiennent pas toujours sur une seule rangée.
/// Sans proposition de largeur, la taille minimale reste celle du plus grand élément : elle ne grandit
/// ni en largeur ni en hauteur avec le nombre de contrôles. À la largeur réelle, les éléments passent à la ligne.
/// Un élément marqué `flowGrows()` prend le reste de sa rangée.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8
    /// Propose à chaque élément la hauteur de sa rangée : un élément extensible en hauteur (bouton d'en-tête)
    /// prend la hauteur du plus haut de sa rangée (le champ de recherche).
    var stretchesRowHeight = false

    private func arrange(_ subviews: Subviews, maxWidth: CGFloat) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var rows: [Int] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var used: CGFloat = 0
        var row = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if subview[FlowGrows.self] {
                // Largeur minimale du champ : un long texte ne pousse pas les boutons à la ligne.
                let lineHeight = size.height
                size.width = 170
                size.height = lineHeight
            }
            if maxWidth > 0, size.width > maxWidth {
                size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
                size.width = min(size.width, maxWidth)
            }
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
                row += 1
            }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            rows.append(row)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            used = max(used, x - spacing)
        }
        var width = used
        if maxWidth > 0, maxWidth.isFinite {
            var stretched = false
            for current in Set(rows) {
                let indices = frames.indices.filter { rows[$0] == current }
                guard let grower = indices.first(where: { subviews[$0][FlowGrows.self] }),
                      let last = indices.last else { continue }
                let slack = maxWidth - frames[last].maxX
                guard slack > 0 else { continue }
                frames[grower].size.width += slack
                for later in indices where later > grower { frames[later].origin.x += slack }
                stretched = true
            }
            if stretched { width = maxWidth }
        }
        if stretchesRowHeight {
            // Hauteur mesurée à la largeur finale : la hauteur idéale du champ, sans largeur proposée, dépasse sa
            // hauteur réelle. Les rangées suivantes se décalent si une rangée change de hauteur.
            var rowHeights: [Int: CGFloat] = [:]
            for index in frames.indices {
                let measured = subviews[index].sizeThatFits(ProposedViewSize(width: frames[index].width, height: nil)).height
                rowHeights[rows[index]] = max(rowHeights[rows[index]] ?? 0, measured)
            }
            var top: CGFloat = 0
            for current in rowHeights.keys.sorted() {
                let height = rowHeights[current] ?? 0
                for index in frames.indices where rows[index] == current {
                    frames[index].origin.y = top
                    frames[index].size.height = height
                }
                top += height + rowSpacing
            }
            y = max(0, top - rowSpacing)
            rowHeight = 0
        }
        return (frames, CGSize(width: width, height: frames.isEmpty ? 0 : y + rowHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        if let width = proposal.width, width > 0, width.isFinite {
            return arrange(subviews, maxWidth: width).size
        }
        var width: CGFloat = 0
        var height: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if subview[FlowGrows.self] {
                let lineHeight = size.height
                size.width = 170
                size.height = lineHeight
            }
            width = max(width, size.width)
            height = max(height, size.height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arranged = arrange(subviews, maxWidth: bounds.width)
        for (subview, frame) in zip(subviews, arranged.frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }
}

// MARK: - Ancrages

/// Où est l'en-tête, pour poser le panneau et le voile dans la même fenêtre.
struct FilterPanelAnchors {
    var header: Anchor<CGRect>?
}

struct FilterPanelAnchorKey: PreferenceKey {
    static let defaultValue = FilterPanelAnchors()
    static func reduce(value: inout FilterPanelAnchors, nextValue: () -> FilterPanelAnchors) {
        let next = nextValue()
        if let header = next.header { value.header = header }
    }
}

// MARK: - Deuxième ligne de l'en-tête

/// Recherche (extensible), « Filtres », « Trier » et « Affichage ». Sur une ligne quand la place y suffit.
struct FilterSearchRow: View {
    @ObservedObject var model: AppModel

    var body: some View {
        FlowLayout(spacing: 8, rowSpacing: 8, stretchesRowHeight: true) {
            FilterSearchField(model: model).flowGrows()
            FiltersButton(model: model)
            HeaderMenuButton(
                model: model, title: L10n.text("FilterSearchRow.sortTitle"), systemImage: "arrow.up.arrow.down",
                marker: "sort-button", menu: .sort, optionMarker: "sort-option",
                value: model.sortMenuAccessibilityValue,
                choices: model.sortMenuChoices
            )
            HeaderMenuButton(
                model: model, title: L10n.text("FilterSearchRow.affichage"),
                systemImage: model.displayMode == .list ? "list.bullet" : "square.grid.2x2",
                marker: "display-button", menu: .display, optionMarker: "display-option",
                value: model.displayMode == .list ? L10n.text("FilterSearchRow.liste") : L10n.text("FilterSearchRow.vignettes"),
                choices: [
                    PresentationChoice(id: .thumbnails, title: L10n.text("FilterSearchRow.vignettes"), selected: model.displayMode == .thumbnails) {
                        model.setDisplayMode(.thumbnails)
                    },
                    PresentationChoice(id: .list, title: L10n.text("FilterSearchRow.liste"), selected: model.displayMode == .list) {
                        model.setDisplayMode(.list)
                    },
                ]
            )
        }
        .zIndex(model.openPresentationMenu == nil ? 0 : 2)
    }
}

struct PresentationChoice: Identifiable {
    enum ID: Hashable { case thumbnails, list, relevance, ascending, descending }

    let id: ID
    let title: String
    let selected: Bool
    let action: () -> Void
}

/// Bouton d'en-tête aux mêmes métriques que « Filtres ». Le menu ouvert prend le cuivre et la pêche.
struct HeaderMenuButton: View {
    @ObservedObject var model: AppModel
    let title: String
    let systemImage: String
    let marker: String
    let menu: LibraryPresentationMenu
    let optionMarker: String
    let value: String
    let choices: [PresentationChoice]
    @FocusState private var focused: Bool

    var body: some View {
        let open = model.openPresentationMenu == menu
        Button { model.togglePresentationMenu(menu) } label: {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 14, height: 12)
                .accessibilityHidden(true)
                Text(title).lineLimit(1)
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(open ? Theme.peach : Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxHeight: .infinity)
            .background(open ? Theme.copper.opacity(0.18) : Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(open ? Theme.copper : Theme.separator, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focused)
        .overlay(alignment: .bottomLeading) {
            if open {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(choices) { choice in
                        FilterOptionRow(title: choice.title, selected: choice.selected, action: choice.action)
                            .background(LayoutMarker(
                                name: optionMarker, label: choice.title, value: choice.selected ? L10n.text("HeaderMenuButton.choisi") : ""
                            ))
                    }
                }
                .padding(4)
                .frame(width: 168, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.separator, lineWidth: 1))
                // Le menu s'ouvre 6 pt sous le bouton, quelle que soit sa hauteur.
                .alignmentGuide(.bottom) { $0[.top] - 6 }
                .onExitCommand { model.closePresentationMenu() }
            }
        }
        .background(LayoutMarker(name: marker, label: title, value: value))
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .help(menu == .sort ? L10n.text("HeaderMenuButton.sortHelp") : L10n.text("HeaderMenuButton.displayHelp"))
    }
}

/// « Filtres » : ouvre le panneau, avec un badge qui compte les conditions **appliquées** (les pastilles), masqué à zéro.
struct FiltersButton: View {
    @ObservedObject var model: AppModel
    /// Ouverture et jeton de focus : la session du panneau (slice 065).
    @ObservedObject private var panel: FilterPanelModel
    @FocusState private var focused: Bool

    init(model: AppModel) {
        self.model = model
        _panel = ObservedObject(wrappedValue: model.filterPanelModel)
    }

    var body: some View {
        let count = model.appliedFilterCount
        let open = panel.isOpen
        let active = count > 0 || open
        Button { model.toggleFilterPanel() } label: {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3").accessibilityHidden(true)
                Text(FilterBarText.filtersButton).lineLimit(1)
                if count > 0 {
                    Text(L10n.number(count))
                        .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                        .foregroundStyle(Color(hex: 0x2B1810))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Theme.peach, in: Capsule())
                        .background(LayoutMarker(name: "filters-badge", label: "\(count)"))
                        .accessibilityHidden(true)
                }
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(active ? Theme.peach : Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxHeight: .infinity)
            .background(active ? Theme.copper.opacity(0.18) : Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Theme.copper : Theme.separator, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focused)
        .onChange(of: panel.filtersButtonFocusToken) { _, _ in focused = true }
        .background(LayoutMarker(
            name: "filters-button", label: FilterBarText.filtersButton,
            value: count > 0 ? FilterBarText.badgeValue(count) : ""
        ))
        .accessibilityLabel(FilterBarText.filtersButton)
        .accessibilityValue(count > 0 ? FilterBarText.badgeValue(count) : "")
        .accessibilityHint(open ? L10n.text("FiltersButton.fermePanneauSansAppliquer") : L10n.text("FiltersButton.ouvrePanneauPourChoisirCriteres"))
        .help(L10n.text("FiltersButton.choisirCriteresDecisionEtoilesMotsCles"))
    }
}

/// « Collection intelligente… » de l'en-tête : la même demande que celle du panneau.
struct SmartCollectionHeaderButton: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button { model.requestSavingSmartCollection() } label: {
            HStack(spacing: 6) {
                Image(systemName: "folder.badge.plus").accessibilityHidden(true)
                Text(FilterBarText.saveShort).lineLimit(1)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .focusable(false)
        .background(LayoutMarker(name: "save-smart-collection", label: FilterBarText.saveAccessibility))
        .accessibilityLabel(FilterBarText.saveAccessibility)
        .disabled(!model.canSaveCollection)
        .help(model.smartCollectionSaveHelp)
    }
}

/// Une ligne de choix : coche à gauche quand le critère est posé, surlignage au survol.
struct FilterOptionRow: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.copper)
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(hovering ? Theme.selectedRow : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovering = $0 }
        .background(LayoutMarker(name: "filter-option", label: title, value: selected ? L10n.text("FilterOptionRow.choisi") : ""))
        .accessibilityLabel(title)
        .accessibilityValue(selected ? L10n.text("FilterOptionRow.choisi") : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}


/// Champ de recherche à deux modes. Nom : filtre immédiat. Contenu : validation à l'Entrée, aucune requête à la frappe.
struct FilterSearchField: View {
    @ObservedObject var model: AppModel
    @FocusState private var focused: Bool

    private var fieldText: Binding<String> {
        Binding(
            get: {
                model.filterSearchMode == .name ? model.filterSearchText : model.contentSearchDraftText
            },
            set: { new in
                if model.filterSearchMode == .name {
                    model.setFilterSearchText(new)
                } else {
                    model.setContentSearchDraftText(new)
                }
            }
        )
    }

    private var showsClear: Bool {
        model.filterSearchMode == .name ? !model.filterSearchText.isEmpty : !model.contentSearchDraftText.isEmpty
    }

    private var placeholder: String {
        model.filterSearchMode == .name
            ? ContentSearchText.Mode.namePlaceholder
            : ContentSearchText.Mode.contentPlaceholder
    }

    private var fieldActive: Bool {
        model.filterSearchMode == .name ? !model.filters.name.isEmpty : model.isContentSearchActive
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            modeSelector
            TextField(placeholder, text: fieldText)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textPrimary)
                // Une ligne : étroit, le champ ne double pas de hauteur et ne déborde pas de l'en-tête.
                .lineLimit(1)
                .focused($focused)
                .onSubmit { model.submitFilterSearchField() }
                .onExitCommand { model.leaveFilterSearch() }
                .accessibilityLabel(
                    model.filterSearchMode == .name
                        ? L10n.text("FilterSearchField.rechercherFichierParSonNom")
                        : L10n.text("FilterSearchField.decrireQueMontrePhotoPourRecherche")
                )
            if model.filterSearchMode == .content {
                Button { model.isContentSearchLimitsPresented = true } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(ContentSearchText.limitsFieldAccessibility)
                .background(LayoutMarker(name: "content-search-limits-field", label: ContentSearchText.limitsTitle))
            }
            if showsClear {
                Button { model.clearActiveSearchFieldDraft() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(L10n.text("FilterSearchField.effacerBrouillon"))
            }
        }
        .sheet(isPresented: $model.isContentSearchLimitsPresented) {
            ContentSearchLimitsSheet()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minWidth: 170, idealWidth: 220, maxWidth: .infinity)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(focused ? Theme.copper : (fieldActive ? Theme.copper.opacity(0.8) : Theme.separator), lineWidth: 1)
                .allowsHitTesting(false)
        )
        .background(LayoutMarker(name: "filter-search-field", value: fieldActive ? L10n.text("FilterSearchField.actif") : ""))
        .onChange(of: focused) { _, new in model.setFilterSearchFocused(new) }
        .onChange(of: model.isFilterSearchFocused) { _, new in if !new, focused { focused = false } }
        .onDisappear { model.setFilterSearchFocused(false) }
    }

    private var modeSelector: some View {
        HStack(spacing: 0) {
            modeButton(
                title: ContentSearchText.Mode.name, mode: .name, marker: "search-mode-name"
            )
            modeButton(
                title: ContentSearchText.Mode.content, mode: .content, marker: "search-mode-content"
            )
        }
        .padding(2)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.separator, lineWidth: 1))
        .accessibilityElement(children: .contain)
    }

    private func modeButton(title: String, mode: ContentSearchFieldMode, marker: String) -> some View {
        let active = model.filterSearchMode == mode
        return Button { model.setFilterSearchMode(mode) } label: {
            Text(title)
                .font(.system(size: 11, weight: active ? .bold : .regular))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .overlay(alignment: .bottom) {
                    if active {
                        Rectangle()
                            .fill(Theme.copper)
                            .frame(height: 2)
                            .padding(.horizontal, 4)
                    }
                }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .background(LayoutMarker(name: marker, label: ContentSearchText.Mode.accessibilityLabel(mode: title), value: active ? L10n.text("FilterSearchField.selectionne") : ""))
        .accessibilityLabel(ContentSearchText.Mode.accessibilityLabel(mode: title))
        .accessibilityValue(active ? L10n.text("FilterSearchField.selectionne") : "")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: - Chips

/// Une chip par critère actif, retirable seule, et « Tout effacer ». Tout effacer retire les filtres ; la vue
/// (collection, personne, période) reste affichée.
struct FilterChips: View {
    @ObservedObject var model: AppModel

    var body: some View {
        let statusActions = model.contentSearchStatusLineModel?.actions.filter { $0 != .clearContentSearch } ?? []
        HStack(alignment: .center, spacing: 8) {
            FlowLayout(spacing: 8, rowSpacing: 6) {
                ForEach(model.filterChips, id: \.self) { chip in
                    if chip == .nearby { NearbyFilterChip(model: model) } else { chipView(chip) }
                }
            }
            .frame(maxWidth: model.isProximitySearchActive ? nil : .infinity, alignment: .leading)
            // Les pastilles passent avant la ligne d'état : sans priorité, le `HStack` leur donne une part égale,
            // trop étroite, et elles s'empilent une par rangée.
            .layoutPriority(1)
            if model.isContentSearchActive {
                ContentSearchStatusLine(
                    model: model, includeOuterBanner: false, includeNominalRow: true, nominalOmitsClear: true
                )
                // Plancher : quand la place manque, les pastilles passent à la ligne plutôt que d'écraser l'état.
                .frame(minWidth: 160, maxWidth: .infinity, alignment: .leading)
                if !statusActions.isEmpty {
                    Rectangle()
                        .fill(Theme.separator)
                        .frame(width: 1, height: 14)
                        .accessibilityHidden(true)
                }
            }
            if model.isSimilarPhotoSearchActive {
                SimilarPhotoSearchStatusLine(model: model)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button { model.clearAllFilters() } label: {
                Text(FilterBarText.clearAll)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .fixedSize()
            .background(LayoutMarker(name: "filters-clear-all", label: FilterBarText.clearAll))
            .accessibilityLabel(L10n.text("FilterChips.toutEffacerRetirerTousFiltres"))
            .help(L10n.text("FilterChips.retireFiltresSansQuitterVue"))
        }
        .background(LayoutMarker(name: "filter-chips"))
    }

    private func chipView(_ chip: AppModel.FilterChip) -> some View {
        let title: String
        let accessibility: String
        switch chip {
        case .content:
            title = model.contentSearchChipText ?? ""
            accessibility = ContentSearchText.Chip.accessibilityLabel(
                fullDescription: model.contentSearchController?.activeQueryText ?? ""
            )
        case .similarPhoto:
            let name = model.similarPhotoReferenceName ?? ""
            title = SimilarPhotoSearchText.chipTitle(fileName: name)
            accessibility = SimilarPhotoSearchText.chipAccessibilityLabel(fileName: name)
        default:
            title = FilterBarText.chipTitle(chip, filters: model.filters)
            accessibility = FilterBarText.chipLabel(chip, filters: model.filters)
        }
        // Slice 081 : l'aide de la chip de date dit combien de photos sans date sont exclues.
        let help = chip == .captureDays
            ? model.captureDayExclusionText.map { L10n.text("FilterDateText.chipHelp", accessibility, $0) } ?? accessibility
            : accessibility
        return Button { model.removeFilterChip(chip) } label: {
            HStack(spacing: 7) {
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .accessibilityHidden(true)
            }
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Theme.selectedRow, in: Capsule())
            .overlay(Capsule().stroke(Theme.copper.opacity(0.7), lineWidth: 1))
            .frame(maxWidth: 260)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .background(LayoutMarker(name: chip == .content ? "content-search-chip" : chip == .similarPhoto ? "similar-photo-chip" : "filter-chip", label: title))
        .accessibilityLabel(accessibility)
        .help(help)
    }
}

// MARK: - En-tête du résultat (recherche par contenu)

/// Bandeaux prioritaires sous la ligne pastille (047).
struct ContentSearchResultHeader: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.isContentSearchActive {
            ContentSearchStatusLine(model: model, includeOuterBanner: true, includeNominalRow: false)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .background(LayoutMarker(name: "content-search-header", label: model.contentSearchHeaderAccessibilityLabel()))
                .accessibilityElement(children: .contain)
                .accessibilityLabel(model.contentSearchHeaderAccessibilityLabel())
        }
    }
}

@ViewBuilder
private func contentSearchLimitsBody(fontSize: CGFloat = 12) -> some View {
    VStack(alignment: .leading, spacing: 4) {
        Text(ContentSearchText.Limits.approximate)
        Text(ContentSearchText.Limits.noCounting)
        Text(ContentSearchText.Limits.negation)
        Text(ContentSearchText.Limits.names)
        Text(ContentSearchText.Limits.textInImage)
        Text(ContentSearchText.Limits.metadata)
    }
    .font(.system(size: fontSize))
    .foregroundStyle(Theme.textSecondary)
    .padding(.top, fontSize <= 12 ? 4 : 0)
}

struct ContentSearchLimitsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ContentSearchText.limitsTitle)
                .font(.headline)
            contentSearchLimitsBody(fontSize: 13)
            Spacer()
            Button(ContentSearchText.Panel.close) { dismiss() }
                .buttonStyle(PeachButtonStyle())
        }
        .padding(20)
        .frame(width: 420)
        .accessibilityElement(children: .contain)
    }
}

private struct ContentSearchAnalysisStatusRow: View {
    @ObservedObject var model: AppModel
    let presentation: ContentSearchAnalysisPresentation

    var body: some View {
        let analysis = presentation.primaryStatusText
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(analysis)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .accessibilityLabel(presentation.accessibilityLabel)
            ContentSearchAnalysisControlButtons(model: model, presentation: presentation)
            if presentation.showsAnalyzeButton {
                ContentSearchAnalyzeButton(model: model)
            }
        }
        .background(LayoutMarker(name: "content-search-analysis", label: analysis))
    }
}

private struct ContentSearchAnalysisControlButtons: View {
    @ObservedObject var model: AppModel
    var presentation: ContentSearchAnalysisPresentation?

    var body: some View {
        HStack(spacing: 8) {
            if presentation?.showsAutoStartCancelButton == true {
                Button(ContentSearchText.Analysis.autoStartCancel) { model.cancelSemanticAutoStartFromUser() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                    .accessibilityLabel(ContentSearchText.Analysis.autoStartCancelAccessibility)
            }
            if presentation?.showsPauseButton == true {
                Button(ContentSearchText.Analysis.pauseButton) { model.pauseSemanticAnalysis() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                    .accessibilityLabel(ContentSearchText.Analysis.pauseButtonAccessibility)
            }
            if presentation?.showsResumeButton == true {
                Button(ContentSearchText.Analysis.resumeButton) { model.resumeSemanticAnalysis() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                    .accessibilityLabel(ContentSearchText.Analysis.resumeButtonAccessibility)
            }
            if presentation?.showsResumeDespiteSystemButton == true {
                Button(ContentSearchText.Analysis.resumeDespiteSystemButton) {
                    model.requestResumeSemanticAnalysisDespiteSystemConditions()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                .accessibilityLabel(ContentSearchText.Analysis.resumeDespiteSystemAccessibility)
            }
        }
        .confirmationDialog(
            ContentSearchText.Analysis.resumeDespiteSystemButton,
            isPresented: Binding(
                get: { model.isSemanticResumeDespiteSystemConfirmationPresented },
                set: { if !$0 { model.cancelResumeDespiteSystemConfirmation() } }
            ),
            titleVisibility: .visible
        ) {
            Button(ContentSearchText.Analysis.resumeDespiteSystemButton) {
                model.confirmResumeSemanticAnalysisDespiteSystemConditions()
            }
            Button(L10n.text("FilterBarText.cancel"), role: .cancel) { model.cancelResumeDespiteSystemConfirmation() }
        } message: {
            Text(ContentSearchText.Analysis.resumeDespiteSystemWarning)
        }
    }
}

private struct ContentSearchAnalyzeButton: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button(ContentSearchText.analyzeButton) { model.startSemanticIndexing() }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .frame(minWidth: 28, minHeight: 28)
            .accessibilityLabel(ContentSearchText.analyzeButtonAccessibility)
    }
}

struct ContentSearchDetailsPopover: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(ContentSearchText.Details.popoverTitle)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let coverage = model.contentSearchController?.lastCoverage {
                if coverage.eligible > 0 {
                    countedRow(
                        label: ContentSearchText.Details.analyzed,
                        count: coverage.eligible
                    )
                }
                ForEach(ContentSearchDetailsFormatting.rows(coverage: coverage), id: \.0) { row in
                    Text(L10n.text("ContentSearchDetailsPopover.detailLine", row.1, row.0))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                }
                ForEach(ContentSearchDetailsFormatting.legacyHeaderLines(coverage: coverage), id: \.self) { line in
                    Text(line)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.peach)
                }
            }
            if let presentation = model.contentSearchAnalysisPresentation {
                Text(presentation.primaryStatusText)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityLabel(presentation.accessibilityLabel)
                ContentSearchAnalysisControlButtons(model: model, presentation: presentation)
                if presentation.showsAnalyzeButton {
                    ContentSearchAnalyzeButton(model: model)
                }
            }
            Button(ContentSearchText.Details.limitsLink) {
                model.isContentSearchDetailsPresented = false
                model.isContentSearchLimitsPresented = true
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .frame(minHeight: 28, alignment: .leading)
            .accessibilityLabel(ContentSearchText.limitsFieldAccessibility)
            Button(ContentSearchText.Details.analysisSettingsLink) {
                model.isContentSearchDetailsPresented = false
                model.requestInspectorSettingsForContentSearchModel()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(Theme.peach)
            .frame(minHeight: 28, alignment: .leading)
            .accessibilityLabel(ContentSearchText.Details.analysisSettingsLink)
            Button(ContentSearchText.Panel.close) { model.isContentSearchDetailsPresented = false }
                .buttonStyle(PeachButtonStyle())
        }
        .padding(16)
        .frame(width: 360, alignment: .leading)
        .onExitCommand { model.isContentSearchDetailsPresented = false }
        .background(LayoutMarker(name: "content-search-details-popover", label: ContentSearchText.Details.popoverTitle))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ContentSearchText.Details.popoverTitle)
    }

    private func countedRow(label: String, count: Int) -> some View {
        Text(L10n.text("ContentSearchDetailsPopover.detailNumber", label, count.formatted(.number.locale(AppLocale.formatting))))
            .font(.system(size: 13))
            .foregroundStyle(Theme.textSecondary)
    }
}

// MARK: - Panneau « Filtrer les photos »

/// Voile sous le panneau : couvre la grille, la barre latérale et l'aperçu, pas l'en-tête. Un clic l'abandonne.
struct FilterVeil: View {
    /// Commande seulement : le voile n'affiche aucun état.
    let model: AppModel
    var name = "filter-panel-veil"

    var body: some View {
        Button { model.abandonFilterDraft() } label: {
            Color.black.opacity(0.4).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .background(LayoutMarker(name: name))
        .accessibilityHidden(true)
    }
}

/// Pose le voile et le panneau au-dessus de la colonne centrale, sous l'en-tête (pastilles comprises) : un seul clic
/// atteint une pastille ou « Tout effacer » pendant que le panneau est ouvert.
struct FilterPanelOverlay: View {
    let model: AppModel
    /// Seule l'ouverture de la session décide de la présence du panneau (slice 065).
    @ObservedObject private var panel: FilterPanelModel
    let anchors: FilterPanelAnchors
    static let panelWidth: CGFloat = 340

    init(model: AppModel, anchors: FilterPanelAnchors) {
        self.model = model
        _panel = ObservedObject(wrappedValue: model.filterPanelModel)
        self.anchors = anchors
    }

    var body: some View {
        // Sans panneau ouvert, pas de GeometryReader : sinon il prend toute la colonne et perturbe
        // la disposition quand l’en-tête change (ex. panneau d’état en mode Contenu).
        if panel.isOpen, let headerAnchor = anchors.header {
            GeometryReader { proxy in
                let frame = proxy[headerAnchor]
                let top = frame.maxY
                // « Filtres » est au bout de la deuxième ligne : le panneau s'aligne sur le bord droit de l'en-tête.
                let x = max(8, min(frame.maxX - 24 - Self.panelWidth, proxy.size.width - Self.panelWidth - 8))
                ZStack(alignment: .topLeading) {
                    FilterVeil(model: model)
                        .frame(width: proxy.size.width, height: max(0, proxy.size.height - top))
                        .offset(y: top)
                    FilterPanelView(model: model, maxHeight: max(180, proxy.size.height - top - 12))
                        .offset(x: x, y: top + 4)
                }
            }
        }
    }
}

private struct PanelContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Une section du panneau : son titre, le résumé du brouillon, et son contenu quand elle est déployée.
private struct FilterPanelSection<Content: View>: View {
    let title: String
    let summary: String
    let active: Bool
    let expanded: Bool
    let marker: String
    let toggle: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
            Button(action: toggle) {
                HStack(spacing: 8) {
                    if active {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.copper)
                            .accessibilityHidden(true)
                    }
                    Text(summary)
                        .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? Theme.peach : Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(active ? Theme.copper.opacity(0.14) : Theme.background, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Theme.copper : Theme.separator, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .focusable(false)
            .background(LayoutMarker(name: marker, label: title, value: active ? L10n.text("FilterPanelSection.actif") : ""))
            .accessibilityLabel(title)
            .accessibilityValue(FilterBarText.sectionValue(summary: summary, active: active, expanded: expanded))
            if expanded {
                VStack(alignment: .leading, spacing: 2) { content() }
                    .padding(.top, 2)
            }
        }
    }
}

/// Le panneau : il travaille sur le brouillon de la session (`FilterPanelModel`). Rien n'est appliqué avant
/// « Appliquer ». `AppModel` fournit les formats de la vue, la liste des mots-clés et l'enregistrement.
struct FilterPanelView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var panel: FilterPanelModel
    let maxHeight: CGFloat
    @State private var decisionsOpen = false
    @State private var starsOpen = false
    @State private var moreOpen = false
    @State private var contentHeight: CGFloat = 0
    @FocusState private var focused: Bool

    init(model: AppModel, maxHeight: CGFloat) {
        self.model = model
        _panel = ObservedObject(wrappedValue: model.filterPanelModel)
        self.maxHeight = maxHeight
    }

    private var draft: FilterDraft { panel.draft ?? FilterDraft(model.filters) }

    /// Formats proposés : ceux de la vue, plus ceux que le brouillon porte déjà (pour pouvoir les retirer).
    private var formats: [FileFormat] {
        let present = Set(model.availableFormats).union(draft.formats)
        return FileFormat.allCases.filter(present.contains)
    }

    var body: some View {
        let draft = self.draft
        VStack(alignment: .leading, spacing: 0) {
            Text(FilterBarText.panelTitle)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    decisions(draft)
                    stars(draft)
                    keywords(draft)
                    other(draft)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: PanelContentHeightKey.self, value: proxy.size.height)
                })
            }
            .onPreferenceChange(PanelContentHeightKey.self) { contentHeight = $0 }
            .frame(height: max(60, min(contentHeight, maxHeight - 130)))
            .background(LayoutMarker(name: "filter-panel-scroll"))
            Divider().overlay(Theme.separator)
            footer
        }
        .frame(width: FilterPanelOverlay.panelWidth)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.copper.opacity(0.6), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
        .background(LayoutMarker(name: "filter-panel", label: FilterBarText.panelTitle))
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onExitCommand { model.abandonFilterDraft() }
        .onAppear { focused = true }
        .onChange(of: panel.focusToken) { _, _ in focused = true }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(FilterBarText.panelTitle)
        .preferredColorScheme(.dark)
    }

    private func decisions(_ draft: FilterDraft) -> some View {
        FilterPanelSection(
            title: FilterBarText.decisionSection, summary: FilterBarText.decisionSummary(draft.decisions),
            active: !draft.decisions.isEmpty, expanded: decisionsOpen, marker: "filter-section-decisions",
            toggle: { decisionsOpen.toggle() }
        ) {
            ForEach(DecisionChoice.allCases, id: \.self) { choice in
                FilterOptionRow(title: CoreModelL10n.decisionChoiceTitle(choice), selected: draft.decisions.contains(choice)) {
                    model.toggleDraftDecision(choice)
                }
            }
        }
    }

    private func stars(_ draft: FilterDraft) -> some View {
        FilterPanelSection(
            title: FilterBarText.starsSection, summary: FilterBarText.starsSummary(draft.stars),
            active: draft.stars != nil, expanded: starsOpen, marker: "filter-section-stars",
            toggle: { starsOpen.toggle() }
        ) {
            ForEach(Array(StarFilterMenu.choices.enumerated()), id: \.offset) { _, choice in
                FilterOptionRow(title: NoteFilterText.choiceTitle(choice), selected: draft.stars == choice) {
                    model.setDraftStars(draft.stars == choice ? nil : choice)
                }
            }
            if draft.stars != nil {
                Divider().padding(.vertical, 2)
                FilterOptionRow(title: FilterBarText.removeStars, selected: false) { model.setDraftStars(nil) }
            }
        }
    }

    private func keywords(_ draft: FilterDraft) -> some View {
        FilterPanelSection(
            title: FilterBarText.keywordsSection, summary: FilterBarText.keywordSummary(draft.keyword),
            active: draft.keyword != nil, expanded: model.isKeywordListOpen, marker: "filter-section-keywords",
            toggle: { if model.isKeywordListOpen { model.releaseKeywordList() } else { model.loadKeywordList() } }
        ) {
            if draft.keyword != nil {
                FilterOptionRow(title: FilterBarText.removeKeyword, selected: false) { model.setDraftKeyword(nil) }
            }
            KeywordListView(model: model)
        }
    }

    private func other(_ draft: FilterDraft) -> some View {
        FilterPanelSection(
            title: FilterBarText.otherFilters,
            summary: FilterDateText.otherSummary(
                range: CaptureDayRange(from: draft.captureFrom, to: draft.captureTo), formats: draft.formats
            ),
            active: !draft.formats.isEmpty || draft.captureFrom != nil || draft.captureTo != nil,
            expanded: moreOpen, marker: "filter-section-other",
            toggle: { moreOpen.toggle() }
        ) {
            FilterDateSection(model: model, draft: draft)
            if formats.isEmpty {
                Text(FilterBarText.noFormat)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 10)
            }
            ForEach(formats, id: \.self) { format in
                FilterOptionRow(title: format.title, selected: draft.formats.contains(format)) {
                    model.toggleDraftFormat(format)
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.offersSmartCollectionSave {
                Button { model.requestSavingSmartCollection() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.badge.plus").accessibilityHidden(true)
                        Text(FilterBarText.save).lineLimit(1).truncationMode(.tail)
                    }
                }
                .buttonStyle(QuietButtonStyle())
                .focusable(false)
                .disabled(!model.canSaveCollection)
                .background(LayoutMarker(name: "save-smart-collection-panel", label: FilterBarText.saveAccessibility))
                .accessibilityLabel(FilterBarText.saveAccessibility)
                .help(model.smartCollectionSaveHelp)
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(FilterBarText.close) { model.abandonFilterDraft() }
                    .buttonStyle(QuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .background(LayoutMarker(name: "filter-panel-close", label: FilterBarText.close))
                    .accessibilityHint(L10n.text("FilterPanelView.fermePanneauSansRienAppliquer"))
                Button(FilterBarText.apply) { model.applyFilterDraft() }
                    .buttonStyle(PeachButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .background(LayoutMarker(name: "filter-panel-apply", label: FilterBarText.apply))
            }
        }
        .padding(14)
    }
}

