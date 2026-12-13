import CullingCore
import CullingMedia
import Foundation

/// Textes uniques de la recherche par contenu ([contracts/interface.md](specs/042-recherche-par-contenu/contracts/interface.md)).
enum ContentSearchText {
    static let forbiddenWords: [String] = [
        "probabilité", "confiance", "certitude", "reconnu", "identifié", "correspond",
        "pourcentage", "%", "score",
    ]

    static let encodeFailure = "La description n'a pas pu être préparée."
    static let preparingModel = "Préparation du modèle…"
    static let rankingInProgress = "Classement des photos analysées…"
    static let rankingInProgressAccessibility = "Classement des photos analysées en cours"
    static let waitingForExploration = "En attente de l'exploration de la bibliothèque"
    static let analyzeButton = "Analyser"
    static let analyzeButtonAccessibility =
        "Lancer l'analyse des photos pas encore analysées dans cette vue"
    static let truncatedDescription = "Description raccourcie pour le modèle."
    static let limitsButton = "Limites"
    static let limitsTitle = "Ce que la recherche par contenu ne fait pas"
    static let limitsFieldAccessibility = "Limites de la recherche par contenu"
    static let smartCollectionBlocked = "La recherche par contenu ne s'enregistre pas comme collection intelligente."
    static let inspectorJPEGProvenance = "Proximité calculée sur le JPEG"
    static let modelRemoveConfirmation =
        "La copie importée sera retirée de cet ordinateur. Le modèle fourni avec l'application sera utilisé. Les photos déjà analysées sont conservées : elles ne sont pas effacées."

    enum Mode {
        static let namePlaceholder = "Rechercher un fichier…"
        static let contentPlaceholder = "Décrire ce que montre la photo…"
        static func accessibilityLabel(mode: String) -> String { "Mode de recherche : \(mode)" }
        static let name = "Nom"
        static let content = "Contenu"
    }

    enum Chip {
        static func title(description: String) -> String {
            let limit = 40
            let shortened = description.count > limit
                ? String(description.prefix(limit)) + "…"
                : description
            return "Contenu : \(shortened)"
        }

        static func accessibilityLabel(fullDescription: String) -> String {
            "Contenu : \(fullDescription). Retirer."
        }
    }

    enum Panel {
        static let noModelTitle = "Le modèle n'est pas disponible"
        static let noModelBody =
            "Cette installation ne contient pas le modèle de recherche par contenu. Réinstallez l'application."
        static let verifyingTitle = "Vérification du modèle"
        static let verifyingBody =
            "L'application vérifie le modèle fourni. Au premier lancement, cela prend moins d'une seconde."
        static let verifyingAccessibility = "Vérification du modèle en cours"
        static let embeddedDamagedTitle = "Le modèle fourni avec l'application est inutilisable"
        static let importingTitle = "Import du modèle"
        static let cancelImport = "Annuler"
        static let importFailedTitle = "Le modèle n'a pas été importé"
        static let retry = "Réessayer"
        static let close = "Fermer"
        static let damagedTitle = "Le modèle remplaçant est inutilisable"
        static let damagedBody =
            "Ouvrez Réglages pour le remplacer. Vos photos déjà analysées sont conservées."
        static let analyzeTitle = "Analyser vos photos"
        static let analyzeBody =
            "Pour chercher, l'application doit d'abord regarder vos photos. Cela peut durer longtemps sur une grande bibliothèque et se fait sur cet ordinateur. Vous pouvez chercher dès les premières photos analysées."
        static let analysisWaitingForExplorationTitle = "Analyse en attente"
        static let analysisWaitingForExplorationBody =
            "L'analyse du contenu démarrera dès que l'exploration de la bibliothèque sera terminée."
        static func explorationPhotosFound(_ count: Int) -> String {
            let number = count.formatted(.number.locale(AppLocale.formatting))
            if count > 1 { return "\(number) photos trouvées" }
            return "\(number) photo trouvée"
        }
        static let analysisWaitingForExplorationAccessibility =
            "Analyse du contenu en attente de la fin de l'exploration de la bibliothèque"
        static let analyzeLibraryButton = "Analyser le contenu des photos de cette bibliothèque"
        static func analysisRunningTitle(done: String, total: String) -> String {
            "Analyse en cours : \(done) sur \(total)"
        }
        static let analysisRunningBody = "Les premiers résultats seront disponibles dans un instant."
        static let cancelAnalysis = "Annuler l'analyse"
        static let nothingInViewTitle = "Aucune photo analysée dans cette vue"
        static let nothingInViewBody =
            "Les photos de cette vue n'ont pas encore de vecteur. La grille précédente reste affichée."
        static let analyzeShort = "Analyser…"
        static let tooLargeTitle = "Bibliothèque trop grande pour cette version"
        static let tooLargeBody = "La recherche par contenu est limitée à 130 000 photos analysées."
        static let offlineTitle = "Dossier indisponible"
        static let offlineBody = "Reconnectez le dossier pour lancer l'analyse."
    }

