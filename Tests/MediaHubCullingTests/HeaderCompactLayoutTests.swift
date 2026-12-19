import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Mesure de l'en-tête (recherche par contenu, bandeau faible, bande de période) avant et après la slice 056.
@MainActor
final class HeaderCompactLayoutTests: XCTestCase {
    func testCaptureScenarioPrintsHeaderClusterHeight() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        host.model.selectPeriod(.month(year: 2024, month: 3))
        await host.waitUntil { host.model.viewScope.activePeriod != nil }
        let controller = makeWeakController(photos: host.model.photos)
        controller.validate(description: "eau", readiness: .ready, libraryOnline: true)
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if case .result = controller.state { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        guard case .result = controller.state else {
            return XCTFail("résultat faible attendu, état \(controller.state)")
        }
        host.model.replaceContentSearchControllerForTests(controller)
        host.model.applySemanticModelReadiness(.ready)
        host.model.applyContentSearchModelAvailability(.ready)
        host.model.setFilterSearchMode(.content)
        host.model.setContentSearchDraftText("eau")

        let scene = HeaderMeasureScene(model: host.model, size: NSSize(width: 1280, height: 800))
        defer { scene.close() }
        try await scene.settle()

        let header = try XCTUnwrap(scene.marker("library-header"), "en-tête absent")
        let search = try XCTUnwrap(scene.marker("filter-search-field"), "champ absent")
        let chips = try XCTUnwrap(scene.marker("filter-chips"), "pastilles absentes")
        let period = try XCTUnwrap(scene.marker("keyword-filter-bar"), "bande de période absente")
        let headerFrame = scene.frame(header)
        let searchFrame = scene.frame(search)
        let chipsFrame = scene.frame(chips)
        let periodFrame = scene.frame(period)
        let cluster = headerFrame.union(periodFrame)
        // Slice 096 : le champ est dans la barre d'outils. Le vide mesuré va du haut du contenu (sous la barre)
        // aux pastilles.
        XCTAssertTrue(WindowChrome.isInToolbar(search), "le champ est dans la barre")
        let gap = scene.window.contentLayoutRect.maxY - chipsFrame.maxY
        let clears = scene.markers(named: "filters-clear-all").count
        let contentClears = scene.markers(named: "content-search-clear").count
        let banner = scene.marker("content-search-weak-banner")
        let filters = scene.marker("filters-button").map { scene.frame($0) }
        let weak = banner.map { scene.frame($0) }
        print(
            "HEADER_CLUSTER height=\(cluster.height) header=\(headerFrame.height) gap=\(gap) "
                + "clears=\(clears) contentClears=\(contentClears) "
                + "banner=\(weak?.height ?? -1) period=\(periodFrame.height) "
                + "search=\(searchFrame) chips=\(chipsFrame) filters=\(String(describing: filters)) weak=\(String(describing: weak)) "
                + "panel=\(String(describing: host.model.contentSearchState.contentSearchPanelPresentation))"
        )
        XCTAssertEqual(clears, 1, "un seul Tout effacer")
        XCTAssertEqual(contentClears, 0, "l'effacement de la recherche n'est plus sur la rangée nominale")
        XCTAssertNotNil(banner, "bandeau faible")
        XCTAssertNotNil(scene.marker("content-search-show-despite"))
        XCTAssertLessThan(gap, 16, "le vide entre le haut du contenu et les pastilles dépasse l'espacement de 8 pt")
        XCTAssertLessThan(cluster.height, 274, "la hauteur \(cluster.height) n'est pas sous les 274 pt d'avant")
        let show = try XCTUnwrap(scene.marker("content-search-show-despite"))
        let bannerFrame = scene.frame(try XCTUnwrap(banner))
        let showFrame = scene.frame(show)
        XCTAssertGreaterThan(showFrame.minX, bannerFrame.midX, "le bouton est à droite du texte")
        XCTAssertTrue(bannerFrame.insetBy(dx: -1, dy: -1).contains(showFrame), "le bouton sort de la carte")
    }

