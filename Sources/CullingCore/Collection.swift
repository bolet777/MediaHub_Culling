import Foundation

// Slice 004 : collections intelligentes par mot-clé. Types purs (aucun accès base
// ni fichier). Une collection enregistre **une règle**, jamais une photo
// (`specs/004-smart-collections/data-model.md`, `contracts/regle-collection.md`).

/// Type d'une collection : `smart` (slice 004, une règle) ou `manual` (slice 005, des
/// appartenances dans `cull_member`).
public enum CollectionKind: String, Sendable, Equatable {
    case smart
    case manual
}

public enum CollectionError: Error, Equatable {
    /// Nom vide, ou composé seulement d'espaces ou de caractères invisibles.
    case emptyName
    /// Plus de 80 caractères après retrait des espaces de bord.
    case nameTooLong
    /// Un autre nom de la bibliothèque a la même clé (casse et forme Unicode ignorées).
    case nameTaken
    case notFound
    /// Mot-clé sans composante utilisable : on ne crée jamais une collection sans règle.
    case emptyRule
    /// Slice 005 : on n'ajoute de photo qu'à une collection **manuelle** ; une collection
    /// intelligente ne stocke jamais de photo.
    case notManual
    /// Slice 005 : la photo n'existe pas (ou plus) dans le catalogue. Rien n'est écrit.
    case photoNotFound
    /// Slice 005 : la photo appartient à une autre bibliothèque que la collection. Rien n'est écrit.
    case photoInOtherLibrary
}

// MARK: - Nom

/// Nom d'une collection : normalisation, clé d'unicité et validation.
///
/// - **Normalisation** : espaces et retours à la ligne de bord retirés, forme NFC.
///   Les espaces internes, la casse et les accents sont conservés.
/// - **Validité** : 1 à 80 caractères Unicode, dont au moins un caractère visible.
/// - **Doublons** : deux noms sont le même nom s'ils ont la même clé, c'est-à-dire
///   la même suite de caractères en NFC et en minuscules. « architecture »,
///   « Architecture » et « ARCHITECTURE » sont un seul nom ; « Architecture » et
///   « Architécture » (accent) sont deux noms. L'unicité vaut **par bibliothèque**.
///   Rien n'est suffixé automatiquement : le nom pris est refusé, et la personne choisit.
public enum CollectionName {
    public static let maxLength = 80

    /// Nom normalisé (sans validation).
    public static func normalized(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
    }

    /// Clé d'unicité : le nom normalisé, en minuscules, accents conservés.
    public static func key(of name: String) -> String {
        normalized(name).lowercased().precomposedStringWithCanonicalMapping
    }

    /// Un nom normalisé sans aucun caractère visible (espaces, contrôles et
    /// caractères de mise en forme invisibles seulement) est vide.
    private static func hasVisibleCharacter(_ name: String) -> Bool {
        name.unicodeScalars.contains { scalar in
            switch scalar.properties.generalCategory {
            case .control, .format, .spaceSeparator, .lineSeparator, .paragraphSeparator,
                 .unassigned, .privateUse, .surrogate:
                return false
            default:
                return true
            }
        }
    }

    /// Valide `raw` et renvoie le nom à enregistrer et sa clé.
    public static func validate(_ raw: String) throws -> (name: String, key: String) {
        let name = normalized(raw)
        guard !name.isEmpty, hasVisibleCharacter(name) else { throw CollectionError.emptyName }
        // Compté en caractères Unicode : c'est ce que mesure la contrainte de la table.
        guard name.unicodeScalars.count <= maxLength else { throw CollectionError.nameTooLong }
        return (name, key(of: name))
    }
}

// MARK: - Règle

/// Règle d'une collection intelligente. Trois versions sont reconnues : la version 1, un
/// mot-clé (chemin), descendants compris (`contracts/regle-collection.md`), la version 2
/// (slice 024), une combinaison de critères (`specs/024-combinable-filters/spec.md`), et la
/// version 3 (slice 081), la même combinaison avec un intervalle de jours de prise de vue
/// (`specs/081-filtre-date/spec.md`). Aucune version n'est réécrite ni convertie.
public enum CollectionRule: Equatable, Sendable {
    /// Règle reconnue : composantes du chemin du mot-clé, orthographe d'origine.
    case keyword(components: [String])
    /// Règle de la version 2 (ou 3 avec une date) : décisions, étoiles, mot-clé, nom, format, date, combinés par ET.
    case combined(FilterCriteria)
    /// Autre version, autre champ, plusieurs règles, valeur invalide… Conservée,
    /// jamais évaluée, jamais réécrite.
    case unrecognized