    enum Header {
        static func truncated(showing: Int, eligible: Int, total: Int, unit: String) -> String {
            let showingText = showing.formatted(.number.locale(AppLocale.formatting))
            let eligibleText = eligible.formatted(.number.locale(AppLocale.formatting))
            return "\(showingText) plus proches sur \(eligibleText)"
        }

        static func allRanked(eligible: Int, total: Int, unit: String) -> String {
            if eligible == total {
                return "Les \(total.formatted(.number.locale(AppLocale.formatting))) \(unit) de cette vue sont classées"
            }
            let eligibleText = eligible.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            return "\(eligibleText) classées par proximité sur \(totalText)"
        }

        static func notAnalyzed(_ count: Int) -> String { "· \(count) non analysées" }
        static let detailsButton = "Détails"
        static let detailsAccessibility = "Détails de l'analyse et de la couverture"
        static func analysisProgress(done: String, total: String) -> String {
            ContentSearchText.Analysis.running(done: done, total: total)
        }
        static func newlyAnalyzed(_ count: Int) -> String { "\(count) photos analysées depuis · Actualiser" }
        static let refreshButton = "Actualiser"
    }

    enum Analysis {
        static let modelUnavailable = "Modèle de recherche non prêt."
        static let modelUnavailableAccessibility = "Modèle de recherche non prêt"
        static let catalogUnavailable = "Le catalogue photo n'est pas disponible."
        static let catalogUnavailableAccessibility = "Catalogue photo indisponible"
        static let libraryAccessLost = "Le dossier de la bibliothèque n'a pas pu être ouvert."
        static let libraryAccessLostAccessibility = "Impossible d'ouvrir le dossier de la bibliothèque"
        static let libraryOffline = "Bibliothèque indisponible — analyse impossible."
        static let libraryOfflineAccessibility = "Bibliothèque indisponible, analyse impossible"
        static let autoStartScheduled = "Démarrage automatique prévu"
        static let autoStartAccessibility = "Démarrage automatique de l'analyse du contenu prévu"
        static func autoStartCountdown(seconds: Int) -> String {
            "L'analyse démarre dans \(seconds) s"
        }
        static let autoStartCancel = "Annuler"
        static let autoStartCancelAccessibility = "Annuler le démarrage automatique de l'analyse"
        static let etaUnavailable = "estimation indisponible"
        static let etaBeyond24Hours = "plus de 24 h"
        static let completeInView = "Analyse terminée — toutes les photos de cette vue sont prêtes."
        static let completeAccessibility = "Analyse terminée pour toutes les photos de cette vue"
        static let notStartedAccessibility = "Analyse non lancée"

        static func running(done: String, total: String) -> String {
            "Analyse en cours — \(done) sur \(total)"
        }
        static let runningUnknownTotal = "Analyse en cours…"
        static func notStarted(count: Int) -> String {
            notStarted(remaining: count)
        }
        static func notStarted(remaining: Int) -> String {
            let number = remaining.formatted(.number.locale(AppLocale.formatting))
            let noun = remaining > 1 ? "photos restantes" : "photo restante"
            return "Analyse non lancée — \(number) \(noun)"
        }

