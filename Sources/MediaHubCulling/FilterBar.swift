import AppKit
import CullingCore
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
    static let decisions = "Décisions"
    static let stars = "Étoiles"
    static let keywords = "Mots-clés"
    static let more = "Plus de filtres"
    static let searchPlaceholder = "Rechercher un fichier…"
    static let clearAll = "Tout effacer"
    static let save = "Enregistrer comme collection intelligente…"
    static let removeStars = "Retirer ce filtre"
    static let formatSection = "Format"
    static let noResult = "Aucune photo ne correspond à ces filtres."

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "fr_FR")))
    }

    /// « 42 photos sur 3 336 ».
    static func count(shown: Int, total: Int) -> String {
        "\(Format.photoCount(shown)) sur \(number(total))"
    }

    /// Sans couple : le compteur déjà livré. Avec au moins un couple : prises de vue et fichiers.
    static func headerCount(
        entries: Int, filesInResult: Int, libraryFiles: Int, couplePresent: Bool, filtersEmpty: Bool
    ) -> String {
        guard couplePresent else {
            return filtersEmpty ? Format.photoCount(libraryFiles) : count(shown: entries, total: libraryFiles)
        }
        let body = captureCount(entries: entries, files: filesInResult)
        guard libraryFiles != filesInResult else { return body }
        return "\(body) sur \(number(libraryFiles))"
    }

    static func captureCount(entries: Int, files: Int) -> String {
        let prises = entries > 1 ? "prises de vue" : "prise de vue"
        let fichiers = files > 1 ? "fichiers" : "fichier"
        return "\(number(entries)) \(prises) · \(number(files)) \(fichiers)"
    }

    /// Texte d'une chip : le critère, sans fioriture.
    static func chipTitle(_ chip: AppModel.FilterChip, filters: FilterCriteria) -> String {
        switch chip {
        case let .decision(choice): return choice.title
        case .stars: return filters.stars.map(FilterCriteria.starsTitle) ?? ""
        case .keyword: return (filters.keyword ?? []).joined(separator: " › ")
        case .name: return "Nom : \(filters.name)"
        case let .format(format): return format.title
        case .content: return ""
        }
    }

    static func chipLabel(_ chip: AppModel.FilterChip, filters: FilterCriteria) -> String {
        switch chip {
        case .content:
            return ""
        default:
            return "Retirer le filtre \(chipTitle(chip, filters: filters))"
        }
    }

    /// Annonce vocale quand les filtres changent.
    static func announcement(filters: FilterCriteria, shown: Int, total: Int) -> String {
        if filters.isEmpty { return "Filtres retirés. \(Format.photoCount(total))." }
        return "Filtres : \(filters.summary). \(count(shown: shown, total: total))."
    }

    static func decisionLabel(_ choice: DecisionChoice, selected: Bool) -> String {
        selected ? "\(choice.title), coché" : choice.title
    }

    // MARK: Slice 026

    static let filtersButton = "Filtres"
    static let panelTitle = "Filtrer les photos"
    static let apply = "Appliquer"
    static let close = "Fermer"
    static let otherFilters = "Autres filtres"
    static let saveShort = "Collection intelligente…"
    static let saveAccessibility = "Enregistrer comme collection intelligente…"
    static let decisionSection = "Décision"
    static let starsSection = "Étoiles"
    static let keywordsSection = "Mots-clés"
    static let allDecisions = "Toutes les décisions"
    static let allStars = "Toutes les notes"
    static let allKeywords = "Tous les mots-clés"
    static let noFormat = "Aucun format présent dans cette vue."
    static let removeKeyword = "Retirer ce filtre"
    static let savePromptTitle = "Des modifications de filtres ne sont pas encore appliquées. Quels critères souhaitez-vous enregistrer ?"
    static let applyThenSave = "Appliquer puis enregistrer"
    static let saveApplied = "Enregistrer les critères appliqués"
    static let cancel = "Annuler"

    /// Valeur lue sur « Filtres » : le nombre de conditions appliquées, jamais le brouillon.
    static func badgeValue(_ count: Int) -> String {
        count == 1 ? "1 filtre appliqué" : "\(count) filtres appliqués"
    }

    /// Titre d'une section du panneau : ce que le brouillon contient, ou le libellé d'absence (qui n'est pas une valeur).
    static func decisionSummary(_ decisions: Set<DecisionChoice>) -> String {
        decisions.isEmpty ? allDecisions : DecisionChoice.allCases.filter(decisions.contains).map(\.title).joined(separator: ", ")
    }

    static func starsSummary(_ choice: NoteFilterChoice?) -> String {
        choice.map(FilterCriteria.starsTitle) ?? allStars
    }

    static func keywordSummary(_ keyword: [String]?) -> String {
        keyword.map { $0.joined(separator: " › ") } ?? allKeywords
    }

    static func formatsSummary(_ formats: Set<FileFormat>) -> String {
        FileFormat.allCases.filter(formats.contains).map(\.title).joined(separator: ", ")
    }

    /// Mention lue par VoiceOver sur une section qui porte un critère : l'état n'est pas que la couleur.
    static func sectionValue(summary: String, active: Bool, expanded: Bool) -> String {
        let state = expanded ? "déployée" : "repliée"
        return active ? "\(summary), critère choisi, \(state)" : "\(summary), \(state)"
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
        FlowLayout(spacing: 8, rowSpacing: 8) {
            FilterSearchField(model: model).flowGrows()
            FiltersButton(model: model)
            HeaderMenuButton(
                model: model, title: "Trier", systemImage: "arrow.up.arrow.down",
                marker: "sort-button", menu: .sort, optionMarker: "sort-option",
                value: model.sortMenuAccessibilityValue,
                choices: model.sortMenuChoices
            )
            HeaderMenuButton(
                model: model, title: "Affichage",
                systemImage: model.displayMode == .list ? "list.bullet" : "square.grid.2x2",
                marker: "display-button", menu: .display, optionMarker: "display-option",
                value: model.displayMode == .list ? "Liste" : "Vignettes",
                choices: [
                    PresentationChoice(title: "Vignettes", selected: model.displayMode == .thumbnails) {
                        model.setDisplayMode(.thumbnails)
                    },
                    PresentationChoice(title: "Liste", selected: model.displayMode == .list) {
                        model.setDisplayMode(.list)
                    },
                ]
            )
        }
        .zIndex(model.openPresentationMenu == nil ? 0 : 2)
    }
}