    public static let currentVersion = 1
    public static let combinedVersion = 2
    /// Slice 081 : écrite seulement quand un critère de date est posé.
    public static let combinedWithDateVersion = 3

    /// Clé du mot-clé (celle du filtre), `nil` pour une règle non reconnue.
    public var pathKey: String? {
        guard case let .keyword(components) = self else { return nil }
        return KeywordNormalization.key(of: components)
    }


    /// Composantes utilisables : non vides une fois normalisées.
    static func isUsable(_ components: [String]) -> Bool {
        !components.isEmpty && components.allSatisfy { !KeywordNormalization.comparisonForm($0).isEmpty }
    }

    /// JSON canonique de la règle (clés triées, sans espaces) : deux collections de
    /// même règle ont le même texte.
    public static func canonicalJSON(components: [String]) -> String {
        let rule: [String: Any] = [
            "descendants": true, "field": "file.tag", "op": "is", "value": components,
        ]
        let root: [String: Any] = ["match": "all", "rules": [rule], "version": currentVersion]
        // Un dictionnaire de chaînes, de nombres et de booléens : l'encodage ne peut pas échouer.
        let data = try! JSONSerialization.data(
            withJSONObject: root, options: [.sortedKeys, .withoutEscapingSlashes]
        )
        return String(decoding: data, as: UTF8.self)
    }

