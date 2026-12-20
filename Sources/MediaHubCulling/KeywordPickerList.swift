import CullingCore
import Foundation

/// Slice 098 : lignes du menu d'ajout de mots-clés et navigation au clavier, sans vue.
/// Le nom est le dernier élément du chemin ; le chemin parent est montré à part. Les libellés viennent des données.
struct KeywordPickerList: Equatable {
    /// Ce que la fin de ligne montre : « + » absent, tiret partiel, coche sur toute la sélection.
    enum Mark: Equatable {
        case add
        case partial
        case common
    }

    struct Row: Identifiable, Equatable {
        enum Kind: Equatable {
            /// « Créer “…” » : nom nettoyé, proposé quand la recherche ne trouve rien.
            case create(String)
            case keyword(LibraryKeyword)
        }

        let id: String
        let kind: Kind
        let name: String
        let parent: String?
        let mark: Mark

        /// Une coche indique un état ; le retrait passe par la croix de la pastille.
        var isActionable: Bool { mark != .common }
    }

    static let createID = "\u{1}create"
    static let parentSeparator = " › "

    let rows: [Row]

    init(choices: [LibraryKeyword], coverages: [String: KeywordCoverage], query: String) {
        var rows: [Row] = []
        let cleaned = NomSaisi(query).cleaned
        if choices.isEmpty, !cleaned.isEmpty {
            rows.append(Row(id: Self.createID, kind: .create(cleaned), name: cleaned, parent: nil, mark: .add))
        }
        for keyword in choices {
            let parents = keyword.components.dropLast()
            rows.append(Row(
                id: keyword.pathKey,
                kind: .keyword(keyword),
                name: keyword.components.last ?? keyword.displayText,
                parent: parents.isEmpty ? nil : parents.joined(separator: Self.parentSeparator),
                mark: Self.mark(coverages[keyword.pathKey])
            ))
        }
        self.rows = rows
    }

    static func mark(_ coverage: KeywordCoverage?) -> Mark {
        switch coverage {
        case .common: return .common
        case .partial: return .partial
        case nil: return .add
        }
    }

    /// Ligne surlignée après une frappe : la première, si une recherche est saisie.
    func defaultHighlight(query: String) -> String? {
        NomSaisi(query).cleaned.isEmpty ? nil : rows.first?.id
    }

    /// ↑ / ↓ : sans ligne surlignée, ↓ va à la première et ↑ à la dernière. Les bords ne bouclent pas.
    func moved(from id: String?, by delta: Int) -> String? {
        guard !rows.isEmpty else { return nil }
        guard let id, let index = rows.firstIndex(where: { $0.id == id }) else {
            return delta >= 0 ? rows.first?.id : rows.last?.id
        }
        let next = min(max(index + delta, 0), rows.count - 1)
        return rows[next].id
    }

    /// Entrée : la ligne surlignée si elle ajoute quelque chose. Une coche ne fait rien.
    func submitted(highlighted id: String?) -> Row? {
        guard let id, let row = rows.first(where: { $0.id == id }), row.isActionable else { return nil }
        return row
    }
}
