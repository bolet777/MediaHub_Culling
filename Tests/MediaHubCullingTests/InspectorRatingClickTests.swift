import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Clics réels sur les étoiles de l'inspecteur. Le modèle n'est pas appelé à la place du bouton.
@MainActor
final class InspectorRatingClickTests: XCTestCase {
    func testASinglePhotoStarClickSetsTheRatingAndClickingOneAgainClearsIt() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let path = "2024/03/a.jpg"
        try host.select([path])
        let id = try host.id(path)
        let scene = try Scene(model: host.model)
        defer { scene.close() }
        scene.settle()

        XCTAssertTrue(scene.contains(DecisionCommandID.panel), "une photo montre le panneau simple")
        XCTAssertFalse(scene.contains("group-panel"))
        let click = scene.click(DecisionCommandID.star(4))
        // Slice 089 : l'étoile est visible au retour du clic ; la décision suit par son observation.
        await scene.waitUntil(host) { host.model.notes.ratings[id]?.value == 4 && host.model.decisionState.decisions[id] == .keep }
        XCTAssertEqual(host.model.notes.ratings[id]?.value, 4, click)
        XCTAssertEqual(host.model.decisionState.decisions[id], .keep, "la première étoile conserve la photo")
        XCTAssertEqual(host.model.selectedPhotoID, id, "la note n'avance pas")

        let down = scene.click(DecisionCommandID.star(1))
        await scene.waitUntil(host) { host.model.notes.ratings[id]?.value == 1 }
        XCTAssertEqual(host.model.notes.ratings[id]?.value, 1, down)

