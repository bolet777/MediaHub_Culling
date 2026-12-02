import Foundation

/// Jugement de l'utilisateur sur une photo (`data-model.md`, « Décision »).
///
/// « Sans décision » n'est pas une valeur : c'est l'absence de ligne dans
/// `cull_decision`, donc `nil` partout où l'on parle d'une décision optionnelle.
public enum PhotoDecision: String, Sendable, Equatable, Hashable, CaseIterable {
    /// « Conserver ».
    case keep
    /// « À revoir ».
    case maybe
    /// « Rejeter ». Une valeur, jamais une action sur le fichier.
    case reject
}

/// Ce qu'a produit une écriture de décision.
public enum DecisionWriteResult: Sendable, Equatable {
    /// La ligne a été créée, remplacée ou supprimée.
    case changed
    /// L'état demandé était déjà l'état enregistré : rien n'a été écrit.
    case unchanged
    /// La photo n'existe pas (ou plus) dans `src_asset` : rien n'a été écrit.
    case photoNotFound
}
