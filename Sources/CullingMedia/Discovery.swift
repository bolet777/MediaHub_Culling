import CullingCore
import Foundation

public enum DiscoveryOutcome: Equatable, Sendable {
    /// Parcours complet. `removed` : photos connues dont le fichier a disparu.
    case completed(found: Int, removed: Int)
    /// Arrêtée : les lignes déjà écrites restent, rien n'est supprimé.
    case cancelled(found: Int)
    /// Le dossier n'est pas lisible : l'état de la bibliothèque a été mis à jour.
    case unavailable(LibraryState)
    case failed(DiscoveryFailureReason)
}

/// Résultat complet d'une découverte (slice 008) : l'issue, les sidecars, et ce qui est advenu des départs.
public struct DiscoveryReport: Sendable {
    public var outcome: DiscoveryOutcome
    public var sidecars: [SidecarFile]
    public var relocation: RelocationSummary
}

/// Un fichier `.xmp` vu pendant le parcours (nom, taille, date). Ce n'est pas
/// une photo : `SupportedFormats` ne le connaît pas. Le DNG, lui, est une photo.
public struct SidecarFile: Sendable, Equatable {
    /// Chemin relatif au dossier de la bibliothèque, forme NFC.
    public var relativePath: String
    public var size: Int64
    public var mtime: Double

    public init(relativePath: String, size: Int64, mtime: Double) {
        self.relativePath = relativePath
        self.size = size
        self.mtime = mtime
    }
}

/// Découverte annulable, par lots, des photos d'une bibliothèque `online`
/// (`contracts/parcours-bibliotheque.md`). Lecture seule : rien n'est écrit
/// dans le dossier de photos. Elle énumère aussi les sidecars `.xmp`, sans les
/// compter comme photos (slice 003).
///
/// Les photos sont écrites par lots **croissants** (slice 012) : le premier lot compte `batchSize` photos (les premières
/// apparaissent vite), puis la taille double après chaque lot validé jusqu'à `maximumBatchSize`. Un lot = une transaction
/// du catalogue, tout ou rien ; `found` n'augmente qu'après la validation d'un lot.
public struct LibraryDiscovery: Sendable {
    /// Plafond de la taille d'un lot de découverte (point de départ de la slice 012, réglé par la mesure M-D).
    public static let defaultMaximumBatchSize = 500

    public let catalog: Catalog
    /// Taille du **premier** lot d'écriture.
    public let batchSize: Int
    /// Plafond de la taille des lots suivants ; inférieur à `batchSize`, il vaut `batchSize`.
    public let maximumBatchSize: Int
    /// Ce que la découverte apprend de chaque fichier sans le lire (slice 008).
    public let observer: any FileObserving
    /// Geste explicite « Retirer quand même » : ne pas appliquer l'heuristique du dossier suspect. Les
    /// contrôles d'annulation, d'accès, de lecture complète et de volume restent appliqués.
    public let bypassesSuspectFolderGuard: Bool
    /// Dossier des sauvegardes d'écriture. Nil : le conteneur de l'application.
    public let backupDirectory: URL?

    public init(
        catalog: Catalog, batchSize: Int = 20,
        observer: any FileObserving = SystemFileObserver(),
        bypassesSuspectFolderGuard: Bool = false,
        maximumBatchSize: Int = LibraryDiscovery.defaultMaximumBatchSize,
        backupDirectory: URL? = nil
    ) {
        self.catalog = catalog
        self.batchSize = max(1, batchSize)
        self.maximumBatchSize = max(self.batchSize, maximumBatchSize)
        self.observer = observer
        self.bypassesSuspectFolderGuard = bypassesSuspectFolderGuard
        self.backupDirectory = backupDirectory
    }

    /// Seuil de l'heuristique du dossier suspect (`research.md`, section 8) : une valeur par défaut à
    /// relire, mesurée sur des tests synthétiques, jamais une garantie.
    static let suspectMinimumKnown = 20

    /// À appeler dans une tâche hors de l'acteur principal. L'annulation de la
    /// tâche arrête le parcours à la prochaine photo.
    public func run(
        library: Bibliotheque,
        root: URL,
        progress: @Sendable (Int) -> Void
    ) async -> DiscoveryOutcome {
        await BackgroundWorkAdmission.shared.discoveryBegan()
        let outcome = await FileActivitySerializer.shared.run {
            self.scan(library: library, root: root, progress: progress).outcome
        }
        await BackgroundWorkAdmission.shared.discoveryEnded()
        return outcome
    }

