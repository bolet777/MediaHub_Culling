import Foundation

/// Panneau sous le champ en mode Contenu quand aucune recherche ne peut partir ([contracts/interface.md](../specs/042-recherche-par-contenu/contracts/interface.md) §5).
enum ContentSearchPanelPresentation: Equatable {
    case noModel
    case verifying
    case importing(step: String, progress: Double?)
    case importFailed(String)
    case damaged
    case analyzePlaceholder
    case analysisWaitingForExploration(photosFound: String)
    case analysisRunning(done: String, total: String)
    case nothingInView
    case tooLarge
    case offline
}