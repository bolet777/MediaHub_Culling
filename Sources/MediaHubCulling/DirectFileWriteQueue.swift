import CullingCore
import CullingMedia
import Foundation

/// Photo figée au geste : identifiant, dossier, chemin, état du catalogue, et identité
/// légère du fichier (`stat`). Pas de condensat : il ne se calcule pas au geste.
/// Slice 072 : l'identité légère au geste et la note du fichier connue au geste (`baseNoteCode`)
/// disent, au moment d'écrire, si le fichier a reçu ailleurs une note plus récente.
struct DirectFileTarget: Equatable, Sendable {
    var assetID: Int64
    var relativePath: String
    var libraryID: Int64
    var rootPath: String
    var state: PhotoState
    var byteSize: Int64
    var modifiedAt: TimeInterval
    var fileNo: UInt64?
    var size: Int64
    var mtimeNs: Int64
    /// Code de la note de l'image connue au geste (`ExternalRatingToken.code`). `nil` : jamais lue.
    var baseNoteCode: String?

    init(
        assetID: Int64, relativePath: String, libraryID: Int64,
        rootPath: String = "", state: PhotoState = .present,
        byteSize: Int64 = 0, modifiedAt: TimeInterval = 0,
        fileNo: UInt64? = nil, size: Int64 = 0, mtimeNs: Int64 = 0,
        baseNoteCode: String? = nil
    ) {
        self.assetID = assetID
        self.relativePath = relativePath
        self.libraryID = libraryID
        self.rootPath = rootPath
        self.state = state
        self.byteSize = byteSize
        self.modifiedAt = modifiedAt
        self.fileNo = fileNo
        self.size = size
        self.mtimeNs = mtimeNs
        self.baseNoteCode = baseNoteCode
    }
}

enum DirectFileWork: Equatable, Sendable {
    /// La troisième valeur est l'époque du geste. Un abandon ou un groupe l'incrémente.
    case write(DirectFileTarget, ValeurEcrite, UInt64)
    case restore(DirectFileTarget)

    var assetID: Int64 {
        switch self {
        case let .write(target, _, _): return target.assetID
        case let .restore(target): return target.assetID
        }
    }
}

/// Une intention en attente par photo. La dernière remplace la précédente
/// tant que le remplacement n'a pas commencé. L'écriture commencée va au bout.
struct DirectFileWriteQueue: Equatable {
    private(set) var pending: [Int64: DirectFileWork] = [:]
    private(set) var active: Int64?

    mutating func stage(_ work: DirectFileWork) {
        pending[work.assetID] = work
    }

    /// Retire une écriture pas commencée. Une restauration en attente reste.
    @discardableResult
    mutating func dropPendingWrite(_ assetID: Int64) -> Bool {
        guard case .write = pending[assetID] else { return false }
        pending[assetID] = nil
        return true
    }

    mutating func takeNext() -> DirectFileWork? {
        guard active == nil else { return nil }
        guard let id = pending.keys.sorted().first, let work = pending.removeValue(forKey: id) else { return nil }
        active = work.assetID
        return work
    }

    mutating func finish(_ assetID: Int64) {
        if active == assetID { active = nil }
    }

    /// Slice 072 : une intention posée avant l'écriture qui vient de réussir attend désormais
    /// la note que Culling a écrite, pas celle connue à son geste. Son identité de geste reste :
    /// le fichier a changé (par Culling), mais sa note est celle attendue.
    mutating func rebasePendingWrite(assetID: Int64, writtenNoteCode: String) {
        guard case .write(var current, let valeur, let epoch) = pending[assetID] else { return }
        current.baseNoteCode = writtenNoteCode
        pending[assetID] = .write(current, valeur, epoch)
    }
}

/// Point d'attente des essais, immédiatement avant le remplacement synchrone.
/// Absent en fonctionnement normal : l'écriture n'est pas suspendue.
final class DirectFileWriteProbe: @unchecked Sendable {
    static let shared = DirectFileWriteProbe()

    private let lock = NSLock()
    private var hook: (@Sendable () async -> Void)?
    private var offMain: Bool?

    func setHook(_ hook: (@Sendable () async -> Void)?) {
        lock.lock()
        self.hook = hook
        lock.unlock()
    }

    func beforeWrite() async {
        let current = takeHook()
        if let current { await current() }
    }

    func noteCallingThread() {
        recordOffMain(!Thread.isMainThread)
    }

    func offMainAtWrite() -> Bool? {
        lock.lock()
        defer { lock.unlock() }
        return offMain
    }

    func resetObservation() {
        lock.lock()
        offMain = nil
        lock.unlock()
    }

    private func takeHook() -> (@Sendable () async -> Void)? {
        lock.lock()
        let current = hook
        lock.unlock()
        return current
    }

    private func recordOffMain(_ value: Bool) {
        lock.lock()
        offMain = (offMain ?? true) && value
        lock.unlock()
    }
}
