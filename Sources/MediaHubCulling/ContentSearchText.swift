import CullingCore
import CullingMedia
import Foundation

/// Textes uniques de la recherche par contenu ([contracts/interface.md](specs/042-recherche-par-contenu/contracts/interface.md)).
enum ContentSearchText {
    static var encodeFailure: String { L10n.text("ContentSearchText.encodeFailure") }
    static var preparingModel: String { L10n.text("ContentSearchText.preparingModel") }
    static var rankingInProgress: String { L10n.text("ContentSearchText.rankingInProgress") }
    static var rankingInProgressAccessibility: String {
        L10n.text("ContentSearchText.rankingInProgressAccessibility")
    }
    static var waitingForExploration: String { L10n.text("ContentSearchText.waitingForExploration") }
    static var analyzeButton: String { L10n.text("ContentSearchText.analyzeButton") }
    static var analyzeButtonAccessibility: String { L10n.text("ContentSearchText.analyzeButtonAccessibility") }
    static var truncatedDescription: String { L10n.text("ContentSearchText.truncatedDescription") }
    static var limitsButton: String { L10n.text("ContentSearchText.limitsButton") }
    static var limitsTitle: String { L10n.text("ContentSearchText.limitsTitle") }
    static var limitsFieldAccessibility: String { L10n.text("ContentSearchText.limitsFieldAccessibility") }
    static var smartCollectionBlocked: String { L10n.text("ContentSearchText.smartCollectionBlocked") }
    static var inspectorJPEGProvenance: String { L10n.text("ContentSearchText.inspectorJPEGProvenance") }
    static var modelRemoveConfirmation: String { L10n.text("ContentSearchText.modelRemoveConfirmation") }

    enum Mode {
        static var namePlaceholder: String { L10n.text("ContentSearchText.Mode.namePlaceholder") }
        static var contentPlaceholder: String { L10n.text("ContentSearchText.Mode.contentPlaceholder") }
        static func accessibilityLabel(mode: String) -> String {
            L10n.text("ContentSearchText.Mode.accessibilityLabel", mode)
        }
        static var name: String { L10n.text("ContentSearchText.Mode.name") }
        static var content: String { L10n.text("ContentSearchText.Mode.content") }
    }

    enum Chip {
        static func title(description: String) -> String {
            let limit = 40
            let shortened = description.count > limit
                ? String(description.prefix(limit)) + "…"
                : description
            return L10n.text("ContentSearchText.Chip.title", shortened)
        }

        static func accessibilityLabel(fullDescription: String) -> String {
            L10n.text("ContentSearchText.Chip.accessibilityLabel", fullDescription)
        }
    }

