import AppKit
import CullingCore
import SwiftUI

// Slice 024 : barre de filtres combinables (`Maquette/filtrage.png`,
// `specs/024-combinable-filters/spec.md`). Les contrôles posent des critères qui se combinent
// par ET ; ils s'appliquent dans la vue courante et ne la quittent jamais. Aucun contrôle n'est
// offert s'il ne fait rien : « Plus de filtres » ne propose que les formats présents.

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

    /// Texte d'une chip : le critère, sans fioriture.
    static func chipTitle(_ chip: AppModel.FilterChip, filters: FilterCriteria) -> String {
        switch chip {
        case let .decision(choice): return choice.title
        case .stars: return filters.stars.map(FilterCriteria.starsTitle) ?? ""
        case .keyword: return (filters.keyword ?? []).joined(separator: " › ")
        case .name: return "Nom : \(filters.name)"
        case let .format(format): return format.title
        }
    }

    static func chipLabel(_ chip: AppModel.FilterChip, filters: FilterCriteria) -> String {
        "Retirer le filtre \(chipTitle(chip, filters: filters))"
    }

    /// Annonce vocale quand les filtres changent.
    static func announcement(filters: FilterCriteria, shown: Int, total: Int) -> String {
        if filters.isEmpty { return "Filtres retirés. \(Format.photoCount(total))." }
        return "Filtres : \(filters.summary). \(count(shown: shown, total: total))."
    }

    static func decisionLabel(_ choice: DecisionChoice, selected: Bool) -> String {
        selected ? "\(choice.title), coché" : choice.title
    }
}

// MARK: - Disposition

/// Rangée qui passe à la ligne quand la largeur manque : à 1 020 pt de fenêtre, la colonne centrale n'a
/// guère plus de 430 pt et les contrôles ne tiennent pas sur une seule rangée. Sans proposition de largeur,
/// chaque élément prend sa rangée : la taille minimale de la fenêtre ne dépend jamais du nombre de contrôles.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8

    private func arrange(_ subviews: Subviews, maxWidth: CGFloat) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var used: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            if maxWidth > 0, size.width > maxWidth {
                size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
                size.width = min(size.width, maxWidth)
            }
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            frames.append(CGRect(x: x, y: y, width: size.width, height: size.height))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            used = max(used, x - spacing)
        }
        return (frames, CGSize(width: used, height: frames.isEmpty ? 0 : y + rowHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, maxWidth: proposal.width ?? 0).size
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

// MARK: - Contrôles

/// Libellé d'un contrôle de la barre, avec son fond : un menu au style `borderlessButton` ignore le style de bouton,
/// alors le fond fait partie du libellé et les trois contrôles se ressemblent. Cuivre et pêche quand un critère
/// de ce contrôle est posé.
private struct FilterControlLabel: View {
    let symbol: String
    let title: String
    var active = false
    var chevron = "chevron.down"

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(title).lineLimit(1)
            Image(systemName: chevron)
                .font(.system(size: 9, weight: .semibold))
                .accessibilityHidden(true)
        }
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(active ? Theme.peach : Theme.textPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(active ? Theme.copper.opacity(0.18) : Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(active ? Theme.copper : Theme.separator, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 8))
    }
}

/// Contrôle de la barre qui ouvre une liste de choix dans une fenêtre flottante. Pas de `Menu` : un menu natif
/// n'affiche que l'icône et le texte, sans le fond ni le chevron, et les trois contrôles ne se ressembleraient pas.
private struct FilterPopoverControl<Content: View>: View {
    let symbol: String
    let title: String
    let active: Bool
    let markerName: String
    let markerLabel: String
    let accessibility: String
    let help: String
    @ViewBuilder let content: (_ close: @escaping () -> Void) -> Content
    @State private var isOpen = false

    var body: some View {
        Button { isOpen.toggle() } label: {
            FilterControlLabel(symbol: symbol, title: title, active: active, chevron: isOpen ? "chevron.up" : "chevron.down")
        }
        .buttonStyle(.plain)
        .focusable(false)
        .popover(isPresented: $isOpen, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                content { isOpen = false }
            }
            .padding(8)
            .frame(minWidth: 190, alignment: .leading)
            .background(Theme.card)
            .preferredColorScheme(.dark)
        }
        .background(LayoutMarker(name: markerName, label: markerLabel, value: active ? "actif" : ""))
        .accessibilityLabel(accessibility)
        .help(help)
    }
}