        let clear = scene.click(DecisionCommandID.star(1))
        await scene.waitUntil(host) { host.model.notes.ratings[id] == nil && host.model.decisionState.decisions[id] == .keep }
        XCTAssertNil(host.model.notes.ratings[id], clear)
        XCTAssertEqual(host.model.decisionState.decisions[id], .keep, "retirer la note ne retire pas la décision")
    }

    func testAMixedSelectionClickAppliesOneRatingAndDoesNotReadTheMixAsOneStar() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let rated = "2024/03/a.jpg"
        let plain = "2024/03/b.jpg"
        try host.select([rated])
        host.model.rate(PhotoRating(2))
        let ids = try [rated, plain].map { try host.id($0) }
        await host.waitUntil { host.model.notes.ratings[ids[0]]?.value == 2 }
        try host.select([rated, plain])
        let scene = try Scene(model: host.model)
        defer { scene.close() }
        scene.settle()

        let phrase = "Notes variées : 2 étoiles : 1 · sans note : 1"
        XCTAssertTrue(scene.contains("group-panel"))
        XCTAssertEqual(scene.text(DecisionCommandID.noteStatus), phrase, scene.outline())
        XCTAssertEqual(scene.markerEnabled(DecisionCommandID.star(1)), true, "le mélange reste modifiable")
        XCTAssertEqual(scene.markerEnabled(DecisionCommandID.star(4)), true)
        XCTAssertNotEqual(scene.value(DecisionCommandID.star(1)), DecisionChoiceCopy.selected)

        let click = scene.click(DecisionCommandID.star(1))
        await scene.waitUntil(host) { ids.allSatisfy { host.model.notes.ratings[$0]?.value == 1 } }
        XCTAssertEqual(host.model.notes.ratings[ids[0]]?.value, 1, click)
        XCTAssertEqual(host.model.notes.ratings[ids[1]]?.value, 1, click)

        scene.settle()
        let clear = scene.click(DecisionCommandID.star(1))
        await scene.waitUntil(host) { ids.allSatisfy { host.model.notes.ratings[$0] == nil } }
        XCTAssertNil(host.model.notes.ratings[ids[0]], clear)
        XCTAssertNil(host.model.notes.ratings[ids[1]], clear)
    }

    func testAGroupedPairClickRatesBothMembersLocallyAndLeavesTheDNGBytes() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("a.jpg")
        let dngURL = try host.library.addFile("a.dng", contents: "pas un DNG d'appareil")
        await host.open(photos: 2, displayed: 1)
        let jpeg = try host.id("a.jpg")
        let dng = try host.id("a.dng")
        let before = try Data(contentsOf: dngURL)
        let notesBefore = host.model.selectedLibrary?.notesWriteEnabled
        let decisionsBefore = host.model.selectedLibrary?.decisionsWriteEnabled

        host.model.applySelection(SelectionState(order: [jpeg], anchor: jpeg))
        host.model.showSeparately()
        host.model.applySelection(SelectionState(order: [jpeg], anchor: jpeg))
        host.model.rate(PhotoRating(2))
        await host.waitUntil { host.model.notes.ratings[jpeg]?.value == 2 && host.model.notes.ratings[dng] == nil }
        host.model.regroup()
        XCTAssertEqual(Set(host.model.actionTargetPhotoIDs()), [jpeg, dng])
        XCTAssertEqual(host.model.notes.ratings[jpeg]?.value, 2)
        XCTAssertNil(host.model.notes.ratings[dng])

        let scene = try Scene(model: host.model)
        defer { scene.close() }
        scene.settle()
        XCTAssertTrue(scene.contains("group-panel"))
        XCTAssertEqual(
            scene.text(DecisionCommandID.noteStatus),
            "Notes différentes : JPEG 2 étoiles · DNG sans note",
            scene.outline()
        )
        XCTAssertEqual(scene.markerEnabled(DecisionCommandID.star(4)), true)

        let click = scene.click(DecisionCommandID.star(4))
        await scene.waitUntil(host) {
            host.model.notes.ratings[jpeg]?.value == 4 && host.model.notes.ratings[dng]?.value == 4
        }
        XCTAssertEqual(host.model.notes.ratings[jpeg]?.value, 4, click)
        XCTAssertEqual(host.model.notes.ratings[dng]?.value, 4, click)
        XCTAssertEqual(try Data(contentsOf: dngURL), before)
        XCTAssertFalse(FileManager.default.fileExists(atPath: dngURL.deletingPathExtension().appendingPathExtension("xmp").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dngURL.appendingPathExtension("xmp").path))
        XCTAssertEqual(host.model.selectedLibrary?.notesWriteEnabled, notesBefore)
        XCTAssertEqual(host.model.selectedLibrary?.decisionsWriteEnabled, decisionsBefore)
    }

    func testAFilterThatHidesOneMemberKeepsThatMemberUnchanged() async throws {
        let host = try CapturePairTestHost()
        defer { host.close() }
        try host.library.addImage("a.jpg")
        try host.library.addFile("a.dng", contents: "pas un DNG d'appareil")
        try host.library.addImage("seul.jpg")
        await host.open(photos: 3, displayed: 2)
        let jpeg = try host.id("a.jpg")
        let dng = try host.id("a.dng")
        let other = try host.id("seul.jpg")
        host.model.applySelection(SelectionState(order: [jpeg], anchor: jpeg))
        host.model.showSeparately()
        host.model.applySelection(SelectionState(order: [jpeg], anchor: jpeg))
        host.model.rate(PhotoRating(2))
        await host.waitUntil { host.model.notes.ratings[jpeg]?.value == 2 && host.model.notes.ratings[dng] == nil }
        host.model.regroup()
        XCTAssertNil(host.model.notes.ratings[dng])
        host.model.toggleFormatFilter(.jpeg)
        await host.waitUntil { host.model.actionTargetPhotoIDs() == [jpeg] }

        let scene = try Scene(model: host.model)
        defer { scene.close() }
        scene.settle()
        XCTAssertFalse(scene.contains("group-panel"), "le membre écarté ne laisse pas le panneau de groupe")
        XCTAssertTrue(scene.contains(DecisionCommandID.panel))

        let click = scene.click(DecisionCommandID.star(5))
        await scene.waitUntil(host) { host.model.notes.ratings[jpeg]?.value == 5 }
        XCTAssertEqual(host.model.notes.ratings[jpeg]?.value, 5, click)
        XCTAssertNil(host.model.notes.ratings[dng])
        XCTAssertNil(host.model.notes.ratings[other])
    }

    /// Même panneau, dans une fenêtre aux attributs de l'application : barre de titre
    /// fondue, contenu pleine taille, taille de la fenêtre ouverte. Le clic passe
    /// par `NSApp.sendEvent`, pas seulement par la fenêtre.
    func testTheOpenWindowChromeStillDeliversAMixedStarClick() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let rated = "2024/03/a.jpg"
        let plain = "2024/03/b.jpg"
        try host.select([rated])
        host.model.rate(PhotoRating(2))
        let ids = try [rated, plain].map { try host.id($0) }
        await host.waitUntil { host.model.notes.ratings[ids[0]]?.value == 2 }
        try host.select([rated, plain])
        let scene = try Scene(model: host.model, size: NSSize(width: 1428, height: 876), appChrome: true)
        defer { scene.close() }
        scene.settle()

        let phrase = "Notes variées : 2 étoiles : 1 · sans note : 1"
        XCTAssertEqual(scene.text(DecisionCommandID.noteStatus), phrase, scene.outline())
        let map = scene.coverage(DecisionCommandID.star(1))
        let click = scene.click(DecisionCommandID.star(4), route: .application)
        await scene.waitUntil(host) { ids.allSatisfy { host.model.notes.ratings[$0]?.value == 4 } }
        XCTAssertEqual(host.model.notes.ratings[ids[0]]?.value, 4, map + "\n" + click)
        XCTAssertEqual(host.model.notes.ratings[ids[1]]?.value, 4, map + "\n" + click)
    }
}