    enum Panel {
        static var noModelTitle: String { L10n.text("ContentSearchText.Panel.noModelTitle") }
        static var noModelBody: String { L10n.text("ContentSearchText.Panel.noModelBody") }
        static var verifyingTitle: String { L10n.text("ContentSearchText.Panel.verifyingTitle") }
        static var verifyingBody: String { L10n.text("ContentSearchText.Panel.verifyingBody") }
        static var verifyingAccessibility: String { L10n.text("ContentSearchText.Panel.verifyingAccessibility") }
        static var embeddedDamagedTitle: String { L10n.text("ContentSearchText.Panel.embeddedDamagedTitle") }
        static var importingTitle: String { L10n.text("ContentSearchText.Panel.importingTitle") }
        static var cancelImport: String { L10n.text("ContentSearchText.Panel.cancelImport") }
        static var importFailedTitle: String { L10n.text("ContentSearchText.Panel.importFailedTitle") }
        static var retry: String { L10n.text("ContentSearchText.Panel.retry") }
        static var close: String { L10n.text("ContentSearchText.Panel.close") }
        static var damagedTitle: String { L10n.text("ContentSearchText.Panel.damagedTitle") }
        static var damagedBody: String { L10n.text("ContentSearchText.Panel.damagedBody") }
        static var analyzeTitle: String { L10n.text("ContentSearchText.Panel.analyzeTitle") }
        static var analyzeBody: String { L10n.text("ContentSearchText.Panel.analyzeBody") }
        static var analysisWaitingForExplorationTitle: String {
            L10n.text("ContentSearchText.Panel.analysisWaitingForExplorationTitle")
        }
        static var analysisWaitingForExplorationBody: String {
            L10n.text("ContentSearchText.Panel.analysisWaitingForExplorationBody")
        }
        static func explorationPhotosFound(_ count: Int) -> String {
            let number = count.formatted(.number.locale(AppLocale.formatting))
            if count > 1 {
                return L10n.text("ContentSearchText.Panel.explorationPhotosFound.many", number)
            }
            return L10n.text("ContentSearchText.Panel.explorationPhotosFound.one", number)
        }
        static var analysisWaitingForExplorationAccessibility: String {
            L10n.text("ContentSearchText.Panel.analysisWaitingForExplorationAccessibility")
        }
        static var analyzeLibraryButton: String { L10n.text("ContentSearchText.Panel.analyzeLibraryButton") }
        static func analysisRunningTitle(done: String, total: String) -> String {
            L10n.text("ContentSearchText.Panel.analysisRunningTitle", done, total)
        }
        static var analysisRunningBody: String { L10n.text("ContentSearchText.Panel.analysisRunningBody") }
        static var cancelAnalysis: String { L10n.text("ContentSearchText.Panel.cancelAnalysis") }
        static var nothingInViewTitle: String { L10n.text("ContentSearchText.Panel.nothingInViewTitle") }
        static var nothingInViewBody: String { L10n.text("ContentSearchText.Panel.nothingInViewBody") }
        static var analyzeShort: String { L10n.text("ContentSearchText.Panel.analyzeShort") }
        static var tooLargeTitle: String { L10n.text("ContentSearchText.Panel.tooLargeTitle") }
        static var tooLargeBody: String { L10n.text("ContentSearchText.Panel.tooLargeBody") }
        static var offlineTitle: String { L10n.text("ContentSearchText.Panel.offlineTitle") }
        static var offlineBody: String { L10n.text("ContentSearchText.Panel.offlineBody") }
    }

    enum Header {
        static func truncated(showing: Int, eligible: Int, total: Int, unit: String) -> String {
            let showingText = showing.formatted(.number.locale(AppLocale.formatting))
            let eligibleText = eligible.formatted(.number.locale(AppLocale.formatting))
            return L10n.text("ContentSearchText.Header.truncated", showingText, eligibleText)
        }

        static func allRanked(eligible: Int, total: Int, unit: String) -> String {
            if eligible == total {
                let totalText = total.formatted(.number.locale(AppLocale.formatting))
                return L10n.text("ContentSearchText.Header.allRanked.allInView", totalText, unit)
            }
            let eligibleText = eligible.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            return L10n.text("ContentSearchText.Header.allRanked.partial", eligibleText, totalText)
        }

        static func notAnalyzed(_ count: Int) -> String {
            L10n.text("ContentSearchText.Header.notAnalyzed", count)
        }
        static var detailsButton: String { L10n.text("ContentSearchText.Header.detailsButton") }
        static var detailsAccessibility: String { L10n.text("ContentSearchText.Header.detailsAccessibility") }
        static func analysisProgress(done: String, total: String) -> String {
            ContentSearchText.Analysis.running(done: done, total: total)
        }
        static func newlyAnalyzed(_ count: Int) -> String {
            L10n.text("ContentSearchText.Header.newlyAnalyzed", count)
        }
        static var refreshButton: String { L10n.text("ContentSearchText.Header.refreshButton") }
    }