struct PresentationChoice: Identifiable {
    let title: String
    let selected: Bool
    let action: () -> Void
    var id: String { title }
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
            .background(open ? Theme.copper.opacity(0.18) : Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(open ? Theme.copper : Theme.separator, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focused)
        .overlay(alignment: .topLeading) {
            if open {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(choices) { choice in
                        FilterOptionRow(title: choice.title, selected: choice.selected, action: choice.action)
                            .background(LayoutMarker(
                                name: optionMarker, label: choice.title, value: choice.selected ? "choisi" : ""
                            ))
                    }
                }
                .padding(4)
                .frame(width: 168, alignment: .leading)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.separator, lineWidth: 1))
                .offset(y: 34)
                .onExitCommand { model.closePresentationMenu() }
            }
        }
        .background(LayoutMarker(name: marker, label: title, value: value))
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .help(title == "Trier" ? "Ordre du résultat affiché" : "Vignettes ou liste")
    }
}

/// « Filtres » : ouvre le panneau, avec un badge qui compte les conditions **appliquées** (les pastilles), masqué à zéro.
struct FiltersButton: View {
    @ObservedObject var model: AppModel
    @FocusState private var focused: Bool

    var body: some View {
        let count = model.appliedFilterCount
        let open = model.isFilterPanelOpen
        let active = count > 0 || open
        Button { model.toggleFilterPanel() } label: {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3").accessibilityHidden(true)
                Text(FilterBarText.filtersButton).lineLimit(1)
                if count > 0 {
                    Text("\(count)")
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
            .background(active ? Theme.copper.opacity(0.18) : Theme.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Theme.copper : Theme.separator, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .focusable()
        .focused($focused)
        .onChange(of: model.filtersButtonFocusToken) { _, _ in focused = true }
        .background(LayoutMarker(
            name: "filters-button", label: FilterBarText.filtersButton,
            value: count > 0 ? FilterBarText.badgeValue(count) : ""
        ))
        .accessibilityLabel(FilterBarText.filtersButton)
        .accessibilityValue(count > 0 ? FilterBarText.badgeValue(count) : "")
        .accessibilityHint(open ? "Ferme le panneau sans appliquer" : "Ouvre le panneau pour choisir des critères")
        .help("Choisir des critères : décision, étoiles, mots-clés, format")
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
        .background(LayoutMarker(name: "filter-option", label: title, value: selected ? "choisi" : ""))
        .accessibilityLabel(title)
        .accessibilityValue(selected ? "choisi" : "")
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
                .focused($focused)
                .onSubmit { model.submitFilterSearchField() }
                .onExitCommand { model.leaveFilterSearch() }
                .accessibilityLabel(
                    model.filterSearchMode == .name
                        ? "Rechercher un fichier par son nom"
                        : "Décrire ce que montre la photo pour une recherche par contenu"
                )
            if showsClear {
                Button { model.clearActiveSearchFieldDraft() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel("Effacer le brouillon")
            }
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
        .background(LayoutMarker(name: "filter-search-field", value: fieldActive ? "actif" : ""))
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
        .background(LayoutMarker(name: marker, label: ContentSearchText.Mode.accessibilityLabel(mode: title), value: active ? "sélectionné" : ""))
        .accessibilityLabel(ContentSearchText.Mode.accessibilityLabel(mode: title))
        .accessibilityValue(active ? "sélectionné" : "")
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

// MARK: - Chips

/// Une chip par critère actif, retirable seule, et « Tout effacer ». Tout effacer retire les filtres ; la vue
/// (collection, personne, période) reste affichée.
struct FilterChips: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            FlowLayout(spacing: 8, rowSpacing: 6) {
                ForEach(model.filterChips, id: \.self) { chip in
                    chipView(chip)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { model.clearAllFilters() } label: {
                Text(FilterBarText.clearAll)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .fixedSize()
            .padding(.top, 5)
            .background(LayoutMarker(name: "filters-clear-all", label: FilterBarText.clearAll))
            .accessibilityLabel("Tout effacer : retirer tous les filtres")
            .help("Retire les filtres sans quitter la vue")
        }
        .background(LayoutMarker(name: "filter-chips"))
    }

    private func chipView(_ chip: AppModel.FilterChip) -> some View {
        let title = chip == .content
            ? (model.contentSearchChipText ?? "")
            : FilterBarText.chipTitle(chip, filters: model.filters)
        let accessibility = chip == .content
            ? ContentSearchText.Chip.accessibilityLabel(fullDescription: model.contentSearchController?.activeQueryText ?? "")
            : FilterBarText.chipLabel(chip, filters: model.filters)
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
        .background(LayoutMarker(name: chip == .content ? "content-search-chip" : "filter-chip", label: title))
        .accessibilityLabel(accessibility)
        .help(accessibility)
    }
}

// MARK: - En-tête du résultat (recherche par contenu)

/// Ligne sous les pastilles : couverture, état du calcul, limites.
struct ContentSearchResultHeader: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if model.isContentSearchActive {
            VStack(alignment: .leading, spacing: 6) {
                statusLine
                if let coverage = model.contentSearchController?.lastCoverage, coverage.entriesInView > 0 {
                    coverageLine(coverage)
                }
                if let notice = model.contentSearchLowShareNotice {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(notice)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                            .accessibilityLabel(notice)
                        if model.contentSearchOffersAnalysis {
                            ContentSearchAnalyzeButton(model: model)
                        }
                    }
                }
                if let analysis = model.contentSearchAnalysisStatusText {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(analysis)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .accessibilityLabel(model.contentSearchAnalysisAccessibilityLabel)
                        ContentSearchAnalysisControlButtons(model: model)
                        if model.contentSearchOffersAnalysis {
                            ContentSearchAnalyzeButton(model: model)
                        }
                    }
                    .background(LayoutMarker(name: "content-search-analysis", label: analysis))
                }
                limitsDisclosure
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.textSecondary)
            .background(LayoutMarker(name: "content-search-header", label: model.contentSearchHeaderAccessibilityLabel()))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(model.contentSearchHeaderAccessibilityLabel())
            .sheet(isPresented: $model.isContentSearchDetailsPresented) {
                ContentSearchDetailsSheet(model: model)
            }
            .sheet(isPresented: $model.isContentSearchLimitsPresented) {
                ContentSearchLimitsSheet()
            }
        }
    }

    @ViewBuilder private var statusLine: some View {
        switch model.contentSearch {
        case .preparing:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 14, height: 14)
                Text(ContentSearchText.preparingModel)
                    .foregroundStyle(Theme.peach)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(ContentSearchText.preparingModel)
        case .searching:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 14, height: 14)
                Text(model.contentSearchGridExplanation ?? ContentSearchText.rankingInProgress)
                    .foregroundStyle(Theme.peach)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(model.contentSearchGridExplanation ?? ContentSearchText.rankingInProgressAccessibility)
        case .result(let query, _, _):
            if query.truncated {
                Text(ContentSearchText.truncatedDescription)
            }
        case .failed(let message):
            Text(message)
                .foregroundStyle(Theme.peach)
        default:
            EmptyView()
        }
    }