    /// Reconnaît une règle enregistrée. **Strict** : tout ce qui n'est pas exactement
    /// la forme de la version 1 est non reconnu, y compris une clé en plus.
    public static func parse(version: Int, json: String) -> CollectionRule {
        if version == combinedVersion || version == combinedWithDateVersion { return parseCombined(json, version: version) }
        guard version == currentVersion,
              let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)),
              let root = object as? [String: Any],
              Set(root.keys) == ["version", "match", "rules"],
              isInteger(root["version"], equalTo: currentVersion),
              root["match"] as? String == "all",
              let rules = root["rules"] as? [Any], rules.count == 1,
              let rule = rules[0] as? [String: Any],
              Set(rule.keys) == ["field", "op", "value", "descendants"],
              rule["field"] as? String == "file.tag",
              rule["op"] as? String == "is",
              isTrue(rule["descendants"]),
              let value = rule["value"] as? [Any],
              case let components = value.compactMap({ $0 as? String }),
              components.count == value.count,
              isUsable(components)
        else { return .unrecognized }
        return .keyword(components: components)
    }

    // MARK: Version 2 (slice 024)

    /// Version et JSON à enregistrer pour ces critères. Seul le mot-clé posé : exactement la règle de la
    /// version 1, pour qu'une collection par mot-clé reste lisible par l'ancienne forme. `nil` : critères
    /// vides ou inutilisables, on ne crée jamais une collection sans règle.
    public static func encoding(of criteria: FilterCriteria) -> (version: Int, json: String)? {
        guard criteria.isSavable else { return nil }
        if criteria.isKeywordOnly, let keyword = criteria.keyword {
            return (currentVersion, canonicalJSON(components: keyword))
        }
        var rules: [[String: Any]] = []
        if !criteria.decisions.isEmpty {
            rules.append([
                "field": "cull.decision", "op": "in",
                "value": DecisionChoice.allCases.filter(criteria.decisions.contains).map(\.rawValue),
            ])
        }
        if let stars = criteria.stars {
            rules.append(["field": "cull.rating", "op": "is", "value": ratingCode(stars)])
        }
        if let keyword = criteria.keyword {
            rules.append(["field": "file.tag", "op": "is", "value": keyword, "descendants": true])
        }
        if !criteria.name.isEmpty {
            rules.append(["field": "file.name", "op": "contains", "value": criteria.name])
        }
        if !criteria.formats.isEmpty {
            rules.append([
                "field": "file.format", "op": "in",
                "value": FileFormat.allCases.filter(criteria.formats.contains).map(\.rawValue),
            ])
        }
        // Slice 081 : la date, dernière règle, fait passer en version 3. Sans elle, le texte de la v2 est inchangé.
        var version = combinedVersion
        if let days = criteria.captureDays {
            rules.append([
                "field": "file.captureDay", "op": "between",
                "value": ["from": days.from.isoText, "to": days.to.isoText],
            ])
            version = combinedWithDateVersion
        }
        let root: [String: Any] = ["match": "all", "rules": rules, "version": version]
        let data = try! JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .withoutEscapingSlashes])
        return (version, String(decoding: data, as: UTF8.self))
    }

    private static func ratingCode(_ choice: NoteFilterChoice) -> String {
        switch choice {
        case .unrated: return "unrated"
        case let .atLeast(stars): return "atLeast:\(stars)"
        case .review: return "review"
        }
    }

    private static func ratingChoice(_ code: String) -> NoteFilterChoice? {
        switch code {
        case "unrated": return .unrated
        case "review": return .review
        default:
            guard code.hasPrefix("atLeast:"), let value = Int(code.dropFirst(8)), (1 ... 5).contains(value),
                  code == "atLeast:\(value)" else { return nil }
            return .atLeast(value)
        }
    }

    /// Reconnaît la forme exacte de la version 2 (une à cinq règles) ou de la version 3 (une à six, dont la date,
    /// obligatoire) : chaque champ au plus une fois, chaque valeur valide. Tout le reste est non reconnu (conservé,
    /// jamais évalué ni réécrit).
    private static func parseCombined(_ json: String, version: Int) -> CollectionRule {
        let withDate = version == combinedWithDateVersion
        guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)),
              let root = object as? [String: Any],
              Set(root.keys) == ["version", "match", "rules"],
              isInteger(root["version"], equalTo: version),
              root["match"] as? String == "all",
              let rules = root["rules"] as? [Any], (1 ... (withDate ? 6 : 5)).contains(rules.count)
        else { return .unrecognized }
        var criteria = FilterCriteria()
        var seen: Set<String> = []
        for item in rules {
            guard let rule = item as? [String: Any], let field = rule["field"] as? String,
                  seen.insert(field).inserted else { return .unrecognized }
            switch field {
            case "cull.decision":
                guard Set(rule.keys) == ["field", "op", "value"], rule["op"] as? String == "in",
                      let values = rule["value"] as? [Any], !values.isEmpty else { return .unrecognized }
                let choices = values.compactMap { ($0 as? String).flatMap(DecisionChoice.init(rawValue:)) }
                guard choices.count == values.count, Set(choices).count == choices.count else { return .unrecognized }
                criteria.decisions = Set(choices)
            case "cull.rating":
                guard Set(rule.keys) == ["field", "op", "value"], rule["op"] as? String == "is",
                      let code = rule["value"] as? String, let choice = ratingChoice(code) else { return .unrecognized }
                criteria.stars = choice
            case "file.tag":
                guard Set(rule.keys) == ["field", "op", "value", "descendants"], rule["op"] as? String == "is",
                      isTrue(rule["descendants"]), let value = rule["value"] as? [Any],
                      case let components = value.compactMap({ $0 as? String }),
                      components.count == value.count, isUsable(components) else { return .unrecognized }
                criteria.keyword = components
            case "file.name":
                guard Set(rule.keys) == ["field", "op", "value"], rule["op"] as? String == "contains",
                      let text = rule["value"] as? String, !text.isEmpty,
                      FilterCriteria.normalizedName(text) == text else { return .unrecognized }
                criteria.name = text
            case "file.format":
                guard Set(rule.keys) == ["field", "op", "value"], rule["op"] as? String == "in",
                      let values = rule["value"] as? [Any], !values.isEmpty else { return .unrecognized }
                let formats = values.compactMap { ($0 as? String).flatMap(FileFormat.init(rawValue:)) }
                guard formats.count == values.count, Set(formats).count == formats.count else { return .unrecognized }
                criteria.formats = Set(formats)
            case "file.captureDay" where withDate:
                guard Set(rule.keys) == ["field", "op", "value"], rule["op"] as? String == "between",
                      let value = rule["value"] as? [String: Any], Set(value.keys) == ["from", "to"],
                      let from = (value["from"] as? String).flatMap(CaptureDay.init(isoText:)),
                      let to = (value["to"] as? String).flatMap(CaptureDay.init(isoText:)),
                      from <= to else { return .unrecognized }
                criteria.captureDays = CaptureDayRange(from, to)
            default:
                return .unrecognized
            }
        }
        // La v3 porte toujours une date, la v2 jamais : chaque version garde sa seule forme écrite.
        guard (criteria.captureDays != nil) == withDate else { return .unrecognized }
        return criteria.isSavable ? .combined(criteria) : .unrecognized
    }

    private static func isBoolean(_ value: Any?) -> Bool {
        guard let number = value as? NSNumber else { return false }
        return CFGetTypeID(number) == CFBooleanGetTypeID()
    }

    private static func isTrue(_ value: Any?) -> Bool {
        isBoolean(value) && (value as? NSNumber)?.boolValue == true
    }

    private static func isInteger(_ value: Any?, equalTo expected: Int) -> Bool {
        guard let number = value as? NSNumber, !isBoolean(value) else { return false }
        return number.intValue == expected && number.doubleValue == Double(expected)
    }
}