    enum Analysis {
        static var modelUnavailable: String { L10n.text("ContentSearchText.Analysis.modelUnavailable") }
        static var modelUnavailableAccessibility: String {
            L10n.text("ContentSearchText.Analysis.modelUnavailableAccessibility")
        }
        static var catalogUnavailable: String { L10n.text("ContentSearchText.Analysis.catalogUnavailable") }
        static var catalogUnavailableAccessibility: String {
            L10n.text("ContentSearchText.Analysis.catalogUnavailableAccessibility")
        }
        static var libraryAccessLost: String { L10n.text("ContentSearchText.Analysis.libraryAccessLost") }
        static var libraryAccessLostAccessibility: String {
            L10n.text("ContentSearchText.Analysis.libraryAccessLostAccessibility")
        }
        static var libraryOffline: String { L10n.text("ContentSearchText.Analysis.libraryOffline") }
        static var libraryOfflineAccessibility: String {
            L10n.text("ContentSearchText.Analysis.libraryOfflineAccessibility")
        }
        static var autoStartScheduled: String { L10n.text("ContentSearchText.Analysis.autoStartScheduled") }
        static var autoStartAccessibility: String { L10n.text("ContentSearchText.Analysis.autoStartAccessibility") }
        static func autoStartCountdown(seconds: Int) -> String {
            L10n.text("ContentSearchText.Analysis.autoStartCountdown", seconds)
        }
        static var autoStartCancel: String { L10n.text("ContentSearchText.Analysis.autoStartCancel") }
        static var autoStartCancelAccessibility: String {
            L10n.text("ContentSearchText.Analysis.autoStartCancelAccessibility")
        }
        static var etaUnavailable: String { L10n.text("ContentSearchText.Analysis.etaUnavailable") }
        static var etaBeyond24Hours: String { L10n.text("ContentSearchText.Analysis.etaBeyond24Hours") }
        static var completeInView: String { L10n.text("ContentSearchText.Analysis.completeInView") }
        static var completeAccessibility: String { L10n.text("ContentSearchText.Analysis.completeAccessibility") }
        static var notStartedAccessibility: String { L10n.text("ContentSearchText.Analysis.notStartedAccessibility") }

        static func running(done: String, total: String) -> String {
            L10n.text("ContentSearchText.Analysis.running", done, total)
        }
        static var runningUnknownTotal: String { L10n.text("ContentSearchText.Analysis.runningUnknownTotal") }
        static func notStarted(count: Int) -> String {
            notStarted(remaining: count)
        }
        static func notStarted(remaining: Int) -> String {
            let number = remaining.formatted(.number.locale(AppLocale.formatting))
            if remaining > 1 {
                return L10n.text("ContentSearchText.Analysis.notStarted.many", number)
            }
            return L10n.text("ContentSearchText.Analysis.notStarted.one", number)
        }

