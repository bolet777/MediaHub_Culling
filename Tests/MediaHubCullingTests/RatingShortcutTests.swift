import AppKit
import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

final class RatingShortcutMappingTests: XCTestCase {
    private let ready = DecisionShortcut.Environment(
        gridIsFirstResponder: true, windowIsMainAndActive: true, hasAttachedSheet: false,
        hasModalPanel: false, hasSelection: true
    )

    private func rating(
        _ characters: String?, _ modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false,
        in environment: DecisionShortcut.Environment? = nil
    ) -> RatingKey? {
        DecisionShortcut.rating(
            characters: characters, modifiers: modifiers, isRepeat: isRepeat, environment: environment ?? ready
        )
    }

    func testDigitsRateAndAFrenchUnshiftedRowDoesNot() {
        XCTAssertEqual(DecisionShortcut.rating(forCharacters: "0"), .clear)
        for digit in 1 ... 5 {
            XCTAssertEqual(DecisionShortcut.rating(forCharacters: "\(digit)"), .set(PhotoRating(digit)!))
        }
        for other in ["&", "é", "\"", "'", "(", "6", "7", "8", "9", "p", "P", " ", "10", ""] {
            XCTAssertNil(DecisionShortcut.rating(forCharacters: other), other)
            XCTAssertNil(rating(other), other)
        }
        XCTAssertEqual(rating("1", [.shift]), .set(PhotoRating(1)!), "Maj est permis : il produit le chiffre")
        XCTAssertNil(DecisionShortcut.action(forCharacters: "1"))
        XCTAssertNil(DecisionShortcut.action(forCharacters: "5"))
    }

    func testTheDecisionGuardAlsoBlocksARating() {
        XCTAssertNil(rating("3", [.command]))
        XCTAssertNil(rating("3", [.option]))
        XCTAssertNil(rating("3", [.control]))
        XCTAssertNil(rating("3", isRepeat: true))
        var env = ready
        env.hasSelection = false
        XCTAssertNil(rating("3", in: env))
        env = ready
        env.hasAttachedSheet = true
        XCTAssertNil(rating("3", in: env))
        env = ready
        env.hasModalPanel = true
        XCTAssertNil(rating("3", in: env))
        env = ready
        env.windowIsMainAndActive = false
        XCTAssertNil(rating("3", in: env))
        env = ready
        env.gridIsFirstResponder = false
        XCTAssertNil(rating("3", in: env))
    }
}

@MainActor
final class RatingShortcutGridTests: XCTestCase {
    private var window: NSWindow!
    private var grid: PhotoGridView!
    private var thumbnails: ThumbnailLoader!
    private var cache: URL!
    private var rated: [PhotoRating?] = []
    private var decisions: [DecisionAction] = []
    private var selection: Int64?

    override func setUp() async throws {
        _ = NSApplication.shared
        cache = FileManager.default.temporaryDirectory.appendingPathComponent("culling-rate-key-\(UUID().uuidString)")
        thumbnails = ThumbnailLoader(cacheDirectory: cache)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        grid = PhotoGridView(frame: NSRect(x: 0, y: 0, width: 760, height: 520))
        grid.onSelectionChange = { [unowned self] in selection = $0 }
        grid.onDecision = { [unowned self] in decisions.append($0) }
        grid.onRate = { [unowned self] in rated.append($0) }
        grid.collectionView.windowIsMainAndActive = { _ in true }
        window.contentView = grid
        window.makeKeyAndOrderFront(nil)
        grid.apply(
            photos: (0 ..< 4).map { index in
                Photo(
                    id: 1000 + Int64(index), libraryId: 1, relativePath: "p/\(index).jpg", fileExtension: "jpg",
                    byteSize: 10, modifiedAt: Date(timeIntervalSince1970: 1), state: .unavailable
                )
            },
            libraryID: 1, rootURL: nil, thumbnails: thumbnails, selectedID: nil, focusToken: 0
        )
        grid.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        try? FileManager.default.removeItem(at: cache)
    }

    private func type(_ character: String, modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil,
            characters: character, charactersIgnoringModifiers: character.lowercased(),
            isARepeat: isRepeat, keyCode: 0
        )!
        window.firstResponder?.keyDown(with: event)
    }

    private func selectFirst() {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: 124
        )!
        window.firstResponder?.keyDown(with: event)
        XCTAssertEqual(selection, 1000)
    }

    func testProducedDigitsRateAndAnAmpersandDoesNot() {
        selectFirst()
        type("&")
        type("é")
        type("6")
        XCTAssertEqual(rated, [])
        type("4")
        type("0")
        XCTAssertEqual(rated, [PhotoRating(4), nil])
        XCTAssertEqual(decisions, [])
        type("4", isRepeat: true)
        type("4", modifiers: .command)
        XCTAssertEqual(rated.count, 2)
    }

    func testTwentyDigitsInATextFieldStayText() {
        selectFirst()
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 22))
        grid.addSubview(field)
        XCTAssertTrue(window.makeFirstResponder(field))
        let typed = "01234567890123456789"
        for character in typed { type(String(character)) }
        XCTAssertEqual(rated, [])
        XCTAssertEqual(field.currentEditor()?.string, typed)
        field.removeFromSuperview()
    }
}

@MainActor
final class RatingShortcutViewerTests: XCTestCase {
    func testOnlyTheActivePaneRatesFromTheProducedCharacter() {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled], backing: .buffered, defer: false
        )
        let canvas = ViewerCanvasView(frame: window.contentLayoutRect)
        var rated: [PhotoRating?] = []
        canvas.onRate = { rated.append($0) }
        canvas.windowIsMainAndActive = { _ in true }
        canvas.hasSelection = true
        window.contentView = canvas
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(canvas)
        func type(_ character: String) {
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil,
                characters: character, charactersIgnoringModifiers: character,
                isARepeat: false, keyCode: 0
            )!
            canvas.keyDown(with: event)
        }
        type("4")
        XCTAssertEqual(rated, [PhotoRating(4)])
        canvas.isActivePane = false
        type("2")
        type("&")
        XCTAssertEqual(rated, [PhotoRating(4)], "un volet inactif ne note pas")
        window.orderOut(nil)
    }
}
