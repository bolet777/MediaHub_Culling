import AppKit
import CullingCore
import CullingMedia
import SwiftUI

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
