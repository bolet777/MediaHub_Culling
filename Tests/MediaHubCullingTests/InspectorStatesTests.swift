import AppKit
@testable import MediaHubCulling
import XCTest

/// États de l'inspecteur disponibles avec les fixtures temporaires (aucune photothèque personnelle) : photo seule,
/// nom de 126 caractères, couple groupé, couple séparé, sélection multiple, échec d'écriture de note, sans sélection.
/// Pour chacun, à 340 pt et à 280 pt : les commandes attendues sont là, aucun repère ne dépasse la colonne, la largeur
/// du contenu ne varie pas. Les états qui demandent un vrai disque (volume absent, DNG réel, photothèque volumineuse)
/// ne sont pas simulables ici : voir les réserves de `verification.md`.
@MainActor
final class InspectorStatesTests: XCTestCase {
    private struct State {
        var name: String
        var expected: [String]
        var absent: [String] = []
        var prepare: (InspectorTestHost) async throws -> Void
    }

    private let base = [
        "inspector-header-title", "preview-box", "decision-group", "decision-choice-keep", "decision-choice-maybe",
        "decision-choice-reject", "decision-choice-clear", "decision-rating-star-1", "decision-rating-star-5",
        "note-compact-status", "inspector-row-keywords", "inspector-row-collections", "inspector-row-people",
        "inspector-row-technical", "inspector-footer", "decision-advance", "inspector-settings",
    ]

    private func states() -> [State] {
        [
            State(name: "photo seule", expected: base + ["preview-open-viewer", "preview-info-line", "note-options-menu"],
                  absent: ["couple-badge", "member-picker", "inspector-header-menu"]) { try await $0.select(["portrait.jpg"]) },
            State(name: "nom très long", expected: base) { try await $0.select([InspectorComparisonBench.longName]) },
            State(name: "couple groupé", expected: base + ["couple-badge", "couple-files", "member-picker", "inspector-header-menu"]) {
                try await $0.select(["IMG_2001.jpg"])
            },
            State(name: "sélection multiple", expected: base + ["inspector-header-subtitle", "inspector-add"],
                  absent: ["member-picker", "primary-photo-title"]) { try await $0.select(["portrait.jpg", "paysage.jpg", "IMG_2001.jpg"]) },
            State(name: "échec d'écriture", expected: base + ["note-options-menu"]) {
                try await $0.bench.makeWriteFailure(path: "conflit.jpg")
            },
        ]
    }

    func testEveryStateKeepsItsCommandsInsideTheColumnAtBothWidths() async throws {
        for width in [InspectorComparisonBench.panelWidth, InspectorComparisonBench.narrowWidth] {
            let host = try await InspectorTestHost.make(width: width, height: 1400)
            defer { host.close() }
            for state in states() {
                try await state.prepare(host)
                try await host.settle()
                for name in state.expected {
                    XCTAssertNotNil(host.marker(name), "\(state.name) à \(Int(width)) pt : \(name) manque")
                }
                for name in state.absent {
                    XCTAssertNil(host.marker(name), "\(state.name) à \(Int(width)) pt : \(name) ne doit pas exister")
                }
                // Aucun repère ne dépasse la colonne, ni à gauche ni à droite.
                var overflowing: [String] = []
                func walk(_ view: NSView) {
                    if let marker = view as? LayoutMarker.MarkerView {
                        let frame = InspectorComparisonBench.frame(marker)
                        if frame.width > 1, frame.minX < -0.5 || frame.maxX > width + 0.5 {
                            overflowing.append("\(marker.accessibilityIdentifier()) \(frame)")
                        }
                    }
                    view.subviews.forEach(walk)
                }
                walk(host.host)
                XCTAssertEqual(overflowing, [], "\(state.name) à \(Int(width)) pt : débordement")
                XCTAssertLessThanOrEqual(host.host.fittingSize.width, width + 0.5, "\(state.name) : la colonne ne s'élargit pas")
            }
        }
    }

    func testSeparatedCoupleAndEmptySelection() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["IMG_2001.jpg"])
        host.model.performHeaderAction(.showSeparately)
        try await host.select(["IMG_2001.dng"])
        XCTAssertEqual(host.label("couple-files"), "2 fichiers · séparés")
        XCTAssertNil(host.marker("member-picker"))
        XCTAssertNil(host.marker("couple-badge"))
        host.model.applySelection(.empty)
        try await host.settle()
        XCTAssertNil(host.marker("inspector-footer"), "E01 : colonne absente, sans espace réservé")
        XCTAssertNil(host.marker("decision-group"))
    }

    func testAnUnreadableFileIsSaidInWordsAndKeepsItsDecisionCommands() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["IMG_2001.jpg"])
        host.model.performHeaderAction(.showSeparately)
        try await host.select(["IMG_2001.dng"])
        try await InspectorComparisonBench.wait("aperçu du DNG illisible") {
            if case .failed = host.model.preview.phase { return true } else { return false }
        }
        let info = try XCTUnwrap(host.label("preview-info-line"))
        XCTAssertTrue(info.hasPrefix("DNG"), info)
        XCTAssertNotNil(host.marker("decision-choice-keep"), "la décision reste possible")
        XCTAssertNotNil(host.marker("decision-choice-reject"))
    }
}
