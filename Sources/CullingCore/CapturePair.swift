import Foundation

/// Faits de prise de vue lus pour départager un candidat. Pas une table.
/// L'heure de modification du fichier n'en fait pas partie.
public struct CaptureFacts: Equatable, Sendable {
    public var instant: CaptureInstant?
    public var serial: String?
    public var uniqueID: String?

    /// Écart au-delà duquel deux instants comparables se contredisent.
    public static let tolerance: TimeInterval = 2

    public init(instant: CaptureInstant? = nil, serial: String? = nil, uniqueID: String? = nil) {
        self.instant = instant
        self.serial = serial
        self.uniqueID = uniqueID
    }

    public static let absent = CaptureFacts()
}

/// Instant civil, sans fuseau inventé.
public struct CaptureInstant: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// Secondes civiles, sans décalage. Incomparable à un instant qui en a un.
        case naive(milliseconds: Int64)
        /// Millisecondes Unix. Le décalage était écrit dans la valeur lue.
        case absolute(milliseconds: Int64)
    }

    public var kind: Kind

    public init(kind: Kind) {
        self.kind = kind
    }
}

public enum InstantRelation: Equatable, Sendable {
    case absent
    case comparable(contradicts: Bool)
    case incomparable
}

/// Analyse une chaîne EXIF. N'utilise ni `Calendar` ni le fuseau de l'ordinateur.
public enum CaptureInstantParser {
    public static func parse(_ raw: String) -> CaptureInstant? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 19 else { return nil }
        let chars = Array(text)
        guard let year = number(chars, 0, 4),
              chars[4] == ":",
              let month = number(chars, 5, 2),
              chars[7] == ":",
              let day = number(chars, 8, 2),
              chars[10] == " " || chars[10] == "T",
              let hour = number(chars, 11, 2),
              chars[13] == ":",
              let minute = number(chars, 14, 2),
              chars[16] == ":",
              let second = number(chars, 17, 2),
              (1 ... 12).contains(month), (1 ... 31).contains(day),
              (0 ... 23).contains(hour), (0 ... 59).contains(minute), (0 ... 60).contains(second)
        else { return nil }
        var index = 19
        var fraction = 0
        if index < chars.count, chars[index] == "." {
            index += 1
            let start = index
            while index < chars.count, chars[index].isNumber { index += 1 }
            guard index > start else { return nil }
            let digits = chars[start ..< min(start + 3, index)]
            var scale = 100
            for character in digits {
                guard let value = character.wholeNumberValue else { return nil }
                fraction += value * scale
                scale /= 10
            }
            if index > start + 3, let next = chars[start + 3].wholeNumberValue, next >= 5 {
                fraction += 1
            }
        }
        guard let days = civilDays(year: year, month: month, day: day) else { return nil }
        let civil = Int64(days) * 86_400_000 + Int64(hour) * 3_600_000 + Int64(minute) * 60_000 + Int64(second) * 1_000 + Int64(fraction)
        let zone = String(chars[index...])
        if zone.isEmpty { return CaptureInstant(kind: .naive(milliseconds: civil)) }
        guard let offset = offsetMilliseconds(zone) else { return nil }
        return CaptureInstant(kind: .absolute(milliseconds: civil - offset))
    }

    /// Jours civils depuis 1970-01-01 (Howard Hinnant). `nil` si la date n'existe pas.
    static func civilDays(year: Int, month: Int, day: Int) -> Int? {
        guard month >= 1, month <= 12, day >= 1 else { return nil }
        let lengths = [31, leap(year) ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard day <= lengths[month - 1] else { return nil }
        var y = year
        let m = month
        y -= m <= 2 ? 1 : 0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146_097 + doe - 719_468
    }

    private static func leap(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }

    private static func number(_ chars: [Character], _ start: Int, _ count: Int) -> Int? {
        guard start + count <= chars.count else { return nil }
        return Int(String(chars[start ..< start + count]))
    }

    /// `Z`, `±HH:MM` ou `±HHMM`. Millisecondes à ajouter à l'heure civile pour obtenir l'UTC ? 
    /// Non : décalage local − UTC, en millisecondes. UTC = civil − offset.
    private static func offsetMilliseconds(_ zone: String) -> Int64? {
        if zone == "Z" || zone == "z" { return 0 }
        let chars = Array(zone)
        guard let sign = chars.first, sign == "+" || sign == "-" else { return nil }
        let digits = chars.dropFirst().filter { $0 != ":" }
        guard digits.count == 4, let hours = Int(String(digits.prefix(2))), let minutes = Int(String(digits.suffix(2))),
              (0 ... 23).contains(hours), (0 ... 59).contains(minutes)
        else { return nil }
        let magnitude = Int64(hours) * 3_600_000 + Int64(minutes) * 60_000
        return sign == "-" ? -magnitude : magnitude
    }
}

