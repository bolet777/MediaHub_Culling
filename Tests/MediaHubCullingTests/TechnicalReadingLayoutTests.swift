import AppKit
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Fenêtre minimale 1 020 × 640. La colonne d'aperçu reste à 340 pt : le panneau
/// dispose de 280 pt une fois les marges retirées. Le bouton suit la sélection entière.
@MainActor
final class TechnicalReadingLayoutTests: XCTestCase {
    private var host: SelectionTestHost!
    private var window: NSWindow!
    private var view: NSHostingView<AnyView>!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        view = nil
        host.close()
        host = nil
    }

    func testThePanelStaysNarrowAndTheButtonFollowsTheSelection() async throws {
        try host.select(["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"])
        settle()
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200)
        XCTAssertEqual(host.model.technicalReadingAction(), .read)
        assertTheLongestLabelsFitTheColumn()

        host.model.requestTechnicalReading()
        let selected = try ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"].map { try host.id($0) }
        await host.waitUntil {
            selected.allSatisfy { self.host.model.technicalReadings[$0]?.state == .ready }
                && self.host.model.technicalJob?.phase != .running
        }
        settle()
        XCTAssertEqual(host.model.technicalReadingAction(), .reread)
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200, "la formule repliée n'élargit pas la fenêtre")

        try host.select(["vrac/e.jpg"])
        XCTAssertEqual(host.model.technicalReadingAction(), .read)
        try host.select(["2024/03/c.jpg", "vrac/e.jpg"])
        XCTAssertEqual(host.model.technicalReadingAction(), .reread)
        try host.select(["vrac/e.jpg", "2024/03/c.jpg"])
        XCTAssertEqual(host.model.technicalReadingAction(), .reread, "le bouton ne dépend pas de la photo principale")
        try host.select(["2024/03/c.jpg"])
        XCTAssertEqual(host.model.technicalReadingAction(), .reread)

        let libraryID = try XCTUnwrap(host.model.selectedLibraryID)
        host.model.technicalJob = TechnicalJobStatus(
            jobID: "layout", libraryID: libraryID, assetIDs: selected, done: 1, phase: .running
        )
        XCTAssertEqual(host.model.technicalReadingAction(), .running)
        XCTAssertFalse(host.model.technicalReadingAction().isEnabled)
        settle()
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200)
    }

    func testLongChipsFitThePanelComparisonAndViewer() async throws {
        try host.select(["2024/03/a.jpg"])
        host.model.requestTechnicalReading()
        let id = try host.id("2024/03/a.jpg")
        await host.waitUntil {
            self.host.model.technicalReadings[id]?.state == .ready
                && self.host.model.technicalJob?.phase != .running
        }
        settle()
        let photo = try host.photo("2024/03/a.jpg")
        let shown = host.model.technicalPresentation(for: photo)
        XCTAssertEqual(shown.rows.count, 4)
        for value in shown.rows.map(\.value) {
            XCTAssertFalse(value.contains("%"), value)
            XCTAssertNil(value.first { $0.isNumber }, value)
        }
        XCTAssertNil(shown.summary.first { $0.isNumber })
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200)
        assertTheLongestLabelsFitTheColumn()

        host.model.markOrCompare()
        try host.select(["2024/03/b.jpg"])
        host.model.markOrCompare()
        settle()
        XCTAssertTrue(host.model.isComparing)
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200, "la comparaison n'élargit pas la fenêtre")

        host.model.closeComparison()
        try host.select(["2024/03/a.jpg"])
        host.model.openViewer()
        settle()
        XCTAssertTrue(host.model.isViewerOpen)
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200, "la vue agrandie n'élargit pas la fenêtre")
        XCTAssertNil(host.model.technicalPresentation(for: photo).summary.first { $0.isNumber })
    }

    /// 340 pt de colonne, 20 pt de marge d'aperçu, 10 pt de marge de carte.
    /// Le badge ajoute 12 pt de marge horizontale.
    private func assertTheLongestLabelsFitTheColumn() {
        let content = 340.0 - 40 - 20
        let button = textWidth(TechnicalCopy.rereadAction, size: 12, weight: .medium) + 24
        let running = textWidth(TechnicalCopy.runningAction, size: 12, weight: .medium) + 24
        XCTAssertLessThanOrEqual(button, content, "« Recalculer les indicateurs » tient dans la colonne")
        XCTAssertLessThanOrEqual(running, content)
        let pairs = [
            (TechnicalChipRules.luminanceChipLabel, "Plutôt sombre"),
            (TechnicalCopy.shadowLabel, "Modérés"),
            (TechnicalCopy.shadowLabel, "Nombreux"),
            (TechnicalCopy.sharpnessLabel, "Non évaluée"),
        ]
        for (label, badge) in pairs {
            let row = 16 + 8 + textWidth(label, size: 12, weight: .regular)
                + 8 + textWidth(badge, size: 12, weight: .semibold) + 12
            XCTAssertLessThanOrEqual(row, content, "\(label) et \(badge) tiennent dans la colonne")
        }
    }

    private func textWidth(_ text: String, size: CGFloat, weight: NSFont.Weight) -> CGFloat {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        return (text as NSString).size(withAttributes: [.font: font]).width
    }

    private func settle() {
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        view.layoutSubtreeIfNeeded()
    }
}
