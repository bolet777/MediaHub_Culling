import Foundation

/// Chemins du fichier d'index sémantique (slice 041, `adaptations.md`).
public enum SemanticIndexPaths {
    public static let subdirectoryName = "SemanticIndex"
    public static let filePrefix = "semantic-"
    public static let fileSuffix = ".sqlite"

    /// `Application Support/MediaHubCulling/SemanticIndex/`.
    public static func indexDirectory(beneath catalogDirectory: URL) -> URL {
        catalogDirectory.appendingPathComponent(subdirectoryName, isDirectory: true)
    }

    /// `semantic-<instance-uuid-minuscule>.sqlite`.
    public static func databaseURL(
        catalogInstanceID: UUID, in catalogDirectory: URL
    ) -> URL {
        let name = filePrefix + catalogInstanceID.uuidString.lowercased() + fileSuffix
        return indexDirectory(beneath: catalogDirectory).appendingPathComponent(name)
    }

    /// Clé stable pour coordination / compteurs (résout les symlinks des ancêtres existants).
    public static func coordinationPathKey(for databaseURL: URL) -> String {
        resolvedFilesystemPathKey(for: databaseURL)
    }

    static func resolvedFilesystemPathKey(for url: URL) -> String {
        let fileURL = url.isFileURL ? url : URL(fileURLWithPath: url.path)
        let filename = fileURL.lastPathComponent
        var directory = fileURL.deletingLastPathComponent()
        var missingSuffix: [String] = []
        while !FileManager.default.fileExists(atPath: directory.path) {
            missingSuffix.insert(directory.lastPathComponent, at: 0)
            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path { break }
            directory = parent
        }
        let resolvedDirectory: String
        if FileManager.default.fileExists(atPath: directory.path) {
            resolvedDirectory = directory.resolvingSymlinksInPath().path
        } else {
            resolvedDirectory = directory.standardizedFileURL.path
        }
        var keyPath = resolvedDirectory as NSString
        for component in missingSuffix {
            keyPath = keyPath.appendingPathComponent(component) as NSString
        }
        return keyPath.appendingPathComponent(filename)
    }
}