public enum CaptureFactsRules {
    public static func relation(_ left: CaptureInstant?, _ right: CaptureInstant?) -> InstantRelation {
        switch (left?.kind, right?.kind) {
        case (nil, _), (_, nil):
            return .absent
        case let (.naive(a), .naive(b)), let (.absolute(a), .absolute(b)):
            return .comparable(contradicts: abs(a - b) > Int64(CaptureFacts.tolerance * 1_000))
        default:
            return .incomparable
        }
    }

    /// Vrai seulement si une information présente des deux côtés se contredit.
    /// Un champ absent, ou deux horloges incomparables, ne suffit pas.
    public static func contradicts(_ left: CaptureFacts, _ right: CaptureFacts) -> Bool {
        if case .comparable(true) = relation(left.instant, right.instant) { return true }
        if let a = present(left.serial), let b = present(right.serial), a != b { return true }
        if let a = present(left.uniqueID), let b = present(right.uniqueID), a != b { return true }
        return false
    }

    public static func present(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

public struct CaptureStemGroup: Equatable, Sendable {
    public var libraryID: Int64
    public var folderKey: String
    public var stemKey: String
    public var jpegIDs: [Int64]
    public var dngIDs: [Int64]

    public var structurallyEligible: Bool { jpegIDs.count == 1 && dngIDs.count == 1 }
}

public enum CapturePairing {
    public static func folderKey(_ relativeFolder: String) -> String {
        relativeFolder.precomposedStringWithCanonicalMapping
    }

    public static func stemKey(fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        return base.precomposedStringWithCanonicalMapping.lowercased().precomposedStringWithCanonicalMapping
    }

    public static func isJPEG(_ ext: String) -> Bool {
        let value = ext.lowercased()
        return value == "jpg" || value == "jpeg"
    }

    public static func isDNG(_ ext: String) -> Bool { ext.lowercased() == "dng" }

    /// Noms de fichiers d'un couple parmi des chemins, quand un JPEG et un DNG partagent le nom.
    public static func coupleBasenames(_ paths: [String]) -> [String] {
        struct Key: Hashable { var folder: String; var stem: String }
        var buckets: [Key: [String]] = [:]
        for path in paths {
            let name = (path as NSString).lastPathComponent
            let key = Key(
                folder: folderKey((path as NSString).deletingLastPathComponent),
                stem: stemKey(fileName: name)
            )
            buckets[key, default: []].append(name)
        }
        return buckets.values.flatMap { names -> [String] in
            let jpeg = names.filter { isJPEG(($0 as NSString).pathExtension) }
            let dng = names.filter { isDNG(($0 as NSString).pathExtension) }
            guard jpeg.count == 1, dng.count == 1, names.count == 2 else { return [] }
            return [jpeg[0], dng[0]]
        }
    }

    /// Groupes par bibliothèque, dossier et nom. L'heure de fichier n'entre pas dans la clé.
    public static func groups(photos: [Photo]) -> [CaptureStemGroup] {
        struct Key: Hashable {
            var libraryID: Int64
            var folderKey: String
            var stemKey: String
        }
        var jpeg: [Key: [Int64]] = [:]
        var dng: [Key: [Int64]] = [:]
        for photo in photos {
            let key = Key(
                libraryID: photo.libraryId,
                folderKey: folderKey(photo.relativeFolder),
                stemKey: stemKey(fileName: photo.fileName)
            )
            if isJPEG(photo.fileExtension) { jpeg[key, default: []].append(photo.id) }
            if isDNG(photo.fileExtension) { dng[key, default: []].append(photo.id) }
        }
        let keys = Set(jpeg.keys).union(dng.keys)
        return keys.map { key in
            CaptureStemGroup(
                libraryID: key.libraryID, folderKey: key.folderKey, stemKey: key.stemKey,
                jpegIDs: jpeg[key] ?? [], dngIDs: dng[key] ?? []
            )
        }.sorted { lhs, rhs in
            if lhs.libraryID != rhs.libraryID { return lhs.libraryID < rhs.libraryID }
            if lhs.folderKey != rhs.folderKey { return lhs.folderKey < rhs.folderKey }
            return lhs.stemKey < rhs.stemKey
        }
    }
}

/// Ligne de `cull_capture_pair`. Aucune note, décision, mot-clé ni collection.
public struct StoredCapturePair: Equatable, Sendable {
    public var libraryID: Int64
    public var folderKey: String
    public var stemKey: String
    public var jpegAssetID: Int64?
    public var dngAssetID: Int64?
    public var separated: Bool

    public init(
        libraryID: Int64, folderKey: String, stemKey: String,
        jpegAssetID: Int64?, dngAssetID: Int64?, separated: Bool
    ) {
        self.libraryID = libraryID
        self.folderKey = folderKey
        self.stemKey = stemKey
        self.jpegAssetID = jpegAssetID
        self.dngAssetID = dngAssetID
        self.separated = separated
    }

    public var bothLinked: Bool { jpegAssetID != nil && dngAssetID != nil }
}

public struct BrowseEntry: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable {
        case single
        case couple
    }

    public var identity: Int64
    public var kind: Kind
    public var memberIDs: [Int64]
    public var id: Int64 { identity }

    public init(identity: Int64, kind: Kind, memberIDs: [Int64]) {
        self.identity = identity
        self.kind = kind
        self.memberIDs = memberIDs
    }
}

public enum BrowsePublication {
    /// Une entrée par photo, sauf le DNG d'un couple non séparé dont le JPEG est aussi dans la liste.
    /// L'entrée groupée prend la place du JPEG. L'ordre reçu est conservé.
    public static func entries(orderedPhotos: [Photo], pairs: [StoredCapturePair]) -> [BrowseEntry] {
        let present = Set(orderedPhotos.map(\.id))
        var pairByJPEG: [Int64: StoredCapturePair] = [:]
        var hiddenDNG: Set<Int64> = []
        for pair in pairs where !pair.separated {
            guard let jpeg = pair.jpegAssetID, let dng = pair.dngAssetID,
                  present.contains(jpeg), present.contains(dng) else { continue }
            pairByJPEG[jpeg] = pair
            hiddenDNG.insert(dng)
        }
        return orderedPhotos.compactMap { photo in
            if hiddenDNG.contains(photo.id) { return nil }
            if let pair = pairByJPEG[photo.id], let dng = pair.dngAssetID {
                return BrowseEntry(identity: photo.id, kind: .couple, memberIDs: [photo.id, dng])
            }
            return BrowseEntry(identity: photo.id, kind: .single, memberIDs: [photo.id])
        }
    }

