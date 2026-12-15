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
    case refused(FileWriteFailure, String?)
    /// Le remplacement a été tenté. La cible suivante, s'il y en a une, est l'identité
    /// produite par CETTE écriture. Elle ne reprend pas un fichier arrivé d'ailleurs.
    /// Le troisième élément est le détail technique, s'il existe.
    case completed(FileWriteFailure?, DirectFileTarget?, String?)
    /// Slice 072 : le fichier a reçu ailleurs, après le geste, une autre note. Elle est plus récente :
    /// rien n'est écrit, aucun échec. La lecture faite est rendue pour être enregistrée (et adoptée).
    case superseded(FileRatingRead)
}

extension DirectFileOutcome {
    /// Le fichier a changé entre la relecture de sa note et le remplacement.
    var isExternalChange: Bool {
        switch self {
        case .refused(.externalChange, _), .completed(.externalChange?, _, _): return true
        default: return false
        }
    }
}

extension ValeurEcrite {
    /// Code de la note telle que l'image la porterait (`ExternalRatingToken.code`).
    var noteCode: String {
        etoiles.map { ExternalRatingToken.stars($0).code } ?? ExternalRatingToken.absent.code
    }
}

/// Slice 072 : deux codes de note de fichier disent-ils la même note ? Absent et zéro sont « sans note ».
enum NoteCodeComparison {
    static func same(_ lhs: String, _ rhs: String) -> Bool {
        normalized(lhs) == normalized(rhs)
    }

    private static func normalized(_ code: String) -> String {
        code == ExternalRatingToken.zero.code ? ExternalRatingToken.absent.code : code
    }
}

/// Vérification et remplacement hors du fil d'interface.
enum DirectFileWriteExecution {
    /// Le signet d'écriture ne s'ouvre pas. Ce n'est pas un message à afficher.
    static let unusableWriteGrant = "unusable-write-grant"

    /// Slice 072 : l'empreinte du geste ne refuse plus l'écriture. La note du fichier est relue
    /// juste avant d'écrire ; une note plus récente posée ailleurs gagne (`superseded`). Un fichier
    /// qui change pendant l'écriture elle-même donne un second essai, puis un échec.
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
        if let reason = identityRefusal(catalog: catalog, target: target) {
            return .refused(reason, nil)
        }
        await DirectFileWriteProbe.shared.beforeWrite()
        // Un abandon pendant l'attente est encore à temps. Un remplacement déjà
        // fait par un appel précédent ne se défait pas ici.
        if epochs.current(target.assetID) != epoch { return .skipped }
        if (try? catalog.library(id: target.libraryID))?.notesWriteEnabled != true {
            return .skipped
        }
        if let reason = identityRefusal(catalog: catalog, target: target) {
            return .refused(reason, nil)
        }
        DirectFileWriteProbe.shared.noteCallingThread()
        let first = replace(
            catalog: catalog, access: access, observer: observer,
            target: target, valeur: valeur, backups: backups
        )
        guard first.isExternalChange else { return first }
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

    /// Photo encore la même dans le catalogue (identifiant, bibliothèque, chemin, présence) et
    /// dossier inchangé. Ni la taille ni la date : un fichier retouché ailleurs reste écrivable.
    private static func identityRefusal(catalog: Catalog, target: DirectFileTarget) -> FileWriteFailure? {
        do {
            guard let photo = try catalog.photo(id: target.assetID),
                  photo.libraryId == target.libraryID,
                  photo.relativePath == target.relativePath,
                  photo.state == .present
            else { return .missing }
            guard let library = try catalog.library(id: target.libraryID) else { return .access }
            guard PathNormalization.canonicalPath(of: URL(fileURLWithPath: library.lastPath)) == target.rootPath
            else { return .externalChange }
        } catch {
            return .unreadable
        }
        return nil
    }

    /// Identité légère du fichier tel qu'il est maintenant.
    private static func liveTarget(observer: any FileObserving, target: DirectFileTarget) -> DirectFileTarget? {
        let root = URL(fileURLWithPath: target.rootPath)
        let identity = observer.rootIdentity(of: root)
        guard let seen = observer.observe(
            fileAt: root.appendingPathComponent(target.relativePath), root: identity, at: Date()
        ) else { return nil }
        var live = target
        live.fileNo = seen.fileNo
        live.size = seen.size
        live.mtimeNs = seen.mtimeNs
        return live
    }

