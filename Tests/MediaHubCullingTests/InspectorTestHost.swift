import AppKit
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Support des tests de l'inspecteur (specs/040) : banc hors écran (`InspectorComparisonBench`) plus lecture des
/// repères de disposition, empreinte du dossier temporaire et comptes de lignes du catalogue pour les tests de
/// non-écriture. Dossiers, catalogue et sauvegardes sont temporaires ; aucune boîte de dialogue ne s'ouvre.
@MainActor
final class InspectorTestHost {
    let bench: InspectorComparisonBench
    private(set) var window: NSWindow!
    private(set) var host: NSHostingView<AnyView>!
    var model: AppModel { bench.model }

    static let tables = ["cull_decision", "cull_rating", "cull_keyword", "cull_file_write", "cull_capture_pair"]

    static func make(width: CGFloat? = nil, height: CGFloat = 1100) async throws -> InspectorTestHost {
        let bench = try await InspectorComparisonBench.make()
        let host = InspectorTestHost(bench: bench)
        try await host.remount(width: width ?? InspectorComparisonBench.panelWidth, height: height)
        return host
    }

    private init(bench: InspectorComparisonBench) { self.bench = bench }

    func close() { bench.close() }

    func remount(width: CGFloat, height: CGFloat = 1100) async throws {
        (window, host) = try await bench.mount(width: width, height: height)
    }

    func select(_ paths: [String]) async throws {
        try await bench.select(paths)
        try await settle()
    }

    func settle() async throws {
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 250_000_000)
        host.layoutSubtreeIfNeeded()
    }

    // MARK: - Repères

    func markers(_ name: String) -> [NSView] { InspectorComparisonBench.markers(name, in: host) }
    func marker(_ name: String) -> NSView? { markers(name).first }
    func frame(_ name: String) -> CGRect? { marker(name).map(InspectorComparisonBench.frame) }
    func label(_ name: String) -> String? { marker(name)?.accessibilityLabel() }
    func value(_ name: String) -> String? { marker(name)?.accessibilityValue() as? String }
    func isEnabled(_ name: String) -> Bool? { marker(name)?.isAccessibilityEnabled() }

    /// Texte de tous les repères qui portent un libellé : sert à chercher un mot dans l'inspecteur.
    func announced() -> [String] {
        var found: [String] = []
        func walk(_ view: NSView) {
            if let marker = view as? LayoutMarker.MarkerView {
                if let label = marker.accessibilityLabel(), !label.isEmpty { found.append(label) }
                if let value = marker.accessibilityValue() as? String, !value.isEmpty { found.append(value) }
            }
            view.subviews.forEach(walk)
        }
        walk(host)
        return found
    }

    /// Boutons et cases SwiftUI présents, par libellé accessible.
    func texts() -> [String] {
        var found: [String] = []
        func walk(_ view: NSView) {
            if let label = view.accessibilityLabel(), !label.isEmpty { found.append(label) }
            view.subviews.forEach(walk)
        }
        walk(host)
        return found
    }

    // MARK: - Non-écriture

    /// Taille et date de chaque fichier du dossier temporaire.
    func snapshotOfFolder() throws -> [String: String] {
        var result: [String: String] = [:]
        let root = bench.library.root
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey])
        while let url = enumerator?.nextObject() as? URL {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
            if values.isDirectory == true { continue }
            result[url.path.replacingOccurrences(of: root.path, with: "")] =
                "\(values.fileSize ?? -1)|\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        }
        return result
    }

    func catalogRowCounts() throws -> [String: Int] {
        let file = bench.support.appendingPathComponent("catalog").appendingPathComponent(Catalog.databaseFileName)
        var counts: [String: Int] = [:]
        for table in Self.tables {
            counts[table] = Int(try TestCatalog.rawQuery("SELECT COUNT(*) FROM \(table)", at: file).first?.first ?? "") ?? -1
        }
        return counts
    }

    // MARK: - Événements synthétiques

    /// Clic de souris synthétique au centre d'un repère. Les événements passent par `sendEvent`, comme un vrai clic,
    /// mais ce n'est pas un essai réel.
    func click(_ name: String) async throws {
        let target = try XCTUnwrap(marker(name), "cible absente : \(name)")
        let area = InspectorComparisonBench.frame(target)
        try await click(at: CGPoint(x: area.midX, y: area.midY))
    }

    func click(at point: CGPoint) async throws {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        host.layoutSubtreeIfNeeded()
    }
}