    /// Développe les entrées en identités de fichiers, sans doublon, dans l'ordre reçu.
    public static func expand(_ entryIDs: [Int64], entries: [BrowseEntry]) -> [Int64] {
        let byIdentity = Dictionary(entries.map { ($0.identity, $0) }, uniquingKeysWith: { first, _ in first })
        var result: [Int64] = []
        var seen = Set<Int64>()
        for id in entryIDs {
            let members = byIdentity[id]?.memberIDs ?? [id]
            for member in members where seen.insert(member).inserted {
                result.append(member)
            }
        }
        return result
    }
}

/// Fichier montré pour une entrée. Le choix de session ne change pas l'identité.
public enum BrowseConsultation {
    public static func fileID(entry: BrowseEntry, choice: [Int64: Int64]) -> Int64 {
        if entry.kind == .single { return entry.identity }
        if let chosen = choice[entry.identity], entry.memberIDs.contains(chosen) { return chosen }
        return entry.memberIDs.first ?? entry.identity
    }
}

public struct SelectionSnapshot: Equatable, Sendable {
    public var order: [Int64]
    public var anchor: Int64?

    public init(order: [Int64], anchor: Int64?) {
        self.order = order
        self.anchor = anchor
    }

    public static let empty = SelectionSnapshot(order: [], anchor: nil)
    public var primary: Int64? { order.last }
}

public enum SelectionTransition {
    /// Recalcule la sélection sur les entrées publiées.
    /// Sans changement de nature d'entrée, c'est l'intersection : rien n'est ajouté,
    /// un identifiant absent disparaît, l'ancre reste si elle y est encore.
    public static func remap(
        _ selection: SelectionSnapshot, from previous: [BrowseEntry], to next: [BrowseEntry]
    ) -> SelectionSnapshot {
        let nextByIdentity = Dictionary(next.map { ($0.identity, $0) }, uniquingKeysWith: { first, _ in first })
        let previousByIdentity = Dictionary(previous.map { ($0.identity, $0) }, uniquingKeysWith: { first, _ in first })
        var memberToEntry: [Int64: Int64] = [:]
        for entry in next {
            for member in entry.memberIDs { memberToEntry[member] = entry.identity }
        }
        var order: [Int64] = []
        func add(_ id: Int64) {
            guard nextByIdentity[id] != nil, !order.contains(id) else { return }
            order.append(id)
        }
        for id in selection.order {
            if let current = nextByIdentity[id] {
                if let old = previousByIdentity[id], old.kind == .couple, current.kind == .single {
                    for member in old.memberIDs {
                        if let sibling = memberToEntry[member], sibling != id { add(sibling) }
                    }
                }
                add(id)
            } else if let old = previousByIdentity[id] {
                for member in old.memberIDs {
                    if let mapped = memberToEntry[member] { add(mapped) }
                }
            } else if let mapped = memberToEntry[id] {
                add(mapped)
            }
        }
        guard !order.isEmpty else { return .empty }
        let anchor = selection.anchor.flatMap { order.contains($0) ? $0 : order.last }
        return SelectionSnapshot(order: order, anchor: anchor)
    }
}

public enum CoupleMemberFileState: Equatable, Sendable {
    case written
    case localOnly
    case refused(String)
}

public struct WriteOutcome: Equatable, Sendable {
    public struct Member: Equatable, Sendable {
        public var photoID: Int64
        public var state: CoupleMemberFileState

