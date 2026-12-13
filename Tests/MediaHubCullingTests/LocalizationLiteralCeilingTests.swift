import CullingTestSupport
import Foundation
import XCTest

/// Cliquet slice 050 — aucun littéral visible au-delà du plafond versionné par fichier.
final class LocalizationLiteralCeilingTests: XCTestCase {
    func testVisibleLiteralCountsRespectCeilings() throws {
        let repo = repositoryRoot()
        let config = try LocalizationLiteralConfig.load(from: repo)
        let exempt = config.exemptFiles()
        let measured = try LocalizationLiteralScanner.scanRoots(
            [
                repo.appendingPathComponent("Sources/MediaHubCulling"),
                repo.appendingPathComponent("Sources/CullingMedia"),
                repo.appendingPathComponent("Sources/CullingCore"),
            ],
            repoRoot: repo,
            exemptFiles: exempt
        )
        let ceilings = config.ceilings

        var failures: [String] = []
        for (file, ceiling) in ceilings.sorted(by: { $0.key < $1.key }) {
            let count = measured[file] ?? 0
            if count > ceiling {
                failures.append("\(file): \(count) > plafond \(ceiling)")
            } else if count < ceiling {
                failures.append("\(file): \(count) < plafond \(ceiling) (abaisser le plafond)")
            }
        }
        for (file, count) in measured where ceilings[file] == nil {
            failures.append("\(file): \(count) littéraux sans plafond (ajouter à localization-literal-ceiling.json)")
        }
        XCTAssertTrue(failures.isEmpty, failures.joined(separator: "\n"))
    }

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}