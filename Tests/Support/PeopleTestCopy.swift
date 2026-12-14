import CullingCore

/// Libellés français de provenance « personne » pour fixtures et tests (hors `Sources`).
public enum PeopleTestCopy {
    public static func provenanceLabel(sources: KeywordSources, hasZone: Bool) -> String {
        let zone = hasZone ? "zone de visage" : "nom seul"
        return "\(keywordSourcesLabel(sources)) · \(zone)"
    }

    public static func keywordSourcesLabel(_ sources: KeywordSources) -> String {
        switch sources {
        case .image: return "image"
        case .sidecar: return "sidecar"
        case .both: return "image et sidecar"
        default: return ""
        }
    }
}

public extension PhotoPerson {
  /// Résumé de provenance pour assertions et fixtures (équivalent à l’ancien `provenanceText` du core).
    var provenanceLabel: String { PeopleTestCopy.provenanceLabel(sources: sources, hasZone: hasZone) }
}