        static func pendingInView(count: Int) -> String {
            if count > 1 {
                let number = count.formatted(.number.locale(AppLocale.formatting))
                return L10n.text("ContentSearchText.Analysis.pendingInView.many", number)
            }
            return L10n.text("ContentSearchText.Analysis.pendingInView.one")
        }
        static func runningProgress(done: Int, total: Int, eta: ContentSearchAnalysisETA) -> String {
            let doneText = done.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            let etaPart = eta.phrase
            if case .unavailable = eta {
                return L10n.text("ContentSearchText.Analysis.runningProgress.unavailable", doneText, totalText)
            }
            if case .cappedBeyond24Hours = eta {
                return L10n.text("ContentSearchText.Analysis.runningProgress.beyond24Hours", doneText, totalText)
            }
            return L10n.text("ContentSearchText.Analysis.runningProgress.estimated", doneText, totalText, etaPart)
        }
        static func pausedByUser(done: Int, total: Int) -> String {
            if total > 0 {
                let doneText = done.formatted(.number.locale(AppLocale.formatting))
                let totalText = total.formatted(.number.locale(AppLocale.formatting))
                return L10n.text("ContentSearchText.Analysis.pausedByUser.withProgress", doneText, totalText)
            }
            return paused
        }
        static func etaPhrase(seconds: TimeInterval) -> String {
            let rounded = humanRoundedETA(seconds: seconds)
            if rounded.hours > 0 {
                if rounded.minutes > 0 {
                    return L10n.text(
                        "ContentSearchText.Analysis.etaPhrase.hoursMinutes",
                        rounded.hours,
                        rounded.minutes
                    )
                }
                return L10n.text("ContentSearchText.Analysis.etaPhrase.hoursOnly", rounded.hours)
            }
            if rounded.minutes > 0 { return L10n.text("ContentSearchText.Analysis.etaPhrase.minutes", rounded.minutes) }
            return L10n.text("ContentSearchText.Analysis.etaPhrase.minutes", max(1, rounded.minutes))
        }
        private static func humanRoundedETA(seconds: TimeInterval) -> (hours: Int, minutes: Int) {
            let totalMinutes: Int
            if seconds > 600 {
                totalMinutes = Int(ceil(seconds / 60))
            } else {
                totalMinutes = max(1, Int(ceil(seconds / 60)))
            }
            return (totalMinutes / 60, totalMinutes % 60)
        }
        static func systemPaused(reason: SystemThrottleReason, done: Int?, total: Int?) -> String {
            let reasonText = shortReason(reason)
            guard let done, let total, total > 0 else {
                return L10n.text("ContentSearchText.Analysis.systemPaused.base", reasonText)
            }
            let doneText = done.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            return L10n.text("ContentSearchText.Analysis.systemPaused.withProgress", reasonText, doneText, totalText)
        }
        static func throttledWithReason(reason: SystemThrottleReason, done: Int?, total: Int?) -> String {
            let reasonText = shortReason(reason)
            guard let done, let total, total > 0 else {
                return L10n.text("ContentSearchText.Analysis.throttledWithReason.base", reasonText)
            }
            let doneText = done.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            return L10n.text(
                "ContentSearchText.Analysis.throttledWithReason.withProgress",
                reasonText,
                doneText,
                totalText
            )
        }
        static func systemPausedAccessibility(reason: SystemThrottleReason) -> String {
            L10n.text("ContentSearchText.Analysis.systemPausedAccessibility", shortReason(reason))
        }
        static func libraryWideProgress(percent: Int) -> String {
            L10n.text("ContentSearchText.Analysis.libraryWideProgress", percent)
        }
        static func libraryWideProgressAccessibility(percent: Int) -> String {
            L10n.text("ContentSearchText.Analysis.libraryWideProgressAccessibility", percent)
        }
        private static func shortReason(_ reason: SystemThrottleReason) -> String {
            switch reason {
            case .thermalFair, .thermalSerious, .thermalCritical, .higherPriorityWork:
                return L10n.text("ContentSearchText.Analysis.shortReason.thermal")
            case .batteryLow:
                return L10n.text("ContentSearchText.Analysis.shortReason.batteryLow")
            case .batteryPolicy:
                return L10n.text("ContentSearchText.Analysis.shortReason.batteryPolicy")
            case .batteryPowerSaving:
                return L10n.text("ContentSearchText.Analysis.shortReason.batteryPowerSaving")
            }
        }
        static var finished: String { L10n.text("ContentSearchText.Analysis.finished") }
        static var paused: String { L10n.text("ContentSearchText.Analysis.paused") }
        static var pausedAccessibility: String { L10n.text("ContentSearchText.Analysis.pausedAccessibility") }
        static var runningAccessibility: String { L10n.text("ContentSearchText.Analysis.runningAccessibility") }
        static var throttled: String { L10n.text("ContentSearchText.Analysis.throttled") }
        static var throttledAccessibility: String { L10n.text("ContentSearchText.Analysis.throttledAccessibility") }
        static var pausedBatteryLow: String { L10n.text("ContentSearchText.Analysis.pausedBatteryLow") }
        static var pausedThermal: String { L10n.text("ContentSearchText.Analysis.pausedThermal") }
        static var pausedBatteryPolicy: String { L10n.text("ContentSearchText.Analysis.pausedBatteryPolicy") }
        static var pausedPowerSaving: String { L10n.text("ContentSearchText.Analysis.pausedPowerSaving") }
        static func pausedProgress(done: String, total: String) -> String {
            L10n.text("ContentSearchText.Analysis.pausedProgress", done, total)
        }
        static var pauseButton: String { L10n.text("ContentSearchText.Analysis.pauseButton") }
        static var pauseButtonAccessibility: String { L10n.text("ContentSearchText.Analysis.pauseButtonAccessibility") }
        static var resumeButton: String { L10n.text("ContentSearchText.Analysis.resumeButton") }
        static var resumeButtonAccessibility: String { L10n.text("ContentSearchText.Analysis.resumeButtonAccessibility") }
        static var resumeDespiteSystemButton: String { L10n.text("ContentSearchText.Analysis.resumeDespiteSystemButton") }
        static var resumeDespiteSystemAccessibility: String {
            L10n.text("ContentSearchText.Analysis.resumeDespiteSystemAccessibility")
        }
        static var resumeDespiteSystemWarning: String {
            L10n.text("ContentSearchText.Analysis.resumeDespiteSystemWarning")
        }

        static func message(for reason: SystemThrottleReason) -> String {
            systemPaused(reason: reason, done: nil, total: nil)
        }
    }

