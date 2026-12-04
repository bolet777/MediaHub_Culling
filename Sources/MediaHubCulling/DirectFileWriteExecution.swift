import CullingCore
import CullingMedia
import Foundation

/// Époque par photo. Un abandon, un groupe ou son annulation l'avance.
/// Une nouvelle étoile sur la même photo ne l'avance pas : l'écriture déjà
/// engagée dans le remplacement va au bout, puis la dernière intention suit.
final class FileWriteEpochs: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Int64: UInt64] = [:]

    func current(_ id: Int64) -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return values[id] ?? 0
    }

    func bump(_ ids: [Int64]) {
        lock.lock()
        for id in ids { values[id, default: 0] &+= 1 }
        lock.unlock()
    }
}

enum DirectFileOutcome: Sendable {
    /// L'intention a été abandonnée avant le remplacement des octets.
    case skipped
    /// Refus avant `ecrireUnePhoto` / `restaurerUnePhoto`. La ligne n'est pas encore posée.
    case refused(FileWriteFailure)
    /// Le remplacement a été tenté. La cible suivante, s'il y en a une, est l'identité
    /// produite par CETTE écriture. Elle ne reprend pas un fichier arrivé d'ailleurs.
    case completed(FileWriteFailure?, DirectFileTarget?)
}

/// Vérification et remplacement hors du fil d'interface.
/// Le condensat n'est calculé qu'après la correspondance légère, dans cette tâche.
enum DirectFileWriteExecution {
    static func write(
        catalog: Catalog,
        access: LibraryAccess,
        observer: any FileObserving,
        target: DirectFileTarget,
        valeur: ValeurEcrite,
        epoch: UInt64,
        epochs: FileWriteEpochs,
        backups: URL
    ) async -> DirectFileOutcome {
        if epochs.current(target.assetID) != epoch { return .skipped }
        if let reason = changed(catalog: catalog, observer: observer, target: target) {
            return .refused(reason)
        }
        await DirectFileWriteProbe.shared.beforeWrite()
        // Un abandon pendant l'attente est encore à temps. Un remplacement déjà
        // fait par un appel précédent ne se défait pas ici.
        if epochs.current(target.assetID) != epoch { return .skipped }
        DirectFileWriteProbe.shared.noteCallingThread()
        return replace(
            catalog: catalog, access: access, observer: observer,
            target: target, valeur: valeur, backups: backups
        )
    }

    static func restore(
        catalog: Catalog,
        access: LibraryAccess,
        observer: any FileObserving,
        target: DirectFileTarget,
        backups: URL
    ) async -> DirectFileOutcome {
        await DirectFileWriteProbe.shared.beforeWrite()
        DirectFileWriteProbe.shared.noteCallingThread()
        return restoreFile(
            catalog: catalog, access: access, observer: observer,
            target: target, backups: backups
        )
    }

    /// `stat` et ligne du catalogue. Aucune lecture du contenu.
    private static func changed(
        catalog: Catalog, observer: any FileObserving, target: DirectFileTarget
    ) -> FileWriteFailure? {
        do {
            guard let photo = try catalog.photo(id: target.assetID),
                  photo.id == target.assetID,
                  photo.libraryId == target.libraryID,
                  photo.relativePath == target.relativePath,
                  photo.state == target.state,
                  photo.byteSize == target.byteSize,
                  photo.modifiedAt.timeIntervalSince1970 == target.modifiedAt
            else { return .externalChange }
            guard let library = try catalog.library(id: target.libraryID) else { return .access }
            guard PathNormalization.canonicalPath(of: URL(fileURLWithPath: library.lastPath)) == target.rootPath
            else { return .externalChange }
        } catch {
            return .unreadable
        }
        guard fileMatches(observer: observer, target: target) else { return .externalChange }
        return nil
    }

