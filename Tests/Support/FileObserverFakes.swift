import CullingCore
import CullingMedia
import Foundation

// Observateurs substituables de la slice 008 : aucun ne lit le contenu d'un fichier, aucun n'écrit nulle part.
// Les tests de rapprochement utilisent le vrai `SystemFileObserver` sur des dossiers temporaires (APFS) ;
// ces doubles servent à reproduire un volume sans identifiant fiable, un autre volume, une interruption.

/// Un volume dont les identifiants de fichier ne sont pas pris en charge (HFS+, exFAT, réseau…) :
/// comportement de la slice 002, sans aucun rapprochement. Les tailles et dates restent observées.
public struct NoIdentifierFileObserver: FileObserving {
    public init() {}

    public func rootIdentity(of root: URL) -> RootIdentity {
        let real = SystemFileObserver().rootIdentity(of: root)
        return RootIdentity(volumeUUID: real.volumeUUID, fsKind: .other, device: real.device)
    }

    public func observe(fileAt url: URL, root: RootIdentity, at date: Date) -> Observation? {
        SystemFileObserver().observe(fileAt: url, root: root, at: date)
    }
}

/// Le même dossier vu comme un autre volume APFS (disque remplacé, restauré, cloné).
public struct VolumeOverrideFileObserver: FileObserving {
    public let volumeUUID: String?

    public init(volumeUUID: String?) { self.volumeUUID = volumeUUID }

    public func rootIdentity(of root: URL) -> RootIdentity {
        var identity = SystemFileObserver().rootIdentity(of: root)
        identity.volumeUUID = volumeUUID
        return identity
    }

    public func observe(fileAt url: URL, root: RootIdentity, at date: Date) -> Observation? {
        SystemFileObserver().observe(fileAt: url, root: root, at: date)
    }
}

/// Appelle `onObserve` avant chaque observation : permet d'annuler la découverte au milieu du parcours.
public final class HookedFileObserver: FileObserving, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    private let onObserve: @Sendable (Int) -> Void

    public init(onObserve: @escaping @Sendable (Int) -> Void) { self.onObserve = onObserve }

    public func rootIdentity(of root: URL) -> RootIdentity { SystemFileObserver().rootIdentity(of: root) }

    public func observe(fileAt url: URL, root: RootIdentity, at date: Date) -> Observation? {
        lock.lock()
        count += 1
        let current = count
        lock.unlock()
        onObserve(current)
        return SystemFileObserver().observe(fileAt: url, root: root, at: date)
    }
}
