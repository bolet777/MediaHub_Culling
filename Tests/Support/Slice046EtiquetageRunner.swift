import Foundation

/// Point d’entrée partagé outillage étiquetage (exécutable + tests).
public enum Slice046EtiquetageRunner {
    public static func defaultPackageRoot() -> URL? {
        WeakMatchRealLibrarySession.semanticPackageRoot()
    }

    public static func defaultOutputDirectory() -> URL {
        WeakMatchRealLibrarySession.repoRoot()
            .appendingPathComponent(".build/slice046-etiquetage", isDirectory: true)
    }
    public struct Result: Sendable {
        public var pageURL: URL
        public var eligible: Int
        public var entriesInView: Int
    }

    public static func run(
        libraryRoot: URL,
        packageRoot: URL,
        queriesFile: URL?,
        outputDirectory: URL
    ) async throws -> Result {
        let snapshotBefore = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        let connection = try await WeakMatchRealLibrarySession.open(libraryRoot: libraryRoot)
        defer {
            if connection.ownsTransientCatalog, let work = connection.workRoot {
                try? FileManager.default.removeItem(at: work)
            }
        }
        let queries = try ContentWeakMatchMeasureSupport.loadQueries(from: queriesFile)
        let output = try await ContentWeakMatchMeasureSupport.rankQueries(
            queries: queries,
            connection: connection,
            packageRoot: packageRoot,
            labels: nil
        )
        guard output.analyzedEligible > 0 else {
            throw NSError(
                domain: "Slice046",
                code: 3,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "E=0 — la bibliothèque doit être dans le catalogue Culling avec index sémantique v2",
                ]
            )
        }
        let page = try Slice046EtiquetageBoard.generate(
            options: Slice046EtiquetageBoard.Options(
                libraryRoot: libraryRoot,
                outputDirectory: outputDirectory,
                queries: queries,
                rankings: output.topPathsByQuery
            )
        )
        let snapshotAfter = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        guard RealLibraryFolderSnapshot.digest(snapshotBefore) == RealLibraryFolderSnapshot.digest(snapshotAfter) else {
            throw NSError(domain: "Slice046", code: 9, userInfo: [NSLocalizedDescriptionKey: "empreinte bibliothèque modifiée"])
        }
        return Result(pageURL: page, eligible: output.analyzedEligible, entriesInView: output.totalEntries)
    }
}