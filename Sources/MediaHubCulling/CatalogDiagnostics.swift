import os

/// Journal système des échecs de catalogue sans conséquence visible (slice 093). Rien n'est affiché :
/// le comportement de repli reste celui de l'appelant. Messages techniques, hors localisation.
enum CatalogDiagnostics {
    static let log = Logger(subsystem: "com.mediahub.culling", category: "Catalog")
}