/// Une ligne de choix : coche à gauche quand le critère est posé, surlignage au survol.
private struct FilterOptionRow: View {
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
        .accessibilityLabel(title)
        .accessibilityValue(selected ? "choisi" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Les contrôles : décisions, étoiles, mots-clés, recherche par nom, plus de filtres, et l'enregistrement.
struct FilterControls: View {
    @ObservedObject var model: AppModel

    var body: some View {
        FlowLayout(spacing: 8, rowSpacing: 8) {
            decisionsMenu
            starsMenu
            keywordsButton
            FilterSearchField(model: model)
            moreMenu
            if model.canSaveCollection { saveButton }
        }
    }

    private var decisionsMenu: some View {
        let active = !model.filters.decisions.isEmpty
        return FilterPopoverControl(
            symbol: "checkmark.circle", title: FilterBarText.decisions, active: active,
            markerName: "decision-filter-button", markerLabel: FilterBarText.decisions,
            accessibility: active ? "Décisions, filtre actif" : "Décisions : ouvrir les choix",
            help: "Filtrer par décision. Plusieurs décisions se combinent par OU."
        ) { _ in
            ForEach(DecisionChoice.allCases, id: \.self) { choice in
                FilterOptionRow(title: choice.title, selected: model.filters.decisions.contains(choice)) {
                    model.toggleDecisionFilter(choice)
                }
            }
        }
    }

    private var starsMenu: some View {
        let active = model.filters.stars != nil
        let title = StarFilterMenu.buttonTitle(model.filters.stars)
        return FilterPopoverControl(
            symbol: "star", title: FilterBarText.stars, active: active,
            markerName: "star-filter-button", markerLabel: title,
            accessibility: active ? "Étoiles, \(title), filtre actif" : "Étoiles : ouvrir les choix",
            help: active ? title : "Filtrer par note affichée"
        ) { close in
            ForEach(Array(StarFilterMenu.choices.enumerated()), id: \.offset) { _, choice in
                FilterOptionRow(title: NoteFilterText.choiceTitle(choice), selected: model.filters.stars == choice) {
                    model.setStarFilter(model.filters.stars == choice ? nil : choice)
                    close()
                }
            }
            if active {
                Divider().padding(.vertical, 2)
                FilterOptionRow(title: FilterBarText.removeStars, selected: false) {
                    model.setStarFilter(nil)
                    close()
                }
            }
        }
    }

    private var keywordsButton: some View {
        let active = model.filters.keyword != nil
        return Button { model.toggleKeywordList() } label: {
            FilterControlLabel(
                symbol: "tag", title: FilterBarText.keywords, active: active,
                chevron: model.isKeywordListOpen ? "chevron.up" : "chevron.down"
            )
        }
        .buttonStyle(.plain)
        .focusable(false)
        .background(LayoutMarker(name: "keyword-list-button"))
        .accessibilityLabel(model.isKeywordListOpen ? "Fermer la liste des mots-clés" : "Mots-clés : ouvrir la liste")
        .help("Liste des mots-clés de la bibliothèque")
    }

    private var moreMenu: some View {
        let active = !model.filters.formats.isEmpty
        return FilterPopoverControl(
            symbol: "slider.horizontal.3", title: FilterBarText.more, active: active,
            markerName: "more-filters-button", markerLabel: FilterBarText.more,
            accessibility: active ? "Plus de filtres, filtre actif" : "Plus de filtres : ouvrir les choix",
            help: "Format de fichier"
        ) { _ in
            Text(FilterBarText.formatSection)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
                .padding(.horizontal, 10)
                .padding(.top, 2)
                .accessibilityAddTraits(.isHeader)
            ForEach(model.availableFormats, id: \.self) { format in
                FilterOptionRow(title: format.title, selected: model.filters.formats.contains(format)) {
                    model.toggleFormatFilter(format)
                }
            }
        }
    }

    private var saveButton: some View {
        Button { model.beginSavingCollection() } label: {
            HStack(spacing: 6) {
                Image(systemName: "folder.badge.plus").accessibilityHidden(true)
                Text(FilterBarText.save).lineLimit(1)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .focusable(false)
        .background(LayoutMarker(name: "save-smart-collection"))
        .accessibilityLabel("Enregistrer la combinaison de filtres comme collection intelligente")
        .help(CollectionText.createHelp)
    }
}

/// Champ de recherche par nom de fichier. La frappe filtre la grille à chaque caractère sans lui rendre le
/// clavier : tant que le champ a le focus, les lettres sont du texte et jamais un raccourci de tri. Entrée ou
/// Échap rendent le clavier à la grille et gardent le filtre.
struct FilterSearchField: View {
    @ObservedObject var model: AppModel
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            TextField(
                FilterBarText.searchPlaceholder,
                text: Binding(get: { model.filterSearchText }, set: { model.setFilterSearchText($0) })
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.textPrimary)
            .focused($focused)
            .onSubmit { model.leaveFilterSearch() }
            .onExitCommand { model.leaveFilterSearch() }
            .accessibilityLabel("Rechercher un fichier par son nom")
            if !model.filterSearchText.isEmpty {
                Button { model.removeFilterChip(.name) } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel("Effacer la recherche")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minWidth: 170, idealWidth: 220, maxWidth: 260)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(focused ? Theme.copper : (model.filters.name.isEmpty ? Theme.separator : Theme.copper.opacity(0.8)), lineWidth: 1)
        )
        .background(LayoutMarker(name: "filter-search-field", value: model.filters.name.isEmpty ? "" : "actif"))
        .onChange(of: focused) { _, new in model.setFilterSearchFocused(new) }
        .onChange(of: model.isFilterSearchFocused) { _, new in if !new, focused { focused = false } }
        .onDisappear { model.setFilterSearchFocused(false) }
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
        let title = FilterBarText.chipTitle(chip, filters: model.filters)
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
        .background(LayoutMarker(name: "filter-chip", label: title))
        .accessibilityLabel(FilterBarText.chipLabel(chip, filters: model.filters))
        .help(FilterBarText.chipLabel(chip, filters: model.filters))
    }
}