    private func coverageLine(_ coverage: CoverageReport) -> some View {
        let unit = model.contentSearchCoverageUnit
        let base: String = {
            if coverage.shown < coverage.eligible {
                return ContentSearchText.Header.truncated(
                    showing: coverage.shown, eligible: coverage.eligible, total: coverage.entriesInView, unit: unit
                )
            }
            return ContentSearchText.Header.allRanked(
                eligible: coverage.eligible, total: coverage.entriesInView, unit: unit
            )
        }()
        let notIndexed = coverage.entriesInView - coverage.eligible
        return VStack(alignment: .leading, spacing: 4) {
            Text(base)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            ForEach(ContentSearchDetailsFormatting.legacyHeaderLines(coverage: coverage), id: \.self) { line in
                Text(line)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if notIndexed > 0 {
                    Text(ContentSearchText.Header.notAnalyzed(notIndexed))
                    Button(ContentSearchText.Header.detailsButton) { model.isContentSearchDetailsPresented = true }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.peach)
                        .frame(minWidth: 28, minHeight: 28)
                        .background(LayoutMarker(name: "content-search-details", label: ContentSearchText.Header.detailsButton))
                }
                if let refresh = model.contentSearchNewlyAnalyzedPresentation {
                    Button(refresh.label) { model.refreshContentSearchFromCorpus() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.peach)
                        .frame(minWidth: 28, minHeight: 28)
                        .background(LayoutMarker(name: "content-search-refresh", label: ContentSearchText.Header.refreshButton))
                }
            }
        }
    }

    private var limitsDisclosure: some View {
        Group {
            #if DEBUG
            if model.debugContentSearchInlineLimitsExpanded {
                inlineLimitsDisclosure
            } else {
                limitsSheetButton
            }
            #else
            limitsSheetButton
            #endif
        }
    }

    private var limitsSheetButton: some View {
        Button { model.isContentSearchLimitsPresented = true } label: {
            Text(ContentSearchText.limitsButton)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
                .frame(minWidth: 28, minHeight: 28, alignment: .leading)
        }
        .buttonStyle(.plain)
        .background(LayoutMarker(name: "content-search-limits", label: ContentSearchText.limitsTitle))
        .accessibilityLabel("\(ContentSearchText.limitsButton). \(ContentSearchText.limitsTitle)")
    }

    #if DEBUG
    @State private var debugInlineLimitsExpanded = true

    private var inlineLimitsDisclosure: some View {
        DisclosureGroup(isExpanded: $debugInlineLimitsExpanded) {
            contentSearchLimitsBody()
        } label: {
            Text(ContentSearchText.limitsButton)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.peach)
                .frame(minWidth: 28, minHeight: 28, alignment: .leading)
        }
        .background(LayoutMarker(name: "content-search-limits", label: ContentSearchText.limitsTitle))
    }
    #endif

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

