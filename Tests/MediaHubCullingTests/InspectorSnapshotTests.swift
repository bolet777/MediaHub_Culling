import AppKit
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Captures hors écran, sur demande (`CULLING_INSPECTOR_SNAPSHOT=<dossier>`).
/// Ce ne sont pas les essais manuels de `specs/035-inspecteur-lateral-compact/quickstart.md`.
@MainActor
final class InspectorSnapshotTests: XCTestCase {
    func testWriteInspectorSnapshots() async throws {
        guard let output = ProcessInfo.processInfo.environment["CULLING_INSPECTOR_SNAPSHOT"] else {
            throw XCTSkip("CULLING_INSPECTOR_SNAPSHOT n'est pas défini : aucune capture.")
        }
        _ = NSApplication.shared
        let outputURL = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)

        let support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-inspector-snap-\(UUID().uuidString)")
        let preferencesName = "culling-test-inspector-snap-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-inspector-snap")
        defer {
            library.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.2), to: "vide.jpg", in: library)
        let filled = PeopleXMP.packet([
            PeopleXMP.keywords(["Portrait", "Lumière"]),
            PeopleXMP.personInImage(["Camille"]),
        ])
        guard case let .written(filledData) = try PeopleImages.image(.jpeg, packet: filled) else {
            XCTFail("image remplie refusée")
            return
        }
        try KeywordFixtures.write(filledData, to: "rempli.jpg", in: library)
        let many = (1...10).map { "MotCleAssezLongPourDeBorder\($0)" }
            + ["UnMotCleExtremementLongQuiDepasseLargementLaColonne"]
        let longPacket = PeopleXMP.packet([
            PeopleXMP.keywords(many),
            PeopleXMP.personInImage(["Anne-Claire de la Fontaine des Grands Boulevards"]),
        ])
        guard case let .written(longData) = try PeopleImages.image(.jpeg, packet: longPacket) else {
            XCTFail("image longue refusée")
            return
        }
        try KeywordFixtures.write(longData, to: "plus.jpg", in: library)

        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil }
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        try await waitUntil { model.photos.count == 3 && model.libraryRun.activeRun == nil && model.libraryRun.keywordIndexing == .idle && model.libraryRun.discovery == .idle }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
        defer { window.orderOut(nil) }

        func revealInspector(_ anchor: String = "inspector-row-technical") async throws {
            guard let target = marker(anchor, in: view),
                  let scroll = target.enclosingScrollView else { return }
            let clip = scroll.contentView
            for _ in 0..<10 {
                view.layoutSubtreeIfNeeded()
                let y = target.convert(target.bounds, to: nil).minY
                if (240...420).contains(y) { break }
                var origin = clip.bounds.origin
                origin.y += y < 240 ? 120 : -120
                clip.scroll(to: origin)
                scroll.reflectScrolledClipView(clip)
                try await Task.sleep(nanoseconds: 40_000_000)
            }
            view.layoutSubtreeIfNeeded()
        }

        func snapshot(_ name: String, anchor: String = "inspector-row-technical") async throws {
            try await revealInspector(anchor)
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 250_000_000)
            view.layoutSubtreeIfNeeded()
            let target = outputURL.appendingPathComponent(name)
            try writePNG(of: view, to: target)
            print("CAPTURE \(name)")
        }

        func select(_ path: String) async throws {
            model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == path }).id
            try await waitUntil { model.selectedKeywordInfo.state != .pending && model.selectedPeopleInfo.state != .pending }
            view.layoutSubtreeIfNeeded()
        }

        try await select("vide.jpg")
        try await snapshot("ferme-vide.png")
        for name in ["technical", "keywords", "collections", "people"] {
            try await click(marker("inspector-toggle-\(name)", in: view), in: window)
        }
        try await snapshot("ouvert-vide.png")
        for name in ["technical", "keywords", "collections", "people"] {
            try await click(marker("inspector-toggle-\(name)", in: view), in: window)
        }

        try await select("rempli.jpg")
        model.beginCreatingManualCollection(addingSelectedPhoto: true)
        model.setCollectionDraftName("Tirages")
        model.submitCollectionDraft()
        try await Task.sleep(nanoseconds: 200_000_000)
        try await snapshot("ferme-rempli.png")

        try await select("plus.jpg")
        try await snapshot("ferme-plus-n.png")

        try await select("rempli.jpg")
        for name in ["technical", "keywords", "collections", "people"] {
            try await click(marker("inspector-toggle-\(name)", in: view), in: window)
        }
        try await snapshot("ouvert-rempli.png")

        try await select("plus.jpg")
        try await snapshot("etroit-long.png", anchor: "inspector-row-people")

        try await click(marker("inspector-toggle-technical", in: view), in: window)
        try await click(marker("inspector-toggle-people", in: view), in: window)
        try await select("rempli.jpg")
        try await snapshot("apres-changement.png")
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(20)
        while !condition(), Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
        XCTAssertTrue(condition())
    }

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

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

    private func click(_ target: NSView?, in window: NSWindow) async throws {
        let target = try XCTUnwrap(target)
        if let scroll = target.enclosingScrollView {
            let clip = scroll.contentView
            let before = target.convert(target.bounds, to: nil).minY
            if before < 40 || before > 580 {
                var origin = clip.bounds.origin
                origin.y += 200
                clip.scroll(to: origin)
                scroll.reflectScrolledClipView(clip)
                let after = target.convert(target.bounds, to: nil).minY
                if abs(after - 200) > abs(before - 200) {
                    origin.y -= 400
                    clip.scroll(to: origin)
                    scroll.reflectScrolledClipView(clip)
                }
            }
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        window.contentView?.layoutSubtreeIfNeeded()
        let area = frame(target)
        let point = CGPoint(x: area.minX + 12, y: area.midY)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
            window.sendEvent(event)
        }
        try await Task.sleep(nanoseconds: 80_000_000)
        window.contentView?.layoutSubtreeIfNeeded()
    }

    /// Image de la vue hors écran. `screencapture -l` est tenté ensuite : s'il produit un fichier plus riche, il remplace.
    private func writePNG(of view: NSView, to url: URL) throws {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            XCTFail("représentation absente")
            return
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            XCTFail("png absent")
            return
        }
        try data.write(to: url)
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        let shot = url.deletingPathExtension().appendingPathExtension("screen.png")
        task.arguments = ["-x", "-o", "-l", "\(view.window?.windowNumber ?? 0)", shot.path]
        try? task.run()
        task.waitUntilExit()
        if task.terminationStatus == 0,
           let shotData = try? Data(contentsOf: shot), shotData.count > data.count {
            try shotData.write(to: url)
        }
        try? FileManager.default.removeItem(at: shot)
    }
}
