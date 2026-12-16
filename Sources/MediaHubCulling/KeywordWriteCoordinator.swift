import CullingCore
import CullingMedia
import Foundation

/// Écriture des mots-clés dans les fichiers (slice 036), sortie d’`AppModel` en 077.
/// Les vues ne l’observent pas : l’application garde le sélecteur, l’activation, l’accès en écriture et
/// les dialogues ; elle reçoit le bilan de chaque passe pour l’avis visible.
@MainActor
final class KeywordWriteCoordinator {
    /// Bilan d’une passe d’écriture pour un mot-clé.
    struct Tally: Equatable {
        var verified = 0
        var pending = 0
        var failed = 0
    }

    private let catalog: Catalog
    private let library: @MainActor (Int64) -> Bibliotheque?
    private let photo: @MainActor (Int64) -> Photo?
    private let root: @MainActor (Bibliotheque) -> URL
    private let onTally: @MainActor (Tally) -> Void

    /// Couples photo + mot-clé dont l’écriture est en cours : un même couple n’est jamais écrit deux fois
    /// en même temps.
    private var inFlight: Set<String> = []

    init(
        catalog: Catalog,
        library: @escaping @MainActor (Int64) -> Bibliotheque?,
        photo: @escaping @MainActor (Int64) -> Photo?,
        root: @escaping @MainActor (Bibliotheque) -> URL,
        onTally: @escaping @MainActor (Tally) -> Void
    ) {
        self.catalog = catalog
        self.library = library
        self.photo = photo
        self.root = root
        self.onTally = onTally
    }

    /// Écrit un mot-clé dans les fichiers des photos choisies, une photo après l’autre. L’accord est relu
    /// avant chaque photo : une désactivation laisse les suivantes en attente.
    func write(library: Bibliotheque, photoIDs: [Int64], components: [String], pathKey: String) async {
        let addition = KeywordXMP.Addition(components: components)
        let backup = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-keyword-write-\(UUID().uuidString)", isDirectory: true)
        var tally = Tally()
        for id in photoIDs {
            let token = "\(id)\u{001F}\(pathKey)"
            guard inFlight.insert(token).inserted else { continue }
            defer { inFlight.remove(token) }
            guard self.library(library.id)?.keywordsWriteEnabled == true else {
                tally.pending += 1
                continue
            }
            guard let photo = photo(id), photo.state == .present else {
                try? catalog.setKeywordRelation(
                    pathKey: pathKey, photoID: id, relation: .failed,
                    failureReason: KeywordWriteFailureKind.access.storageCode
                )
                tally.failed += 1
                continue
            }
            let url = root(library).appendingPathComponent(photo.relativePath)
            let agreed = (try? catalog.keywordFileAgreement(forPhoto: id)) ?? (pathKeys: [], writtenKeys: [])
            let locals = (try? catalog.keywordAssociations(forPhoto: id)) ?? []
            let inputs = locals.map {
                KeywordSyncInput(pathKey: $0.pathKey, relation: SuiviRelation(rawValue: $0.relation) ?? .local)
            }
            let current = Set((try? catalog.assignedFileKeywordKeys(forPhoto: id)) ?? [])
            let plan = KeywordWriteReconcile.plan(
                locals: inputs, current: current,
                agreed: Set(agreed.pathKeys), written: Set(agreed.writtenKeys)
            )
            if plan.conflicts.contains(pathKey) {
                try? catalog.setKeywordRelation(pathKey: pathKey, photoID: id, relation: .conflict, failureReason: nil)
                tally.failed += 1
                continue
            }
            if plan.leftRemoved.contains(pathKey) {
                try? catalog.setKeywordRelation(pathKey: pathKey, photoID: id, relation: .local, failureReason: nil)
                tally.pending += 1
                continue
            }
            if !plan.write.contains(pathKey) {
                if plan.alreadyPresent.contains(pathKey) {
                    try? catalog.setKeywordRelation(pathKey: pathKey, photoID: id, relation: .verified, failureReason: nil)
                    tally.verified += 1
                }
                continue
            }
            let before = (try? catalog.rawKeywordValues(forPhoto: id)) ?? []
            let outcome = await Task.detached {
                await FileActivitySerializer.shared.run {
                    KeywordFileWrite.ecrire(
                        au: url, additions: [addition], dejaPresents: before, dossier: backup
                    )
                }
            }.value
            if outcome.verified {
                try? catalog.setKeywordRelation(pathKey: pathKey, photoID: id, relation: .verified, failureReason: nil)
                let keys = Array(current.union([pathKey]))
                let written = agreed.writtenKeys + [pathKey]
                try? catalog.setKeywordFileAgreement(photoID: id, pathKeys: keys, writtenKeys: Array(Set(written)))
                tally.verified += 1
            } else if outcome.unchanged {
                try? catalog.setKeywordRelation(
                    pathKey: pathKey, photoID: id, relation: .failed,
                    failureReason: outcome.failureKind?.storageCode
                        ?? KeywordWriteFailureKind.formatRefused.storageCode
                )
                tally.failed += 1
            } else {
                try? catalog.setKeywordRelation(
                    pathKey: pathKey, photoID: id, relation: .failed,
                    failureReason: outcome.failureKind?.storageCode
                        ?? KeywordWriteFailureKind.verificationFailed.storageCode
                )
                tally.failed += 1
            }
        }
        if tally.verified + tally.pending + tally.failed > 0 {
            onTally(tally)
        }
    }

    /// Reprend les associations encore locales de cette bibliothèque. L’activation ne se limite pas au dernier ajout.
    func resumePending(libraryID: Int64) async {
        guard let library = library(libraryID), library.keywordsWriteEnabled == true else { return }
        let waiting = (try? catalog.keywordsAwaitingFileWrite(inLibrary: libraryID)) ?? []
        var groups: [String: (components: [String], ids: [Int64])] = [:]
        for row in waiting {
            let components = row.displayPath
                .components(separatedBy: KeywordNormalization.componentSeparator)
                .filter { !KeywordNormalization.clean($0).isEmpty }
            if groups[row.pathKey] == nil {
                groups[row.pathKey] = (components.isEmpty ? [row.displayPath] : components, [])
            }
            groups[row.pathKey]?.ids.append(row.photoID)
        }
        for (pathKey, group) in groups.sorted(by: { $0.key < $1.key }) {
            await write(library: library, photoIDs: group.ids, components: group.components, pathKey: pathKey)
        }
    }
}