private struct ContentSearchLimitsSheet: View {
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

private struct ContentSearchAnalysisControlButtons: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            if model.contentSearchShowsPauseButton {
                Button(ContentSearchText.Analysis.pauseButton) { model.pauseSemanticAnalysis() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                    .accessibilityLabel(ContentSearchText.Analysis.pauseButtonAccessibility)
            }
            if model.contentSearchShowsResumeButton {
                Button(ContentSearchText.Analysis.resumeButton) { model.resumeSemanticAnalysis() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.peach)
                    .frame(minHeight: 28)
                    .accessibilityLabel(ContentSearchText.Analysis.resumeButtonAccessibility)
            }
            if model.contentSearchShowsResumeDespiteSystemButton {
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
            Button("Annuler", role: .cancel) { model.cancelResumeDespiteSystemConfirmation() }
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

private struct ContentSearchDetailsSheet: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ContentSearchText.Header.detailsButton)
                .font(.headline)
            if let analysis = model.contentSearchAnalysisStatusText {
                Text(analysis)
                    .font(.system(size: 13))
                    .accessibilityLabel(model.contentSearchAnalysisAccessibilityLabel)
                ContentSearchAnalysisControlButtons(model: model)
                if model.contentSearchOffersAnalysis {
                    ContentSearchAnalyzeButton(model: model)
                }
            }
            if let notice = model.contentSearchLowShareNotice {
                Text(notice)
                    .font(.system(size: 13))
                    .accessibilityLabel(notice)
            }
            if let coverage = model.contentSearchController?.lastCoverage {
                ForEach(ContentSearchDetailsFormatting.rows(coverage: coverage), id: \.0) { row in
                    Text("\(row.1) : \(row.0)")
                        .font(.system(size: 13))
                }
            }
            Spacer()
            Button(ContentSearchText.Panel.close) { dismiss() }
                .buttonStyle(PeachButtonStyle())
        }
        .padding(20)
        .frame(width: 360)
    }

}