        public init(photoID: Int64, state: CoupleMemberFileState) {
            self.photoID = photoID
            self.state = state
        }
    }

    public var members: [Member]
    public var text: String

    public init(members: [Member], text: String) {
        self.members = members
        self.text = text
    }
}

public enum CoupleWriteReport {
    public static let jpegWrittenDNGLocal = "JPEG écrit · DNG : dans Culling uniquement"
    public static let dngLocal = "DNG : dans Culling uniquement"

    public static func text(jpeg: CoupleMemberFileState, dng: CoupleMemberFileState) -> String {
        // Le DNG n'est jamais annoncé écrit, même si l'appelant se trompe d'état.
        let dngStaysLocal = dngLocal
        _ = dng
        switch jpeg {
        case .written:
            return jpegWrittenDNGLocal
        case let .refused(reason):
            return "\(reason) \(dngStaysLocal)"
        case .localOnly:
            return dngStaysLocal
        }
    }

    public static func outcome(
        jpegID: Int64, jpeg: CoupleMemberFileState, dngID: Int64, dng: CoupleMemberFileState
    ) -> WriteOutcome {
        WriteOutcome(
            members: [
                WriteOutcome.Member(photoID: jpegID, state: jpeg),
                WriteOutcome.Member(photoID: dngID, state: dng == .written ? .localOnly : dng),
            ],
            text: text(jpeg: jpeg, dng: .localOnly)
        )
    }
}

public enum CapturePairText {
    public static let badge = "DNG + JPG"
    public static let viewJPEG = "Voir le JPEG"
    public static let viewDNG = "Voir le DNG"
    public static let separate = "Afficher séparément"
    public static let regroup = "Revenir au regroupement"
    public static let consultedJPEG = "Consulté : JPEG"
    public static let consultedDNG = "Consulté : DNG"
    public static let missingDNG = "DNG manquant"
    public static let missingJPEG = "JPEG manquant"
    public static let removeCouple = "Retirer les deux fichiers de la collection"

    public static func filesConcerned(_ names: [String]) -> String {
        let unique = names.filter { !$0.isEmpty }
        guard unique.count >= 2 else { return "" }
        return " Fichiers concernés : \(unique.joined(separator: ", "))."
    }

    public static func removedFromCollection(_ names: [String]) -> String {
        "Retirés de la collection : \(names.joined(separator: ", ")). Aucun fichier n'a été supprimé."
    }
}
