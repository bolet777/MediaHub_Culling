import Foundation

/// Audit local des entitlements (fichier projet ou bundle) — pas de surveillance runtime réseau.
public enum SemanticEntitlementAudit {
    public static let repositoryRelativePath = "Config/MediaHubCulling.entitlements"

    public static func repositoryEntitlementsURL(near sourceFile: URL) -> URL? {
        var directory = sourceFile.deletingLastPathComponent()
        for _ in 0..<8 {
            let candidate = directory.appendingPathComponent(repositoryRelativePath)
            if FileManager.default.isReadableFile(atPath: candidate.path) {
                return candidate
            }
            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path { break }
            directory = parent
        }
        return nil
    }

    public static func text(of url: URL) -> String? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func declaresClientNetwork(_ entitlementsText: String) -> Bool {
        entitlementsText.contains("com.apple.security.network.client")
    }

    public static func declaresAppSandbox(_ entitlementsText: String) -> Bool {
        entitlementsText.contains("com.apple.security.app-sandbox")
    }
}