import CullingCore
import SwiftUI

/// Avis après une découverte : ce qui a été retrouvé ou mis à part, ou pourquoi rien n'a été retiré.
enum RelocationNotice: Equatable {
    case summary(RelocationSummary)
    case skipped(RelocationSkip)

    /// `nil` quand la découverte n'a rien à dire (aucun avis n'est affiché).
    init?(_ summary: RelocationSummary) {
        if let skipped = summary.skipped {
            self = .skipped(skipped)
        } else if summary.relocated > 0 || summary.setAside > 0 {
            self = .summary(summary)
        } else {
            return nil
        }
    }
}

/// Textes (purs, donc testables sans fenêtre). Vocabulaire : « photo », « emplacement », « retrouvée »,
/// « mise à part ». Jamais « identique » sans le critère, « reconnue », « fusionnée », « même image ».
enum RelocationText {
    static var sectionTitle: String { L10n.text("RelocationText.sectionTitle") }
    static var sheetTitle: String { L10n.text("RelocationText.sheetTitle") }
    static var foundSection: String { L10n.text("RelocationText.foundSection") }
    static var setAsideSection: String { L10n.text("RelocationText.setAsideSection") }
    static var close: String { L10n.text("RelocationText.close") }
    static var undo: String { L10n.text("RelocationText.undo") }
    static var removeAnyway: String { L10n.text("RelocationText.removeAnyway") }
    static var useThisVolume: String { L10n.text("RelocationText.useThisVolume") }
    static var viewHistory: String { L10n.text("RelocationText.viewHistory") }
    static var nothing: String { L10n.text("RelocationText.nothing") }
    static var foundHelp: String { L10n.text("RelocationText.foundHelp") }
    static var setAsideHelp: String { L10n.text("RelocationText.setAsideHelp") }

    static var undoTitle: String { L10n.text("RelocationText.undoTitle") }
    static var undoMessage: String { L10n.text("RelocationText.undoMessage") }

