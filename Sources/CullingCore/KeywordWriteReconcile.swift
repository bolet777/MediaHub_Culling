import Foundation

public enum SuiviRelation: String, Equatable, Sendable {
    case local
    case pending
    case verified
    case failed
    case conflict

    /// Phrase lue sur la pastille existante, sans seconde pastille.
    public var phrase: String {
        switch self {
        case .local: return "enregistré dans Culling"
        case .pending: return "en attente d'écriture"
        case .verified: return "vérifié dans le fichier"
        case .failed: return "en échec"
        case .conflict: return "en conflit"
        }
    }

    public static func plusGrave(_ left: SuiviRelation?, _ right: SuiviRelation?) -> SuiviRelation? {
        func rang(_ relation: SuiviRelation?) -> Int {
            switch relation {
            case .conflict: return 5
            case .failed: return 4
            case .pending: return 3
            case .local: return 2
            case .verified: return 1
            case nil: return 0
            }
        }
        return rang(left) >= rang(right) ? left : right
    }
}

/// `specs/036-mots-cles-inspecteur/data-model.md` : `SuiviMotCle.relation`, `AccordFichier.pathKeys`, `AccordFichier.writtenKeys`.
public struct KeywordSyncInput: Equatable, Sendable {
    public var pathKey: String
    public var relation: SuiviRelation

    public init(pathKey: String, relation: SuiviRelation) {
        self.pathKey = pathKey
        self.relation = relation
    }
}

public struct KeywordSyncDecision: Equatable, Sendable {
    /// À ajouter dans le fichier. Ne contient pas un mot-clé déjà présent, ni un conflit, ni un préexistant retiré ailleurs.
    public var write: [String]
    /// Déjà dans le fichier : pas de réécriture.
    public var alreadyPresent: [String]
    /// Vérifié par Culling puis retiré ailleurs.
    public var conflicts: [String]
    /// Présent au dernier accord, pas écrit par Culling, retiré ailleurs.
    public var leftRemoved: [String]

    public init(write: [String], alreadyPresent: [String], conflicts: [String], leftRemoved: [String]) {
        self.write = write
        self.alreadyPresent = alreadyPresent
        self.conflicts = conflicts
        self.leftRemoved = leftRemoved
    }
}

public enum KeywordWriteReconcile {
    /// `agreed` et `written` sont les ensembles du dernier succès. `current` est la lecture d'avant remplacement.
    public static func plan(
        locals: [KeywordSyncInput],
        current: Set<String>,
        agreed: Set<String>,
        written: Set<String>
    ) -> KeywordSyncDecision {
        var write: [String] = []
        var already: [String] = []
        var conflicts: [String] = []
        var left: [String] = []
        for local in locals {
            let key = local.pathKey
            let removedAfterSync = written.contains(key) && !current.contains(key)
            let preexistingRemoved = agreed.contains(key) && !written.contains(key) && !current.contains(key)
            if removedAfterSync {
                conflicts.append(key)
            } else if preexistingRemoved {
                left.append(key)
            } else if current.contains(key) {
                already.append(key)
            } else if local.relation != .verified {
                write.append(key)
            }
        }
        return KeywordSyncDecision(write: write, alreadyPresent: already, conflicts: conflicts, leftRemoved: left)
    }
}
