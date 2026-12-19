import Combine
import CullingCore
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Chantier des types, D2 : liste des bibliothèques et comptes de photos gardés pendant l'extraction de leur type.
@MainActor
final class LibraryListCharacterizationTests: XCTestCase {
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

    func testTheListAndItsCountsFollowAddingWithdrawingAndRelaunching() async throws {
        let model = host.model!
        let first = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertEqual(model.libraryList.libraries.map(\.id), [first])
        await host.waitUntil { model.libraryList.photoCounts[first] == SelectionTestHost.paths.count }

        await model.add(folder: host.other.root)
        await host.waitUntil { model.selectedLibraryID != first && model.libraryRun.activeRun == nil }
        let second = try XCTUnwrap(model.selectedLibraryID)
        XCTAssertEqual(Set(model.libraryList.libraries.map(\.id)), [first, second])
        await host.waitUntil { model.libraryList.photoCounts[second] != nil }

        model.requestLibraryWithdrawal(id: second)
        let withdrawn = changes { model.confirmLibraryWithdrawal() }
        XCTAssertEqual(model.libraryList.libraries.map(\.id), [first], "la liste est relue tout de suite")
        XCTAssertEqual(model.selectedLibraryID, first, "la voisine est affichée")

        model.shutDown()
        let relaunched = AppModel(
            catalogDirectory: host.support.appendingPathComponent("catalog"),
            cacheDirectory: host.support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: host.preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() },
            semanticServices: .testMock(encoder: { _ in DeterministicSemanticImageEncoder() }),
            chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        defer { relaunched.shutDown() }
        let restoring = relaunched.start()
        XCTAssertEqual(relaunched.libraryList.libraries.map(\.id), [first], "la liste est là dès le lancement")
        await restoring?.value
        await host.waitUntil { relaunched.libraryList.photoCounts[first] == SelectionTestHost.paths.count }
        XCTAssertEqual([withdrawn], [80])
    }
}