    /// Part des photos analysées dans la vue, en dessous de 20 %. `nil` sinon.
    static func lowSharePercent(eligible: Int, inView total: Int) -> Int? {
        guard total > 0, eligible * 5 < total else { return nil }
        if eligible == 0 { return 0 }
        return max(1, Int((Double(eligible) / Double(total) * 100).rounded()))
    }

    static func lowShareMessage(percent: Int) -> String {
        L10n.text("ContentSearchText.lowShareMessage", percent)
    }

    enum StatusLine {
        static var detailsMenu: String { L10n.text("ContentSearchText.StatusLine.detailsMenu") }
        static var clearContentSearch: String { L10n.text("ContentSearchText.StatusLine.clearContentSearch") }
        static var clearContentSearchAccessibility: String {
            L10n.text("ContentSearchText.StatusLine.clearContentSearchAccessibility")
        }
        static var openSettings: String { L10n.text("ContentSearchText.StatusLine.openSettings") }
        static var openSettingsAccessibility: String {
            L10n.text("ContentSearchText.StatusLine.openSettingsAccessibility")
        }
        static var modelBlocked: String { L10n.text("ContentSearchText.StatusLine.modelBlocked") }
        static var retrySearch: String { L10n.text("ContentSearchText.StatusLine.retrySearch") }
        static var retrySearchAccessibility: String { L10n.text("ContentSearchText.StatusLine.retrySearchAccessibility") }
        static var saveAsCollection: String { L10n.text("ContentSearchText.StatusLine.saveAsCollection") }
        static var saveAsCollectionAccessibility: String {
            L10n.text("ContentSearchText.StatusLine.saveAsCollectionAccessibility")
        }
    }

    /// Texte posé sur la grille tant que le classement n'est pas affiché. `nil` une fois le résultat montré.
    static func gridStatus(isRanking: Bool, explorationRunning: Bool, photosLoaded: Bool) -> String? {
        guard isRanking else { return nil }
        if explorationRunning, !photosLoaded { return waitingForExploration }
        return rankingInProgress
    }

    enum Details {
        static var analyzed: String { L10n.text("ContentSearchText.Details.analyzed") }
        static var pending: String { L10n.text("ContentSearchText.Details.pending") }
        static var stale: String { L10n.text("ContentSearchText.Details.stale") }
        static var unsupported: String { L10n.text("ContentSearchText.Details.unsupported") }
        static var failed: String { L10n.text("ContentSearchText.Details.failed") }
        static var coupleDNG: String { L10n.text("ContentSearchText.Details.coupleDNG") }
        static var legacyRecipe: String { L10n.text("ContentSearchText.Details.legacyRecipe") }
        static var limitsLink: String { L10n.text("ContentSearchText.Details.limitsLink") }
        static var analysisSettingsLink: String { L10n.text("ContentSearchText.Details.analysisSettingsLink") }
        static var popoverTitle: String { L10n.text("ContentSearchText.Details.popoverTitle") }
    }

    enum Legacy {
        static var needsReanalysis: String { L10n.text("ContentSearchText.Legacy.needsReanalysis") }
        static var needsReanalysisExplanation: String {
            L10n.text("ContentSearchText.Legacy.needsReanalysisExplanation")
        }
        static func analyzedWithCurrentRecipe(_ count: Int) -> String {
            L10n.text("ContentSearchText.Legacy.analyzedWithCurrentRecipe", count)
        }
        static func stillOnPreviousRecipe(_ count: Int) -> String {
            L10n.text("ContentSearchText.Legacy.stillOnPreviousRecipe", count)
        }
    }

    enum Limits {
        static var approximate: String { L10n.text("ContentSearchText.Limits.approximate") }
        static var noCounting: String { L10n.text("ContentSearchText.Limits.noCounting") }
        static var negation: String { L10n.text("ContentSearchText.Limits.negation") }
        static var names: String { L10n.text("ContentSearchText.Limits.names") }
        static var textInImage: String { L10n.text("ContentSearchText.Limits.textInImage") }
        static var metadata: String { L10n.text("ContentSearchText.Limits.metadata") }
    }

    enum Sort {
        static var proximity: String { L10n.text("ContentSearchText.Sort.proximity") }
    }

