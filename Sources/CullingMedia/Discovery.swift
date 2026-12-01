import CullingCore
import Foundation

public enum DiscoveryOutcome: Equatable, Sendable {
    /// Parcours complet. `removed` : photos connues dont le fichier a disparu.
    case completed(found: Int, removed: Int)
    /// Arrêtée : les lignes déjà écrites restent, rien n'est supprimé.
    case cancelled(found: Int)
    /// Le dossier n'est pas lisible : l'état de la bibliothèque a été mis à jour.
    case unavailable(LibraryState)
    case failed(String)
}

/// Découverte annulable, par lots, des photos d'une bibliothèque `online`
/// (`contracts/parcours-bibliotheque.md`). Lecture seule : rien n'est écrit
/// dans le dossier de photos.
public struct LibraryDiscovery: Sendable {
    public let catalog: Catalog
    public let batchSize: Int

    public init(catalog: Catalog, batchSize: Int = 20) {
        self.catalog = catalog
        self.batchSize = max(1, batchSize)
    }

    /// À appeler dans une tâche hors de l'acteur principal. L'annulation de la
    /// tâche arrête le parcours à la prochaine photo.
    public func run(
        library: Bibliotheque,
        root: URL,
        progress: @Sendable (Int) -> Void
    ) async -> DiscoveryOutcome {
        scan(library: library, root: root, progress: progress)
    }

    private func scan(
        library: Bibliotheque, root: URL, progress: @Sendable (Int) -> Void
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

        func flush() throws {
            guard !pending.isEmpty else { return }
            try catalog.upsertPhotos(pending, inLibrary: library.id)
            found += pending.count
            pending.removeAll(keepingCapacity: true)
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
                pending.append(DiscoveredPhoto(
                    relativePath: normalized,
                    fileExtension: ext,
                    byteSize: Int64(values.fileSize ?? 0),
                    modifiedAt: values.contentModificationDate ?? Date(timeIntervalSince1970: 0),
                    state: ImageDecoder.isReadable(url) ? .present : .unreadable
                ))
                if pending.count >= batchSize { try flush() }
            }
            if Task.isCancelled { return .cancelled(found: found) }
            try flush()
        } catch {
            return .failed(String(describing: error))
        }

        // Complet et sans erreur de lecture : les photos non revues ont disparu.
        // Si un sous-dossier n'a pas pu être lu, on ne supprime rien.
        var removed = 0
        if !hadErrors {
            do { removed = try catalog.removePhotos(inLibrary: library.id, notIn: seen) } catch {
                return .failed(String(describing: error))
            }
        }
        return .completed(found: found, removed: removed)
    }

    private func markUnavailable(_ state: LibraryState, library: Bibliotheque) -> DiscoveryOutcome {
        do { try catalog.setState(state, forLibrary: library.id) } catch {
            return .failed(String(describing: error))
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