@MainActor
private final class Scene {
    let window: NSWindow
    let view: NSHostingView<AnyView>
    private let previousAppearance: NSAppearance?

    init(model: AppModel, size: NSSize = NSSize(width: 1020, height: 640), appChrome: Bool = false) throws {
        _ = NSApplication.shared
        var mask: NSWindow.StyleMask = [.titled, .resizable, .closable]
        if appChrome { mask.insert(.fullSizeContentView) }
        window = NSWindow(
            contentRect: NSRect(x: 200, y: 80, width: size.width, height: size.height),
            styleMask: mask, backing: .buffered, defer: false
        )
        previousAppearance = NSApp.appearance
        if appChrome {
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.toolbar = nil
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model)
                .frame(minWidth: size.width, minHeight: size.height)
                .preferredColorScheme(.dark)
                .toolbar(.hidden, for: .windowToolbar)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(size)
    }

    func close() {
        window.orderOut(nil)
        NSApp.appearance = previousAppearance
    }

    func settle() {
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        view.layoutSubtreeIfNeeded()
        reveal()
    }

    func waitUntil(_ host: SelectionTestHost, _ condition: @MainActor () -> Bool) async {
        await host.waitUntil(condition)
    }

    func waitUntil(_ host: CapturePairTestHost, _ condition: @MainActor () -> Bool) async {
        await host.waitUntil(condition)
    }

    func text(_ identifier: String) -> String {
        if let label = semantic(identifier)?.label, !label.isEmpty { return label }
        var found = ""
        func walk(_ view: NSView) {
            if found.isEmpty, view.accessibilityIdentifier() == identifier {
                if let field = view as? NSTextField, !field.stringValue.isEmpty { found = field.stringValue }
                if let button = view as? NSButton, !button.title.isEmpty { found = button.title }
            }
            if found.isEmpty { view.subviews.forEach(walk) }
        }
        walk(view)
        return found
    }

    func value(_ identifier: String) -> String {
        semantic(identifier)?.value ?? ""
    }

    func contains(_ identifier: String) -> Bool {
        !markers(identifier).isEmpty
    }

    func markerEnabled(_ identifier: String) -> Bool? {
        markers(identifier).first?.markerEnabled
    }

    enum ClickRoute { case window, application }

