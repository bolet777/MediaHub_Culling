import CullingCore
import CullingTestSupport
@testable import CullingMedia
@testable import MediaHubCulling
import XCTest

@MainActor
final class PickWriteModelTests: XCTestCase {
    func testADecisionWritesOnlyThePickLabelAndUndoRestoresIt() async throws {
        _ = NSApplication.shared
        let support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-pick-model-\(UUID().uuidString)")
        let preferencesName = "culling-pick-model-\(UUID().uuidString)"
        let library = try TemporaryLibrary(prefix: "culling-pick-model-lib")
        let backups = try TemporaryLibrary(prefix: "culling-pick-model-bak")
        defer {
            library.remove()
            backups.remove()
            try? FileManager.default.removeItem(at: support)
            UserDefaults().removePersistentDomain(forName: preferencesName)
        }
        let rated = try KeywordFixtures.jpeg(xmp: XMPFields(
            dcSubject: ["Architecture"], extra: "<xmp:Rating>4</xmp:Rating>"
        ))
        try KeywordFixtures.write(rated, to: "a.jpg", in: library)
        try KeywordFixtures.write(rated, to: "b.jpg", in: library)
        let model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            chooseDecisionsActivation: { _ in
                XCTFail("la préférence des décisions est déjà oui")
                return false
            },
            fileWriteBackups: backups.root
        )
        defer { model.shutDown() }
        await model.start()?.value
        await model.add(folder: library.root)
        let deadline = Date().addingTimeInterval(8)
        while model.photos.count < 2 || model.activeRun != nil, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(model.photos.count, 2)
        let listed = try XCTUnwrap(model.selectedLibrary)
        try model.catalog?.updateWriteBookmark(Data(listed.lastPath.utf8), forLibrary: listed.id)
        try model.catalog?.setDecisionsWriteEnabled(true, forLibrary: listed.id)
        while model.selectedLibrary?.writeBookmark == nil || model.selectedLibrary?.decisionsWriteEnabled != true, Date() < deadline {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNotEqual(model.selectedLibrary?.notesWriteEnabled, true)
        let ids = model.photos.map(\.id)
        model.applySelection(SelectionState(order: ids, anchor: ids[0]))
        model.decide(.keep)
        try await waitUntil {
            self.label(at: library.url("a.jpg")) == .keep && self.label(at: library.url("b.jpg")) == .keep
        }
        for name in ["a.jpg", "b.jpg"] {
            let data = try Data(contentsOf: library.url(name))
            XCTAssertNotNil(data.range(of: Data("<xmp:Rating>4</xmp:Rating>".utf8)))
            XCTAssertNotNil(data.range(of: Data("Architecture".utf8)))
            XCTAssertNotNil(data.range(of: Data("<digiKam:PickLabel>3</digiKam:PickLabel>".utf8)))
            XCTAssertNil(data.range(of: Data("<xmp:Rating>3</xmp:Rating>".utf8)))
            XCTAssertEqual(PickJPEG.scan(rated), PickJPEG.scan(data))
        }
        model.undoManager.undo()
        try await waitUntil {
            self.label(at: library.url("a.jpg")) == .none && self.label(at: library.url("b.jpg")) == .none
        }
        XCTAssertNil(model.decisions[ids[0]])
        XCTAssertNil(model.decisions[ids[1]])
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(8)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(condition())
    }

    private func label(at url: URL) -> PickFileLabel {
        if case let .label(label) = PickLabelFile.readHeader(at: url).kind { return label }
        return .invalid
    }
}