extension AppModel {
    var contentSearchCoverageUnit: String {
        browseEntries.contains { $0.kind == .couple } ? "prises de vue" : "photos"
    }

    var contentSearchAnalysisProgressSuffix: String? {
        guard case let .running(done, total) = semanticIndexingStatus.phase, total > 0 else { return nil }
        let doneText = done.formatted(.number.locale(Locale(identifier: "fr_FR")))
        let totalText = total.formatted(.number.locale(Locale(identifier: "fr_FR")))
        return ContentSearchText.Analysis.running(done: doneText, total: totalText)
    }

    /// États d'analyse affichés dans la ligne d'état et dans Détails.
    var contentSearchAnalysisStatusText: String? {
        guard isContentSearchActive else { return nil }
        if loadSemanticAnalysisPolicy().userPaused {
            return contentSearchUserPausedStatusText
        }
        if let reason = semanticSystemPauseReason {
            return ContentSearchText.Analysis.message(for: reason)
        }
        switch semanticIndexingStatus.phase {
        case let .running(done, total), let .encoding(_, done, total):
            if semanticSystemThrottleReason != nil {
                return ContentSearchText.Analysis.throttled
            }
            guard total > 0 else { return ContentSearchText.Analysis.runningUnknownTotal }
            let doneText = done.formatted(.number.locale(Locale(identifier: "fr_FR")))
            let totalText = total.formatted(.number.locale(Locale(identifier: "fr_FR")))
            return ContentSearchText.Analysis.running(done: doneText, total: totalText)
        case .idle:
            guard let unanalyzed = contentSearchUnanalyzedInView else { return nil }
            if unanalyzed > 0 { return ContentSearchText.Analysis.notStarted(count: unanalyzed) }
            return ContentSearchText.Analysis.finished
        }
    }

