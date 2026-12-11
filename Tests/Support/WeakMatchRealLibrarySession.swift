import CullingCore
import CullingMedia
import Foundation

/// Ouvre le catalogue qui porte l’index sémantique v2 pour une bibliothèque (lecture seule sur les photos).
public enum WeakMatchRealLibrarySession {
    struct Connection: Sendable {
        var catalog: Catalog
        var library: Bibliotheque
        var libraryRoot: URL
        /// Catalogue temporaire sous `workRoot` à supprimer après usage.
        var ownsTransientCatalog: Bool
        var workRoot: URL?
    }

    enum OpenError: Error, CustomStringConvertible {
        case libraryNotRegistered(canonicalPath: String)
        case catalogUnreadable(String)

        var description: String {
            switch self {
            case let .libraryNotRegistered(path):
                return "bibliothèque absente du catalogue Culling (\(path)) — ouvrir la bibliothèque dans l’app ou définir MEDIAHUB_CULLING_CATALOG_DIRECTORY"
            case let .catalogUnreadable(msg):
                return "catalogue illisible : \(msg)"
            }
        }
    }

  public static func repoRoot(fromFile: URL = URL(fileURLWithPath: #filePath)) -> URL {
        var dir = fromFile.deletingLastPathComponent()
        while dir.path != "/" {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("Package.swift").path) {
                return dir
            }
            dir = dir.deletingLastPathComponent()
        }
        return fromFile.deletingLastPathComponent()
    }

    public static func semanticPackageRoot() -> URL? {
        if let fromEnv = SemanticModelBundleLocator.bundleRootFromEnvironment() {
            return fromEnv
        }
        let vendor = repoRoot()
            .appendingPathComponent(".vendor/semantic-msiglip-paquet-v2", isDirectory: true)
        let manifest = vendor.appendingPathComponent(SemanticTextBundle.manifestFileName)
        guard FileManager.default.isReadableFile(atPath: manifest.path) else { return nil }
        return vendor
    }

    static func workspaceBuildDirectory(fromFile: URL = URL(fileURLWithPath: #filePath)) -> URL {
        repoRoot(fromFile: fromFile).appendingPathComponent(".build", isDirectory: true)
    }

    /// Tente le catalogue persistant (`MEDIAHUB_CULLING_CATALOG_DIRECTORY` ou Application Support), sinon catalogue éphémère + découverte.
    /// Indexe v2 dans le catalogue éphémère si aucun vecteur n’est encore servi (photos en lecture seule).
    static func ensureV2IndexIfNeeded(connection: Connection, packageRoot: URL) async throws {
        guard connection.ownsTransientCatalog else { return }
        if ProcessInfo.processInfo.environment["MEDIAHUB_SLICE046_SKIP_AUTO_INDEX"] == "1" { return }
        let bundle = try SemanticModelBundle.loadProductionImageWeights(from: packageRoot)
        let space = bundle.vectorSpace
        let catalog = connection.catalog
        let library = connection.library
        let libraryRoot = connection.libraryRoot
        let photos = try catalog.photos(inLibrary: library.id).filter {
            SemanticImageEncodingFormats.admits(extension: $0.fileExtension)
        }
        guard !photos.isEmpty else { return }
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? index.shutDown() }
        let token = try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: space.id)
        if token.validCount > 0 { return }

        let makeEncoder: @Sendable () throws -> any SemanticImageEncoding = {
            try CoreMLSemanticImageEncoder(bundle: bundle)
        }
        var indexer = SemanticIndexer()
        indexer.testingRetryPolicy = SemanticIndexingRetryPolicy(maxAttempts: 1, minBackoffSeconds: 0)
        await SemanticHeavyEncodingLimiter.shared.testing_reset()
        _ = await indexer.run(
            catalog: catalog,
            library: library,
            libraryRoot: libraryRoot,
            vectorSpace: space,
            encoder: try makeEncoder(),
            assetIDs: photos.map(\.id),
            progress: { _, _ in },
            makeSupplementalEncoder: makeEncoder
        )
    }

    static func open(libraryRoot: URL) async throws -> Connection {
        let canonical = PathNormalization.canonicalPath(of: libraryRoot)
        if let persistent = try openPersistentCatalog(libraryRoot: libraryRoot, canonical: canonical) {
            return persistent
        }
        let workRoot = try makeWorkRoot()
        let catalogDir = workRoot.appendingPathComponent("catalog", isDirectory: true)
        let catalog = try Catalog(directory: catalogDir)
        let library = try LibraryAccess(catalog: catalog).add(folder: libraryRoot)
        _ = await LibraryDiscovery(catalog: catalog, batchSize: 500).run(library: library, root: libraryRoot) { _ in }
        return Connection(
            catalog: catalog,
            library: library,
            libraryRoot: libraryRoot,
            ownsTransientCatalog: true,
            workRoot: workRoot
        )
    }

    private static func openPersistentCatalog(libraryRoot: URL, canonical: String) throws -> Connection? {
        let candidates = catalogDirectoryCandidates()
        for dir in candidates {
            guard FileManager.default.isReadableFile(atPath: dir.path) else { continue }
            do {
                let catalog = try Catalog(directory: dir)
                if let library = try findLibrary(in: catalog, canonicalPath: canonical) {
                    return Connection(
                        catalog: catalog,
                        library: library,
                        libraryRoot: libraryRoot,
                        ownsTransientCatalog: false,
                        workRoot: nil
                    )
                }
            } catch {
                continue
            }
        }
        return nil
    }

    private static func catalogDirectoryCandidates() -> [URL] {
        var list: [URL] = []
        if let raw = ProcessInfo.processInfo.environment["MEDIAHUB_CULLING_CATALOG_DIRECTORY"], !raw.isEmpty {
            list.append(URL(fileURLWithPath: raw, isDirectory: true))
        }
        if let support = try? Catalog.defaultDirectory() {
            list.append(support)
        }
        return list
    }

    private static func findLibrary(in catalog: Catalog, canonicalPath: String) throws -> Bibliotheque? {
        let target = PathNormalization.nfc(canonicalPath)
        return try catalog.libraries().first { PathNormalization.nfc($0.lastPath) == target }
    }

    private static func makeWorkRoot() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("slice046-weak-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

}