    private static func fileMatches(observer: any FileObserving, target: DirectFileTarget) -> Bool {
        let root = URL(fileURLWithPath: target.rootPath)
        let identity = observer.rootIdentity(of: root)
        guard let seen = observer.observe(
            fileAt: root.appendingPathComponent(target.relativePath), root: identity, at: Date()
        ) else { return false }
        return seen.size == target.size && seen.mtimeNs == target.mtimeNs && seen.fileNo == target.fileNo
    }

    private static func replace(
        catalog: Catalog,
        access: LibraryAccess,
        observer: any FileObserving,
        target: DirectFileTarget,
        valeur: ValeurEcrite,
        backups: URL
    ) -> DirectFileOutcome {
        guard let library = try? catalog.library(id: target.libraryID) else { return .refused(.access) }
        let opened = access.openWrite(library)
        guard case let .granted(session, _) = opened else { return .refused(.access) }
        defer { session.stop() }
        guard PathNormalization.canonicalPath(of: session.url) == target.rootPath else {
            return .refused(.externalChange)
        }
        guard fileMatches(observer: observer, target: target) else { return .refused(.externalChange) }
        let fileURL = session.url.appendingPathComponent(target.relativePath)
        guard let empreinte = RatingFileWrite.observer(fileURL) else { return .refused(.unreadable) }
        // Le condensat ne sert que si l'identité du geste est encore celle du fichier.
        guard fileMatches(observer: observer, target: target) else { return .refused(.externalChange) }
        do {
            let etat = try FileWriteCoordination.ecrireUnePhoto(
                catalog: catalog, assetID: target.assetID, url: fileURL, valeur: valeur,
                backups: backups, empreinte: empreinte, observer: observer, root: session.url
            )
            let reason = failure(of: etat)
            let rebase = reason == nil
                ? adoptedTarget(catalog: catalog, observer: observer, previous: target) : nil
            return .completed(reason, rebase)
        } catch {
            return .refused(.access)
        }
    }

    private static func restoreFile(
        catalog: Catalog,
        access: LibraryAccess,
        observer: any FileObserving,
        target: DirectFileTarget,
        backups: URL
    ) -> DirectFileOutcome {
        guard let library = try? catalog.library(id: target.libraryID) else { return .refused(.access) }
        let opened = access.openWrite(library)
        guard case let .granted(session, _) = opened else { return .refused(.access) }
        defer { session.stop() }
        let fileURL = session.url.appendingPathComponent(target.relativePath)
        do {
            let etat = try FileWriteCoordination.restaurerUnePhoto(
                catalog: catalog, assetID: target.assetID, url: fileURL, backups: backups,
                observer: observer, root: session.url
            )
            return .completed(failure(of: etat), nil)
        } catch {
            return .refused(.access)
        }
    }

    private static func failure(of etat: EtatEcriture) -> FileWriteFailure? {
        guard etat.kind == .failed else { return nil }
        return etat.failureReason.flatMap { FileWriteFailure(rawValue: $0.rawValue) } ?? .unreadable
    }

    /// Identité du fichier juste écrit, lue dans le catalogue et par `stat`.
    private static func adoptedTarget(
        catalog: Catalog, observer: any FileObserving, previous: DirectFileTarget
    ) -> DirectFileTarget? {
        guard let photo = try? catalog.photo(id: previous.assetID),
              photo.libraryId == previous.libraryID,
              photo.relativePath == previous.relativePath
        else { return nil }
        let root = URL(fileURLWithPath: previous.rootPath)
        let identity = observer.rootIdentity(of: root)
        guard let seen = observer.observe(
            fileAt: root.appendingPathComponent(previous.relativePath), root: identity, at: Date()
        ) else { return nil }
        return DirectFileTarget(
            assetID: photo.id, relativePath: photo.relativePath, libraryID: photo.libraryId,
            rootPath: previous.rootPath, state: photo.state, byteSize: photo.byteSize,
            modifiedAt: photo.modifiedAt.timeIntervalSince1970,
            fileNo: seen.fileNo, size: seen.size, mtimeNs: seen.mtimeNs
        )
    }
}