    func testWeakBannerPutsTheButtonUnderTheTextWhenNarrow() async throws {
        let host = try await captureModel()
        defer { host.close() }
        for language in [AppLanguage.fr, AppLanguage.en] {
            L10n.resetForTests()
            AppLanguage.apply(language)
            let scene = FixedWidthScene(width: 300) {
                ContentSearchStatusLine(model: host.model, includeOuterBanner: true, includeNominalRow: false)
                    .frame(width: 300, alignment: .leading)
            }
            defer { scene.close() }
            try await scene.settle()
            let banner = try XCTUnwrap(scene.marker("content-search-weak-banner"), "carte absente en \(language)")
            let button = try XCTUnwrap(scene.marker("content-search-show-despite"), "bouton absent en \(language)")
            let bannerFrame = scene.frame(banner)
            let buttonFrame = scene.frame(button)
            XCTAssertGreaterThan(buttonFrame.midY, bannerFrame.midY + 8, "\(language) : le bouton devrait passer sous le texte")
            XCTAssertLessThan(buttonFrame.minX, bannerFrame.midX, "\(language) : le bouton reste à gauche, sous le texte")
            XCTAssertTrue(bannerFrame.insetBy(dx: -1, dy: -1).contains(buttonFrame), "\(language) : débordement")
            XCTAssertEqual(banner.accessibilityLabel(), ContentSearchText.WeakMatch.bannerTitle)
            XCTAssertEqual(banner.accessibilityValue() as? String, ContentSearchText.WeakMatch.bannerSubtitle)
            L10n.resetForTests()
        }
    }

    func testPeriodBarFitsFrom340To1000InFrenchAndEnglish() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        host.model.selectPeriod(.month(year: 2024, month: 3))
        await host.waitUntil { host.model.viewScope.activePeriod == .month(year: 2024, month: 3) }
        for language in [AppLanguage.fr, AppLanguage.en] {
            L10n.resetForTests()
            AppLanguage.apply(language)
            let expected = PeriodText.bar(
                .month(year: 2024, month: 3),
                shown: host.model.displayedPhotoCount,
                total: host.model.libraryPhotoCount,
                partial: host.model.arePeriodCountsProvisional
            )
            for width in [CGFloat(340), 640, 1000] {
                let scene = FixedWidthScene(width: width) {
                    PeriodBar(model: host.model, selection: .month(year: 2024, month: 3))
                        .frame(width: width, alignment: .leading)
                }
                defer { scene.close() }
                try await scene.settle()
                let text = try XCTUnwrap(scene.marker("scope-bar-text"), "texte absent \(language) \(width)")
                XCTAssertEqual(text.accessibilityLabel(), expected)
                let exit = try XCTUnwrap(scene.marker("scope-exit"))
                XCTAssertEqual(exit.accessibilityLabel(), PeriodText.leave)
                try scene.assertInside(text)
                try scene.assertInside(exit)
            }
            L10n.resetForTests()
        }
    }

    func testEnglishChipRowDoesNotOverflow() async throws {
        let host = try await captureModel()
        defer { host.close() }
        L10n.resetForTests()
        AppLanguage.apply(.en)
        defer { L10n.resetForTests() }
        let scene = HeaderMeasureScene(model: host.model, size: NSSize(width: 1280, height: 800))
        defer { scene.close() }
        try await scene.settle()
        let header = try XCTUnwrap(scene.marker("library-header"))
        for name in ["filters-clear-all", "content-search-details", "content-search-show-despite"] {
            let marker = try XCTUnwrap(scene.marker(name), name)
            let headerFrame = scene.frame(header)
            XCTAssertTrue(headerFrame.insetBy(dx: -2, dy: -2).contains(scene.frame(marker)), "\(name) sort de l'en-tête")
        }
        let exit = try XCTUnwrap(scene.marker("scope-exit"))
        XCTAssertEqual(exit.accessibilityLabel(), PeriodText.leave)
        let period = try XCTUnwrap(scene.marker("keyword-filter-bar"))
        XCTAssertTrue(scene.frame(period).insetBy(dx: -2, dy: -2).contains(scene.frame(exit)))
    }

    func testSearchFailedKeepsClearContentSearch() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let controller = ContentSearchController(
            dependencies: .init(
                tokenizer: HeaderMeasureTokenizer(),
                textEncoder: MockSemanticTextEncoder(),
                vectorSpace: .testMockV1,
                prepareTextEncoder: {},
                rank: { _ in throw HeaderRankError() }
            )
        )
        controller.validate(description: "eau", readiness: .ready, libraryOnline: true)
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if case .failed = controller.state { break }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        guard case .failed = controller.state else {
            return XCTFail("échec attendu, état \(controller.state)")
        }
        host.model.replaceContentSearchControllerForTests(controller)
        host.model.applyContentSearchModelAvailability(.ready)
        host.model.setFilterSearchMode(.content)
        let scene = HeaderMeasureScene(model: host.model, size: NSSize(width: 1280, height: 800))
        defer { scene.close() }
        try await scene.settle()
        let clears = scene.markers(named: "content-search-clear")
        XCTAssertEqual(clears.count, 1, "l'effacement reste dans le bandeau d'erreur")
        let banner = try XCTUnwrap(scene.marker("content-search-priority-banner"))
        XCTAssertTrue(scene.frame(banner).insetBy(dx: -2, dy: -2).contains(scene.frame(clears[0])))
        XCTAssertNil(scene.marker("content-search-status-line"), "pas de rangée nominale sur un échec")
    }
}