        static func pendingInView(count: Int) -> String {
            let number = count.formatted(.number.locale(AppLocale.formatting))
            if count > 1 {
                return "Pas encore \(number) photos analysées dans cette vue"
            }
            return "Pas encore une photo analysée dans cette vue"
        }
        static func runningProgress(done: Int, total: Int, eta: ContentSearchAnalysisETA) -> String {
            let doneText = done.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            let etaPart = eta.phrase
            if case .unavailable = eta {
                return "Analyse en cours — \(doneText) sur \(totalText). Estimation indisponible."
            }
            if case .cappedBeyond24Hours = eta {
                return "Analyse en cours — \(doneText) sur \(totalText). Plus de 24 h restantes."
            }
            return "Analyse en cours — \(doneText) sur \(totalText). Environ \(etaPart) restantes."
        }
        static func pausedByUser(done: Int, total: Int) -> String {
            if total > 0 {
                let doneText = done.formatted(.number.locale(AppLocale.formatting))
                let totalText = total.formatted(.number.locale(AppLocale.formatting))
                return "Analyse en pause — \(doneText) sur \(totalText)"
            }
            return paused
        }
        static func etaPhrase(seconds: TimeInterval) -> String {
            let rounded = humanRoundedETA(seconds: seconds)
            if rounded.hours > 0 {
                if rounded.minutes > 0 {
                    return "\(rounded.hours) h \(String(format: "%02d", rounded.minutes))"
                }
                return "\(rounded.hours) h"
            }
            if rounded.minutes > 0 { return "\(rounded.minutes) min" }
            return "\(max(1, rounded.minutes)) min"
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
            let base = "Analyse en pause — \(shortReason(reason))"
            guard let done, let total, total > 0 else { return base }
            let doneText = done.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            return "\(base) — \(doneText) sur \(totalText)"
        }
        static func throttledWithReason(reason: SystemThrottleReason, done: Int?, total: Int?) -> String {
            let base = "Analyse ralentie — \(shortReason(reason))"
            guard let done, let total, total > 0 else { return base }
            let doneText = done.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            return "\(base) — \(doneText) sur \(totalText)"
        }
        static func systemPausedAccessibility(reason: SystemThrottleReason) -> String {
            "Analyse en pause : \(shortReason(reason))"
        }
        static func libraryWideProgress(percent: Int) -> String {
            "Analyse du contenu : \(percent) %"
        }
        static func libraryWideProgressAccessibility(percent: Int) -> String {
            "Analyse du contenu, \(percent) pour cent"
        }
        private static func shortReason(_ reason: SystemThrottleReason) -> String {
            switch reason {
            case .thermalFair, .thermalSerious, .thermalCritical, .higherPriorityWork:
                return "l'ordinateur chauffe"
            case .batteryLow:
                return "batterie faible"
            case .batteryPolicy:
                return "sur batterie (réglage)"
            case .batteryPowerSaving:
                return "mode économie d'énergie"
            }
        }
        static let finished = "Analyse terminée"
        static let paused = "Analyse en pause"
        static let pausedAccessibility = "Analyse en pause"
        static let runningAccessibility = "Analyse en cours"
        static let throttled = "Analyse ralentie — l'ordinateur chauffe"
        static let throttledAccessibility = "Analyse ralentie : l'ordinateur chauffe"
        static let pausedBatteryLow = "Analyse en pause — batterie faible"
        static let pausedThermal = "Analyse en pause — l'ordinateur chauffe"
        static let pausedBatteryPolicy = "Analyse en pause — sur batterie (réglage)"
        static let pausedPowerSaving = "Analyse en pause — mode économie d'énergie"
        static func pausedProgress(done: String, total: String) -> String {
            "Analyse en pause — \(done) sur \(total)"
        }
        static let pauseButton = "Mettre en pause"
        static let pauseButtonAccessibility = "Mettre l'analyse en pause"
        static let resumeButton = "Reprendre"
        static let resumeButtonAccessibility = "Reprendre l'analyse"
        static let resumeDespiteSystemButton = "Reprendre quand même"
        static let resumeDespiteSystemAccessibility = "Reprendre l'analyse malgré les conditions système"
        static let resumeDespiteSystemWarning =
            "L'analyse peut réchauffer l'ordinateur ou vider la batterie plus vite."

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
        "Seulement \(percent) % des photos de cette vue sont analysées pour la recherche."
    }

