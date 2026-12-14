import CullingTestSupport
import Foundation
import XCTest

/// Cliquet slice 052 — zéro littéral structurel (UI) ou libellé FR hors exemptions nommées.
final class LocalizationLiteralCeilingTests: XCTestCase {
    func testExemptionEntriesReferenceExistingFiles() throws {
        let repo = repositoryRoot()
        let config = try LocalizationLiteralConfig.load(from: repo)
        for exemption in config.exemptions {
            for file in exemption.files {
                let path = repo.appendingPathComponent(file).path
                XCTAssertTrue(FileManager.default.fileExists(atPath: path), "\(exemption.id) : \(file) introuvable")
            }
        }
    }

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
            if ceiling != 0 {
                failures.append("\(file): plafond \(ceiling) ≠ 0 (cliquet absolu)")
            }
            if count > 0 {
                failures.append("\(file): \(count) littéral(s) UI/FR (attendu 0 hors exemption)")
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