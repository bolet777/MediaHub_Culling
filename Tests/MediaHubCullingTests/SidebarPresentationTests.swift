import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Textes, symboles et colonnes de la barre latérale, sans fenêtre.
final class SidebarPresentationTextTests: XCTestCase {
    func testTheSidebarUsesOneSymbolPerKindAndKeepsNeutralPeople() {
        for name in [
            SidebarSymbol.library, SidebarSymbol.collection, SidebarSymbol.person,
            SidebarSymbol.smartTag, SidebarSymbol.smartGear, SidebarSymbol.warning,
        ] {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
        }
        XCTAssertEqual(SidebarSymbol.library, "folder")
        XCTAssertEqual(SidebarSymbol.collection, "rectangle.stack")
        XCTAssertEqual(SidebarSymbol.person, "person.crop.circle.fill")
        XCTAssertEqual(SidebarSymbol.smartTag, "tag")
        XCTAssertEqual(SidebarSymbol.smartGear, "gearshape.fill")
        XCTAssertFalse(SidebarSymbol.smartTag.contains("sparkle"))
        XCTAssertFalse(SidebarSymbol.person.contains("face"))
    }

    func testEmptySectionsSayOnlyWhatIsKnownAndCreationHelpStaysOnThePlusButtons() {
        XCTAssertEqual(ManualCollectionText.emptyState, "Aucune collection")
        XCTAssertEqual(CollectionText.emptyState, "Aucune collection intelligente")
        XCTAssertEqual(PeopleText.none, "Aucune personne trouvée")
        XCTAssertFalse(ManualCollectionText.emptyState.contains("Sélectionnez"))
        XCTAssertFalse(CollectionText.emptyState.contains("Filtrez"))
        XCTAssertTrue(ManualCollectionText.createHelp.contains("Ajouter à une collection"))
        XCTAssertTrue(CollectionText.createHelp.contains("Enregistrer comme collection"))
        XCTAssertEqual(PeopleText.allPeople(12), "Toutes les personnes (12)")
        XCTAssertEqual(PeopleText.emptyLine(provisional: true, limits: .none), PeopleText.reading)
        XCTAssertEqual(PeopleText.emptyLine(provisional: false, limits: .none), PeopleText.none)
        XCTAssertNil(PeopleText.emptyLine(provisional: false, limits: PeopleReadLimits(photosUnread: 2, photosPotentiallyIncomplete: 0)))
        XCTAssertNil(PeopleText.emptyLine(provisional: false, limits: PeopleReadLimits(photosUnread: 0, photosPotentiallyIncomplete: 2)))
    }

    func testTheIncompleteWarningStaysShorterThanItsExplanation() {
        XCTAssertEqual(PeopleText.incompleteCompact(4), "Lecture incomplète · 4 photos")
        XCTAssertEqual(PeopleText.incompleteCompact(1), "Lecture incomplète · 1 photo")
        XCTAssertNotEqual(PeopleText.incompleteCompact(4), PeopleText.incompleteLine(4))
        XCTAssertTrue(PeopleText.incompleteAccessibility(4).contains("potentiellement incomplète"))
        XCTAssertTrue(PeopleText.incompleteAccessibility(4).contains(PeopleText.incompleteCompact(4)))
    }

    func testClickTargetsAndTheMonthRowStillFitAt200Points() {
        XCTAssertGreaterThanOrEqual(SidebarMetrics.chevronWidth, 16)
        XCTAssertGreaterThanOrEqual(SidebarMetrics.libraryChevronHeight, 28)
        XCTAssertGreaterThanOrEqual(SidebarMetrics.yearChevronHeight, 24)
        XCTAssertGreaterThanOrEqual(SidebarMetrics.plusWidth, 22)
        XCTAssertGreaterThanOrEqual(SidebarMetrics.plusHeight, 20)
        XCTAssertEqual(SidebarMetrics.rowLeading, SidebarMetrics.chevronWidth, "la gouttière du chevron aligne les icônes sans les décaler")

        let digits = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        let titleFont = NSFont.systemFont(ofSize: 13)
        func width(_ text: String, _ font: NSFont) -> CGFloat {
            ceil((text as NSString).size(withAttributes: [.font: font]).width)
        }
        let count = width("8 888…", digits)
        let scrollPadding: CGFloat = 20
        let fixed = scrollPadding + SidebarMetrics.rowLeading + SidebarMetrics.iconColumn
            + SidebarMetrics.iconGap + 4 + count + SidebarMetrics.rowTrailing
        XCTAssertLessThan(fixed, 200, "à 200 pt, il reste de la place pour un nom à côté du nombre")
        let month = scrollPadding + PeriodMetrics.monthIndent + 20 + width("Septembre", titleFont)
            + SidebarMetrics.iconGap + 4 + count
        XCTAssertLessThanOrEqual(month, 200, "« Septembre » et son nombre tiennent encore à 200 pt")
    }
}

