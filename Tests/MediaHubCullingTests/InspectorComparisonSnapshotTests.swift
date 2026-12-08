import AppKit
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Mesures et captures « avant / après » de la slice 040, sur les mêmes scènes. Hors écran : ce ne sont ni des
/// essais réels, ni une preuve de lisibilité dans une vraie fenêtre.
///
/// - `CULLING_INSPECTOR_MEASURE=<fichier>` : écrit les hauteurs idéales et les tailles de cibles.
/// - `CULLING_INSPECTOR_SNAPSHOT=<dossier>` : écrit les PNG des scènes (photo seule, couple, sélection multiple,
///   conflit, panneau étroit).
///
/// Sans variable, les deux tests sont ignorés.
@MainActor
final class InspectorComparisonSnapshotTests: XCTestCase {
    private struct Scene {
        var name: String
        var width: CGFloat
        var prepare: (InspectorComparisonBench) async throws -> Void
    }

    private func scenes() -> [Scene] {
        let wide = InspectorComparisonBench.panelWidth
        let narrow = InspectorComparisonBench.narrowWidth
        return [
            Scene(name: "photo-seule", width: wide) { try await $0.select(["portrait.jpg"]) },
            Scene(name: "photo-seule-paysage", width: wide) { try await $0.select(["paysage.jpg"]) },
            Scene(name: "couple", width: wide) { try await $0.select(["IMG_2001.jpg"]) },
            Scene(name: "selection-multiple", width: wide) {
                try await $0.select(["portrait.jpg", "paysage.jpg", "IMG_2001.jpg"])
            },
            Scene(name: "conflit", width: wide) { try await $0.makeNoteConflict(path: "conflit.jpg") },
            Scene(name: "etroit-photo-seule", width: narrow) { try await $0.select([InspectorComparisonBench.longName]) },
            Scene(name: "etroit-couple", width: narrow) { try await $0.select(["IMG_2001.jpg"]) },
        ]
    }

    func testMeasureHeightsAndTargets() async throws {
        guard let output = ProcessInfo.processInfo.environment["CULLING_INSPECTOR_MEASURE"] else {
            throw XCTSkip("CULLING_INSPECTOR_MEASURE n'est pas défini : aucune mesure.")
        }
        let bench = try await InspectorComparisonBench.make()
        defer { bench.close() }
        var lines: [String] = []
        for scene in scenes() {
            try await scene.prepare(bench)
            let natural = try await bench.naturalHeight(width: scene.width)
            let (window, view) = try await bench.mount(width: scene.width, height: ceil(natural) + 4)
            _ = window
            let ink = InspectorComparisonBench.inkBottom(of: view)
            lines.append("hauteur \(scene.name) largeur \(Int(scene.width)) : idéale \(String(format: "%.1f", natural)) pt, dernier pixel \(String(format: "%.1f", ink)) pt (fenêtre \(Int(ceil(natural) + 4)) pt)")
        }

        // Cibles interactives de la photo seule : taille de chaque marqueur présent.
        try await bench.select(["portrait.jpg"])
        let natural = try await bench.naturalHeight(width: InspectorComparisonBench.panelWidth)
        let (_, view) = try await bench.mount(width: InspectorComparisonBench.panelWidth, height: ceil(natural) + 4)
        let ids = [
            "decision-choice-keep", "decision-choice-maybe", "decision-choice-reject", "decision-choice-clear",
            "decision-rating-star-1", "decision-rating-star-5", "note-options-menu", "note-info-button",
            "decision-advance", "technical-reading-automatic",
            "inspector-row-technical", "inspector-row-keywords", "inspector-row-collections", "inspector-row-people",
            "inspector-add", "inspector-keyword-add",
        ]
        for name in ids {
            let frames = InspectorComparisonBench.markers(name, in: view).map(InspectorComparisonBench.frame)
            let text = frames.map { "\(Int($0.width.rounded())) × \(Int($0.height.rounded()))" }.joined(separator: " ; ")
            lines.append("cible \(name) : \(text.isEmpty ? "absente" : text)")
        }
        let report = lines.joined(separator: "\n") + "\n"
        try report.write(toFile: output, atomically: true, encoding: .utf8)
        print(report)
    }

    func testWriteComparisonCaptures() async throws {
        guard let output = ProcessInfo.processInfo.environment["CULLING_INSPECTOR_SNAPSHOT"] else {
            throw XCTSkip("CULLING_INSPECTOR_SNAPSHOT n'est pas défini : aucune capture.")
        }
        let folder = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let bench = try await InspectorComparisonBench.make()
        defer { bench.close() }
        for scene in scenes() {
            try await scene.prepare(bench)
            let natural = try await bench.naturalHeight(width: scene.width)
            let (_, view) = try await bench.mount(width: scene.width, height: ceil(natural) + 4)
            try InspectorComparisonBench.writePNG(of: view, to: folder.appendingPathComponent("\(scene.name).png"))
            print("CAPTURE \(scene.name) \(Int(scene.width)) × \(Int(ceil(natural) + 4))")
        }
    }
}
