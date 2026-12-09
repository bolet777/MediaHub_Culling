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
    static let searching = "Recherche…"
    static let searchInProgressAccessibility = "Recherche en cours"
    static let truncatedDescription = "Description raccourcie à la longueur que le modèle accepte."
    static let limitsButton = "Limites"
    static let limitsTitle = "Ce que la recherche par contenu ne fait pas"
    static let smartCollectionBlocked = "La recherche par contenu ne s'enregistre pas comme collection intelligente."
    static let inspectorJPEGProvenance = "Proximité calculée sur le JPEG"
    static let modelRemoveConfirmation =
        "Les photos analysées sont conservées. La recherche cessera de fonctionner jusqu'à un nouvel import."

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
        static let noModelTitle = "Chercher par ce que montre la photo"
        static let noModelBody =
            "Décrivez une photo avec des mots, en français ou en anglais. La recherche se fait entièrement sur cet ordinateur : rien n'est envoyé. Il faut d'abord importer un modèle (environ 750 Mo)."
        static let importButton = "Importer un modèle…"
        static let importingTitle = "Import du modèle"
        static let cancelImport = "Annuler"
        static let importFailedTitle = "Le modèle n'a pas été importé"
        static let retry = "Réessayer"
        static let close = "Fermer"
        static let damagedTitle = "Le modèle importé est endommagé"
        static let damagedBody = "Importez-le de nouveau. Vos photos analysées sont conservées."
        static let analyzeTitle = "Analyser vos photos"
        static let analyzeBody =
            "Pour chercher, l'application doit d'abord regarder vos photos. Cela peut durer longtemps sur une grande bibliothèque et se fait sur cet ordinateur. Vous pouvez chercher dès les premières photos analysées."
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
            "\(showing) plus proches · \(eligible) \(unit) analysées sur \(total) dans cette vue"
        }

        static func allRanked(eligible: Int, total: Int, unit: String) -> String {
            if eligible == total {
                return "Toutes les \(total) \(unit) de cette vue sont classées par proximité"
            }
            return "\(eligible) classées par proximité · \(eligible) analysées sur \(total) dans cette vue"
        }

        static func notAnalyzed(_ count: Int) -> String { "· \(count) non analysées" }
        static let detailsButton = "Détails"
        static func analysisProgress(done: String, total: String) -> String {
            "· analyse en cours : \(done) sur \(total)"
        }
        static func newlyAnalyzed(_ count: Int) -> String { "\(count) photos analysées depuis · Actualiser" }
        static let refreshButton = "Actualiser"
    }

    enum Details {
        static let pending = "en attente d'analyse"
        static let stale = "à réanalyser (fichier modifié)"
        static let unsupported = "non pris en charge"
        static let failed = "échec d'analyse"
        static let coupleDNG = "pas de vecteur propre (DNG d'un couple)"
        static let legacyRecipe = "analyse ancienne (à refaire)"
    }

    enum Legacy {
        static let needsReanalysis = "Analyse sur l’ancienne recette — à refaire"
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

    enum Settings {
        static let lineImported = "Recherche par contenu : modèle importé"
        static let removeModel = "retirer"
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
            return "Ce dossier ne contient pas un paquet de modèle complet."
        case .manifestInvalid:
            return "Ce dossier ne contient pas un paquet de modèle complet."
        case .artifactMissing, .compiledModelTreeIncomplete:
            return "Il manque un fichier du modèle."
        case .artifactHashMismatch:
            return "Un fichier du modèle ne correspond pas à son empreinte. Il est peut-être endommagé."
        case .artifactPathNotConfined, .compiledModelSymlinkEscape:
            return "Le paquet contient un chemin qui sort du dossier. Il n'est pas importé."
        case .vectorSpaceMismatch, .pairingMismatch:
            return "Ce modèle ne correspond pas à l'analyse déjà faite sur vos photos."
        case .legacyImageRecipe:
            return SemanticModelLaunch.reimportUserMessage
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
        var strings: [String] = [
            encodeFailure, preparingModel, searching, searchInProgressAccessibility,
            truncatedDescription, limitsButton, limitsTitle, smartCollectionBlocked,
            inspectorJPEGProvenance, modelRemoveConfirmation,
            Mode.namePlaceholder, Mode.contentPlaceholder, Mode.name, Mode.content,
            Mode.accessibilityLabel(mode: Mode.name), Mode.accessibilityLabel(mode: Mode.content),
            Panel.noModelTitle, Panel.noModelBody, Panel.importButton, Panel.importingTitle,
            Panel.cancelImport, Panel.importFailedTitle, Panel.retry, Panel.close,
            Panel.damagedTitle, Panel.damagedBody, Panel.analyzeTitle, Panel.analyzeBody,
            Panel.analyzeLibraryButton, Panel.analysisRunningBody, Panel.cancelAnalysis,
            Panel.nothingInViewTitle, Panel.nothingInViewBody, Panel.analyzeShort,
            Panel.tooLargeTitle, Panel.tooLargeBody, Panel.offlineTitle, Panel.offlineBody,
            Header.notAnalyzed(1), Header.detailsButton, Header.refreshButton,
            Details.pending, Details.stale, Details.unsupported, Details.failed, Details.coupleDNG,
            Details.legacyRecipe,
            Legacy.needsReanalysis,
            Legacy.analyzedWithCurrentRecipe(3),
            Legacy.stillOnPreviousRecipe(2),
            Limits.approximate, Limits.noCounting, Limits.negation, Limits.names,
            Limits.textInImage, Limits.metadata,
            Sort.proximity,             Settings.lineImported, Settings.removeModel,
            Import.verify, Import.copy, Import.textCheck,
            importRefusalMessage(.manifestMissing),
            importRefusalMessage(.legacyImageRecipe),
            importRefusalMessage(.selfCheckFailed),
            readableFailure(NSError(domain: "test", code: 0)),
            Chip.title(description: "exemple"),
            Chip.accessibilityLabel(fullDescription: "exemple"),
            Panel.analysisRunningTitle(done: "1", total: "2"),
            Header.truncated(showing: 200, eligible: 300, total: 400, unit: "photos"),
            Header.allRanked(eligible: 3, total: 3, unit: "photos"),
            Header.allRanked(eligible: 2, total: 5, unit: "prises de vue"),
            Header.analysisProgress(done: "1", total: "9"),
            Header.newlyAnalyzed(4),
        ]
        return strings
    }
}