import CullingCore
import Darwin
import Foundation

// Slice 008 : ce que la découverte apprend d'un fichier SANS en lire le contenu. Un `stat` par fichier,
// un `statfs` et une clé de volume par découverte. Rien n'est écrit dans un dossier de photos.

/// Identité de la racine d'une bibliothèque, relevée **à chaque découverte** (jamais déduite du chemin).
public struct RootIdentity: Equatable, Sendable {
    /// `volumeUUIDStringKey` de la racine ; `nil` si le système ne la donne pas.
    public var volumeUUID: String?
    /// `statfs.f_fstypename` de la racine : seul `apfs` est pris en charge (livraison 1).
    public var fsKind: FSKind
    /// `st_dev` de la racine ; un fichier d'un autre appareil (sous-montage) n'a pas d'identifiant utilisable.
    public var device: Int32?

    public init(volumeUUID: String?, fsKind: FSKind, device: Int32?) {
        self.volumeUUID = volumeUUID
        self.fsKind = fsKind
        self.device = device
    }
}

/// Interface substituable : les tests y branchent un volume sans identifiant fiable ou un autre volume.
public protocol FileObserving: Sendable {
    func rootIdentity(of root: URL) -> RootIdentity
    /// `nil` si `stat` échoue ou si ce n'est pas un fichier régulier : aucune observation n'est alors écrite.
    func observe(fileAt url: URL, root: RootIdentity, at date: Date) -> Observation?
}

/// Observateur du système : `stat`, `statfs`, clé de volume. **Aucune lecture du contenu.**
///
/// Un identifiant (`st_ino`) n'est rendu utilisable que si **toutes** les conditions de
/// `data-model.md` sont réunies : fichier régulier, APFS, volume connu, même appareil que la racine,
/// `st_nlink == 1` (les trois dernières étant imposées par `Observation.init`).
public struct SystemFileObserver: FileObserving {
    public init() {}

    public func rootIdentity(of root: URL) -> RootIdentity {
        var fs = statfs()
        var info = stat()
        let isAPFS = statfs(root.path, &fs) == 0 && Self.typeName(of: &fs) == "apfs"
        let uuid = (try? root.resourceValues(forKeys: [.volumeUUIDStringKey]))?.volumeUUIDString
        let device: Int32? = stat(root.path, &info) == 0 ? info.st_dev : nil
        return RootIdentity(volumeUUID: uuid, fsKind: isAPFS ? .apfs : .other, device: device)
    }

    public func observe(fileAt url: URL, root: RootIdentity, at date: Date) -> Observation? {
        var info = stat()
        guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return nil }
        let sameDevice = root.device != nil && root.device == info.st_dev
        let nanoseconds = Int64(info.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(info.st_mtimespec.tv_nsec)
        return Observation(
            fileNo: sameDevice ? UInt64(info.st_ino) : nil,
            volumeUUID: root.volumeUUID,
            fsKind: root.fsKind,
            linkCount: Int(info.st_nlink),
            size: Int64(info.st_size),
            mtimeNs: nanoseconds,
            observedAt: date.timeIntervalSince1970,
            basis: .observed
        )
    }

    private static func typeName(of fs: inout statfs) -> String {
        withUnsafePointer(to: &fs.f_fstypename) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MFSTYPENAMELEN)) { String(cString: $0) }
        }
    }
}