    /// Comme `runCollectingSidecars`, et rend aussi ce que la découverte a fait des départs
    /// (rapprochements, photos mises à part, découverte non destructive et pourquoi).
    public func runReporting(
        library: Bibliotheque,
        root: URL,
        progress: @Sendable (Int) -> Void
    ) async -> DiscoveryReport {
        await BackgroundWorkAdmission.shared.discoveryBegan()
        let report = await FileActivitySerializer.shared.run {
            let result = self.scan(library: library, root: root, progress: progress)
            return DiscoveryReport(outcome: result.outcome, sidecars: result.sidecars, relocation: result.relocation)
        }
        await BackgroundWorkAdmission.shared.discoveryEnded()
        return report
    }

    /// Comme `run`, et rend aussi les sidecars `.xmp` vus pendant le parcours.
    public func runCollectingSidecars(
        library: Bibliotheque,
        root: URL,
        progress: @Sendable (Int) -> Void
    ) async -> (outcome: DiscoveryOutcome, sidecars: [SidecarFile]) {
        await BackgroundWorkAdmission.shared.discoveryBegan()
        let collected = await FileActivitySerializer.shared.run {
            let result = self.scan(library: library, root: root, progress: progress)
            return (result.outcome, result.sidecars)
        }
        await BackgroundWorkAdmission.shared.discoveryEnded()
        return collected
    }

    private func scan(
        library: Bibliotheque, root: URL, progress: @Sendable (Int) -> Void
    ) -> (outcome: DiscoveryOutcome, sidecars: [SidecarFile], relocation: RelocationSummary) {
        var sidecars: [SidecarFile] = []
        var relocation = RelocationSummary.none
        let outcome = scanPhotos(
            library: library, root: root, progress: progress, sidecars: &sidecars, relocation: &relocation
        )
        return (outcome, sidecars, relocation)
    }

    private func scanPhotos(
        library: Bibliotheque, root: URL, progress: @Sendable (Int) -> Void,
        sidecars: inout [SidecarFile], relocation: inout RelocationSummary
    ) -> DiscoveryOutcome {
        let fileManager = FileManager.default

        // Dossier illisible : on le dit, on ne le prend pas pour un dossier vide.
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return markUnavailable(.missing, library: library)
        }
        do {
            _ = try fileManager.contentsOfDirectory(atPath: root.path)
        } catch {
            return markUnavailable(
                SystemFolderAccess.isNotFound(error) ? .missing : .inaccessible, library: library
            )
        }

