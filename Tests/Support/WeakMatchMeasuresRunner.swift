import Darwin
import Foundation

/// Campagne opt-in mesures slice 046.
public enum WeakMatchMeasuresRunner {
    public struct Outcome: Sendable {
        public var logURL: URL
        public var draftMeasuresURL: URL
    }

    public static func run(
        libraryRoot: URL,
        packageRoot: URL,
        labelsPath: String?,
        queriesFile: URL?
    ) async throws -> Outcome {
        let snapshotBefore = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        let connection = try await WeakMatchRealLibrarySession.open(libraryRoot: libraryRoot)
        defer {
            if connection.ownsTransientCatalog, let work = connection.workRoot {
                try? FileManager.default.removeItem(at: work)
            }
        }

        let resolved = ContentWeakMatchMeasureSupport.resolveLabelsPath(explicit: labelsPath)
        let labels = ContentWeakMatchMeasureSupport.loadLabels(from: resolved.path)
        let queries: [String]
        if let queriesFile {
            queries = try ContentWeakMatchMeasureSupport.loadQueries(from: queriesFile)
        } else {
            let defaultFile = WeakMatchRealLibrarySession.repoRoot()
                .appendingPathComponent("specs/046-rien-ne-ressort/outils/requetes-defaut.txt")
            queries = try ContentWeakMatchMeasureSupport.loadQueries(from: defaultFile)
        }

        let ranking = try await ContentWeakMatchMeasureSupport.rankQueries(
            queries: queries,
            connection: connection,
            packageRoot: packageRoot,
            labels: labels
        )
        guard ranking.analyzedEligible > 0 else {
            throw NSError(
                domain: "Slice046", code: 4,
                userInfo: [NSLocalizedDescriptionKey: "E=0 — index v2 requis dans le catalogue Culling"]
            )
        }

        let repo = WeakMatchRealLibrarySession.repoRoot()
        let git = ContentWeakMatchMeasureSupport.gitRevision(repoRoot: repo)
        let logBody = ContentWeakMatchMeasureSupport.formatLog(
            output: ranking,
            libraryRoot: libraryRoot,
            packageRoot: packageRoot,
            labelsPath: resolved.path,
            gitRev: git
        )
        let logURL = WeakMatchRealLibrarySession.workspaceBuildDirectory()
            .appendingPathComponent("slice046-weak-match-measures.log")
        try FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try logBody.write(to: logURL, atomically: true, encoding: .utf8)

        let draftURL = repo.appendingPathComponent("specs/046-rien-ne-ressort/.build-measures-draft.md")
        let draft = ContentWeakMatchMeasureSupport.measuresMarkdownDraft(
            output: ranking,
            libraryRoot: libraryRoot,
            packageRoot: packageRoot,
            labelsPath: resolved.path,
            labelsProvisional: resolved.provisional,
            gitRev: git,
            machine: machineLabel(),
            dateISO: todayISO()
        )
        try draft.write(to: draftURL, atomically: true, encoding: .utf8)

        let snapshotAfter = try RealLibraryFolderSnapshot.capture(root: libraryRoot)
        guard RealLibraryFolderSnapshot.digest(snapshotBefore) == RealLibraryFolderSnapshot.digest(snapshotAfter) else {
            throw NSError(domain: "Slice046", code: 9, userInfo: [NSLocalizedDescriptionKey: "empreinte bibliothèque modifiée"])
        }

        return Outcome(logURL: logURL, draftMeasuresURL: draftURL)
    }

    private static func machineLabel() -> String {
        var name = utsname()
        uname(&name)
        let model = withUnsafePointer(to: &name.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        return "\(model) / \(ProcessInfo.processInfo.operatingSystemVersionString)"
    }

    private static func todayISO() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        return f.string(from: Date())
    }
}