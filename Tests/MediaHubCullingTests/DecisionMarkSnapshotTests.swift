import AppKit
import CullingCore
import CullingMedia
import CullingTestSupport
@testable import MediaHubCulling
import XCTest

/// Captures hors écran avec `CULLING_DECISION_MARK_SNAPSHOT=<dossier>`.
/// Ces PNG ne prouvent pas la lisibilité dans la vraie fenêtre ; `Maquette/decision.png` n'est pas un oracle.
@MainActor
final class DecisionMarkSnapshotTests: XCTestCase {
    func testWriteDecisionMarkSnapshots() throws {
        guard let output = ProcessInfo.processInfo.environment["CULLING_DECISION_MARK_SNAPSHOT"] else {
            throw XCTSkip("CULLING_DECISION_MARK_SNAPSHOT n'est pas défini : aucune capture.")
        }
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        func image(shade: Double) -> CGImage {
            let data = try! KeywordFixtures.jpeg(shade: shade)
            return NSImage(data: data)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        }

        func photo(_ id: Int64, name: String) -> Photo {
            Photo(
                id: id, libraryId: 1, relativePath: name, fileExtension: "jpg", byteSize: 40,
                modifiedAt: .distantPast, state: .present
            )
        }

        let keep = photo(1, name: "claire.jpg")
        let reject = photo(2, name: "sombre.jpg")
        let maybe = photo(3, name: "moyenne.jpg")
        let empty = photo(4, name: "quatre.jpg")

        try writePNG(
            montage(width: 520, cells: [
                (.keep, keep, image(shade: 0.85), .none, false),
                (.maybe, maybe, image(shade: 0.5), .none, false),
                (.reject, reject, image(shade: 0.15), .none, false),
                (nil, empty, image(shade: 0.55), .none, false),
            ]),
            to: folder.appendingPathComponent("grille-decisions.png")
        )

        try writePNG(
            montage(width: 520, cells: [
                (.keep, keep, image(shade: 0.85), .selected, true),
                (.reject, reject, image(shade: 0.15), .primary, true),
                (.maybe, maybe, image(shade: 0.5), .selected, true),
                (nil, empty, image(shade: 0.55), .selected, true),
            ]),
            to: folder.appendingPathComponent("grille-selection-mixte.png")
        )

        try writePNG(
            montage(width: 280, cells: [
                (.keep, keep, image(shade: 0.9), .primary, false),
                (.reject, reject, image(shade: 0.1), .none, false),
            ], itemWidth: 120),
            to: folder.appendingPathComponent("grille-claire-sombre.png")
        )

        try writePNG(listRow(reject: reject, image: image(shade: 0.2)),
                     to: folder.appendingPathComponent("liste-rejet.png"))

        try writePNG(
            montage(width: 300, cells: [
                (.keep, keep, image(shade: 0.85), .none, false),
                (.reject, reject, image(shade: 0.15), .none, false),
            ], itemWidth: 130, itemHeight: 170),
            to: folder.appendingPathComponent("grille-etroite.png")
        )

        try writePNG(
            montage(width: 900, cells: [
                (.keep, keep, image(shade: 0.85), .none, false),
                (.maybe, maybe, image(shade: 0.5), .none, false),
                (.reject, reject, image(shade: 0.15), .none, false),
                (nil, empty, image(shade: 0.55), .none, false),
            ], itemWidth: 200, itemHeight: 220),
            to: folder.appendingPathComponent("grille-large.png")
        )
    }

    private func montage(
        width: CGFloat,
        cells: [(PhotoDecision?, Photo, CGImage, SelectionRole, Bool)],
        itemWidth: CGFloat = 118,
        itemHeight: CGFloat = 190
    ) -> NSView {
        let height = itemHeight + 16
        let container = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        var x: CGFloat = 8
        for (decision, sample, thumb, role, grouped) in cells {
            let item = PhotoItem()
            item.view.frame = NSRect(x: x, y: 8, width: itemWidth, height: itemHeight)
            item.configure(
                photo: sample, libraryID: 1, rootURL: nil, thumbnails: nil,
                decision: decision, noteKey: 3, role: role, grouped: grouped
            )
            item.applyThumbnailForTesting(thumb)
            item.isSelected = role != .none
            item.setSelectionRole(role, grouped: grouped)
            container.addSubview(item.view)
            x += itemWidth + 8
        }
        container.layoutSubtreeIfNeeded()
        return container
    }

    private func listRow(reject: Photo, image: CGImage) -> NSView {
        let item = PhotoListItem()
        item.view.frame = NSRect(x: 0, y: 0, width: 360, height: PhotoListItem.rowHeight)
        item.configure(
            photo: reject, libraryID: 1, rootURL: nil, thumbnails: nil,
            decision: .reject, noteKey: 2, role: .primary, grouped: false
        )
        item.applyThumbnailForTesting(image)
        item.isSelected = true
        item.setSelectionRole(.primary, grouped: false)
        item.view.layoutSubtreeIfNeeded()
        return item.view
    }

    private func writePNG(_ view: NSView, to url: URL) throws {
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            XCTFail("capture impossible \(url.lastPathComponent)")
            return
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            XCTFail("PNG \(url.lastPathComponent)")
            return
        }
        try data.write(to: url)
    }
}