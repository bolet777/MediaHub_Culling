import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// La colonne de droite suit la sélection réelle. Une image non décodée ne la ferme pas.
/// Le redimensionnement ne doit ni osciller ni vider la sélection.
@MainActor
final class InspectorVisibilityTests: XCTestCase {
    private var host: SelectionTestHost!
    private var window: NSWindow!
    private var view: NSHostingView<AnyView>!

    override func setUp() async throws {
        _ = NSApplication.shared
        host = try SelectionTestHost()
        await host.open()
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        _ = try await settledGridWidth()
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        view = nil
        host?.close()
        host = nil
    }

    func testTheColumnFollowsTheRealSelectionAndKeepsItsMemory() async throws {
        XCTAssertEqual(host.model.photos.count, SelectionTestHost.paths.count)
        XCTAssertNil(host.model.selectedPhotoID, "le démarrage ne choisit pas une photo pour garder l'inspecteur")
        try await assertColumnEmpty("démarrage")
        let narrow = try await settledGridWidth()

        try host.select(["2024/03/a.jpg"])
        let selectedID = try host.id("2024/03/a.jpg")
        try await assertColumnShown("une photo", width: 340)
        let afterSelect = try await settledGridWidth()
        XCTAssertEqual(afterSelect, narrow, accuracy: 2, "la sélection ne change pas la largeur")
        XCTAssertEqual(host.model.selectionCount, 1)
        XCTAssertEqual(host.model.selectedPhotoID, selectedID)

        try await click(marker("inspector-toggle-technical", in: view))
        XCTAssertEqual(value("inspector-row-technical", in: view), "ouvert")
        host.model.setAutomaticTechnicalReading(false)
        XCTAssertFalse(host.model.presentation.automaticTechnicalReading)

        let held = host.model.selection
        host.model.applySelectionGesture(.emptyArea(commandOrShiftHeld: true))
        XCTAssertEqual(host.model.selection, held, "⌘ ou ⇧ sur le vide ne vide pas la sélection")
        try await assertColumnShown("sélection tenue", width: 340)

        host.model.applySelectionGesture(.emptyArea(commandOrShiftHeld: false))
        XCTAssertNil(host.model.selectedPhotoID)
        XCTAssertEqual(host.model.selectionCount, 0)
        try await assertColumnEmpty("désélection complète")
        XCTAssertFalse(host.model.presentation.automaticTechnicalReading, "la case mémorisée ne revient pas à sa valeur d'origine")
        let afterClear = try await settledGridWidth()
        XCTAssertEqual(afterClear, narrow, accuracy: 2)

        try host.select(["2024/03/a.jpg"])
        try await assertColumnShown("retour", width: 340)
        XCTAssertEqual(value("inspector-row-technical", in: view), "ouvert", "la section dépliée est conservée")
        XCTAssertFalse(host.model.presentation.automaticTechnicalReading)
        revealInspectorEnd()
        // Spec 040 : la case « Calculer à la sélection » vit dans la feuille Réglages ; c'est le pied de
        // l'inspecteur qui revient avec la colonne, et la valeur mémorisée reste décochée.
        try await waitUntil("le pied et ses réglages reviennent avec l'inspecteur") {
            self.flush()
            return self.marker("inspector-settings", in: self.view) != nil
        }
        XCTAssertFalse(host.model.presentation.automaticTechnicalReading)
        let back = try await settledGridWidth()
        XCTAssertEqual(back, narrow, accuracy: 2)

        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        XCTAssertEqual(host.model.selectionCount, 2)
        XCTAssertEqual(host.model.selectedPhotoID, try host.id("2024/03/b.jpg"), "la principale reste la dernière")
        try await assertColumnShown("sélection multiple", width: 340)
        XCTAssertEqual(marker("inspector-add", in: view)?.accessibilityLabel(), GroupActionText.addMenu)
        let grouped = try await settledGridWidth()
        XCTAssertEqual(grouped, narrow, accuracy: 2, "plusieurs photos ne changent pas la largeur de la colonne")

        try host.select(["2024/03/a.jpg"])
        try await assertColumnShown("une photo restante", width: 340)

        host.model.toggleFormatFilter(.png)
        XCTAssertFalse(host.model.displayedPhotos.contains { $0.id == selectedID })
        XCTAssertNil(host.model.selectedPhotoID, "le filtre ne choisit pas une autre photo")
        XCTAssertEqual(host.model.selectionCount, 0)
        try await assertColumnEmpty("filtre qui retire la dernière photo")
        host.model.toggleFormatFilter(.png)
        XCTAssertEqual(host.model.photos.count, SelectionTestHost.paths.count)
        XCTAssertNil(host.model.selectedPhotoID, "retirer le filtre ne restaure pas la sélection")
        try await assertColumnEmpty("filtre retiré")

        let firstLibrary = try XCTUnwrap(host.model.selectedLibraryID)
        await host.model.add(folder: host.other.root)
        await host.waitUntil {
            self.host.model.selectedLibraryID != firstLibrary && self.host.model.photosLoaded && self.host.model.libraryRun.activeRun == nil
        }
        XCTAssertGreaterThan(host.model.photos.count, 0)
        XCTAssertNil(host.model.selectedPhotoID, "changer de bibliothèque ne sélectionne rien")
        try await assertColumnEmpty("autre bibliothèque")

        host.model.select(libraryID: firstLibrary)
        await host.waitUntil {
            self.host.model.selectedLibraryID == firstLibrary
                && self.host.model.photos.count == SelectionTestHost.paths.count
                && self.host.model.libraryRun.activeRun == nil
        }
        XCTAssertNil(host.model.selectedPhotoID)
        try await assertColumnEmpty("retour à la première bibliothèque")

        host.model.presentation.setKeepInspectorVisible(false)
        assertColumnHidden("préférence : ne pas garder l'inspecteur")
        try host.select(["2024/03/a.jpg"])
        try await assertColumnShown("préférence décochée : la sélection affiche l'inspecteur", width: 340)
        try host.select(["2024/03/a.jpg", "vrac/e.jpg"])
        XCTAssertEqual(host.model.selectionCount, 2)
        try await assertColumnPresent("préférence décochée : la multi-sélection affiche l'inspecteur")
        host.model.applySelection(.empty)
        assertColumnHidden("préférence décochée : sans sélection, l'inspecteur se cache")
        host.model.presentation.setKeepInspectorVisible(true)
        try await assertColumnEmpty("préférence réactivée sans sélection")
        try host.select(["2024/03/a.jpg"])
        try await assertColumnShown("préférence réactivée", width: 340)

        try host.select(["vrac/e.jpg"])
        let unavailableID = try host.id("vrac/e.jpg")
        try XCTUnwrap(host.model.catalog).setState(.missing, forLibrary: firstLibrary)
        await host.waitUntil {
            self.host.model.selectedPhoto?.id == unavailableID && self.host.model.selectedPhoto?.state == .unavailable
        }
        XCTAssertEqual(host.model.selectedPhotoID, unavailableID)
        try await assertColumnShown("photo indisponible", width: 340)
        try await waitUntil("l'erreur de la photo indisponible reste affichée") {
            self.flush()
            let state = self.value("preview-effective-state", in: self.view)
            let label = self.marker("preview-effective-state", in: self.view)?.accessibilityLabel() ?? ""
            return state == PhotoState.unavailable.rawValue && label.contains("Photo indisponible")
        }
        let shown = texts(in: view).joined(separator: "\n")
        XCTAssertFalse(shown.contains("Aucune photo sélectionnée"), shown)
        XCTAssertFalse(host.model.presentation.automaticTechnicalReading)
        XCTAssertEqual(value("inspector-row-technical", in: view), "ouvert")
    }

