import Foundation

/// Exclusion par chemin de fichier pour ouverture, session d'encodage et mutations exclusives (erase / quarantaine).
///
/// **Ordre des verrous** : `SemanticIndexPathCoordination.lock` d'abord, puis
/// `SemanticIndexOpenHandleRegistry` / `SemanticEncodingSessionRegistry` (via hooks de coordination).
/// Aucun verrou chemin pendant l'encodage image hors « admission » courte à l'ouverture du run.
public final class SemanticIndexPathCoordination: @unchecked Sendable {
    public static let shared = SemanticIndexPathCoordination()

    /// Jeton : mutation exclusive engagée ; la libération appelle `endExclusiveFileMutation`.
    public struct FileMutationLease: Sendable {
        fileprivate let path: String
    }

    private struct PathState {
        var exclusiveFileMutation = false
        var initialFileBootstrap = false
        var openingAdmissions = 0
        var sessionAdmissions = 0
    }

    private let lock = NSLock()
    private var state: [String: PathState] = [:]

    /// Entre admission ouverte et `didOpen` / création du pool.
    public var testingAfterOpeningAdmissionBarrier: (() -> Void)?
    /// Entre admission session et `register` effectif.
    public var testingAfterSessionAdmissionBarrier: (() -> Void)?
    /// Après acquisition mutation exclusive, avant suppression / déplacement disque.
    public var testingFileMutationBarrier: (() -> Void)?
    public var testingFileMutationProceed: (() -> Void)?
    /// Juste avant `DatabasePool` sur un fichier encore absent (bootstrap initial).
    public var testingBeforeInitialDatabasePoolOpen: (() -> Void)?
    /// Création initiale seulement : après création du pool (fichier présent), avant les migrations (slice 068).
    var testingAfterInitialDatabasePoolOpen: (() -> Void)?

    private init() {}

    private func key(for databaseURL: URL) -> String {
        SemanticIndexPaths.coordinationPathKey(for: databaseURL)
    }

    private func pathState(_ path: String) -> PathState {
        state[path] ?? PathState()
    }

    // MARK: - Admissions (scopes)

    /// Couvre la création physique du pool, migrations et `didOpen`.
    public func withOpeningAdmission<T>(databaseURL: URL, _ body: () throws -> T) throws -> T {
        let path = key(for: databaseURL)
        lock.lock()
        var s = pathState(path)
        if s.exclusiveFileMutation {
            lock.unlock()
            throw SemanticIndexError.fileMutationInProgress
        }
        s.openingAdmissions += 1
        state[path] = s
        lock.unlock()

        testingAfterOpeningAdmissionBarrier?()

        defer {
            lock.lock()
            if var current = state[path] {
                current.openingAdmissions -= 1
                if current.openingAdmissions <= 0, current.sessionAdmissions <= 0, !current.exclusiveFileMutation {
                    state.removeValue(forKey: path)
                } else {
                    if current.openingAdmissions < 0 { current.openingAdmissions = 0 }
                    state[path] = current
                }
            }
            lock.unlock()
        }
        return try body()
    }

    /// Couvre l'enregistrement session dans `SemanticEncodingSessionRegistry`.
    public func withSessionAdmission<T>(databaseURL: URL, _ body: () throws -> T) throws -> T {
        let path = key(for: databaseURL)
        lock.lock()
        var s = pathState(path)
        if s.exclusiveFileMutation {
            lock.unlock()
            throw SemanticIndexError.fileMutationInProgress
        }
        s.sessionAdmissions += 1
        state[path] = s
        lock.unlock()

        testingAfterSessionAdmissionBarrier?()

        defer {
            lock.lock()
            if var current = state[path] {
                current.sessionAdmissions -= 1
                if current.openingAdmissions <= 0, current.sessionAdmissions <= 0, !current.exclusiveFileMutation {
                    state.removeValue(forKey: path)
                } else {
                    if current.sessionAdmissions < 0 { current.sessionAdmissions = 0 }
                    state[path] = current
                }
            }
            lock.unlock()
        }
        return try body()
    }

    func requireOpeningAdmissionHeld(for databaseURL: URL) throws {
        let path = key(for: databaseURL)
        lock.lock()
        defer { lock.unlock() }
        let held = pathState(path).openingAdmissions > 0
        if !held {
            throw SemanticIndexError.fileMutationInProgress
        }
    }

    /// Activité en cours (admissions ouvertes, handles, sessions) visible avant mutation.
    func activeAdmissionCount(for databaseURL: URL) -> (opening: Int, session: Int) {
        let path = key(for: databaseURL)
        lock.lock()
        defer { lock.unlock() }
        let s = pathState(path)
        return (s.openingAdmissions, s.sessionAdmissions)
    }

    /// Sérialise la première création physique du fichier SQLite (pas de `createFile` tronquant).
    func withExclusiveInitialFileBootstrap<T>(databaseURL: URL, _ body: () throws -> T) throws -> T {
        let path = key(for: databaseURL)
        let filePath = databaseURL.path
        while true {
            lock.lock()
            if pathState(path).exclusiveFileMutation {
                lock.unlock()
                throw SemanticIndexError.fileMutationInProgress
            }
            // Une autre création est en cours : le fichier peut déjà exister sans ses migrations (slice 068).
            if pathState(path).initialFileBootstrap {
                lock.unlock()
                sched_yield()
                continue
            }
            if FileManager.default.fileExists(atPath: filePath) {
                lock.unlock()
                return try body()
            }
            var s = pathState(path)
            s.initialFileBootstrap = true
            state[path] = s
            lock.unlock()
            defer {
                lock.lock()
                if var current = state[path] {
                    current.initialFileBootstrap = false
                    state[path] = current
                }
                lock.unlock()
            }
            return try body()
        }
    }

    /// Attend la fin d'une création initiale en cours sur ce fichier : tant qu'elle dure, le fichier peut exister sans
    /// migrations ni identité (slice 068). Refus si une mutation exclusive est engagée.
    func awaitInitialFileBootstrap(databaseURL: URL) throws {
        let path = key(for: databaseURL)
        while true {
            lock.lock()
            let s = pathState(path)
            lock.unlock()
            if s.exclusiveFileMutation { throw SemanticIndexError.fileMutationInProgress }
            if !s.initialFileBootstrap { return }
            sched_yield()
        }
    }

    // MARK: - Mutation exclusive (un seul titulaire par chemin)

    public func beginExclusiveFileMutation(databaseURL: URL) throws -> FileMutationLease {
        let path = key(for: databaseURL)
        lock.lock()
        var s = pathState(path)
        if s.exclusiveFileMutation {
            lock.unlock()
            throw SemanticIndexError.fileMutationInProgress
        }
        if s.openingAdmissions > 0 || s.sessionAdmissions > 0 {
            lock.unlock()
            throw SemanticIndexError.fileMutationInProgress
        }
        s.exclusiveFileMutation = true
        state[path] = s
        lock.unlock()

        testingFileMutationBarrier?()
        return FileMutationLease(path: path)
    }

    public func endExclusiveFileMutation(_ lease: FileMutationLease) {
        lock.lock()
        if var s = state[lease.path] {
            s.exclusiveFileMutation = false
            if s.openingAdmissions <= 0, s.sessionAdmissions <= 0 {
                state.removeValue(forKey: lease.path)
            } else {
                state[lease.path] = s
            }
        }
        lock.unlock()
        testingFileMutationProceed?()
    }
}