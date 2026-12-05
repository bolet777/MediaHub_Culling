import AppKit
import CullingCore
import SwiftUI
@testable import MediaHubCulling
import XCTest

/// Slice 026 : **captures de l'en-tête de la grille**, **sur demande seulement**
/// (`CULLING_HEADER_SNAPSHOT=<dossier>`). Aucune assertion : les images sont écrites pour être **regardées**
/// (essai graphique distinct des tests). La fenêtre est montée hors écran avec les fixtures synthétiques de
/// `SelectionTestHost` ; aucune bibliothèque réelle n'est ouverte.
///
///     CULLING_HEADER_SNAPSHOT=/tmp/culling-026 CULLING_HEADER_PREFIX=avant swift test --filter HeaderSnapshotTests
///
/// `CULLING_HEADER_PREFIX=avant` : seulement l'en-tête fermé sans filtre (T001, avant toute modification).
/// Sans préfixe ou avec `apres` : toutes les scènes de la slice.
@MainActor
final class HeaderSnapshotTests: XCTestCase {
    func testWriteHeaderSnapshots() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let output = env["CULLING_HEADER_SNAPSHOT"] else {
            throw XCTSkip("CULLING_HEADER_SNAPSHOT n'est pas défini : aucune capture.")
        }
        let prefix = env["CULLING_HEADER_PREFIX"] ?? "apres"
        _ = NSApplication.shared
        let outputURL = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)

        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800), styleMask: [.titled, .resizable, .closable],
            backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        try await Task.sleep(nanoseconds: 800_000_000)

        /// Capture de la **vraie fenêtre** (`screencapture -l`), pas de `cacheDisplay` : seule la capture de la fenêtre
        /// montre le panneau et son voile composés au-dessus de la grille AppKit, comme à l'écran.
        func snapshot(_ name: String, size: NSSize? = nil) async throws {
            if let size { window.setContentSize(size) }
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 700_000_000)
            view.layoutSubtreeIfNeeded()
            let target = outputURL.appendingPathComponent("\(prefix)-\(name).png")
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            do {
                task.arguments = ["-x", "-o", "-l", "\(window.windowNumber)", target.path]
            }
            try task.run()
            task.waitUntilExit()
            XCTAssertEqual(task.terminationStatus, 0, "screencapture a échoué pour \(name)")
            print("CAPTURE \(prefix)-\(name).png")
        }

        try await snapshot("en-tete-ferme")
        if prefix == "avant" { return }
        // BEGIN-SCENES
        let model = try XCTUnwrap(host.model)
        let wide = NSSize(width: 1280, height: 800)
        let minimal = NSSize(width: 1020, height: 640)

        try await snapshot("sans-filtre-large", size: wide)
        try await snapshot("sans-filtre-1020", size: minimal)

        // Plusieurs filtres appliqués : pastilles, badge, compteur « n photos sur N ».
        model.toggleDecisionFilter(.undecided)
        model.setStarFilter(.unrated)
        model.toggleFormatFilter(.jpeg)
        try await snapshot("filtres-appliques-large", size: wide)
        try await snapshot("filtres-appliques-1020", size: minimal)

        // Panneau ouvert, brouillon différent : les pastilles, le badge et la grille ne changent pas.
        model.openFilterPanel()
        model.toggleDraftDecision(.keep)
        try await snapshot("panneau-ouvert-1020")
        try await snapshot("panneau-ouvert-large", size: wide)

        // Section « Mots-clés » déployée : la liste est dans le panneau, qui défile.
        model.loadKeywordList()
        try await snapshot("panneau-mots-cles-1020", size: minimal)
        model.abandonFilterDraft()
        try await snapshot("panneau-ferme-apres-abandon-1020")

        // Titre long et beaucoup de pastilles.
        model.clearAllFilters()
        DecisionChoice.allCases.forEach { model.toggleDecisionFilter($0) }
        model.setStarFilter(.atLeast(4))
        model.setFilterSearchText("IMG_très_long_nom_de_fichier")
        FileFormat.allCases.forEach { model.toggleFormatFilter($0) }
        try await snapshot("nombreuses-pastilles-1020", size: minimal)
        model.openFilterPanel()
        try await snapshot("nombreuses-pastilles-panneau-1020")
        model.abandonFilterDraft()
        model.clearAllFilters()

        // Dialogue à trois choix : brouillon différent et critères enregistrables.
        model.toggleDecisionFilter(.undecided)
        model.openFilterPanel()
        model.setDraftStars(.atLeast(3))
        model.requestSavingSmartCollection()
        // La feuille du dialogue est une fenêtre à part : `screencapture -l` ne la montre pas. Elle est vérifiée par
        // `FilterPanelInteractionTests` (feuille réelle, trois boutons, Échap). Cette capture montre la fenêtre pendant
        // que le panneau est tenu derrière le dialogue.
        for _ in 0..<30 where window.attachedSheet == nil { try await Task.sleep(nanoseconds: 100_000_000) }
        try await snapshot("panneau-tenu-derriere-dialogue-1020")
        model.resolveFilterSavePrompt(.cancel)
        model.abandonFilterDraft()
        model.clearAllFilters()
        // END-SCENES
    }
}