        // Une écriture interrompue est conclue avant que le parcours ne voie un nouveau numéro de fichier.
        do {
            try FileWriteCoordination.reprendre(
                catalog: catalog, libraryID: library.id, root: root,
                backups: backupDirectory ?? FileWriteBackup.directory(),
                observer: observer
            )
        } catch {
            return .failed(.ratingResumeFailed)
        }

        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        var hadErrors = false
        guard let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in hadErrors = true; return true }
        ) else {
            return markUnavailable(.inaccessible, library: library)
        }

        let prefixes = Self.prefixes(for: root)
        var seen = Set<String>()
        var pending: [DiscoveredPhoto] = []
        var found = 0
        var batchesWritten = 0

        // Slice 008 : identité de la racine relevée à CHAQUE découverte ; photos connues avant le parcours
        // (les lots du parcours en ajoutent), pour l'heuristique du dossier suspect.
        let rootIdentity = observer.rootIdentity(of: root)
        let knownBefore = (try? catalog.photoCount(inLibrary: library.id)) ?? 0
        var pendingObservations: [String: Observation] = [:]
        var identityChanges: [IdentityChange] = []

        func flush() throws {
            guard !pending.isEmpty else { return }
            identityChanges += try catalog.upsertPhotos(
                pending, inLibrary: library.id, observations: pendingObservations
            )
            found += pending.count
            batchesWritten += 1
            pending.removeAll(keepingCapacity: true)
            pendingObservations.removeAll(keepingCapacity: true)
            progress(found)
        }

        do {
            while let next = enumerator.nextObject() {
                if Task.isCancelled { return .cancelled(found: found) }
                guard let url = next as? URL,
                      let values = try? url.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true else { continue }
                let ext = url.pathExtension.lowercased()
                if ext == "xmp" {
                    // Un sidecar n'est jamais une photo : on le note pour la lecture des mots-clés.
                    if let relative = Self.relativePath(of: url, prefixes: prefixes) {
                        sidecars.append(SidecarFile(
                            relativePath: PathNormalization.nfc(relative),
                            size: Int64(values.fileSize ?? 0),
                            mtime: (values.contentModificationDate ?? Date(timeIntervalSince1970: 0))
                                .timeIntervalSince1970
                        ))
                    }
                    continue
                }
                guard SupportedFormats.isSupported(extension: ext),
                      let relative = Self.relativePath(of: url, prefixes: prefixes) else { continue }

                let normalized = PathNormalization.nfc(relative)
                seen.insert(normalized)
                if let observation = observer.observe(fileAt: url, root: rootIdentity, at: Date()) {
                    pendingObservations[normalized] = observation
                }
                pending.append(DiscoveredPhoto(
                    relativePath: normalized,
                    fileExtension: ext,
                    byteSize: Int64(values.fileSize ?? 0),
                    modifiedAt: values.contentModificationDate ?? Date(timeIntervalSince1970: 0),
                    state: ImageDecoder.isReadable(url) ? .present : .unreadable
                ))
                let nextBatchSize = DiscoveryBatchSchedule.size(at: batchesWritten, first: batchSize, maximum: maximumBatchSize)
                if pending.count >= nextBatchSize { try flush() }
            }
            if Task.isCancelled { return .cancelled(found: found) }
            try flush()
        } catch {
            return .failed(.unexpected(description: String(describing: error)))
        }

        // Une découverte n'est « complète » que si : non annulée, sans erreur de lecture, volume non
        // contradictoire. L'heuristique du dossier suspect S'AJOUTE à ces contrôles, elle ne les remplace
        // pas. Sinon : aucune ligne retirée, aucun départ, aucun rapprochement (règle R6).
        if Task.isCancelled { return .cancelled(found: found) }
        if hadErrors {
            relocation = RelocationSummary(skipped: .unreadableFolders)
            return .completed(found: found, removed: 0)
        }
        if let stored = library.volumeUUID, let current = rootIdentity.volumeUUID, stored != current {
            relocation = RelocationSummary(skipped: .volumeChanged(current: current))
            return .completed(found: found, removed: 0)
        }
        let suspect = (seen.isEmpty && knownBefore > 0)
            || (knownBefore >= Self.suspectMinimumKnown && seen.count * 2 < knownBefore)
        if suspect, !bypassesSuspectFolderGuard {
            relocation = RelocationSummary(skipped: .suspectFolder(seen: seen.count, known: knownBefore))
            return .completed(found: found, removed: 0)
        }
        do {
            let result = try catalog.reconcileAfterCompleteDiscovery(
                libraryID: library.id, seen: seen, identityChanges: identityChanges
            )
            relocation = result.summary
            // Seulement après une découverte complète : pas d'annulation, d'erreur,
            // de volume contradictoire ni de dossier suspect (ces issues sont déjà sorties).
            try CapturePairRefresh.refresh(catalog: catalog, libraryID: library.id, root: root)
            return .completed(found: found, removed: result.removed)
        } catch {
            return .failed(.unexpected(description: String(describing: error)))
        }
    }

    private func markUnavailable(_ state: LibraryState, library: Bibliotheque) -> DiscoveryOutcome {
        do { try catalog.setState(state, forLibrary: library.id) } catch {
            return .failed(.unexpected(description: String(describing: error)))
        }
        return .unavailable(state)
    }

    /// Préfixes sous lesquels le parcours peut renvoyer les chemins
    /// (`/var` et `/private/var` désignent le même dossier).
    private static func prefixes(for root: URL) -> [String] {
        var result = [root.standardizedFileURL.path]
        let resolved = root.resolvingSymlinksInPath().standardizedFileURL.path
        if !result.contains(resolved) { result.append(resolved) }
        let real = PathNormalization.canonicalPath(of: root)
        if !result.contains(real) { result.append(real) }
        return result
    }

    private static func relativePath(of url: URL, prefixes: [String]) -> String? {
        let candidates = [url.path, url.standardizedFileURL.path, url.resolvingSymlinksInPath().path]
        for prefix in prefixes {
            for path in candidates where path.hasPrefix(prefix + "/") {
                return String(path.dropFirst(prefix.count + 1))
            }
        }
        return nil
    }
}
