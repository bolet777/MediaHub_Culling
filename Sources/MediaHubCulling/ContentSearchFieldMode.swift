import Foundation

/// Mode du champ de recherche de l'en-tête (slice 042). Non persisté.
enum ContentSearchFieldMode: String, Equatable, Sendable {
    case name
    case content
}

/// Tri de session pendant une recherche par contenu active. Disparaît quand la pastille est retirée.
enum ContentSearchSessionSortOrder: Equatable, Sendable {
    case proximity
    case pathAscending
    case pathDescending
}