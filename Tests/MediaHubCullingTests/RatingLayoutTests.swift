import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import SwiftUI
import XCTest

/// Fenêtre minimale. La phrase mixte reste dans la colonne, et la rangée reste une commande.
@MainActor
final class RatingLayoutTests: XCTestCase {
    func testTheMixedPhraseFitsTheMinimumWindowAndSelectsNoStar() async throws {
        let host = try SelectionTestHost()
        await host.open()
        defer { host.close() }
        let rated = ["2024/03/a.jpg", "2024/03/b.jpg", "2024/03/c.jpg"]
        let rest = ["2024/04/d.jpg", "vrac/e.jpg", "vrac/f.jpg", "vrac/g.jpg"]
        try host.select([rated[0], rated[1]])
        for path in [rated[0], rated[1]] {
            try host.select([path])
            host.model.rate(PhotoRating(5))
        }
        try host.select([rated[2]])
        host.model.rate(PhotoRating(1))
        let ids = try (rated + rest).map { try host.id($0) }
        await host.waitUntil {
            selfRating(host, ids[0]) == 5 && selfRating(host, ids[2]) == 1
        }
        try host.select(rated + rest)
        let segments = GroupRatingSummary.make(ids: ids, ratings: host.model.notes.ratings).mixedPhraseSegments
        let phrase = segments.map(CoreModelL10n.groupRatingMixedPhrase)
        XCTAssertEqual(phrase, "Notes variées : 5 étoiles : 2 · 1 étoile : 1 · sans note : 4")

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
            styleMask: [.titled, .resizable], backing: .buffered, defer: false
        )
        let view = NSHostingView(rootView: AnyView(
            LibraryWindow(model: host.model).frame(minWidth: 1020, minHeight: 640)
        ))
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        window.setContentSize(NSSize(width: 1020, height: 640))
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertLessThanOrEqual(view.fittingSize.width, 1200)
        let labels = labels(in: view)
        XCTAssertTrue(labels.contains { $0.contains(phrase ?? "") }, labels.joined(separator: "\n"))
        window.orderOut(nil)
    }

    private func selfRating(_ host: SelectionTestHost, _ id: Int64) -> Int? {
        host.model.notes.ratings[id]?.value
    }

    private func labels(in root: NSView) -> [String] {
        var found: [String] = []
        func walk(_ view: NSView) {
            if let label = view.accessibilityLabel(), !label.isEmpty { found.append(label) }
            if let field = view as? NSTextField, !field.stringValue.isEmpty { found.append(field.stringValue) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return found
    }
}
