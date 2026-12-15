import CullingCore
import CullingMedia
import Foundation

/// Traductions des modèles partagés (`CullingCore` / `CullingMedia`), hors vue.
enum CoreModelL10n {
    static func decisionChoiceTitle(_ choice: DecisionChoice) -> String {
        L10n.text(choice.localizationKey)
    }

    static func fileFormatTitle(_ format: FileFormat) -> String { format.title }

    static func filterStarsTitle(_ choice: NoteFilterChoice) -> String {
        switch choice {
        case .unrated, .review:
            return L10n.text(FilterCriteria.starsLocalizationKey(choice))
        case let .atLeast(stars) where stars == 1:
            return L10n.text("FilterCriteria.starsTitle.atLeastOne")
        case let .atLeast(stars):
            return L10n.text("FilterCriteria.starsTitle.atLeastMany", stars)
        }
    }

    static func filterCriteriaSummary(_ criteria: FilterCriteria) -> String {
        var parts: [String] = []
        if !criteria.decisions.isEmpty {
            let titles = DecisionChoice.allCases.filter(criteria.decisions.contains).map(decisionChoiceTitle)
            parts.append(L10n.text("FilterCriteria.summary.decisions", titles.joined(separator: ", ")))
        }
        if let stars = criteria.stars {
            parts.append(L10n.text("FilterCriteria.summary.stars", filterStarsTitle(stars)))
        }
        if let keyword = criteria.keyword {
            parts.append(L10n.text("FilterCriteria.summary.keyword", keyword.joined(separator: " › ")))
        }
        if !criteria.name.isEmpty {
            parts.append(L10n.text("FilterCriteria.summary.name", criteria.name))
        }
        if !criteria.formats.isEmpty {
            let formats = FileFormat.allCases.filter(criteria.formats.contains).map(fileFormatTitle)
            parts.append(L10n.text("FilterCriteria.summary.formats", formats.joined(separator: ", ")))
        }
        return parts.joined(separator: " · ")
    }

    static func collectionRuleDisplayText(_ rule: CollectionRule) -> String {
        switch rule {
        case let .keyword(components):
            return L10n.text("CollectionRule.keyword", components.joined(separator: " › "))
        case let .combined(criteria):
            return filterCriteriaSummary(criteria)
        case .unrecognized:
            return L10n.text("CollectionRule.unrecognized")
        }
    }

    static func capturePair(_ key: CapturePairCopyKey) -> String {
        L10n.text(key.catalogKey)
    }

    static func capturePairFilesConcerned(_ names: [String]) -> String {
        let unique = names.filter { !$0.isEmpty }
        guard unique.count >= 2 else { return "" }
        return L10n.text("CapturePairText.filesConcerned", unique.joined(separator: ", "))
    }

    static func capturePairRemovedFromCollection(_ names: [String]) -> String {
        L10n.text("CapturePairText.removedFromCollection", names.joined(separator: ", "))
    }

    static func coupleWriteReport(_ kind: CoupleWriteReportKind) -> String {
        switch kind {
        case .jpegWrittenDNGLocal:
            return L10n.text("CoupleWriteReport.jpegWrittenDNGLocal")
        case .dngLocalOnly:
            return L10n.text("CoupleWriteReport.dngLocal")
        case let .refused(reason):
            return L10n.text("CoupleWriteReport.refused", reason)
        }
    }

    static func suiviRelationPhrase(_ relation: SuiviRelation) -> String {
        L10n.text(relation.localizationKey)
    }

    static func ratingConflictSentence(_ facts: RatingConflictFacts) -> String {
        L10n.text(
            "RatingSync.conflictSentence",
            ratingLabel(facts.localStars),
            ratingTokenLabel(facts.fileToken)
        )
    }

    static func ratingLabel(_ stars: Int?) -> String {
        guard let stars else { return L10n.text("RatingLabel.none") }
        if stars == 1 { return L10n.text("RatingLabel.oneStar") }
        return L10n.text("RatingLabel.manyStars", stars)
    }

    private static func ratingTokenLabel(_ token: ExternalRatingToken) -> String {
        switch token {
        case let .stars(value): return ratingLabel(value)
        case .absent, .zero: return L10n.text("RatingLabel.none")
        default: return L10n.text("RatingLabel.unreadable")
        }
    }

    static func groupRatingStateName(_ rating: PhotoRating?) -> String {
        rating.map { ratingLabel($0.value) } ?? L10n.text("RatingLabel.none")
    }

    /// Slice 070 : couple dont le JPEG et le DNG n'ont pas la même note.
    static func coupleRatingDifference(jpeg: String, dng: String) -> String {
        L10n.text("CapturePairText.ratingsDiffer", jpeg, dng)
    }

    static func groupRatingMixedPhrase(_ segments: [GroupRatingPhraseSegment]) -> String {
        let body = segments.map(groupRatingSegment).joined(separator: " · ")
        return L10n.text("GroupRatingSummary.mixedLead", body)
    }

    private static func groupRatingSegment(_ segment: GroupRatingPhraseSegment) -> String {
        switch segment {
        case let .starCount(stars, count):
            return L10n.text("GroupRatingSummary.starSegment", ratingLabel(stars), count)
        case let .unrated(count):
            return L10n.text("GroupRatingSummary.unratedSegment", count)
        case let .review(count):
            return L10n.text("GroupRatingSummary.reviewSegment", count)
        }
    }
}

extension L10n {
    static func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = text(key)
        return String(format: format, locale: locale, arguments: arguments)
    }
}