    enum WeakMatch {
        static var bannerTitle: String { ContentSearchL10n.weakMatchText(.bannerTitle) }
        static var bannerSubtitle: String { ContentSearchL10n.weakMatchText(.bannerSubtitle) }
        static var showDespiteButton: String { ContentSearchL10n.weakMatchText(.showDespiteButton) }
        static var showDespiteAccessibility: String { ContentSearchL10n.weakMatchText(.showDespiteAccessibility) }
        static var gridAttenuatedAccessibility: String { ContentSearchL10n.weakMatchText(.gridAttenuatedAccessibility) }
        static var showTwoHundredMore: String { ContentSearchL10n.weakMatchText(.showTwoHundredMore) }
        static var showTwoHundredMoreAccessibility: String { ContentSearchL10n.weakMatchText(.showTwoHundredMoreAccessibility) }

        static var bannerAccessibility: String { ContentSearchL10n.weakMatchBannerAccessibility }
    }

    enum Settings {
        static var advancedTitle: String { L10n.text("ContentSearchText.Settings.advancedTitle") }
        static var embedded: String { L10n.text("ContentSearchText.Settings.embedded") }
        static var replacement: String { L10n.text("ContentSearchText.Settings.replacement") }
        static var replaceButton: String { L10n.text("ContentSearchText.Settings.replaceButton") }
        static var replaceAccessibility: String { L10n.text("ContentSearchText.Settings.replaceAccessibility") }
        static var restoreButton: String { L10n.text("ContentSearchText.Settings.restoreButton") }
        static var restoreAccessibility: String { L10n.text("ContentSearchText.Settings.restoreAccessibility") }
        static var restoreFailed: String { L10n.text("ContentSearchText.Settings.restoreFailed") }
        static var removeCopyFailed: String { L10n.text("ContentSearchText.Settings.removeCopyFailed") }
        static var removeDuplicate: String { L10n.text("ContentSearchText.Settings.removeDuplicate") }
        static var removeDuplicateAccessibility: String {
            L10n.text("ContentSearchText.Settings.removeDuplicateAccessibility")
        }
        static var removePrevious: String { L10n.text("ContentSearchText.Settings.removePrevious") }
        static var removePreviousAccessibility: String {
            L10n.text("ContentSearchText.Settings.removePreviousAccessibility")
        }
        static var replaceConfirmationTitle: String { L10n.text("ContentSearchText.Settings.replaceConfirmationTitle") }
        static var replaceConfirmation: String { L10n.text("ContentSearchText.Settings.replaceConfirmation") }
        static var restoreConfirmationTitle: String { L10n.text("ContentSearchText.Settings.restoreConfirmationTitle") }
        static var restoreConfirmation: String { L10n.text("ContentSearchText.Settings.restoreConfirmation") }
        static var redundantNotice: String { L10n.text("ContentSearchText.Settings.redundantNotice") }
        static var differentPackageNotice: String { L10n.text("ContentSearchText.Settings.differentPackageNotice") }
        static var removeCopyConfirmation: String { L10n.text("ContentSearchText.Settings.removeCopyConfirmation") }
        static var autoAnalyzeToggle: String { L10n.text("ContentSearchText.Settings.autoAnalyzeToggle") }
        static var autoAnalyzeHelp: String { L10n.text("ContentSearchText.Settings.autoAnalyzeHelp") }
        static var autoAnalyzeAccessibility: String { L10n.text("ContentSearchText.Settings.autoAnalyzeAccessibility") }
        static var skipOnBatteryToggle: String { L10n.text("ContentSearchText.Settings.skipOnBatteryToggle") }
        static var skipOnBatteryHelp: String { L10n.text("ContentSearchText.Settings.skipOnBatteryHelp") }
        static var skipOnBatteryAccessibility: String { L10n.text("ContentSearchText.Settings.skipOnBatteryAccessibility") }
    }

    static func migrationNotice(_ notice: EmbeddedSemanticMigration.Notice) -> String {
        switch notice {
        case .redundantImport:
            return Settings.redundantNotice
        case .importedPackageLeftInPlace:
            return Settings.differentPackageNotice
        case .reimportRequired:
            return ContentSearchL10n.semanticNotice(.reimportRequired)
        }
    }

    enum Import {
        static var verify: String { L10n.text("ContentSearchText.Import.verify") }
        static var copy: String { L10n.text("ContentSearchText.Import.copy") }
        static var textCheck: String { L10n.text("ContentSearchText.Import.textCheck") }
    }