    /// Clic au centre du repère, sans `performClick` ni pression d'accessibilité.
    func click(_ identifier: String, route: ClickRoute = .window) -> String {
        reveal()
        guard let marker = markers(identifier).max(by: { area($0) < area($1) }) else {
            return "\(identifier) introuvable \(outline())"
        }
        marker.scrollToVisible(marker.bounds)
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        let windowRect = marker.convert(marker.bounds, to: nil)
        let point = CGPoint(x: windowRect.midX, y: windowRect.midY)
        let local = view.convert(point, from: nil)
        let hit = view.hitTest(local)
        let info = "\(identifier) route \(route) cadre \(windowRect) touche \(describe(hit)) activé \(marker.markerEnabled.map(String.init) ?? "nil")"
        guard let down = event(.leftMouseDown, at: point), let up = event(.leftMouseUp, at: point) else {
            return info + " événement impossible"
        }
        switch route {
        case .window:
            window.sendEvent(down)
            window.sendEvent(up)
        case .application:
            NSApp.sendEvent(down)
            NSApp.sendEvent(up)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        return info
    }

    func coverage(_ identifier: String) -> String {
        let sample = samples(identifier)
        let inside = sample.filter(\.inside).count
        let kinds = Dictionary(grouping: sample, by: \.kind).map { "\($0.key): \($0.value.count)" }.sorted()
        return "\(identifier) \(inside)/\(sample.count) dans le repère [\(kinds.joined(separator: ", "))]"
    }

    private struct Sample {
        var inside: Bool
        var kind: String
    }

    private func samples(_ identifier: String) -> [Sample] {
        reveal()
        guard let marker = markers(identifier).max(by: { area($0) < area($1) }) else { return [] }
        marker.scrollToVisible(marker.bounds)
        view.layoutSubtreeIfNeeded()
        let rect = marker.convert(marker.bounds, to: nil)
        var found: [Sample] = []
        for row in 0 ..< 5 {
            for column in 0 ..< 5 {
                let point = CGPoint(
                    x: rect.minX + rect.width * (CGFloat(column) + 0.5) / 5,
                    y: rect.minY + rect.height * (CGFloat(row) + 0.5) / 5
                )
                let hit = view.hitTest(view.convert(point, from: nil))
                found.append(Sample(inside: owns(hit, marker: marker), kind: kind(of: hit)))
            }
        }
        return found
    }

    private func owns(_ hit: NSView?, marker: NSView) -> Bool {
        var current = hit
        while let view = current {
            if view === marker { return true }
            current = view.superview
        }
        return false
    }

    private func kind(of hit: NSView?) -> String {
        guard let hit else { return "rien" }
        let ident = hit.accessibilityIdentifier()
        if !ident.isEmpty { return ident }
        return String(describing: type(of: hit))
    }

    func outline() -> String {
        let names = gathered().map(\.identifier).filter { !$0.isEmpty }
        return names.prefix(30).joined(separator: ", ")
    }

    private func reveal() {
        view.layoutSubtreeIfNeeded()
        let anchor = markers(DecisionCommandID.star(3)).first
            ?? markers("group-panel").first
            ?? markers(DecisionCommandID.panel).first
        anchor?.scrollToVisible(anchor?.bounds ?? .zero)
        view.layoutSubtreeIfNeeded()
    }

    private func event(_ type: NSEvent.EventType, at point: CGPoint) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, eventNumber: 1, clickCount: 1, pressure: 1
        )
    }

    private func describe(_ hit: NSView?) -> String {
        guard let hit else { return "rien" }
        var chain: [String] = []
        var current: NSView? = hit
        while let view = current, chain.count < 6 {
            let ident = view.accessibilityIdentifier()
            let name = ident.isEmpty ? String(describing: type(of: view)) : ident
            let enabled = (view as? NSControl)?.isEnabled
            chain.append(enabled.map { "\(name):\($0)" } ?? name)
            current = view.superview
        }
        return chain.joined(separator: " < ")
    }

    private func markers(_ identifier: String) -> [LayoutMarker.MarkerView] {
        var found: [LayoutMarker.MarkerView] = []
        func walk(_ view: NSView) {
            if let marker = view as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == identifier {
                found.append(marker)
            }
            view.subviews.forEach(walk)
        }
        walk(view)
        return found
    }

    private func marker(_ identifier: String) -> LayoutMarker.MarkerView? {
        markers(identifier).first
    }

    private func area(_ view: NSView) -> CGFloat {
        view.bounds.width * view.bounds.height
    }

    private struct AccessNode {
        var identifier: String
        var label: String
        var value: String
        var isMarker: Bool
    }

    private func semantic(_ identifier: String) -> AccessNode? {
        let matches = gathered().filter { $0.identifier == identifier }
        return matches.first { !$0.isMarker && !$0.label.isEmpty }
            ?? matches.first { !$0.label.isEmpty }
            ?? matches.first { !$0.isMarker }
            ?? matches.first
    }

    private func gathered() -> [AccessNode] {
        var seen = Set<ObjectIdentifier>()
        var found: [AccessNode] = []
        func visit(_ object: AnyObject) {
            guard seen.insert(ObjectIdentifier(object)).inserted else { return }
            if let view = object as? NSView {
                found.append(AccessNode(
                    identifier: view.accessibilityIdentifier(),
                    label: view.accessibilityLabel() ?? "",
                    value: accessText(view.accessibilityValue()),
                    isMarker: view is LayoutMarker.MarkerView
                ))
                view.subviews.forEach { visit($0) }
                for child in view.accessibilityChildren() ?? [] {
                    visit(child as AnyObject)
                }
            } else if let element = object as? NSAccessibilityElement {
                found.append(AccessNode(
                    identifier: element.accessibilityIdentifier() ?? "",
                    label: element.accessibilityLabel() ?? "",
                    value: accessText(element.accessibilityValue()),
                    isMarker: false
                ))
                for child in element.accessibilityChildren() ?? [] {
                    visit(child as AnyObject)
                }
            }
        }
        visit(view)
        return found
    }

    private func accessText(_ raw: Any?) -> String {
        if let text = raw as? String { return text }
        if let text = raw as? NSString { return text as String }
        return ""
    }
}
