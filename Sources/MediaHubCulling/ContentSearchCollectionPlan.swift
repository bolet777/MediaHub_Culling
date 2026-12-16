import CullingCore
import Foundation

// Slice 079 : enregistrer une recherche par contenu comme collection **manuelle** figée
// (`specs/079-recherche-en-collection/spec.md`). Règles pures, sans accès au catalogue.

/// Photos à enregistrer, choisies dans la feuille.
enum ContentSearchCollectionChoice: Equatable {
    /// Toutes les entrées affichées par la grille (fenêtre d'affichage), couples complets.
    case allDisplayed
    /// La sélection, figée à l'ouverture de la feuille.
    case selection
}

enum ContentSearchCollectionPlan {
    /// L'enregistrement est possible (US4, FR-014) : un résultat publié, des résultats que le bandeau
    /// « rien ne ressort » ne masque pas, et un classement **effectivement appliqué** à la grille. Chaque
    /// entrée affichée appartient au préfixe classé. Sinon la grille est un repli non classé (CT-4b) :
    /// ses photos ne doivent jamais être enregistrées.
    static func isAvailable(
        state: ContentSearchState,
        rankedPrefix: [Int64],
        displayedEntries: [Int64],
        gridDimmedForWeakMatch: Bool
    ) -> Bool {
        guard case .result = state, !gridDimmedForWeakMatch,
              !rankedPrefix.isEmpty, !displayedEntries.isEmpty
        else { return false }
        return Set(displayedEntries).isSubset(of: Set(rankedPrefix))
    }

    /// Nom proposé (FR-004) : le texte de la requête normalisé comme un nom de collection, coupé à
    /// `CollectionName.maxLength` caractères Unicode, sans espace final. Jamais suffixé.
    static func defaultName(query: String) -> String {
        let name = CollectionName.normalized(query)
        guard name.unicodeScalars.count > CollectionName.maxLength else { return name }
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: name.unicodeScalars.prefix(CollectionName.maxLength))
        return String(scalars).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Textes de la feuille d'enregistrement (catalogue `Localizable.xcstrings`).
enum ContentSearchCollectionText {
    static var sheetTitle: String { L10n.text("ContentSearchCollectionText.sheetTitle") }
    static var choiceLabel: String { L10n.text("ContentSearchCollectionText.choiceLabel") }
    static var frozenNote: String { L10n.text("ContentSearchCollectionText.frozenNote") }

    static func allDisplayed(_ count: Int) -> String {
        L10n.text("ContentSearchCollectionText.allDisplayed", count)
    }

    static func selection(_ count: Int) -> String {
        L10n.text("ContentSearchCollectionText.selection", count)
    }
}