    /// Le fichier a changé depuis le geste (taille, date ou identité) et sa note n'est plus celle
    /// que Culling connaissait au geste, ou Culling ne la connaissait pas : elle est plus récente et gagne.
    /// Un fichier inchangé depuis le geste est écrit, même si Culling avait une lecture périmée : le geste
    /// est alors le dernier changement. Une note illisible ou à vérifier ne gagne pas.
    static func newerNoteElsewhere(current: ExternalRatingToken, live: DirectFileTarget, atGesture: DirectFileTarget) -> Bool {
        let changed = live.size != atGesture.size || live.mtimeNs != atGesture.mtimeNs || live.fileNo != atGesture.fileNo
        guard changed else { return false }
        switch current {
        case .absent, .zero, .stars: break
        default: return false
        }
        if let base = atGesture.baseNoteCode, NoteCodeComparison.same(current.code, base) { return false }
        return true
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
        guard let library = try? catalog.library(id: target.libraryID) else { return .refused(.access, nil) }
        let opened = access.openWrite(library)
        guard case let .granted(session, _) = opened else {
            if case let .unavailable(state) = opened, state == .missing {
                return .refused(.missing, nil)
            }
            return .refused(.access, unusableWriteGrant)
        }
        defer { session.stop() }
        guard PathNormalization.canonicalPath(of: session.url) == target.rootPath else {
            return .refused(.externalChange, nil)
        }
        let fileURL = session.url.appendingPathComponent(target.relativePath)
        if !FileManager.default.fileExists(atPath: fileURL.path) { return .refused(.missing, nil) }
        guard let live = liveTarget(observer: observer, target: target) else { return .refused(.missing, nil) }
        let current = RatingFileWrite.relectureApplication(fileURL)
        if newerNoteElsewhere(current: current, live: live, atGesture: target) {
            return .superseded(FileRatingRead(
                imageToken: current, imageFailed: false, sidecarToken: nil, sidecarFailed: false, readAt: Date()
            ))
        }
        // Slice 073 : pas d'empreinte complète. Taille et date suffisent ; la transaction relit les octets
        // avant de remplacer.
        guard fileMatches(observer: observer, target: live) else { return .refused(.externalChange, nil) }
        let empreinte = EmpreinteFichier(
            octets: Int(live.size), modifiee: Double(live.mtimeNs) / 1_000_000_000, somme: nil, note: current
        )
        let target = live
        do {
            let etat = try FileWriteCoordination.ecrireUnePhoto(
                catalog: catalog, assetID: target.assetID, url: fileURL, valeur: valeur,
                backups: backups, empreinte: empreinte, observer: observer, root: session.url
            )
            let reason = failure(of: etat)
            let rebase = reason == nil
                ? adoptedTarget(catalog: catalog, observer: observer, previous: target) : nil
            return .completed(reason, rebase, etat.diagnostic)
        } catch {
            let classe = EcritureDiagnostic.classify(error)
            let reason = FileWriteFailure(rawValue: classe.reason.rawValue) ?? .access
            return .refused(reason == .unreadable ? .access : reason, classe.detail)
        }
    }

    private static func restoreFile(
        catalog: Catalog,
        access: LibraryAccess,
        observer: any FileObserving,
        target: DirectFileTarget,
        backups: URL
    ) -> DirectFileOutcome {
        guard let library = try? catalog.library(id: target.libraryID) else { return .refused(.access, nil) }
        let opened = access.openWrite(library)
        guard case let .granted(session, _) = opened else { return .refused(.access, unusableWriteGrant) }
        defer { session.stop() }
        let fileURL = session.url.appendingPathComponent(target.relativePath)
        do {
            let etat = try FileWriteCoordination.restaurerUnePhoto(
                catalog: catalog, assetID: target.assetID, url: fileURL, backups: backups,
                observer: observer, root: session.url
            )
            return .completed(failure(of: etat), nil, etat.diagnostic)
        } catch {
            return .refused(.access, nil)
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