    func testGridAndListUseTheFreedWidthAndResizingSettlesWithoutLosingTheSelection() async throws {
        window.setContentSize(NSSize(width: 1020, height: 640))
        try await assertColumnEmpty("fenêtre étroite, sans sélection")
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5)
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)
        let narrow = try await settledGridWidth()

        try host.select(["2024/03/a.jpg", "2024/03/b.jpg"])
        let selection = host.model.selection
        let withSelection = try await settledGridWidth()
        XCTAssertEqual(withSelection, narrow, accuracy: 2)
        try await assertColumnShown("fenêtre étroite, deux photos", width: 340)
        view.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1020.5, "la colonne ne grandit pas la fenêtre minimale")
        XCTAssertLessThanOrEqual(view.fittingSize.height, 640.5)

        host.model.setDisplayMode(.list)
        _ = try await settledGridWidth()
        XCTAssertEqual(host.model.presentation.displayMode, .list)
        XCTAssertEqual(host.model.selection, selection, "la liste ne change pas la sélection")
        try await assertColumnShown("liste", width: 340)
        let listed = try await settledGridWidth()
        XCTAssertEqual(listed, narrow, accuracy: 2)

        host.model.setDisplayMode(.thumbnails)
        XCTAssertEqual(host.model.selection, selection)
        let thumbs = try await settledGridWidth()
        XCTAssertEqual(thumbs, narrow, accuracy: 2)

        for size in strideSizes {
            window.setContentSize(size)
            let width = try await settledGridWidth()
            XCTAssertEqual(host.model.selection, selection, "redimensionnement \(size.width)×\(size.height)")
            try await assertColumnShown("redimensionnement", width: 340)
            XCTAssertGreaterThan(width, 120, "la grille garde une largeur utile")
        }

        host.model.applySelection(.empty)
        XCTAssertEqual(host.model.selectionCount, 0)
        for size in strideSizes.reversed() {
            window.setContentSize(size)
            _ = try await settledGridWidth()
            XCTAssertNil(host.model.selectedPhotoID, "un redimensionnement ne sélectionne pas \(size)")
            try await assertColumnEmpty("sans sélection, \(Int(size.width))")
        }
    }

    private var strideSizes: [NSSize] {
        [
            NSSize(width: 1020, height: 640),
            NSSize(width: 1400, height: 800),
            NSSize(width: 1680, height: 900),
            NSSize(width: 1100, height: 700),
        ]
    }

    private func assertColumnEmpty(
        _ context: String, file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        try await waitUntil("\(context) : colonne vide sans sélection") {
            self.flush()
            guard self.host.model.presentation.keepInspectorVisible else { return false }
            return self.columnFrame() != nil && self.marker("inspector-empty-selection", in: self.view) != nil
        }
        let column = try XCTUnwrap(columnFrame(), context, file: file, line: line)
        XCTAssertEqual(column.width, 340, accuracy: 2, context, file: file, line: line)
        XCTAssertNotNil(marker("inspector-empty-selection", in: view), context, file: file, line: line)
        XCTAssertNil(marker("inspector-row-technical", in: view), context, file: file, line: line)
    }

    private func assertColumnHidden(_ context: String, file: StaticString = #filePath, line: UInt = #line) {
        view.layoutSubtreeIfNeeded()
        XCTAssertFalse(host.model.presentation.keepInspectorVisible, "\(context) : la colonne vide attend `keepInspectorVisible`", file: file, line: line)
        XCTAssertEqual(host.model.selectionCount, 0, "\(context) : une sélection garde l'inspecteur", file: file, line: line)
        XCTAssertNil(marker("inspector-row-technical", in: view), context, file: file, line: line)
        XCTAssertNil(marker("inspector-empty-selection", in: view), context, file: file, line: line)
        XCTAssertNil(marker("inspector-empty-technical", in: view), context, file: file, line: line)
        XCTAssertNil(marker("technical-reading-action", in: view), context, file: file, line: line)
        XCTAssertNil(marker("technical-reading-automatic", in: view), context, file: file, line: line)
        XCTAssertFalse(texts(in: view).joined(separator: "\n").contains(TechnicalL10n.readAction), context, file: file, line: line)
        XCTAssertFalse(texts(in: view).joined(separator: "\n").contains(TechnicalL10n.automaticToggle), context, file: file, line: line)
        XCTAssertNil(columnFrame(), "\(context) : la colonne de 340 pt est encore là", file: file, line: line)
    }

    /// Colonne de 340 pt au bord droit, quel que soit son contenu (photo seule ou groupe).
    private func assertColumnPresent(_ context: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        view.layoutSubtreeIfNeeded()
        _ = try await settledGridWidth()
        let column = try XCTUnwrap(columnFrame(), context, file: file, line: line)
        XCTAssertEqual(column.width, 340, accuracy: 2, context, file: file, line: line)
        XCTAssertLessThan(view.bounds.maxX - column.maxX, 2, "\(context) : la colonne n'est pas au bord droit", file: file, line: line)
    }

    private func assertColumnShown(
        _ context: String, width: CGFloat, file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        view.layoutSubtreeIfNeeded()
        _ = try await settledGridWidth()
        let column = try XCTUnwrap(columnFrame(), context, file: file, line: line)
        XCTAssertEqual(column.width, width, accuracy: 2, context, file: file, line: line)
        XCTAssertNotNil(marker("inspector-row-technical", in: view), context, file: file, line: line)
        let rightGap = view.bounds.maxX - column.maxX
        XCTAssertLessThan(rightGap, 2, "\(context) : la colonne n'est pas au bord droit", file: file, line: line)
    }

    /// Trois mesures successives identiques. Une oscillation de disposition échoue ici.
    @discardableResult
    private func settledGridWidth(file: StaticString = #filePath, line: UInt = #line) async throws -> CGFloat {
        var last: CGFloat?
        var stable = 0
        let deadline = Date().addingTimeInterval(3)
        while stable < 3, Date() < deadline {
            try await Task.sleep(nanoseconds: 40_000_000)
            view.layoutSubtreeIfNeeded()
            guard let current = gridWidthIfPresent() else {
                stable = 0
                last = nil
                continue
            }
            if let last, abs(current - last) < 0.5 {
                stable += 1
            } else {
                stable = 0
            }
            last = current
        }
        let width = try XCTUnwrap(last, "grille absente", file: file, line: line)
        XCTAssertGreaterThanOrEqual(stable, 3, "la largeur de la grille oscille autour de \(width)", file: file, line: line)
        return width
    }

    private func gridWidthIfPresent() -> CGFloat? {
        view.layoutSubtreeIfNeeded()
        guard let grid = find(PhotoGridView.self, in: view).first else { return nil }
        return grid.convert(grid.bounds, to: view).width
    }

    /// Cadre de la colonne dans les coordonnées de la fenêtre hébergée.
    private func columnFrame() -> CGRect? {
        let anchor = marker("inspector-row-technical", in: view)
            ?? marker("inspector-empty-selection", in: view)
        guard let anchor else { return nil }
        var current: NSView? = anchor
        while let candidate = current {
            if abs(candidate.bounds.width - 340) < 2 { return candidate.convert(candidate.bounds, to: view) }
            current = candidate.superview
        }
        return nil
    }

    private func click(_ target: NSView?, file: StaticString = #filePath, line: UInt = #line) async throws {
        let target = try XCTUnwrap(target, "cible du clic absente", file: file, line: line)
        reveal(target)
        try await Task.sleep(nanoseconds: 50_000_000)
        view.layoutSubtreeIfNeeded()
        let area = target.convert(target.bounds, to: nil)
        let point = CGPoint(x: area.minX + 12, y: area.midY)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ), file: file, line: line)
            window.sendEvent(event)
        }
        try await Task.sleep(nanoseconds: 80_000_000)
        view.layoutSubtreeIfNeeded()
    }

    /// Les observations du catalogue arrivent sur la file principale, hors du
    /// sommeil d'une tâche. La boucle d'exécution applique alors la vue.
    private func flush() {
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        view.layoutSubtreeIfNeeded()
    }

    private func waitUntil(
        _ context: String, timeout: TimeInterval = 2, _ condition: @escaping @MainActor () -> Bool,
        file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 40_000_000)
        }
        XCTAssertTrue(condition(), "\(context)\n\(texts(in: view).joined(separator: "\n"))", file: file, line: line)
    }

    /// La case « Calculer à la sélection » est sous les sections, souvent hors de la zone visible.
    private func revealInspectorEnd() {
        guard let anchor = marker("inspector-row-technical", in: view),
              let scroll = anchor.enclosingScrollView,
              let document = scroll.documentView
        else { return }
        let clip = scroll.contentView
        var origin = clip.bounds.origin
        origin.y = max(0, document.frame.maxY - clip.bounds.height)
        clip.scroll(to: origin)
        scroll.reflectScrolledClipView(clip)
        view.layoutSubtreeIfNeeded()
    }

    private func reveal(_ target: NSView) {
        guard let scroll = target.enclosingScrollView else { return }
        let clip = scroll.contentView
        let before = target.convert(target.bounds, to: nil).minY
        guard before < 80 || before > view.bounds.height - 40 else { return }
        var origin = clip.bounds.origin
        origin.y += before < 80 ? -220 : 220
        clip.scroll(to: origin)
        scroll.reflectScrolledClipView(clip)
    }

    private func texts(in root: NSView) -> [String] {
        var texts: [String] = []
        func walk(_ view: NSView) {
            if let field = view as? NSTextField, !field.stringValue.isEmpty { texts.append(field.stringValue) }
            if let text = view as? NSTextView, !text.string.isEmpty { texts.append(text.string) }
            if let button = view as? NSButton, !button.title.isEmpty { texts.append(button.title) }
            if let label = view.accessibilityLabel(), !label.isEmpty { texts.append(label) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return texts
    }

    private func marker(_ name: String, in root: NSView) -> LayoutMarker.MarkerView? {
        var found: LayoutMarker.MarkerView?
        func walk(_ view: NSView) {
            if found == nil, let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found = marker
            }
            if found == nil { view.subviews.forEach(walk) }
        }
        walk(root)
        return found
    }

    private func value(_ name: String, in root: NSView) -> String? {
        marker(name, in: root)?.accessibilityValue() as? String
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }
}
