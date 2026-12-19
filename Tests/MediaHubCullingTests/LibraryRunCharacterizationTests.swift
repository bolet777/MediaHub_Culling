import Combine
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, C15 : état de la découverte et de la relance (lancement, progrès, fraîcheur, bilan)
/// gardé pendant l'extraction de son type.
@MainActor
final class LibraryRunCharacterizationTests: XCTestCase {
    private var host: SelectionTestHost!

    override func setUp() async throws {
        host = try SelectionTestHost()
        await host.open()
    }

    override func tearDown() { host?.close() }

    private func changes(_ action: () -> Void) -> Int {
        var count = 0
        let sink = host.model.objectWillChange.sink { count += 1 }
        action()
        sink.cancel()
        return count
    }

    func testARefreshRunsOnceReportsAndItsReportCloses() async throws {
        let model = host.model!
        XCTAssertNil(model.libraryRun.activeRun, "l'ouverture est finie")
        XCTAssertEqual(model.libraryRun.discovery, .idle)
        XCTAssertEqual(model.libraryRun.keywordIndexing, .idle)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
        XCTAssertNil(model.libraryRun.refreshReport, "l'ouverture n'a pas de bilan")
        XCTAssertTrue(model.canRefresh)

        let started = changes { model.refresh() }
        XCTAssertEqual(model.libraryRun.activeRun, .refresh, "posé de façon synchrone")
        XCTAssertEqual(model.libraryRun.discovery, .running(found: 0))
        XCTAssertFalse(model.canRefresh)
        let ignored = changes { model.refresh() }
        XCTAssertEqual(model.libraryRun.activeRun, .refresh)

        await host.waitUntil { model.libraryRun.activeRun == nil }
        XCTAssertEqual(model.libraryRun.discovery, .idle)
        XCTAssertEqual(model.libraryRun.keywordIndexing, .idle)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)
        let report = try XCTUnwrap(model.libraryRun.refreshReport)
        XCTAssertEqual(report.reread, 0, "l'hôte de test ne relit aucun mot-clé")
        XCTAssertEqual(report.notReread, 0)
        XCTAssertTrue(model.canRefresh)

        let dismissed = changes { model.dismissRefreshReport() }
        XCTAssertNil(model.libraryRun.refreshReport)
        XCTAssertEqual([started, ignored, dismissed], [5, 0, 2])
    }

    func testAMissingFolderMarksTheKeywordsStaleAndAChangeOfLibraryResetsIt() async throws {
        let model = host.model!
        let library = try XCTUnwrap(model.selectedLibraryID)
        model.refresh()
        await host.waitUntil { model.libraryRun.activeRun == nil }
        XCTAssertNotNil(model.libraryRun.refreshReport)

        await model.add(folder: host.other.root)
        await host.waitUntil { model.selectedLibraryID != library && model.libraryRun.activeRun == nil }
        XCTAssertNil(model.libraryRun.refreshReport, "le bilan ne suit pas dans une autre bibliothèque")
        XCTAssertEqual(model.libraryRun.keywordFreshness, .current)

        let root = host.library.root
        XCTAssertTrue(root.path.hasPrefix(FileManager.default.temporaryDirectory.path), "dossier de test")
        let moved = root.deletingLastPathComponent().appendingPathComponent(root.lastPathComponent + "-ailleurs")
        try FileManager.default.moveItem(at: root, to: moved)
        defer { try? FileManager.default.moveItem(at: moved, to: root) }
        let opened = changes { model.select(libraryID: library) }
        XCTAssertEqual(model.libraryRun.activeRun, .opening)
        await host.waitUntil { model.libraryRun.activeRun == nil }
        XCTAssertEqual(model.libraryRun.discovery, .idle)
        XCTAssertEqual(model.libraryRun.keywordFreshness, .stale(.libraryUnavailable(.missing)), "rien n'a été relu")
        XCTAssertNil(model.libraryRun.refreshReport)
        XCTAssertEqual([opened], [77])
    }

    func testRemoveAnywayLiftsTheSuspectFolderGuardForOneDiscoveryOnly() async throws {
        let model = host.model!
        let relocation = try XCTUnwrap(model.relocationModel)
        XCTAssertTrue(host.library.root.path.hasPrefix(FileManager.default.temporaryDirectory.path), "dossier de test")
        for path in SelectionTestHost.paths { try FileManager.default.removeItem(at: host.library.url(path)) }
        model.refresh()
        await host.waitUntil { model.libraryRun.activeRun == nil }
        XCTAssertEqual(relocation.relocationNotice, .skipped(.suspectFolder(seen: 0, known: SelectionTestHost.paths.count)))
        XCTAssertEqual(model.photos.count, SelectionTestHost.paths.count, "rien n'est retiré")

        relocation.removeAnywayAfterSuspectFolder()
        await host.waitUntil { model.photos.isEmpty && model.libraryRun.activeRun == nil }
        XCTAssertNil(relocation.relocationNotice)

        _ = try host.library.addImage("vrac/neuve.jpg", shade: 0.4)
        model.refresh()
        await host.waitUntil { model.photos.count == 1 && model.libraryRun.activeRun == nil }
        try FileManager.default.removeItem(at: host.library.url("vrac/neuve.jpg"))
        model.refresh()
        await host.waitUntil { model.libraryRun.activeRun == nil }
        XCTAssertEqual(relocation.relocationNotice, .skipped(.suspectFolder(seen: 0, known: 1)), "la garde est revenue")
        XCTAssertEqual(model.photos.count, 1)
    }
}
