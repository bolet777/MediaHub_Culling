import CullingTestSupport
import XCTest

/// Fabrique, à la demande seulement, le dossier `Scripts/demo-library.sh --performance`.
///
///     CULLING_EXPORT_PERFORMANCE=/tmp/culling-demo-performance CULLING_PERFORMANCE_COUNT=500 \
///         swift test --filter PerformanceFixtureExportTests
final class PerformanceFixtureExportTests: XCTestCase {
    func testExportPerformanceFixturesWhenAskedTo() throws {
        guard let path = ProcessInfo.processInfo.environment["CULLING_EXPORT_PERFORMANCE"], !path.isEmpty else {
            throw XCTSkip("CULLING_EXPORT_PERFORMANCE n'est pas défini : rien n'est écrit.")
        }
        let count = ProcessInfo.processInfo.environment["CULLING_PERFORMANCE_COUNT"].flatMap { Int($0) } ?? PerformanceDemo.defaultCount
        let library = try TemporaryLibrary(emptyFolder: URL(fileURLWithPath: path, isDirectory: true))
        let written = try PerformanceDemo.populate(library, count: count)
        try KeywordFixtures.writeDemoMarker(in: library)
        print("Fixtures écrites dans \(library.root.path) (\(written) photos)")
    }
}
