import CullingCore
import Foundation

/// Catalogue de test dans un dossier temporaire, séparé de tout catalogue réel.
public final class TestCatalog {
    public let directory: URL
    public private(set) var catalog: Catalog

    public init() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("culling-catalog-\(UUID().uuidString)", isDirectory: true)
        catalog = try Catalog(directory: directory)
    }

    /// Ferme et rouvre la base, comme le ferait un relancement.
    public func reopen() throws -> Catalog {
        catalog = try Catalog(directory: directory)
        return catalog
    }

    public func remove() {
        try? FileManager.default.removeItem(at: directory)
    }
}