    /// Refus d'import en mots simples ([contracts/modele-texte.md](../specs/042-recherche-par-contenu/contracts/modele-texte.md)).
    static func importRefusalMessage(_ refusal: SemanticModelImportRefusal) -> String {
        switch refusal {
        case .manifestMissing:
            return L10n.text("ContentSearchText.importRefusal.manifestMissing")
        case .manifestInvalid:
            return L10n.text("ContentSearchText.importRefusal.manifestInvalid")
        case .artifactMissing, .compiledModelTreeIncomplete:
            return L10n.text("ContentSearchText.importRefusal.artifactMissing")
        case .artifactHashMismatch:
            return L10n.text("ContentSearchText.importRefusal.artifactHashMismatch")
        case .artifactPathNotConfined, .compiledModelSymlinkEscape:
            return L10n.text("ContentSearchText.importRefusal.artifactPathNotConfined")
        case .vectorSpaceMismatch, .pairingMismatch:
            return L10n.text("ContentSearchText.importRefusal.vectorSpaceMismatch")
        case .legacyImageRecipe:
            return ContentSearchL10n.semanticNotice(.reimportRequired)
        case let .insufficientDisk(requiredBytes):
            let mo = max(1, Int((Double(requiredBytes) / 1_000_000.0).rounded()))
            return L10n.text("ContentSearchText.importRefusal.insufficientDisk", mo)
        case .selfCheckFailed:
            return L10n.text("ContentSearchText.importRefusal.selfCheckFailed")
        case .modelLoadFailed:
            return L10n.text("ContentSearchText.importRefusal.modelLoadFailed")
        case .cancelled:
            return ""
        }
    }

    static func readableFailure(_ error: Error) -> String {
        L10n.text("ContentSearchText.readableFailure")
    }

