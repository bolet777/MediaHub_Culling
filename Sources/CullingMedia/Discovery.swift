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

/// Résultat complet d'une découverte (slice 008) : l'issue et ce qui est advenu des départs.
public struct DiscoveryReport: Sendable {
    public var outcome: DiscoveryOutcome
    public var relocation: RelocationSummary
}

/// Ce que la découverte revérifie dans un fichier **inchangé** (slice 084 : même extension, taille et date que
/// `src_asset`). Un fichier nouveau ou modifié est toujours ouvert.
public enum DiscoveryRecheck: Sendable, Equatable {
    /// Ouverture (et « Réessayer ») : un fichier inchangé garde son état enregistré, illisible compris.
    case changedFiles
    /// « Actualiser » (⌘R) : chaque fichier est rouvert, et tous les couples sont recalculés.
    case everyFile
}

/// Ouverture d'une image pour savoir si elle est lisible ; injectable pour les tests.
public protocol ImageReadabilityChecking: Sendable {
    func isReadable(_ url: URL) -> Bool
}

public struct ImageIOReadability: ImageReadabilityChecking {
    public init() {}
    public func isReadable(_ url: URL) -> Bool { ImageDecoder.isReadable(url) }
}

/// Découverte annulable, par lots, des photos d'une bibliothèque `online`
/// (`contracts/parcours-bibliotheque.md`). Lecture seule : rien n'est écrit
/// dans le dossier de photos. Un `.xmp` n'est pas une photo et n'est pas relevé (slice 074).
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
    /// Slice 084 : ce qui est revérifié dans un fichier inchangé.
    public let recheck: DiscoveryRecheck
    public let readability: any ImageReadabilityChecking

    public init(
        catalog: Catalog, batchSize: Int = 20,
        observer: any FileObserving = SystemFileObserver(),
        bypassesSuspectFolderGuard: Bool = false,
        maximumBatchSize: Int = LibraryDiscovery.defaultMaximumBatchSize,
        backupDirectory: URL? = nil,
        recheck: DiscoveryRecheck = .changedFiles,
        readability: any ImageReadabilityChecking = ImageIOReadability()
    ) {
        self.catalog = catalog
        self.batchSize = max(1, batchSize)
        self.maximumBatchSize = max(self.batchSize, maximumBatchSize)
        self.observer = observer
        self.bypassesSuspectFolderGuard = bypassesSuspectFolderGuard
        self.backupDirectory = backupDirectory
        self.recheck = recheck
        self.readability = readability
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

    /// Comme `run`, et rend aussi ce que la découverte a fait des départs
    /// (rapprochements, photos mises à part, découverte non destructive et pourquoi).
    public func runReporting(
        library: Bibliotheque,
        root: URL,
        progress: @Sendable (Int) -> Void
    ) async -> DiscoveryReport {
        await BackgroundWorkAdmission.shared.discoveryBegan()
        let report = await FileActivitySerializer.shared.run {
            let result = self.scan(library: library, root: root, progress: progress)
            return DiscoveryReport(outcome: result.outcome, relocation: result.relocation)
        }
        await BackgroundWorkAdmission.shared.discoveryEnded()
        return report
    }

    private func scan(
        library: Bibliotheque, root: URL, progress: @Sendable (Int) -> Void
    ) -> (outcome: DiscoveryOutcome, relocation: RelocationSummary) {
        var relocation = RelocationSummary.none
        let outcome = scanPhotos(library: library, root: root, progress: progress, relocation: &relocation)
        return (outcome, relocation)
    }

    private func scanPhotos(
        library: Bibliotheque, root: URL, progress: @Sendable (Int) -> Void,
        relocation: inout RelocationSummary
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
        /// Photos enregistrées : écrites dans un lot validé, ou inchangées (déjà en base, rien à écrire).
        var found = 0
        var lastReported = 0
        var batchesWritten = 0

        // Slice 084 : ce que le catalogue sait déjà, lu une fois. Une lecture impossible revient à tout réécrire.
        let baseline = try? catalog.discoveryBaseline(inLibrary: library.id)
        let known = baseline ?? [:]
        var stable = Set<Int64>()
        var wroteAny = false
        let pairsPending = (try? catalog.capturePairsPending(inLibrary: library.id)) ?? true
        // Bibliothèque revenue en ligne : ses états « present » sont provisoires, chaque fichier est rouvert.
        let revalidate = recheck == .everyFile || ((try? catalog.statesToRevalidate(inLibrary: library.id)) ?? true)

        // Slice 008 : identité de la racine relevée à CHAQUE découverte ; photos connues avant le parcours
        // (les lots du parcours en ajoutent), pour l'heuristique du dossier suspect.
        let rootIdentity = observer.rootIdentity(of: root)
        let knownBefore = baseline?.count ?? (try? catalog.photoCount(inLibrary: library.id)) ?? 0
        var pendingObservations: [String: Observation] = [:]
        var identityChanges: [IdentityChange] = []

        func flush() throws {
            guard !pending.isEmpty else { return }
            // Le lot marque aussi, dans sa transaction, les couples à recalculer (slice 084) : si la découverte
            // s'arrête ensuite, la suivante les recalcule tous.
            wroteAny = true
            identityChanges += try catalog.upsertPhotos(
                pending, inLibrary: library.id, observations: pendingObservations
            )
            found += pending.count
            batchesWritten += 1
            pending.removeAll(keepingCapacity: true)
            pendingObservations.removeAll(keepingCapacity: true)
            lastReported = found
            progress(found)
        }

        do {
            while let next = enumerator.nextObject() {
                if Task.isCancelled { return .cancelled(found: found) }
                guard let url = next as? URL,
                      let values = try? url.resourceValues(forKeys: Set(keys)),
                      values.isRegularFile == true else { continue }
                let ext = url.pathExtension.lowercased()
                guard SupportedFormats.isSupported(extension: ext),
                      let relative = Self.relativePath(of: url, prefixes: prefixes) else { continue }

                let normalized = PathNormalization.nfc(relative)
                seen.insert(normalized)
                let observation = observer.observe(fileAt: url, root: rootIdentity, at: Date())
                let byteSize = Int64(values.fileSize ?? 0)
                let modifiedAt = values.contentModificationDate ?? Date(timeIntervalSince1970: 0)
                let knownFile = known[normalized]
                let state: PhotoState
                if !revalidate, let knownFile,
                   keepsKnownState(knownFile, extension: ext, byteSize: byteSize, modifiedAt: modifiedAt) {
                    state = knownFile.state
                } else {
                    state = readability.isReadable(url) ? .present : .unreadable
                }
                let photo = DiscoveredPhoto(
                    relativePath: normalized, fileExtension: ext, byteSize: byteSize, modifiedAt: modifiedAt, state: state
                )
                if let knownFile, knownFile.needsNoWrite(photo, observation: observation) {
                    // Slice 084 : déjà en base à l'identique ; rien n'est écrit, aucune observation n'est réveillée.
                    stable.insert(knownFile.id)
                    found += 1
                    if found - lastReported >= maximumBatchSize {
                        lastReported = found
                        progress(found)
                    }
                    continue
                }
                if let observation { pendingObservations[normalized] = observation }
                pending.append(photo)
                let nextBatchSize = DiscoveryBatchSchedule.size(at: batchesWritten, first: batchSize, maximum: maximumBatchSize)
                if pending.count >= nextBatchSize { try flush() }
            }
            if Task.isCancelled { return .cancelled(found: found) }
            try flush()
            if found != lastReported { progress(found) }
            // Parcours allé au bout : chaque fichier vu a été rouvert. Un sous-dossier illisible garde le marqueur.
            if revalidate, !hadErrors { try catalog.clearStatesToRevalidate(inLibrary: library.id) }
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
            // Slice 084 : rien d'ajouté, de modifié ni de retiré, couples à jour : rien à recalculer.
            let unchanged = baseline != nil && !wroteAny && seen.count == known.count && result.removed == 0
            if recheck == .everyFile || pairsPending || baseline == nil {
                try CapturePairRefresh.refresh(catalog: catalog, libraryID: library.id, root: root)
            } else if !unchanged {
                try CapturePairRefresh.refresh(catalog: catalog, libraryID: library.id, root: root, stable: stable)
            }
            if pairsPending || wroteAny { try catalog.clearCapturePairsPending(inLibrary: library.id) }
            return .completed(found: found, removed: result.removed)
        } catch {
            return .failed(.unexpected(description: String(describing: error)))
        }
    }

    /// Slice 084 : un fichier inchangé garde son état enregistré (`present` ou `unreadable`), sauf avec ⌘R.
    private func keepsKnownState(
        _ known: KnownPhotoFile, extension ext: String, byteSize: Int64, modifiedAt: Date
    ) -> Bool {
        guard known.describesSameFile(extension: ext, byteSize: byteSize, modifiedAt: modifiedAt) else { return false }
        return known.state == .present || known.state == .unreadable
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
