import AppKit
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Slice 096 : sonde du pont SwiftUI → AppKit, écrite **avant** tout code de production (risques 1 et 2 de la spec).
/// Une vue de test seulement, dans un `NSWindow` ordinaire. Elle éprouve aussi les aides partagées `WindowChrome` :
/// - la barre, le titre et le sous-titre arrivent dans la fenêtre (sans réglage de `sceneBridgingOptions`) ;
/// - un `LayoutMarker` posé dans un élément de la barre se trouve depuis le cadre de la fenêtre, dans la bande
///   de la barre, et un vrai clic l'atteint ;
/// - un `Menu` natif de la barre (sur macOS 14 : un `NSPopUpButton` que SwiftUI remplit à l'ouverture) montre la
///   coche du système sur l'option courante, et choisir une autre option change la valeur liée.
@MainActor
final class ToolbarBridgingChromeTests: XCTestCase {
    private var window: NSWindow?
    private var previousAppearance: NSAppearance?

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        if let previousAppearance { NSApp.appearance = previousAppearance }
    }

    func testTheHostingViewPublishesTitleSubtitleAndToolbarItemsThatAClickReaches() async throws {
        let state = ProbeState()
        let (window, view) = mount(state)
        try await settle(window)

        XCTAssertNotNil(window.toolbar, "le pont ne publie pas de barre")
        XCTAssertEqual(window.title, "Titre sonde")
        XCTAssertEqual(window.subtitle, "Sous-titre sonde")

        let button = try XCTUnwrap(WindowChrome.marker("probe-button", around: view), WindowChrome.describeToolbar(of: window))
        let field = try XCTUnwrap(WindowChrome.marker("probe-field", around: view))
        XCTAssertTrue(WindowChrome.isInToolbar(button), "le bouton est dans la bande de la barre : \(WindowChrome.frame(button))")
        XCTAssertLessThan(WindowChrome.frame(field).maxX, WindowChrome.frame(button).minX + 1, "l'ordre du groupe est respecté")
        XCTAssertNil(WindowChrome.markers("probe-button", around: view).first { !WindowChrome.isInsideWindow($0) })

        WindowChrome.click(button)
        try await settle(window)
        XCTAssertEqual(state.taps, 1, "un vrai clic atteint le bouton de la barre")
    }

    func testANativeToolbarMenuShowsTheCheckAndItsChoiceChangesTheValue() async throws {
        let state = ProbeState()
        let (window, _) = mount(state)
        try await settle(window)

        func popUp() throws -> NSPopUpButton {
            try XCTUnwrap(WindowChrome.toolbarPopUp(labeled: "Trier sonde", in: window), WindowChrome.describeToolbar(of: window))
        }
        var seen = WindowChrome.openMenu(try popUp())
        XCTAssertEqual(seen.map(\.title), ["Croissant sonde", "Décroissant sonde"], "options lues menu ouvert")
        XCTAssertEqual(seen.map(\.checked), [true, false], "l'option courante porte la coche du système")

        WindowChrome.choose("Décroissant sonde", in: try popUp())
        try await settle(window)
        XCTAssertEqual(state.sort, 1, "choisir une option change la valeur")

        seen = WindowChrome.openMenu(try popUp())
        XCTAssertEqual(seen.map(\.checked), [false, true], "la coche suit le choix")
    }

    // MARK: - Montage

    private func mount(_ state: ProbeState) -> (NSWindow, NSView) {
        _ = NSApplication.shared
        previousAppearance = NSApp.appearance
        NSApp.appearance = NSAppearance(named: .darkAqua)
        let window = NSWindow(
            contentRect: NSRect(x: 120, y: 80, width: 1020, height: 640),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: ProbeView(state: state))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        self.window = window
        return (window, view)
    }

    private func settle(_ window: NSWindow) async throws {
        window.contentView?.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 300_000_000)
        window.contentView?.superview?.layoutSubtreeIfNeeded()
    }
}

// MARK: - Vue de sonde (code de test seulement)

@MainActor
private final class ProbeState: ObservableObject {
    @Published var taps = 0
    @Published var sort = 0
    @Published var text = ""
}

private struct ProbeView: View {
    @ObservedObject var state: ProbeState

    var body: some View {
        NavigationSplitView {
            List { Text("Bibliothèque sonde") }
        } detail: {
            Text("Contenu sonde")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle("Titre sonde")
                .navigationSubtitle("Sous-titre sonde")
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        TextField("Rechercher sonde", text: $state.text)
                            .frame(width: 200)
                            .background(LayoutMarker(name: "probe-field"))
                        Button("Bouton sonde") { state.taps += 1 }
                            .background(LayoutMarker(name: "probe-button"))
                        Menu("Trier sonde") {
                            Picker("Trier sonde", selection: $state.sort) {
                                Text("Croissant sonde").tag(0)
                                Text("Décroissant sonde").tag(1)
                            }
                            .pickerStyle(.inline)
                        }
                    }
                }
        }
        .frame(minWidth: 1020, minHeight: 640)
    }
}