private struct HeaderRankError: Error {}

@MainActor
private func captureModel() async throws -> SelectionTestHost {
    let host = try SelectionTestHost()
    await host.open()
    host.model.selectPeriod(.month(year: 2024, month: 3))
    await host.waitUntil { host.model.viewScope.activePeriod != nil }
    let controller = makeWeakController(photos: host.model.photos)
    controller.validate(description: "eau", readiness: .ready, libraryOnline: true)
    let deadline = Date().addingTimeInterval(4)
    while Date() < deadline {
        if case .result = controller.state { break }
        try await Task.sleep(nanoseconds: 20_000_000)
    }
    guard case .result = controller.state else {
        host.close()
        XCTFail("résultat faible attendu, état \(controller.state)")
        return host
    }
    host.model.replaceContentSearchControllerForTests(controller)
    host.model.applySemanticModelReadiness(.ready)
    host.model.applyContentSearchModelAvailability(.ready)
    host.model.setFilterSearchMode(.content)
    host.model.setContentSearchDraftText("eau")
    return host
}

@MainActor
private func makeWeakController(photos: [Photo]) -> ContentSearchController {
    let photos = photos
    let ranked = photos.enumerated().map { index, photo in
        RankedEntry(
            entryIdentity: photo.id,
            analyzedFileID: photo.id,
            rank: index + 1,
            provenance: .own,
            score: 0.01
        )
    }
    let count = max(photos.count, 1)
    let coverage = CoverageReport(entriesInView: count, eligible: count, shown: count)
    return ContentSearchController(
        dependencies: .init(
            tokenizer: HeaderMeasureTokenizer(),
            textEncoder: MockSemanticTextEncoder(),
            vectorSpace: .testMockV1,
            prepareTextEncoder: {},
            rank: { _ in
                ContentSearchRankingOutput(ranked: ranked, coverage: coverage)
            }
        )
    )
}

private struct HeaderMeasureTokenizer: ContentQueryTokenizing {
    func encode(_ text: String) throws -> TokenizedQuery {
        TokenizedQuery(ids: Array(repeating: Int32(1), count: 8), truncated: false, isEmpty: false)
    }
}

@MainActor
private final class HeaderMeasureScene {
    let window: NSWindow
    let view: NSHostingView<AnyView>

    init(model: AppModel, size: NSSize) {
        _ = NSApplication.shared
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .resizable, .closable],
            backing: .buffered,
            defer: false
        )
        // Slice 096 : fenêtre titrée ordinaire ; la barre d'outils unifiée est publiée par la vue.
        view = NSHostingView(rootView: AnyView(AppWindowRoot(model: model)))
        window.contentView = view
        window.setContentSize(size)
    }

    func close() { window.orderOut(nil) }

    func settle() async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 400_000_000)
        view.layoutSubtreeIfNeeded()
    }

    func marker(_ name: String) -> NSView? { markers(named: name).first }

    func markers(named name: String) -> [NSView] {
        var found: [NSView] = []
        func walk(_ node: NSView) {
            if let marker = node as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found.append(marker)
            }
            node.subviews.forEach(walk)
        }
        // Slice 096 : les commandes sont dans la barre d'outils, hors de `contentView` : la recherche part du cadre.
        walk(WindowChrome.root(of: view))
        return found
    }

    func frame(_ marker: NSView) -> CGRect { marker.convert(marker.bounds, to: nil) }
}

@MainActor
private final class FixedWidthScene {
    let window: NSWindow
    let view: NSHostingView<AnyView>

    init(width: CGFloat, @ViewBuilder content: () -> some View) {
        _ = NSApplication.shared
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: 280),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        view = NSHostingView(rootView: AnyView(content()))
        window.contentView = view
        window.setContentSize(NSSize(width: width, height: 280))
    }

    func close() { window.orderOut(nil) }

    func settle() async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        view.layoutSubtreeIfNeeded()
    }

    func marker(_ name: String) -> NSView? {
        var found: NSView?
        func walk(_ node: NSView) {
            if found == nil, let marker = node as? LayoutMarker.MarkerView, marker.accessibilityIdentifier() == name {
                found = marker
            }
            node.subviews.forEach(walk)
        }
        walk(view)
        return found
    }

    func frame(_ marker: NSView) -> CGRect { marker.convert(marker.bounds, to: view) }

    func assertInside(_ marker: NSView, file: StaticString = #filePath, line: UInt = #line) {
        let frame = frame(marker)
        XCTAssertTrue(view.bounds.insetBy(dx: -2, dy: -2).contains(frame), "\(frame) hors \(view.bounds)", file: file, line: line)
    }
}