    var contentSearchAnalysisAccessibilityLabel: String {
        contentSearchAnalysisStatusText ?? ""
    }

    private var contentSearchUserPausedStatusText: String {
        if let snap = semanticIndexingProgressSnapshot, snap.total > 0 {
            let doneText = snap.done.formatted(.number.locale(Locale(identifier: "fr_FR")))
            let totalText = snap.total.formatted(.number.locale(Locale(identifier: "fr_FR")))
            return ContentSearchText.Analysis.pausedProgress(done: doneText, total: totalText)
        }
        return ContentSearchText.Analysis.paused
    }

    var contentSearchSemanticAnalysisIsRunning: Bool {
        switch semanticIndexingStatus.phase {
        case .running, .encoding: return true
        case .idle: return false
        }
    }

    var contentSearchShowsPauseButton: Bool {
        isContentSearchActive
            && contentSearchSemanticAnalysisIsRunning
            && !loadSemanticAnalysisPolicy().userPaused
    }

    var contentSearchShowsResumeButton: Bool {
        guard isContentSearchActive else { return false }
        return loadSemanticAnalysisPolicy().userPaused
    }

    var contentSearchShowsResumeDespiteSystemButton: Bool {
        guard isContentSearchActive else { return false }
        guard !loadSemanticAnalysisPolicy().userPaused else { return false }
        return semanticSystemPauseReason != nil
    }

    var contentSearchLowShareNotice: String? {
        guard isContentSearchActive, let coverage = contentSearchController?.lastCoverage else { return nil }
        guard let percent = ContentSearchText.lowSharePercent(
            eligible: coverage.eligible, inView: coverage.entriesInView
        ) else { return nil }
        return ContentSearchText.lowShareMessage(percent: percent)
    }

    var contentSearchOffersAnalysis: Bool {
        guard isContentSearchActive else { return false }
        if loadSemanticAnalysisPolicy().userPaused { return false }
        if semanticSystemPauseReason != nil { return false }
        if case .running = semanticIndexingStatus.phase { return false }
        if case .encoding = semanticIndexingStatus.phase { return false }
        return contentSearchLowShareNotice != nil
            || (contentSearchUnanalyzedInView ?? 0) > 0
    }

    private var contentSearchUnanalyzedInView: Int? {
        guard let coverage = contentSearchController?.lastCoverage, coverage.entriesInView > 0 else { return nil }
        return max(0, coverage.entriesInView - coverage.eligible)
    }

    struct ContentSearchRefreshPresentation {
        var label: String
    }

    var contentSearchNewlyAnalyzedPresentation: ContentSearchRefreshPresentation? {
        guard isContentSearchActive else { return nil }
        guard case let .result(_, _, count) = contentSearch, count > 0 else { return nil }
        return ContentSearchRefreshPresentation(label: ContentSearchText.Header.newlyAnalyzed(count))
    }

    var sortMenuChoices: [PresentationChoice] {
        var choices: [PresentationChoice] = []
        if isContentSearchActive {
            choices.append(
                PresentationChoice(
                    title: ContentSearchText.Sort.proximity,
                    selected: contentSearchSessionSort == .proximity
                ) { self.setContentSearchProximitySort() }
            )
        }
        choices.append(
            PresentationChoice(title: "Croissant", selected: contentSearchSessionSortSelectedAscending) {
                self.setSortDirection(.ascending)
            }
        )
        choices.append(
            PresentationChoice(title: "Décroissant", selected: contentSearchSessionSortSelectedDescending) {
                self.setSortDirection(.descending)
            }
        )
        return choices
    }

    private var contentSearchSessionSortSelectedAscending: Bool {
        if isContentSearchActive {
            return contentSearchSessionSort == .pathAscending
        }
        return sortDirection == .ascending
    }

    private var contentSearchSessionSortSelectedDescending: Bool {
        if isContentSearchActive {
            return contentSearchSessionSort == .pathDescending
        }
        return sortDirection == .descending
    }

