import CullingCore
import Foundation

enum DiscoveryStatus: Equatable {
    case idle
    case running(found: Int)
}

/// Lecture des mots-clés après la découverte (slice 003). Elle ne retient jamais
/// la grille : les photos sont affichées avant, pendant et après.
enum KeywordIndexingStatus: Equatable {
    case idle
    case running(done: Int, total: Int)
}

/// Filtre par mot-clé de la bibliothèque affichée (slice 003, story 2). Un seul
/// à la fois, jamais mémorisé : il vaut pour la bibliothèque affichée et pour la
/// session. Identifié par la clé de comparaison du chemin (casse et Unicode
/// ignorés, accents conservés), pas par son orthographe affichée.
struct KeywordFilter: Equatable {
    let pathKey: String
    /// Orthographe affichée, telle que la liste ou le bloc la donnaient au choix.
    let components: [String]

    var displayText: String { components.joined(separator: " › ") }
}

/// Personne dont la vue est affichée (slice 006) : identifiée par sa forme de comparaison, comme un
/// filtre l'est par la clé de son chemin. `displayName` suit l'orthographe la plus fréquente de la
/// bibliothèque tant que la personne y figure, puis reste celle de la dernière liste.
struct ActivePerson: Equatable {
    let nameKey: String
    var displayName: String
}

/// Feuille de nom d'une collection (slice 004) : création depuis le filtre actif, ou
/// renommage. Le message d'erreur est affiché dans la feuille, qui reste ouverte.
struct CollectionDraft: Equatable {
    enum Mode: Equatable {
        /// Enregistrer la combinaison de filtres active (slice 024 ; un mot-clé seul reste la règle de la
        /// slice 004), bibliothèque affichée.
        case create(libraryID: Int64, criteria: FilterCriteria)
        /// Slice 005 : collection **manuelle**, vide, ou avec la photo sélectionnée à l'ouverture
        /// (capturée ici, comme une décision capture sa photo) : créée et remplie en une transaction.
        case createManual(libraryID: Int64, addingPhotoID: Int64?)
        /// Slice 079 : collection manuelle remplie par une recherche par contenu. Les deux cibles sont
        /// figées à l'ouverture de la feuille ; `query` est gardé comme provenance (`source_query`).
        case createFromContentSearch(libraryID: Int64, query: String, allIDs: [Int64], selectionIDs: [Int64])
        case rename(id: Int64)
    }

    let mode: Mode
    var name: String
    /// « Mot-clé : Lieux › Architecture », « Décisions : Conserver · Étoiles : … » (création d'une intelligente) ; vide sinon.
    let ruleText: String
    var message: String?
    /// Slice 079 : photos à enregistrer, pour `.createFromContentSearch` seulement.
    var contentSearchChoice: ContentSearchCollectionChoice = .allDisplayed
}

struct BrowseSnapshot {
    var entries: [BrowseEntry]
    var capturePairs: [StoredCapturePair]
    var displayedPhotoIDs: [Int64]
}