    enum StatusLine {
        static let detailsMenu = "Détails ▾"
        static let clearContentSearch = "Tout effacer"
        static let clearContentSearchAccessibility = "Tout effacer la recherche par contenu"
        static let openSettings = "Ouvrir les réglages"
        static let openSettingsAccessibility = "Ouvrir les réglages pour le modèle de recherche"
        static let modelBlocked = "Le modèle de recherche n'est pas prêt."
        static let retrySearch = "Réessayer"
        static let retrySearchAccessibility = "Relancer la recherche par contenu"
    }

    /// Texte posé sur la grille tant que le classement n'est pas affiché. `nil` une fois le résultat montré.
    static func gridStatus(isRanking: Bool, explorationRunning: Bool, photosLoaded: Bool) -> String? {
        guard isRanking else { return nil }
        if explorationRunning, !photosLoaded { return waitingForExploration }
        return rankingInProgress
    }

    enum Details {
        static let analyzed = "analysées"
        static let pending = "pas encore analysées"
        static let stale = "à réanalyser (fichier modifié)"
        static let unsupported = "non pris en charge"
        static let failed = "échec d'analyse"
        static let coupleDNG = "pas de vecteur propre (DNG d'un couple)"
        static let legacyRecipe = "analyse ancienne (à refaire)"
        static let limitsLink = "Limites de la recherche…"
        static let analysisSettingsLink = "Réglages d'analyse…"
        static let popoverTitle = "Détails de l'analyse et de la couverture"
    }

    enum Legacy {
        static let needsReanalysis = "Analyse sur l’ancienne recette — à refaire"
        static let needsReanalysisExplanation =
            "Ces photos ne serviront pas à la recherche par contenu tant qu’elles n’auront pas été réanalysées avec la recette actuelle."
        static func analyzedWithCurrentRecipe(_ count: Int) -> String {
            "\(count) photos analysées avec la recette actuelle"
        }
        static func stillOnPreviousRecipe(_ count: Int) -> String {
            "\(count) photos encore sur l’ancienne analyse"
        }
    }

    enum Limits {
        static let approximate =
            "Les relations sont approximatives (une personne près d'un canoë rouge)."
        static let noCounting = "Les nombres ne sont pas comptés."
        static let negation = "La négation est ignorée."
        static let names = "Les noms propres de personnes sont inconnus."
        static let textInImage = "Le texte présent dans l'image n'est pas lu de façon fiable."
        static let metadata = "Les dates, lieux et réglages ne sont pas pris en compte."
    }

