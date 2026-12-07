import AppKit
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Fenêtre hors écran 1 020 × 640. `specs/035-inspecteur-lateral-compact/data-model.md` et
/// `specs/035-inspecteur-lateral-compact/contracts/resumes.md`.
@MainActor
final class InspectorLayoutTests: XCTestCase {
    func testFourHeadersShareHeightAndTheTechnicalCardIsGone() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let (window, view) = try await mount(host.model)
        defer { window.orderOut(nil) }
        try host.select(["2024/03/a.jpg"])
        try await settle(view)

        let rows = ["technical", "keywords", "collections", "people"].map { marker("inspector-row-\($0)", in: view) }
        let frames = try rows.map { frame(try XCTUnwrap($0)) }
        let height = frames[0].height
        for item in frames {
            XCTAssertEqual(item.height, height, accuracy: 1, "les quatre en-têtes ont la même hauteur")
            XCTAssertGreaterThanOrEqual(item.height, 32)
        }
        let toggles = ["technical", "keywords", "collections", "people"].map { marker("inspector-toggle-\($0)", in: view) }
        let origins = try toggles.map { frame(try XCTUnwrap($0)).minX }
        for origin in origins {
            XCTAssertEqual(origin, origins[0], accuracy: 1, "chevrons alignés")
        }
        XCTAssertEqual(marker("inspector-toggle-technical", in: view)?.accessibilityLabel(), "Détails techniques")
        XCTAssertFalse(announced(in: view).contains("Indicateurs techniques"))
        let stacked = frames[0].minY - frames[1].maxY
        XCTAssertEqual(stacked, 1, accuracy: 2, "les en-têtes se suivent, sans carte entre eux")
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200)
        let column = try XCTUnwrap(column(containing: rows[0]!, in: view))
        XCTAssertEqual(column.width, 340, accuracy: 2)
        XCTAssertEqual(markers("inspector-add", in: view).count, 1)
    }

    func testClosedRowsDoNotClaimFalseEmptinessAndCountsStayHonest() async throws {
        let scene = try await Scene()
        defer { scene.close() }
        let view = scene.host

        try await scene.select("vide.jpg")
        XCTAssertEqual(value("inspector-count-collections", in: view), "0")
        XCTAssertEqual(value("inspector-count-people", in: view), "0")
        XCTAssertNil(marker("inspector-status-keywords", in: view))
        XCTAssertNil(marker("inspector-keyword-pill", in: view))
        assertNoFalseEmpty(announced(in: view))

        try await click(marker("inspector-toggle-keywords", in: view), in: scene.window)
        try await click(marker("inspector-toggle-people", in: view), in: scene.window)
        try await click(marker("inspector-toggle-collections", in: view), in: scene.window)
        try await settle(view)
        let opened = announced(in: view).joined(separator: "\n")
        XCTAssertTrue(opened.contains("Aucun mot-clé"))
        XCTAssertTrue(opened.contains("Aucune personne inscrite"))
        XCTAssertTrue(opened.contains("Dans aucune collection."))

        for name in ["keywords", "people", "collections"] {
            try await click(marker("inspector-toggle-\(name)", in: view), in: scene.window)
        }
        try await settle(view)

        try await scene.select("incomplet.jpg")
        let incomplete = scene.model.selectedKeywordInfo
        XCTAssertEqual(
            marker("inspector-status-keywords", in: view)?.accessibilityLabel(),
            "Aucun mot-clé lu",
            "état \(incomplete.state) avis \(incomplete.notices) mots \(incomplete.keywords.map(\.displayText))"
        )
        XCTAssertEqual(value("inspector-count-people", in: view), "0")
        assertNoFalseEmpty(announced(in: view))

        try await scene.select("mots.jpg")
        let pills = markers("inspector-keyword-pill", in: view)
        let overflow = try XCTUnwrap(marker("inspector-overflow", in: view))
        let hiddenText = try XCTUnwrap(overflow.accessibilityValue() as? String)
        let hidden = try XCTUnwrap(Int(hiddenText.dropFirst()))
        XCTAssertEqual(pills.count + hidden, scene.model.selectedKeywordInfo.keywords.count)
        XCTAssertGreaterThan(hidden, 0)
        XCTAssertNotNil(marker("inspector-warning-keywords", in: view))
        assertNoFalseEmpty(announced(in: view))
    }

    func testActionsDoNotToggleAndInventedAddsStayAbsent() async throws {
        let scene = try await Scene()
        defer { scene.close() }
        let view = scene.host
        try await scene.select("mots.jpg")
        scene.model.beginCreatingManualCollection(addingSelectedPhoto: true)
        scene.model.setCollectionDraftName("Tirages")
        scene.model.submitCollectionDraft()
        scene.model.beginCreatingManualCollection(addingSelectedPhoto: false)
        scene.model.setCollectionDraftName("Autres")
        scene.model.submitCollectionDraft()
        try await settle(view)

        let before = value("inspector-row-keywords", in: view)
        try await click(marker("inspector-keyword-pill", in: view), in: scene.window)
        try await settle(view)
        XCTAssertEqual(value("inspector-row-keywords", in: view), before)
        XCTAssertNotNil(scene.model.keywordFilter)
        scene.model.clearKeywordFilter()

        try await click(marker("inspector-overflow", in: view), in: scene.window)
        try await settle(view)
        XCTAssertEqual(value("inspector-row-keywords", in: view), "ouvert")
        XCTAssertNil(marker("inspector-overflow", in: view), "« +N » quitte l'en-tête ouvert")

        try await click(marker("inspector-toggle-keywords", in: view), in: scene.window)
        try await settle(view)
        let collections = value("inspector-row-collections", in: view)
        try await clickTracking(marker("inspector-add", in: view), in: scene.window)
        try await settle(view)
        XCTAssertEqual(value("inspector-row-collections", in: view), collections)
        XCTAssertEqual(marker("inspector-add", in: view)?.accessibilityLabel(), "Ajouter à une collection")

        let titles = menuTitles(in: view).isEmpty ? capturedMenu.map(\.title) : menuTitles(in: view)
        XCTAssertTrue(titles.contains("Tirages"), "menu : \(titles)")
        XCTAssertTrue(titles.contains("Autres"), "menu : \(titles)")
        XCTAssertTrue(titles.contains(ManualCollectionText.newCollectionItem), "menu : \(titles)")
        XCTAssertFalse(titles.contains("Ajouter à une collection…"))
        let tiragesEnabled = menuItems(in: view).first { $0.title == "Tirages" }?.isEnabled
            ?? capturedMenu.first { $0.title == "Tirages" }?.enabled
        XCTAssertEqual(tiragesEnabled, false)

        try await click(marker("inspector-toggle-collections", in: view), in: scene.window)
        try await settle(view)
        XCTAssertFalse(announced(in: view).contains("Ajouter à une collection…"))
        XCTAssertEqual(marker("inspector-keyword-add", in: view)?.accessibilityLabel(), "Ajouter un mot-clé")
        let blob = announced(in: view).joined(separator: "\n")
        XCTAssertFalse(blob.contains("Associer une personne"))
    }

    func testNarrowPanelKeepsControlsInsideAndFocusIsVisible() async throws {
        let scene = try await Scene()
        defer { scene.close() }
        let view = scene.host
        try await scene.select("mots.jpg")
        let column = try XCTUnwrap(column(containing: marker("inspector-row-collections", in: view)!, in: view))
        let add = frame(try XCTUnwrap(marker("inspector-add", in: view)))
        let overflowMarker = try XCTUnwrap(marker("inspector-overflow", in: view))
        XCTAssertTrue((overflowMarker.accessibilityLabel() ?? "").contains("mots-clés de plus"))
        let overflow = frame(overflowMarker)
        XCTAssertGreaterThanOrEqual(add.width, 28)
        XCTAssertGreaterThanOrEqual(add.height, 28)
        XCTAssertGreaterThanOrEqual(overflow.width, 28)
        XCTAssertGreaterThanOrEqual(overflow.height, 28)
        XCTAssertLessThanOrEqual(add.maxX, column.maxX + 1)
        XCTAssertLessThanOrEqual(overflow.maxX, column.maxX + 1)
        let pill = frame(try XCTUnwrap(marker("inspector-keyword-pill", in: view)))
        XCTAssertLessThanOrEqual(pill.maxX, overflow.minX + 1)
        XCTAssertLessThan(pill.width, 280, "le mot-clé très long est tronqué")

        try await click(marker("inspector-toggle-people", in: view), in: scene.window)
        try await scene.select("personne.jpg")
        let name = announced(in: view).first { $0.contains("Anne-Claire") }
        XCTAssertNotNil(name)
        XCTAssertEqual(marker("inspector-toggle-people", in: view)?.accessibilityLabel(), PeopleText.panelTitle)
        XCTAssertEqual(marker("inspector-toggle-people", in: view)?.accessibilityValue() as? String, "ouvert")
        XCTAssertEqual(marker("inspector-add", in: view)?.accessibilityLabel(), "Ajouter à une collection")

        let grid = try XCTUnwrap(find(PhotoGridView.self, in: view).first)
        XCTAssertTrue(scene.window.makeFirstResponder(grid))
        try await scene.select("vide.jpg")
        let responder = scene.window.firstResponder as? NSView
        XCTAssertTrue(responder === grid || responder?.isDescendant(of: grid) == true)

        let stars = markers(DecisionCommandID.star(1), in: view)
        XCTAssertFalse(stars.isEmpty)
        if let starButton = button(containing: stars[0]) {
            XCTAssertFalse(scene.window.makeFirstResponder(starButton))
        }
    }

    // MARK: - Scène lue

    @MainActor
    private final class Scene {
        let library: TemporaryLibrary
        let support: URL
        let preferencesName: String
        let model: AppModel
        let window: NSWindow
        let host: NSHostingView<AnyView>

        init() async throws {
            _ = NSApplication.shared
            support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-inspector-\(UUID().uuidString)")
            preferencesName = "culling-test-inspector-\(UUID().uuidString)"
            library = try TemporaryLibrary(prefix: "culling-inspector")
            try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.2), to: "vide.jpg", in: library)
            try KeywordFixtures.write(
                KeywordFixtures.jpeg(
                    xmp: XMPFields(extra: "<xmp:Rating>1</xmp:Rating>"), iptc: [""], shade: 0.35
                ),
                to: "incomplet.jpg", in: library
            )
            let subjects = (1...8).map { String(format: "MotCleAssezLong%02d", $0) }
                + ["UnMotCleExtremementLongQuiDepasseLargementLaColonneDeLApercuLateral"]
            try KeywordFixtures.write(
                KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: subjects), iptc: ["Reserve"], shade: 0.55),
                to: "mots.jpg", in: library
            )
            let packet = PeopleXMP.packet([
                PeopleXMP.personInImage(["Anne-Claire de la Fontaine des Grands Boulevards"]),
            ])
            guard case let .written(data) = try PeopleImages.image(.jpeg, packet: packet) else {
                throw SceneError.image
            }
            try KeywordFixtures.write(data, to: "personne.jpg", in: library)

            let model = AppModel(
                catalogDirectory: support.appendingPathComponent("catalog"),
                cacheDirectory: support.appendingPathComponent("cache"),
                folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
                chooseFolder: { nil }
            )
            self.model = model
            await model.start()?.value
            await model.add(folder: library.root)
            let deadline = Date().addingTimeInterval(20)
            while Date() < deadline {
                if model.photos.count == 4, model.activeRun == nil, model.keywordIndexing == .idle, model.discovery == .idle {
                    break
                }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
                styleMask: [.titled, .resizable], backing: .buffered, defer: false
            )
            host = NSHostingView(rootView: AnyView(
                LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
            ))
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            window.setContentSize(NSSize(width: 1020, height: 640))
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 300_000_000)
            host.layoutSubtreeIfNeeded()
        }

        func select(_ path: String) async throws {
            model.selectedPhotoID = try XCTUnwrap(model.photos.first { $0.relativePath == path }).id
            let deadline = Date().addingTimeInterval(15)
            while Date() < deadline {
                if model.selectedKeywordInfo.state != .pending, model.selectedPeopleInfo.state != .pending { break }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(nanoseconds: 200_000_000)
            host.layoutSubtreeIfNeeded()
        }

        func close() {
            model.shutDown()
            window.orderOut(nil)
            library.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
    }

    private enum SceneError: Error { case image }

    // MARK: - Fenêtre

    private func mount(_ model: AppModel) async throws -> (NSWindow, NSHostingView<AnyView>) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
        try await settle(view)
        return (window, view)
    }

    private func settle(_ view: NSView) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 250_000_000)
        view.layoutSubtreeIfNeeded()
    }

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    private func reveal(_ target: NSView) {
        guard let scroll = target.enclosingScrollView else { return }
        let clip = scroll.contentView
        let before = target.convert(target.bounds, to: nil).minY
        guard before < 40 || before > 580 else { return }
        var origin = clip.bounds.origin
        origin.y += 200
        clip.scroll(to: origin)
        scroll.reflectScrolledClipView(clip)
        let afterPlus = target.convert(target.bounds, to: nil).minY
        if abs(afterPlus - 200) > abs(before - 200) {
            origin.y -= 400
            clip.scroll(to: origin)
            scroll.reflectScrolledClipView(clip)
        }
    }

    private func click(_ target: NSView?, in window: NSWindow, file: StaticString = #filePath, line: UInt = #line) async throws {
        let target = try XCTUnwrap(target, "cible du clic absente", file: file, line: line)
        reveal(target)
        try await Task.sleep(nanoseconds: 50_000_000)
        window.contentView?.layoutSubtreeIfNeeded()
        let area = frame(target)
        let point = CGPoint(x: area.minX + 16, y: area.midY)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ), file: file, line: line)
            window.sendEvent(event)
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        window.contentView?.layoutSubtreeIfNeeded()
    }

    /// Le menu suit le clic jusqu'à un mouseUp. On l'envoie pendant le suivi pour ne pas bloquer le test.
    private func clickTracking(_ target: NSView?, in window: NSWindow, file: StaticString = #filePath, line: UInt = #line) async throws {
        let target = try XCTUnwrap(target, "cible du clic absente", file: file, line: line)
        reveal(target)
        try await Task.sleep(nanoseconds: 50_000_000)
        window.contentView?.layoutSubtreeIfNeeded()
        let area = frame(target)
        let point = CGPoint(x: area.midX, y: area.midY)
        let up = try XCTUnwrap(NSEvent.mouseEvent(
            with: .leftMouseUp, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ), file: file, line: line)
        let down = try XCTUnwrap(NSEvent.mouseEvent(
            with: .leftMouseDown, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ), file: file, line: line)
        var tracked: NSMenu?
        let token = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil
        ) { note in
            tracked = note.object as? NSMenu
        }
        defer { NotificationCenter.default.removeObserver(token) }
        let timer = Timer(timeInterval: 0.12, repeats: false) { _ in
            let items = (tracked?.items ?? self.menuItems(in: window.contentView ?? target))
                .filter { !$0.isSeparatorItem }
            if !items.isEmpty {
                self.capturedMenu = items.map { ($0.title, $0.isEnabled) }
            }
            tracked?.cancelTracking()
            NSApp.postEvent(up, atStart: true)
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        window.sendEvent(down)
        timer.invalidate()
        try await Task.sleep(nanoseconds: 80_000_000)
    }

    private var capturedMenu: [(title: String, enabled: Bool)] = []

    private func key(_ code: UInt16, in window: NSWindow) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
                isARepeat: false, keyCode: code
            )!
            window.sendEvent(event)
        }
    }

    private func focus(_ marker: NSView, in window: NSWindow) throws {
        var view: NSView? = marker
        while let current = view {
            if window.makeFirstResponder(current) { return }
            view = current.superview
        }
        XCTFail("aucun répondeur pour le repliage")
    }

    private func markers(_ name: String, in root: NSView) -> [LayoutMarker.MarkerView] {
        find(LayoutMarker.MarkerView.self, in: root).filter { $0.accessibilityIdentifier() == name }
    }

    private func marker(_ name: String, in root: NSView) -> LayoutMarker.MarkerView? { markers(name, in: root).first }

    private func value(_ name: String, in root: NSView) -> String? {
        marker(name, in: root)?.accessibilityValue() as? String
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }

    private func deep(_ identifier: String, in root: NSView) -> NSView? {
        if root.accessibilityIdentifier() == identifier { return root }
        for sub in root.subviews {
            if let found = deep(identifier, in: sub) { return found }
        }
        return nil
    }

    private func column(containing marker: NSView, in root: NSView) -> CGRect? {
        var view: NSView? = marker
        while let current = view {
            if abs(current.bounds.width - 340) < 2 { return frame(current) }
            view = current.superview
        }
        return nil
    }

    private func button(containing marker: NSView) -> NSButton? {
        var view: NSView? = marker
        while let current = view {
            if let button = current as? NSButton { return button }
            view = current.superview
        }
        return nil
    }

    private func announced(in root: NSView) -> [String] {
        var texts: [String] = []
        var seen = Set<ObjectIdentifier>()
        func visit(_ object: AnyObject) {
            guard seen.insert(ObjectIdentifier(object)).inserted else { return }
            if let view = object as? NSView {
                if let field = view as? NSTextField, !field.stringValue.isEmpty { texts.append(field.stringValue) }
                if let button = view as? NSButton, !button.title.isEmpty { texts.append(button.title) }
                if let label = view.accessibilityLabel(), !label.isEmpty { texts.append(label) }
                if let value = view.accessibilityValue() as? String, !value.isEmpty { texts.append(value) }
                view.subviews.forEach { visit($0) }
                for child in view.accessibilityChildren() ?? [] {
                    guard let child = child as? AnyObject else { continue }
                    visit(child)
                }
            } else if let element = object as? NSAccessibilityElement {
                if let label = element.accessibilityLabel(), !label.isEmpty { texts.append(label) }
                if let value = element.accessibilityValue() as? String, !value.isEmpty { texts.append(value) }
                for child in element.accessibilityChildren() ?? [] {
                    guard let child = child as? AnyObject else { continue }
                    visit(child)
                }
            }
        }
        visit(root)
        return texts
    }

    private func assertNoFalseEmpty(_ texts: [String], file: StaticString = #filePath, line: UInt = #line) {
        let blob = texts.joined(separator: "\n")
        let stripped = blob.replacingOccurrences(of: "Aucun mot-clé lu", with: "")
        XCTAssertFalse(stripped.contains("Aucun mot-clé"), file: file, line: line)
        XCTAssertFalse(blob.contains("Dans aucune collection."), file: file, line: line)
        XCTAssertFalse(blob.contains("Aucune personne inscrite"), file: file, line: line)
    }

    private func menuItems(in root: NSView) -> [NSMenuItem] {
        var items: [NSMenuItem] = []
        func walk(_ view: NSView) {
            if let popup = view as? NSPopUpButton { items += popup.itemArray }
            if let button = view as? NSButton, let menu = button.menu { items += menu.items }
            view.subviews.forEach(walk)
        }
        walk(root)
        for window in NSApp.windows {
            if let content = window.contentView { walk(content) }
        }
        return items.filter { !$0.isSeparatorItem }
    }

    private func menuTitles(in root: NSView) -> [String] { menuItems(in: root).map(\.title) }
}