// MARK: - Collection

/// Une collection du catalogue. Elle ne contient aucune photo : ses photos sont
/// celles que sa règle trouve à chaque instant.
public struct PhotoCollection: Equatable, Sendable, Identifiable {
    public let id: Int64
    public let libraryID: Int64
    public var name: String
    public let kind: CollectionKind
    public let rule: CollectionRule
    public let createdAt: Date
    /// Slice 079 : texte de la recherche par contenu dont la collection (manuelle) a été remplie.
    /// Provenance seulement : jamais évalué, jamais montré dans cette slice. `nil` pour toute autre collection.
    public let sourceQuery: String?

    public init(
        id: Int64, libraryID: Int64, name: String, kind: CollectionKind,
        rule: CollectionRule, createdAt: Date, sourceQuery: String? = nil
    ) {
        self.id = id
        self.libraryID = libraryID
        self.name = name
        self.kind = kind
        self.rule = rule
        self.createdAt = createdAt
        self.sourceQuery = sourceQuery
    }
}

/// Une collection et son nombre de photos : celui du filtre de sa règle.
public struct CollectionSummary: Equatable, Sendable, Identifiable {
    public let collection: PhotoCollection
    /// `nil` pour une règle non reconnue (jamais évaluée).
    public let photoCount: Int?

    public var id: Int64 { collection.id }

    public init(collection: PhotoCollection, photoCount: Int?) {
        self.collection = collection
        self.photoCount = photoCount
    }
}

// MARK: - Collections manuelles (slice 005)

/// Résultat de l'ajout d'une photo à une collection manuelle. Une photo déjà membre n'est
/// pas une erreur : rien ne change, ni la date ni le chemin copié.
public enum MemberAddResult: Equatable, Sendable {
    case added
    case alreadyMember
}

/// Bilan d'un ajout groupé. Les tableaux suivent l'ordre de l'entrée, doublons écartés.
public struct GroupMemberAddResult: Equatable, Sendable {
    public var added: [Int64]
    public var alreadyMember: [Int64]
    public var missing: [Int64]

    public init(added: [Int64], alreadyMember: [Int64], missing: [Int64]) {
        self.added = added
        self.alreadyMember = alreadyMember
        self.missing = missing
    }
}

public enum MemberRemoveResult: Equatable, Sendable {
    case removed
    case notAMember
}

/// Membre introuvable : l'appartenance existe mais la photo n'est plus dans le catalogue
/// de la bibliothèque. `relativePath` est la copie de contexte écrite à l'ajout : elle sert
/// **seulement** à le nommer, jamais à le rattacher à un fichier.
///
/// Slice 008 : `awaitsRelocation` vaut vrai quand la photo est **mise à part et en attente de rapprochement**.
/// Son appartenance est alors la donnée à restituer au fichier retrouvé : elle n'est **pas oubliable**.
public struct MissingMember: Equatable, Sendable {
    public let assetID: Int64
    public let relativePath: String
    public let awaitsRelocation: Bool

    public init(assetID: Int64, relativePath: String, awaitsRelocation: Bool = false) {
        self.assetID = assetID
        self.relativePath = relativePath
        self.awaitsRelocation = awaitsRelocation
    }
}

/// Une collection manuelle, le nombre de ses photos **présentes** (celles que la grille
/// montre) et ses membres introuvables (conservés, non comptés, oubliables).
public struct ManualCollectionSummary: Equatable, Sendable, Identifiable {
    public let collection: PhotoCollection
    public let presentCount: Int
    public let missing: [MissingMember]

    public var id: Int64 { collection.id }
    public var missingCount: Int { missing.count }
    /// Introuvables en attente de rapprochement (slice 008) : **non oubliables**.
    public var awaitingRelocationCount: Int { missing.filter(\.awaitsRelocation).count }
    /// Introuvables que « Oublier » peut retirer : ceux qui n'attendent aucun rapprochement.
    public var forgettableCount: Int { missingCount - awaitingRelocationCount }

    public init(collection: PhotoCollection, presentCount: Int, missing: [MissingMember]) {
        self.collection = collection
        self.presentCount = presentCount
        self.missing = missing
    }
}