    enum Sort {
        static let proximity = "Proximité"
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
        static let advancedTitle = "Avancé"
        static let embedded = "Modèle fourni avec l'application"
        static let replacement = "Modèle remplaçant (importé)"
        static let replaceButton = "Remplacer le modèle…"
        static let replaceAccessibility = "Remplacer le modèle"
        static let restoreButton = "Rétablir le modèle fourni avec l'application"
        static let restoreAccessibility = "Rétablir le modèle fourni avec l'application"
        static let removeDuplicate = "Retirer la copie en double"
        static let removeDuplicateAccessibility = "Retirer la copie en double du modèle"
        static let removePrevious = "Retirer l'ancien modèle importé"
        static let removePreviousAccessibility = "Retirer l'ancien modèle importé"
        static let replaceConfirmationTitle = "Remplacer le modèle ?"
        static let replaceConfirmation =
            "Le modèle choisi sera utilisé à la place de celui fourni avec l'application. Les photos déjà analysées sont conservées : elles ne sont pas effacées. Une nouvelle analyse peut être nécessaire si le modèle n'est pas le même."
        static let restoreConfirmationTitle = "Rétablir le modèle fourni avec l'application ?"
        static let restoreConfirmation =
            "La copie importée sera retirée de cet ordinateur. Le modèle fourni avec l'application sera utilisé. Les photos déjà analysées sont conservées : elles ne sont pas effacées."
        static let redundantNotice =
            "Une copie du même modèle est encore sur cet ordinateur. Vous pouvez la retirer. Les photos déjà analysées sont conservées."
        static let differentPackageNotice =
            "Un ancien modèle importé est encore sur cet ordinateur. La recherche utilise le modèle fourni avec l'application. Les photos déjà analysées sont conservées."
        static let removeCopyConfirmation =
            "Retirer cette copie de cet ordinateur ? Les photos déjà analysées sont conservées : elles ne sont pas effacées."
        static let autoAnalyzeToggle = "Analyser automatiquement"
        static let autoAnalyzeHelp =
            "Après environ 45 secondes sans autre tâche en cours, l’analyse du contenu démarre pour la bibliothèque affichée. "
            + "Vous pouvez toujours lancer ou interrompre l’analyse manuellement."
        static let autoAnalyzeAccessibility =
            "Analyser automatiquement le contenu des photos de la bibliothèque affichée après un court délai"
        static let skipOnBatteryToggle = "Ne pas analyser sur batterie"
        static let skipOnBatteryHelp =
            "Sur batterie, l'analyse ne démarre pas et s'arrête si vous débranchez l'ordinateur. Branché sur secteur, seule la chaleur peut ralentir ou interrompre l'analyse."
        static let skipOnBatteryAccessibility = "Ne pas analyser le contenu des photos sur batterie"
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
        static let verify = "Vérification…"
        static let copy = "Copie…"
        static let textCheck = "Contrôle du texte…"
    }

    /// Refus d'import en mots simples ([contracts/modele-texte.md](../specs/042-recherche-par-contenu/contracts/modele-texte.md)).
    static func importRefusalMessage(_ refusal: SemanticModelImportRefusal) -> String {
        switch refusal {
        case .manifestMissing:
            return "Ce dossier ne contient pas un modèle complet."
        case .manifestInvalid:
            return "Ce dossier ne contient pas un modèle complet."
        case .artifactMissing, .compiledModelTreeIncomplete:
            return "Il manque un fichier du modèle."
        case .artifactHashMismatch:
            return "Un fichier du modèle ne correspond pas à son empreinte. Il est peut-être endommagé."
        case .artifactPathNotConfined, .compiledModelSymlinkEscape:
            return "Le dossier du modèle contient un chemin qui sort du dossier. Il n'est pas importé."
        case .vectorSpaceMismatch, .pairingMismatch:
            return "Ce modèle ne correspond pas à l'analyse déjà faite sur vos photos."
        case .legacyImageRecipe:
            return ContentSearchL10n.semanticNotice(.reimportRequired)
        case let .insufficientDisk(requiredBytes):
            let mo = max(1, Int((Double(requiredBytes) / 1_000_000.0).rounded()))
            return "Il n'y a pas assez de place pour copier le modèle (\(mo) Mo nécessaires)."
        case .selfCheckFailed:
            return "Le modèle de texte ne donne pas les résultats attendus."
        case .modelLoadFailed:
            return "Le modèle ne peut pas être chargé sur cet ordinateur."
        case .cancelled:
            return ""
        }
    }

    static func readableFailure(_ error: Error) -> String {
        "La recherche n'a pas abouti."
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
            Settings.restoreButton, Settings.restoreAccessibility,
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
            Header.truncated(showing: 200, eligible: 300, total: 400, unit: "photos"),
            Header.allRanked(eligible: 3, total: 3, unit: "photos"),
            Header.allRanked(eligible: 2, total: 5, unit: "prises de vue"),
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