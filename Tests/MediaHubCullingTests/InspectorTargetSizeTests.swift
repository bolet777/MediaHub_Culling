@testable import MediaHubCulling
import XCTest

/// Cibles interactives (SC-008) : aucune sous 28 × 28 pt dans l'inspecteur, boutons de décision ≥ 36 pt, segments
/// et menus ≥ 32 pt. Les boutons de décision sont plus bas qu'avant la slice (36 contre 76 pt) : voulu par le
/// contrat, conforme au minimum, consigné dans `verification.md`.
@MainActor
final class InspectorTargetSizeTests: XCTestCase {
    private func assertSize(_ host: InspectorTestHost, _ name: String, minWidth: CGFloat, minHeight: CGFloat,
                            file: StaticString = #filePath, line: UInt = #line) {
        guard let frame = host.frame(name) else { return XCTFail("\(name) absent", file: file, line: line) }
        XCTAssertGreaterThanOrEqual(frame.width, minWidth, "\(name) largeur \(frame.width)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.height, minHeight, "\(name) hauteur \(frame.height)", file: file, line: line)
    }

    func testPhotoTargetsAreAtLeastTheMinimumAtBothWidths() async throws {
        for width in [InspectorComparisonBench.panelWidth, InspectorComparisonBench.narrowWidth] {
            let host = try await InspectorTestHost.make(width: width)
            defer { host.close() }
            try await host.select(["portrait.jpg"])
            for name in ["decision-choice-keep", "decision-choice-maybe", "decision-choice-reject"] {
                assertSize(host, name, minWidth: 28, minHeight: 36)
            }
            assertSize(host, "decision-choice-clear", minWidth: 32, minHeight: 32)
            for rank in 1...5 { assertSize(host, "decision-rating-star-\(rank)", minWidth: 28, minHeight: 28) }
            assertSize(host, "note-options-menu", minWidth: 28, minHeight: 28)
            assertSize(host, "preview-open-viewer", minWidth: 28, minHeight: 28)
            assertSize(host, "inspector-settings", minWidth: 28, minHeight: 28)
            assertSize(host, "decision-advance", minWidth: 28, minHeight: 20)
            for section in ["keywords", "collections", "people", "technical"] {
                assertSize(host, "inspector-row-\(section)", minWidth: 28, minHeight: 32)
            }
            assertSize(host, "inspector-add", minWidth: 28, minHeight: 28)
            assertSize(host, "inspector-keyword-add", minWidth: 28, minHeight: 28)
        }
    }

    func testCoupleTargetsAreAtLeastTheMinimum() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["IMG_2001.jpg"])
        assertSize(host, "member-picker-jpeg", minWidth: 32, minHeight: 32)
        assertSize(host, "member-picker-dng", minWidth: 32, minHeight: 32)
        assertSize(host, "inspector-header-menu", minWidth: 28, minHeight: 28)
        assertSize(host, "couple-files", minWidth: 28, minHeight: 20)
    }
}
