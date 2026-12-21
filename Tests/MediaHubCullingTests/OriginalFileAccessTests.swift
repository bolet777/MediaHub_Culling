import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Accès à l'original : le Finder et l'application par défaut reçoivent l'URL du fichier sous le dossier ouvert.
@MainActor
final class OriginalFileAccessTests: XCTestCase {
    private var folder: TemporaryLibrary!
    private var support: URL!
    private var preferencesName = ""
    private var model: AppModel!
    private var revealed: [URL] = []
    private var opened: [URL] = []

    override func setUp() async throws {
        support = FileManager.default.temporaryDirectory
            .appendingPathComponent("culling-original-file-\(UUID().uuidString)")
        preferencesName = "culling-test-original-file-\(UUID().uuidString)"
        folder = try TemporaryLibrary(prefix: "culling-original-file")
        try folder.addImage("p/IMG_001.jpg", shade: 0.2)
        try folder.addImage("p/IMG_002.jpg", shade: 0.6)
        model = AppModel(
            catalogDirectory: support.appendingPathComponent("catalog"),
            cacheDirectory: support.appendingPathComponent("cache"),
            folders: OpenFolderAccess(), preferences: UserDefaults(suiteName: preferencesName)!,
            keywordIndexer: { _ in IdleKeywordIndexer() }, chooseFolder: { nil },
            chooseWriteFolder: { nil },
            confirmWriteAuthorization: { _ in true }
        )
        model.originalFileWorkspace = OriginalFileWorkspace(
            reveal: { [unowned self] in revealed.append($0) },
            open: { [unowned self] in opened.append($0) }
        )
        await model.start()?.value
        await model.add(folder: folder.root)
        let deadline = Date().addingTimeInterval(10)
        while model.photos.count < 2, Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(model.photos.count, 2)
    }

    override func tearDown() async throws {
        model.shutDown()
        model = nil
        folder.remove()
        try? FileManager.default.removeItem(at: support)
        UserDefaults().removePersistentDomain(forName: preferencesName)
    }

    func testRevealInFinderSelectsTheFileOfTheEntry() throws {
        let photo = try XCTUnwrap(model.photos.first { $0.relativePath.hasSuffix("IMG_002.jpg") })
        model.revealOriginalInFinder(entryIdentity: photo.id)
        XCTAssertEqual(revealed.map(canonical), [canonical(folder.root.appendingPathComponent("p/IMG_002.jpg"))])
        XCTAssertTrue(opened.isEmpty)
    }

    func testOpenSendsTheShownFileToTheDefaultApplication() throws {
        let photo = try XCTUnwrap(model.photos.first { $0.relativePath.hasSuffix("IMG_001.jpg") })
        model.openOriginal(photo)
        XCTAssertEqual(opened.map(canonical), [canonical(folder.root.appendingPathComponent("p/IMG_001.jpg"))])
        XCTAssertTrue(revealed.isEmpty)
    }

    func testUnavailableFileIsNeitherRevealedNorOpened() throws {
        var photo = try XCTUnwrap(model.photos.first)
        photo.state = .unavailable
        XCTAssertNil(model.originalFileURL(of: photo))
        model.openOriginal(photo)
        model.revealOriginalInFinder(entryIdentity: -1)
        XCTAssertTrue(opened.isEmpty)
        XCTAssertTrue(revealed.isEmpty)
    }

    func testLabelsComeFromTheCatalogue() {
        XCTAssertFalse(OriginalFileText.revealInFinder.hasPrefix("OriginalFile."))
        XCTAssertFalse(OriginalFileText.open.hasPrefix("OriginalFile."))
    }

    private func canonical(_ url: URL) -> String { url.resolvingSymlinksInPath().standardizedFileURL.path }
}