    static var removeAnywayTitle: String { L10n.text("RelocationText.removeAnywayTitle") }
    static var removeAnywayMessage: String { L10n.text("RelocationText.removeAnywayMessage") }
    static var useThisVolumeTitle: String { L10n.text("RelocationText.useThisVolumeTitle") }
    static var useThisVolumeMessage: String { L10n.text("RelocationText.useThisVolumeMessage") }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.locale(AppLocale.formatting))
    }

    /// Texte de l'avis (une ou deux phrases) : ce qui s'est passé, puis ce qui reste possible.
    static func notice(_ notice: RelocationNotice) -> String {
        switch notice {
        case let .summary(summary):
            return summaryNotice(summary)
        case let .skipped(skip):
            switch skip {
            case let .suspectFolder(seen, known):
                return L10n.plural("RelocationText.notice.suspectFolder", count: seen, arguments: L10n.number(seen), number(known))
            case .unreadableFolders:
                return L10n.text("RelocationText.notice.unreadableFolders")
            case .volumeChanged:
                return L10n.text("RelocationText.notice.volumeChanged")
            }
        }
    }

    private enum NoticeCount {
        case none, one, many

        init(_ value: Int) { self = value <= 0 ? .none : (value == 1 ? .one : .many) }
    }

    private static func summaryNotice(_ summary: RelocationSummary) -> String {
        let relocated = number(summary.relocated)
        let aside = number(summary.setAside)
        let replaced = number(summary.replaced)
        switch (NoticeCount(summary.relocated), NoticeCount(summary.setAside), NoticeCount(summary.replaced)) {
        case (.none, .none, _): return ""
        case (.none, .one, .none): return L10n.text("RelocationText.summary.noRelocated.oneAside.noReplacement", aside)
        case (.none, .one, .one): return L10n.text("RelocationText.summary.noRelocated.oneAside.oneReplacement", aside, replaced)
        case (.none, .one, .many): return L10n.text("RelocationText.summary.noRelocated.oneAside.manyReplacements", aside, replaced)
        case (.none, .many, .none): return L10n.text("RelocationText.summary.noRelocated.manyAside.noReplacement", aside)
        case (.none, .many, .one): return L10n.text("RelocationText.summary.noRelocated.manyAside.oneReplacement", aside, replaced)
        case (.none, .many, .many): return L10n.text("RelocationText.summary.noRelocated.manyAside.manyReplacements", aside, replaced)
        case (.one, .none, _): return L10n.text("RelocationText.summary.oneRelocated.noAside.noReplacement", relocated)
        case (.one, .one, .none): return L10n.text("RelocationText.summary.oneRelocated.oneAside.noReplacement", relocated, aside)
        case (.one, .one, .one): return L10n.text("RelocationText.summary.oneRelocated.oneAside.oneReplacement", relocated, aside, replaced)
        case (.one, .one, .many): return L10n.text("RelocationText.summary.oneRelocated.oneAside.manyReplacements", relocated, aside, replaced)
        case (.one, .many, .none): return L10n.text("RelocationText.summary.oneRelocated.manyAside.noReplacement", relocated, aside)
        case (.one, .many, .one): return L10n.text("RelocationText.summary.oneRelocated.manyAside.oneReplacement", relocated, aside, replaced)
        case (.one, .many, .many): return L10n.text("RelocationText.summary.oneRelocated.manyAside.manyReplacements", relocated, aside, replaced)
        case (.many, .none, _): return L10n.text("RelocationText.summary.manyRelocated.noAside.noReplacement", relocated)
        case (.many, .one, .none): return L10n.text("RelocationText.summary.manyRelocated.oneAside.noReplacement", relocated, aside)
        case (.many, .one, .one): return L10n.text("RelocationText.summary.manyRelocated.oneAside.oneReplacement", relocated, aside, replaced)
        case (.many, .one, .many): return L10n.text("RelocationText.summary.manyRelocated.oneAside.manyReplacements", relocated, aside, replaced)
        case (.many, .many, .none): return L10n.text("RelocationText.summary.manyRelocated.manyAside.noReplacement", relocated, aside)
        case (.many, .many, .one): return L10n.text("RelocationText.summary.manyRelocated.manyAside.oneReplacement", relocated, aside, replaced)
        case (.many, .many, .many): return L10n.text("RelocationText.summary.manyRelocated.manyAside.manyReplacements", relocated, aside, replaced)
        }
    }

    /// Explication d'un rapprochement, **calculée** depuis le relevé enregistré.
    static func explanation(of entry: RelocationEntry) -> String {
        switch RelocationEvidence.read(entry.evidenceJSON) {
        case let .evidence(evidence):
            if evidence.kind == "confirmed" { return confirmedExplanation(evidence) }
            if evidence.basis == Observation.Basis.baseline.rawValue {
                let date = Date(timeIntervalSince1970: evidence.observedAt)
                    .formatted(.dateTime.day().month(.wide).year().locale(AppLocale.formatting))
                return L10n.text("RelocationText.explanation.baseline", date)
            }
            return L10n.text("RelocationText.explanation.apfs")
        case .otherVersion:
            return L10n.text("RelocationText.explanation.otherVersion")
        case .unreadable:
            return L10n.text("RelocationText.explanation.unreadable")
        }
    }

    static func setAsideExplanation(_ entry: SetAsideEntry) -> String {
        switch entry.cause {
        case .disappeared:
            return L10n.text("RelocationText.setAside.disappeared")
        case .replaced:
            return L10n.text("RelocationText.setAside.replaced")
        }
    }

    /// Ce que la photo mise à part porte : « 1 décision, 2 collections ».
    static func carries(_ entry: SetAsideEntry) -> String {
        let count = entry.membershipCount
        switch (entry.hasDecision, entry.hasRating, count > 0) {
        case (false, false, false): return ""
        case (true, false, false): return L10n.text("RelocationText.carries.decision")
        case (false, true, false): return L10n.text("RelocationText.carries.rating")
        case (true, true, false): return L10n.text("RelocationText.carries.decisionRating")
        case (false, false, true): return L10n.plural("RelocationText.carries.collections", count: count, arguments: L10n.number(count))
        case (true, false, true): return L10n.plural("RelocationText.carries.decisionCollections", count: count, arguments: L10n.number(count))
        case (false, true, true): return L10n.plural("RelocationText.carries.ratingCollections", count: count, arguments: L10n.number(count))
        case (true, true, true): return L10n.plural("RelocationText.carries.decisionRatingCollections", count: count, arguments: L10n.number(count))
        }
    }

    static func undoRefusal(_ refusal: RelocationUndoRefusal) -> String {
        switch refusal {
        case .notApplied: return L10n.text("RelocationText.undoRefusal.notApplied")
        case .notLatest: return L10n.text("RelocationText.undoRefusal.notLatest")
        case .alreadySetAside: return L10n.text("RelocationText.undoRefusal.alreadySetAside")
        case .photoMovedSince:
            return L10n.text("RelocationText.undoRefusal.photoMovedSince")
        case .fileChangedSince:
            return L10n.text("RelocationText.undoRefusal.fileChangedSince")
        case .decisionChangedSince:
            return L10n.text("RelocationText.undoRefusal.decisionChangedSince")
        case .membershipAddedSince:
            return L10n.text("RelocationText.undoRefusal.membershipAddedSince")
        case .ratingChangedSince:
            return L10n.text("RelocationText.undoRefusal.ratingChangedSince")
        case .dataChangedSince:
            return L10n.text("RelocationText.undoRefusal.dataChangedSince")
        }
    }

    static func sidebarLabel(_ overview: RelocationOverview) -> String {
        let applied = overview.appliedCount
        let aside = overview.setAsideTotal
        switch (NoticeCount(applied), NoticeCount(aside)) {
        case (.none, .none): return sectionTitle
        case (.none, .one): return L10n.text("RelocationText.sidebarLabel.noneApplied.oneAside", number(aside))
        case (.none, .many): return L10n.text("RelocationText.sidebarLabel.noneApplied.manyAside", number(aside))
        case (.one, .none): return L10n.text("RelocationText.sidebarLabel.oneApplied.noneAside", number(applied))
        case (.one, .one): return L10n.text("RelocationText.sidebarLabel.oneApplied.oneAside", number(applied), number(aside))
        case (.one, .many): return L10n.text("RelocationText.sidebarLabel.oneApplied.manyAside", number(applied), number(aside))
        case (.many, .none): return L10n.text("RelocationText.sidebarLabel.manyApplied.noneAside", number(applied))
        case (.many, .one): return L10n.text("RelocationText.sidebarLabel.manyApplied.oneAside", number(applied), number(aside))
        case (.many, .many): return L10n.text("RelocationText.sidebarLabel.manyApplied.manyAside", number(applied), number(aside))
        }
    }

    static func sidebarCount(_ overview: RelocationOverview) -> String {
        number(overview.appliedCount + overview.setAsideTotal)
    }

    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(AppLocale.formatting))
    }
}