/// Disposition de la vraie barre, hors écran : largeur, noms longs, sections vides ou garnies,
/// défilement, sélection, filets et zones de clic des chevrons. Pas un rendu graphique.
@MainActor
final class SidebarPresentationLayoutTests: XCTestCase {
    private var library: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var window: NSWindow!
    private var host: NSHostingView<AnyView>!

    override func setUp() async throws {
        _ = NSApplication.shared
        support = FileManager.default.temporaryDirectory.appendingPathComponent("culling-sidebar-\(UUID().uuidString)")
        preferencesName = "culling-test-sidebar-\(UUID().uuidString)"
        library = try TemporaryLibrary(prefix: "culling-sidebar")
    }

    override func tearDown() async throws {
        model?.shutDown()
        if let sheet = window?.attachedSheet { window.endSheet(sheet) }
        window?.orderOut(nil)
        window = nil
        host = nil
        model = nil
        library?.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    func testEmptySectionsSeparatorsMinimumWidthAndChevronTargets() async throws {
        for path in ["2024/01/a.jpg", "2024/06/b.jpg", "2023/03/c.jpg", "note.jpg"] {
            try library.addImage(path, format: .jpeg, width: 16, height: 12)
        }
        try await mount(photoCount: 4)
        let reference = try XCTUnwrap(measure())
        XCTAssertEqual(reference.fitting, CGSize(width: 1020, height: 640))
        XCTAssertGreaterThanOrEqual(reference.sidebar.width, 200)

        let empty = placed()
        XCTAssertEqual(empty.label("sidebar-empty-manual"), "Aucune collection")
        XCTAssertEqual(empty.label("sidebar-empty-smart"), "Aucune collection intelligente")
        XCTAssertEqual(empty.label("sidebar-empty-people"), "Aucune personne trouvée")
        for name in ["sidebar-empty-manual", "sidebar-empty-smart", "sidebar-empty-people"] {
            let line = try XCTUnwrap(empty.first(name))
            XCTAssertLessThanOrEqual(line.frame.height, 32, "\(name) reste une ligne, pas un paragraphe")
            XCTAssertLessThanOrEqual(line.frame.maxX, empty.sidebar.maxX + 1)
        }
        XCTAssertEqual(empty.all("sidebar-separator").count, 4, "collections, intelligentes, personnes, puis notes")
        for name in [
            "note-choice-unrated", "note-choice-at-least-1", "note-choice-at-least-2",
            "note-choice-at-least-3", "note-choice-at-least-4", "note-choice-at-least-5",
            "note-choice-review",
        ] {
            let line = try XCTUnwrap(empty.first(name), name)
            XCTAssertLessThanOrEqual(line.frame.maxX, empty.sidebar.maxX + 1, name)
        }
        XCTAssertEqual(empty.label("note-choice-unrated"), "Sans note, 4 photos")
        XCTAssertEqual(empty.label("note-choice-review"), "À vérifier, 0 photo")
        for line in empty.all("sidebar-separator") {
            XCTAssertLessThanOrEqual(line.frame.height, 2, "filet fin")
            XCTAssertGreaterThan(line.frame.width, 80)
        }
        XCTAssertFalse(empty.labels.contains("Toutes les photos"))
        XCTAssertFalse(empty.labels.contains("Mes favoris"))
        assertPlusButtons(empty)
        try assertChevronTargets(empty)

        let longManual = Self.longSidebarName("Collection très longue")
        let longSmart = Self.longSidebarName("Règle très longue")
        try fillCatalog(manual: longManual, extras: 30, smart: longSmart)
        await waitUntil {
            self.model.collectionLists.manualCollections.contains { $0.collection.name == longManual }
                && self.model.collectionLists.collections.contains { $0.collection.name == longSmart }
                && self.model.libraryRun.activeRun == nil && self.model.libraryRun.keywordIndexing == .idle
                && self.model.libraryRun.discovery == .idle
        }
        _ = await settleMarkers()
        narrowSidebar()
        let filled = placed()
        XCTAssertLessThanOrEqual(filled.sidebar.width, 210, "la barre se réduit à sa largeur minimale")
        XCTAssertNil(filled.first("sidebar-empty-manual"))
        XCTAssertNil(filled.first("sidebar-empty-smart"))
        XCTAssertEqual(filled.label("sidebar-empty-people"), "Aucune personne trouvée")
        XCTAssertGreaterThanOrEqual(filled.sidebar.width, 200)
        assertRowsInside(filled)
        assertColumnsAlign(filled)
        try assertLongNameFits(longManual, in: filled)
        let rule = try XCTUnwrap(filled.all("sidebar-name").first { $0.label == longSmart })
        XCTAssertLessThanOrEqual(rule.frame.maxX, filled.sidebar.maxX - 20, "le nom long est tronqué avant le bord")

        let manual = try XCTUnwrap(model.collectionLists.manualCollections.first { $0.collection.name == longManual })
        model.selectManualCollection(id: manual.id)
        let manualSelected = await settleMarkers()
        XCTAssertEqual(manualSelected.value("sidebar-manual-row", label: longManual), "selected")
        XCTAssertEqual(manualSelected.value("sidebar-library-row", label: model.selectedLibrary?.name ?? ""), "")
        XCTAssertNotEqual(manualSelected.value("sidebar-smart-row", label: longSmart), "selected")

        let smart = try XCTUnwrap(model.collectionLists.collections.first { $0.collection.name == longSmart })
        model.selectCollection(id: smart.id)
        let smartSelected = await settleMarkers()
        XCTAssertEqual(smartSelected.value("sidebar-smart-row", label: longSmart), "selected")
        XCTAssertEqual(smartSelected.value("sidebar-manual-row", label: longManual), "")

        model.selectPeriod(.year(2024))
        let period = await settleMarkers()
        XCTAssertEqual(period.value("sidebar-period-row", label: "2024"), "selected")
        XCTAssertEqual(period.value("sidebar-library-row", label: model.selectedLibrary?.name ?? ""), "")
        model.leaveCollection()
        let libraryAgain = await settleMarkers()
        XCTAssertEqual(libraryAgain.value("sidebar-library-row", label: model.selectedLibrary?.name ?? ""), "selected")
        XCTAssertNotEqual(libraryAgain.value("sidebar-period-row", label: "2024"), "selected")

        // Choisir l'année la déplie. On la replie d'abord pour mesurer l'ouverture.
        if model.periodTree.isYearExpanded(2024) {
            model.periodTree.toggleYear(2024)
            _ = await settleMarkers()
        }
        let beforeMonths = sidebarScrollHeight()
        model.periodTree.toggleYear(2024)
        let months = await settleMarkers()
        XCTAssertNotNil(months.all("sidebar-period-row").first { $0.label == "Janvier" })
        XCTAssertNotNil(months.all("sidebar-period-row").first { $0.label == "Juin" })
        try assertChevronTargets(months)
        XCTAssertGreaterThan(sidebarScrollHeight(), beforeMonths)
        let scrolled = try XCTUnwrap(sidebarScrollView())
        XCTAssertGreaterThan(sidebarScrollHeight(), scrolled.contentView.bounds.height, "les collections et l'arbre dépassent la zone visible")

        model.periodTree.toggleCollapsed()
        let hidden = await settleMarkers()
        XCTAssertTrue(hidden.all("sidebar-year-chevron").isEmpty)
        model.periodTree.toggleCollapsed()
        let shown = await settleMarkers()
        try assertChevronTargets(shown)
        let end = try XCTUnwrap(measure())
        XCTAssertEqual(end.fitting, reference.fitting, "la taille minimale de la fenêtre n'a pas bougé")
        XCTAssertEqual(end.sidebar.width, reference.sidebar.width, accuracy: 40)
    }

    func testPeopleListChevronAndTheIncompleteWarningKeepTheirTargets() async throws {
        try PeopleLibraryFixtures.populate(library)
        try PeopleLibraryFixtures.populateMany(library, people: 4, longNames: true)
        let photos = PeopleLibraryFixtures.photoCount + 5
        try await mount(photoCount: photos)
        await waitUntil {
            self.model.peopleList.readLimits == PeopleReadLimits(photosUnread: 3, photosPotentiallyIncomplete: 4)
                && self.model.peopleList.rows(keeping: self.model.viewScope.activePerson).count > 8
        }
        XCTAssertGreaterThan(model.peopleList.rows(keeping: model.viewScope.activePerson).count, 8)
        XCTAssertEqual(model.peopleList.readLimits.photosPotentiallyIncomplete, 4)
        let reference = try XCTUnwrap(measure())
        _ = await settleMarkers()
        narrowSidebar()
        let collapsed = placed()
        XCTAssertLessThanOrEqual(collapsed.sidebar.width, 210, "la barre se réduit à sa largeur minimale")
        XCTAssertNil(collapsed.first("sidebar-empty-people"), "des personnes sont connues : pas de phrase d'absence")
        let unread = try XCTUnwrap(collapsed.first("sidebar-unread-warning"))
        XCTAssertTrue(unread.label.contains("personnes non lues"))
        let warning = try XCTUnwrap(collapsed.first("sidebar-incomplete-warning"))
        XCTAssertEqual(warning.value, PeopleText.incompleteCompact(4))
        XCTAssertEqual(warning.label, PeopleText.incompleteLine(4))
        XCTAssertNotEqual(warning.value, warning.label)
        XCTAssertGreaterThanOrEqual(warning.frame.height, SidebarMetrics.libraryChevronHeight)
        XCTAssertLessThanOrEqual(warning.frame.maxX, collapsed.sidebar.maxX + 1)
        let more = try XCTUnwrap(collapsed.first("sidebar-people-more"))
        XCTAssertEqual(more.label, PeopleText.allPeople(model.peopleList.rows(keeping: model.viewScope.activePerson).count))
        XCTAssertGreaterThanOrEqual(more.frame.height, SidebarMetrics.libraryChevronHeight)
        XCTAssertGreaterThan(more.frame.width, collapsed.sidebar.width * 0.7)
        let chevron = try XCTUnwrap(collapsed.first("sidebar-people-chevron"))
        XCTAssertGreaterThanOrEqual(chevron.frame.width, 16)
        XCTAssertGreaterThan(chevron.frame.midX, more.frame.midX, "le chevron est à droite du titre")
        XCTAssertLessThanOrEqual(chevron.frame.maxX, more.frame.maxX + 1)
        assertColumnsAlign(collapsed)

        let folded = sidebarScrollHeight()
        model.togglePeopleList()
        let expanded = await settleMarkers()
        XCTAssertEqual(expanded.label("sidebar-people-more"), PeopleText.lessPeople)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(expanded.first("sidebar-people-more")).frame.height, SidebarMetrics.libraryChevronHeight)
        XCTAssertGreaterThan(sidebarScrollHeight(), folded)
        let longName = try XCTUnwrap(expanded.all("sidebar-name").first { $0.label.contains("particulièrement long") })
        let count = try XCTUnwrap(expanded.all("sidebar-count").first { abs($0.frame.midY - longName.frame.midY) < 14 })
        XCTAssertLessThanOrEqual(longName.frame.maxX, count.frame.minX + 1)
        XCTAssertLessThanOrEqual(count.frame.maxX, expanded.sidebar.maxX + 1)
        let end = try XCTUnwrap(measure())
        XCTAssertEqual(end.fitting, reference.fitting)
        XCTAssertGreaterThanOrEqual(end.sidebar.width, 200)
    }