    func contentSearchHeaderAccessibilityLabel() -> String {
        var parts: [String] = []
        switch contentSearch {
        case .preparing:
            parts.append(ContentSearchText.preparingModel)
        case .searching:
            parts.append(contentSearchGridExplanation ?? ContentSearchText.rankingInProgressAccessibility)
        case .result(let query, let coverage, _):
            if query.truncated { parts.append(ContentSearchText.truncatedDescription) }
            let unit = contentSearchCoverageUnit
            if coverage.shown < coverage.eligible {
                parts.append(
                    ContentSearchText.Header.truncated(
                        showing: coverage.shown, eligible: coverage.eligible,
                        total: coverage.entriesInView, unit: unit
                    )
                )
            } else {
                parts.append(
                    ContentSearchText.Header.allRanked(
                        eligible: coverage.eligible, total: coverage.entriesInView, unit: unit
                    )
                )
            }
            let notIndexed = coverage.entriesInView - coverage.eligible
            if notIndexed > 0 {
                parts.append(ContentSearchText.Header.notAnalyzed(notIndexed))
            }
        case .failed(let message):
            parts.append(message)
        default:
            break
        }
        if let analysis = contentSearchAnalysisStatusText { parts.append(analysis) }
        if let notice = contentSearchLowShareNotice { parts.append(notice) }
        if contentSearchOffersAnalysis { parts.append(ContentSearchText.analyzeButtonAccessibility) }
        if let refresh = contentSearchNewlyAnalyzedPresentation { parts.append(refresh.label) }
        return parts.joined(separator: " ")
    }
}

// MARK: - Panneau « Filtrer les photos »

/// Voile sous le panneau : couvre la grille, la barre latérale et l'aperçu, pas l'en-tête. Un clic l'abandonne.
struct FilterVeil: View {
    @ObservedObject var model: AppModel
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
    @ObservedObject var model: AppModel
    let anchors: FilterPanelAnchors
    static let panelWidth: CGFloat = 340

    var body: some View {
        // Sans panneau ouvert, pas de GeometryReader : sinon il prend toute la colonne et perturbe
        // la disposition quand l’en-tête change (ex. panneau d’état en mode Contenu).
        if model.isFilterPanelOpen, let headerAnchor = anchors.header {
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
            .background(LayoutMarker(name: marker, label: title, value: active ? "actif" : ""))
            .accessibilityLabel(title)
            .accessibilityValue(FilterBarText.sectionValue(summary: summary, active: active, expanded: expanded))
            if expanded {
                VStack(alignment: .leading, spacing: 2) { content() }
                    .padding(.top, 2)
            }
        }
    }
}

/// Le panneau : il travaille sur le brouillon de `model.filterPanel`. Rien n'est appliqué avant « Appliquer ».
struct FilterPanelView: View {
    @ObservedObject var model: AppModel
    let maxHeight: CGFloat
    @State private var decisionsOpen = false
    @State private var starsOpen = false
    @State private var moreOpen = false
    @State private var contentHeight: CGFloat = 0
    @FocusState private var focused: Bool

    private var draft: FilterDraft { model.filterPanel.draft ?? FilterDraft(model.filters) }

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
        .onChange(of: model.filterPanelFocusToken) { _, _ in focused = true }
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
                FilterOptionRow(title: choice.title, selected: draft.decisions.contains(choice)) {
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
            summary: draft.formats.isEmpty ? "Format" : FilterBarText.formatsSummary(draft.formats),
            active: !draft.formats.isEmpty, expanded: moreOpen, marker: "filter-section-other",
            toggle: { moreOpen.toggle() }
        ) {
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
                    .accessibilityHint("Ferme le panneau sans rien appliquer")
                Button(FilterBarText.apply) { model.applyFilterDraft() }
                    .buttonStyle(PeachButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .background(LayoutMarker(name: "filter-panel-apply", label: FilterBarText.apply))
            }
        }
        .padding(14)
    }
}