    /// Tous les textes exposés à l'interface ou à l'accessibilité (contrôle V-21).
    static var allUserFacingStrings: [String] {
        let strings: [String] = [
            encodeFailure, preparingModel, rankingInProgress, rankingInProgressAccessibility,
            waitingForExploration, analyzeButton, analyzeButtonAccessibility,
            truncatedDescription, limitsButton, limitsTitle, limitsFieldAccessibility, smartCollectionBlocked,
            inspectorJPEGProvenance, modelRemoveConfirmation,
            Mode.namePlaceholder, Mode.contentPlaceholder, Mode.name, Mode.content,
            Mode.accessibilityLabel(mode: Mode.name), Mode.accessibilityLabel(mode: Mode.content),
            Panel.noModelTitle, Panel.noModelBody, Panel.verifyingTitle, Panel.verifyingBody,
            Panel.verifyingAccessibility, Panel.embeddedDamagedTitle, Panel.importingTitle,
            Panel.cancelImport, Panel.importFailedTitle, Panel.retry, Panel.close,
            Panel.damagedTitle, Panel.damagedBody, Panel.analyzeTitle, Panel.analyzeBody,
            Panel.analysisWaitingForExplorationTitle, Panel.analysisWaitingForExplorationBody,
            Panel.analysisWaitingForExplorationAccessibility,
            Panel.explorationPhotosFound(12_329),
            Panel.analyzeLibraryButton, Panel.analysisRunningBody, Panel.cancelAnalysis,
            Panel.nothingInViewTitle, Panel.nothingInViewBody, Panel.analyzeShort,
            Panel.tooLargeTitle, Panel.tooLargeBody, Panel.offlineTitle, Panel.offlineBody,
            Header.notAnalyzed(1), Header.detailsButton, Header.detailsAccessibility, Header.refreshButton,
            StatusLine.clearContentSearch, StatusLine.clearContentSearchAccessibility,
            StatusLine.openSettings, StatusLine.openSettingsAccessibility, StatusLine.modelBlocked,
            StatusLine.retrySearch, StatusLine.retrySearchAccessibility,
            Analysis.pendingInView(count: 12), Analysis.pendingInView(count: 1),
            Details.analyzed, Details.pending, Details.stale, Details.unsupported, Details.failed,
            Details.coupleDNG, Details.legacyRecipe, Details.limitsLink, Details.analysisSettingsLink,
            Details.popoverTitle, StatusLine.detailsMenu,
            Legacy.needsReanalysis, Legacy.needsReanalysisExplanation,
            Legacy.analyzedWithCurrentRecipe(3),
            Legacy.stillOnPreviousRecipe(2),
            Limits.approximate, Limits.noCounting, Limits.negation, Limits.names,
            Limits.textInImage, Limits.metadata,
            Sort.proximity,
            Settings.advancedTitle, Settings.embedded, Settings.replacement,
            Settings.replaceButton, Settings.replaceAccessibility,
            Settings.restoreButton, Settings.restoreAccessibility, Settings.restoreFailed, Settings.removeCopyFailed,
            Settings.removeDuplicate, Settings.removeDuplicateAccessibility,
            Settings.removePrevious, Settings.removePreviousAccessibility,
            Settings.replaceConfirmationTitle, Settings.replaceConfirmation,
            Settings.restoreConfirmationTitle, Settings.restoreConfirmation,
            Settings.redundantNotice, Settings.differentPackageNotice, Settings.removeCopyConfirmation,
            migrationNotice(.redundantImport), migrationNotice(.reimportRequired),
            Import.verify, Import.copy, Import.textCheck,
            importRefusalMessage(.manifestMissing),
            importRefusalMessage(.legacyImageRecipe),
            importRefusalMessage(.selfCheckFailed),
            readableFailure(NSError(domain: "test", code: 0)),
            Chip.title(description: "exemple"),
            Chip.accessibilityLabel(fullDescription: "exemple"),
            Panel.analysisRunningTitle(done: "1", total: "2"),
            Analysis.running(done: "1", total: "9"),
            Analysis.runningUnknownTotal,
            Analysis.notStarted(count: 1),
            Analysis.notStarted(count: 75_854),
            Analysis.notStarted(remaining: 3),
            Analysis.runningProgress(done: 2, total: 10, eta: .unavailable),
            Analysis.runningProgress(done: 1, total: 9, eta: .seconds(600)),
            Analysis.modelUnavailable,
            Analysis.modelUnavailableAccessibility,
            Analysis.catalogUnavailable, Analysis.catalogUnavailableAccessibility,
            Analysis.libraryAccessLost, Analysis.libraryAccessLostAccessibility,
            Analysis.libraryOffline,
            Analysis.libraryOfflineAccessibility,
            Analysis.autoStartScheduled,
            Analysis.autoStartCountdown(seconds: 30),
            Analysis.autoStartCancel,
            Analysis.autoStartCancelAccessibility,
            Analysis.autoStartAccessibility,
            Analysis.completeInView,
            Analysis.completeAccessibility,
            Analysis.etaUnavailable,
            Analysis.etaBeyond24Hours,
            Analysis.libraryWideProgress(percent: 12),
            Analysis.libraryWideProgressAccessibility(percent: 12),
            Analysis.systemPaused(reason: .batteryLow, done: 1, total: 9),
            Analysis.throttledWithReason(reason: .thermalFair, done: 2, total: 40),
            Analysis.finished,
            Analysis.paused,
            Analysis.pausedAccessibility,
            Analysis.throttled,
            Analysis.throttledAccessibility,
            Analysis.pausedBatteryLow,
            Analysis.pausedThermal,
            Analysis.pauseButton,
            Analysis.pauseButtonAccessibility,
            Analysis.resumeButton,
            Analysis.resumeButtonAccessibility,
            Analysis.resumeDespiteSystemButton,
            Analysis.resumeDespiteSystemAccessibility,
            Analysis.resumeDespiteSystemWarning,
            Settings.skipOnBatteryToggle,
            Settings.skipOnBatteryHelp,
            Settings.skipOnBatteryAccessibility,
            lowShareMessage(percent: 6),
            Header.analysisProgress(done: "1", total: "9"),
            Header.newlyAnalyzed(4),
            WeakMatch.bannerTitle,
            WeakMatch.bannerSubtitle,
            WeakMatch.showDespiteButton,
            WeakMatch.showDespiteAccessibility,
            WeakMatch.gridAttenuatedAccessibility,
            WeakMatch.showTwoHundredMore,
            WeakMatch.showTwoHundredMoreAccessibility,
            WeakMatch.bannerAccessibility,
        ]
        return strings
    }
}