    // MARK: - Montage

    private func mount(photoCount: Int) async throws {
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            chooseFolder: { nil }
        )
        await model.start()?.value
        await model.add(folder: library.root)
        await waitUntil { self.model.photos.count == photoCount && self.model.libraryRun.activeRun == nil }
        await waitUntil { self.model.libraryRun.keywordIndexing == .idle && self.model.libraryRun.discovery == .idle }
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false
        )
        host = NSHostingView(rootView: AnyView(
            LibraryWindow(model: model).frame(minWidth: 1020, minHeight: 640).preferredColorScheme(.dark)
        ))
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
        await settle()
    }

    private func fillCatalog(manual longManual: String, extras: Int, smart longSmart: String) throws {
        let catalog = try Catalog(directory: support.appendingPathComponent("catalog"))
        let libraryID = try XCTUnwrap(model.selectedLibraryID)
        try catalog.createManualCollection(libraryID: libraryID, name: longManual)
        for index in 0..<extras {
            try catalog.createManualCollection(libraryID: libraryID, name: String(format: "Série %02d", index))
        }
        try catalog.createSmartCollection(
            libraryID: libraryID, name: longSmart,
            components: ["Lieux", "Architecture", "Sous-mot-clé au nom particulièrement long"]
        )
        model.select(libraryID: libraryID, restart: true)
    }

    private func waitUntil(
        _ condition: @MainActor () -> Bool, timeout: TimeInterval = 20,
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(condition(), "délai dépassé", file: file, line: line)
    }

    /// 80 caractères au plus, sans espace final : le catalogue coupe et rogne les noms.
    private static func longSidebarName(_ seed: String) -> String {
        String(String(repeating: seed + " ", count: 6).prefix(80))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func narrowSidebar() {
        host.layoutSubtreeIfNeeded()
        guard let split = find(NSSplitView.self, in: host).first(where: { ($0.arrangedSubviews.first?.frame.width ?? 0) > 80 })
        else { return }
        split.setPosition(200, ofDividerAt: 0)
        host.layoutSubtreeIfNeeded()
    }

    // MARK: - Mesures

    private struct Geometry: Equatable {
        var fitting: CGSize
        var sidebar: CGRect
    }

    private struct Mark {
        var name: String
        var label: String
        var value: String
        var frame: CGRect
    }

    private struct Placed {
        var sidebar: CGRect
        var marks: [Mark]
        func all(_ name: String) -> [Mark] { marks.filter { $0.name == name } }
        func first(_ name: String) -> Mark? { all(name).first }
        func label(_ name: String) -> String { first(name)?.label ?? "" }
        func value(_ name: String, label: String) -> String { all(name).first { $0.label == label }?.value ?? "" }
        var labels: [String] { marks.map(\.label) }
    }

    private func find<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
        var found: [T] = []
        if let match = view as? T { found.append(match) }
        for sub in view.subviews { found += find(type, in: sub) }
        return found
    }

    private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: nil) }

    private func measure() -> Geometry? {
        host.layoutSubtreeIfNeeded()
        guard let split = find(NSSplitView.self, in: host).first,
              let sidebar = split.arrangedSubviews.first
        else { return nil }
        return Geometry(fitting: host.fittingSize, sidebar: frame(sidebar))
    }

    @discardableResult
    private func settle() async -> Geometry {
        var last = measure()
        var stable = 0
        let deadline = Date().addingTimeInterval(5)
        while stable < 3, Date() < deadline {
            try? await Task.sleep(nanoseconds: 60_000_000)
            let current = measure()
            stable = current == last ? stable + 1 : 0
            last = current
        }
        return last ?? Geometry(fitting: .zero, sidebar: .zero)
    }

    private func sidebarView() -> NSView? {
        find(NSSplitView.self, in: host).first?.arrangedSubviews.first
    }

    /// Tous les marqueurs de la barre, y compris ceux défilés hors de la zone visible.
    /// Le défilement les éloigne de la fenêtre ; il ne les retire pas du document.
    private func placed() -> Placed {
        host.layoutSubtreeIfNeeded()
        let sidebarView = sidebarView()
        let sidebar = sidebarView.map(frame) ?? .zero
        var marks: [Mark] = []
        func walk(_ view: NSView) {
            if let marker = view as? LayoutMarker.MarkerView {
                marks.append(Mark(
                    name: marker.accessibilityIdentifier(),
                    label: marker.accessibilityLabel() ?? "",
                    value: marker.accessibilityValue() as? String ?? "",
                    frame: frame(marker)
                ))
            }
            view.subviews.forEach(walk)
        }
        if let sidebarView { walk(sidebarView) }
        return Placed(sidebar: sidebar, marks: marks)
    }

    private func settleMarkers() async -> Placed {
        await settle()
        return placed()
    }

    private func sidebarScrollView() -> NSScrollView? {
        find(NSScrollView.self, in: host).first { frame($0).maxX < 420 }
    }

    private func sidebarScrollHeight() -> CGFloat {
        host.layoutSubtreeIfNeeded()
        return sidebarScrollView()?.documentView?.frame.height ?? 0
    }

    private func assertPlusButtons(_ placed: Placed, file: StaticString = #filePath, line: UInt = #line) {
        let buttons = placed.all("sidebar-plus")
        XCTAssertGreaterThanOrEqual(buttons.count, 2, file: file, line: line)
        XCTAssertTrue(buttons.contains { $0.value == ManualCollectionText.createHelp }, file: file, line: line)
        XCTAssertTrue(buttons.contains { $0.value == LibraryText.addFolderHelp }, file: file, line: line)
        for button in buttons {
            XCTAssertGreaterThanOrEqual(button.frame.width, SidebarMetrics.plusWidth, file: file, line: line)
            XCTAssertGreaterThanOrEqual(button.frame.height, SidebarMetrics.plusHeight, file: file, line: line)
        }
    }

    private func assertChevronTargets(_ placed: Placed, file: StaticString = #filePath, line: UInt = #line) throws {
        let libraryChevron = try XCTUnwrap(placed.first("sidebar-library-chevron"), file: file, line: line)
        XCTAssertGreaterThanOrEqual(libraryChevron.frame.width, 16, file: file, line: line)
        XCTAssertGreaterThanOrEqual(libraryChevron.frame.height, 28, file: file, line: line)
        let libraryRow = try XCTUnwrap(placed.first("sidebar-library-row"), file: file, line: line)
        XCTAssertLessThanOrEqual(libraryChevron.frame.maxX, libraryRow.frame.minX + 1, "le chevron empiète sur le nom", file: file, line: line)
        XCTAssertLessThan(libraryChevron.frame.minX, libraryRow.frame.minX, file: file, line: line)
        let years = placed.all("sidebar-year-chevron")
        XCTAssertGreaterThanOrEqual(years.count, 2, file: file, line: line)
        for chevron in years {
            XCTAssertGreaterThanOrEqual(chevron.frame.width, 16, file: file, line: line)
            XCTAssertGreaterThanOrEqual(chevron.frame.height, 24, file: file, line: line)
            let row = try XCTUnwrap(
                placed.all("sidebar-period-row").first { $0.label == chevron.label },
                "année \(chevron.label)", file: file, line: line
            )
            XCTAssertLessThanOrEqual(chevron.frame.maxX, row.frame.minX + 1, file: file, line: line)
            XCTAssertLessThan(chevron.frame.minX, row.frame.minX, file: file, line: line)
            let overlap = chevron.frame.intersection(row.frame)
            XCTAssertLessThanOrEqual(overlap.width, 1, file: file, line: line)
        }
    }

    private func assertRowsInside(_ placed: Placed, file: StaticString = #filePath, line: UInt = #line) {
        let names = ["sidebar-library-row", "sidebar-manual-row", "sidebar-smart-row", "sidebar-period-row"]
        for name in names {
            for row in placed.all(name) {
                XCTAssertLessThanOrEqual(row.frame.maxX, placed.sidebar.maxX + 1, name, file: file, line: line)
                XCTAssertGreaterThanOrEqual(row.frame.minX, placed.sidebar.minX - 1, name, file: file, line: line)
            }
        }
    }

    private func assertColumnsAlign(_ placed: Placed, file: StaticString = #filePath, line: UInt = #line) {
        let icons = placed.all("sidebar-icon")
        XCTAssertGreaterThanOrEqual(icons.count, 2, file: file, line: line)
        let iconX = icons[0].frame.minX
        for icon in icons {
            XCTAssertEqual(icon.frame.minX, iconX, accuracy: 1, "icônes sur une colonne", file: file, line: line)
            XCTAssertGreaterThanOrEqual(icon.frame.width, SidebarMetrics.iconColumn - 1, file: file, line: line)
        }
        let counts = placed.all("sidebar-count")
        XCTAssertGreaterThanOrEqual(counts.count, 2, file: file, line: line)
        let countEdge = counts.map(\.frame.maxX).max() ?? 0
        for count in counts {
            XCTAssertEqual(count.frame.maxX, countEdge, accuracy: 1.5, "nombres alignés à droite", file: file, line: line)
        }
    }

    private func assertLongNameFits(_ name: String, in placed: Placed, file: StaticString = #filePath, line: UInt = #line) throws {
        let title = try XCTUnwrap(placed.all("sidebar-name").first { $0.label == name }, file: file, line: line)
        let count = try XCTUnwrap(placed.all("sidebar-count").first { abs($0.frame.midY - title.frame.midY) < 14 }, file: file, line: line)
        XCTAssertLessThanOrEqual(title.frame.maxX, count.frame.minX + 1, "le nom long recouvre le nombre", file: file, line: line)
        XCTAssertLessThanOrEqual(count.frame.maxX, placed.sidebar.maxX + 1, file: file, line: line)
        XCTAssertGreaterThan(count.frame.width, 6, file: file, line: line)
    }
}
