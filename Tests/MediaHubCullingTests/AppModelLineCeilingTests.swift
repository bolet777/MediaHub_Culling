import Foundation
import XCTest

/// Cliquet de fin du chantier des types (2026-12-19) : `AppModel.swift` est le coordinateur central, exception écrite
/// à la règle des 500 lignes (`docs/07-chantier-types.md` §6). Le plafond ne fait que baisser : on le descend quand
/// une extraction retire des lignes, on ne le monte jamais.
final class AppModelLineCeilingTests: XCTestCase {
    /// 3 978 : la slice 096 retire le menu maison de Trier et Affichage (les menus natifs se ferment seuls).
    private static let ceiling = 3_978

    func testAppModelStaysUnderItsCeiling() throws {
        let file = repositoryRoot().appendingPathComponent("Sources/MediaHubCulling/AppModel.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        var lines = text.components(separatedBy: "\n").count
        if text.hasSuffix("\n") { lines -= 1 }
        XCTAssertLessThanOrEqual(
            lines, Self.ceiling,
            "AppModel.swift : \(lines) lignes, plafond \(Self.ceiling) — mets le nouveau code dans un sous-modèle"
        )
    }

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
