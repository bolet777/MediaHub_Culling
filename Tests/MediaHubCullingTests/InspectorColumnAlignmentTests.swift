import AppKit
import SwiftUI
import CullingCore
@testable import MediaHubCulling
import XCTest

/// Disposition des lignes de section : chevron, titre et compteur gris juste après le titre ; résumé flexible ;
/// « + » dans une dernière colonne fixe, réservée même quand une section n'en a pas, contre la marge droite.
/// Hors écran, clic synthétique ; aucun menu système n'est ouvert (un clic sur un `Menu` lance une boucle de suivi).
@MainActor
final class InspectorColumnAlignmentTests: XCTestCase {
    private let sections = ["keywords", "collections", "people", "technical"]
    private let tolerance: CGFloat = 0.5

    private func frame(_ host: InspectorTestHost, _ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> CGRect {
        try XCTUnwrap(host.frame(name), "repère absent : \(name)", file: file, line: line)
    }

    /// Les quatre lignes ont la même largeur et la même colonne de « + » (réservée même vide), le titre est entier.
    private func assertRowsShareTheirTrailingColumn(_ host: InspectorTestHost, _ context: String) throws {
        let rows = try sections.map { try frame(host, "inspector-row-\($0)") }
        let trailings = try sections.map { try frame(host, "inspector-trailing-column-\($0)") }
        for index in sections.indices {
            let name = sections[index]
            XCTAssertEqual(trailings[index].width, InspectorLine<EmptyView, EmptyView, EmptyView>.trailingColumnWidth, accuracy: tolerance, "\(context) : largeur de la colonne du « + » de \(name)")
            XCTAssertEqual(trailings[index].maxX, trailings[0].maxX, accuracy: tolerance, "\(context) : colonne du « + » de \(name)")
            XCTAssertEqual(trailings[index].maxX, rows[index].maxX, accuracy: tolerance, "\(context) : le « + » de \(name) touche la marge droite de la ligne")
            XCTAssertEqual(rows[index].width, rows[0].width, accuracy: tolerance, "\(context) : la ligne de \(name) occupe toute la largeur")
            XCTAssertEqual(rows[index].minX, rows[0].minX, accuracy: tolerance, "\(context) : début de la ligne de \(name)")
            let toggle = try frame(host, "inspector-toggle-\(name)")
            XCTAssertLessThanOrEqual(toggle.maxX, trailings[index].minX + tolerance, "\(context) : le titre de \(name) ne recouvre pas la colonne du « + »")
            // Le titre n'est jamais tronqué : le bouton a au moins la largeur du chevron et du texte.
            let title = host.label("inspector-toggle-\(name)") ?? ""
            let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            let measured = ceil((title as NSString).size(withAttributes: [.font: font]).width) + 12 + 6
            XCTAssertGreaterThanOrEqual(toggle.width, measured - 1, "\(context) : titre « \(title) » entier")
        }
    }

    /// Compteurs (zéros compris) juste après leur titre, avec le même petit espacement ; « + » dans sa colonne,
    /// hors de la zone qui déplie.
    private func assertContentSitsWhereTheMockupPutsIt(_ host: InspectorTestHost, _ context: String, requiresPeopleCounter: Bool = true) throws {
        var gaps: [CGFloat] = []
        var counted = ["collections"]
        if requiresPeopleCounter { counted.append("people") }
        for name in counted {
            let counter = try frame(host, "inspector-count-\(name)")
            let toggle = try frame(host, "inspector-toggle-\(name)")
            let trailing = try frame(host, "inspector-trailing-column-\(name)")
            let gap = counter.minX - toggle.maxX
            gaps.append(gap)
            XCTAssertGreaterThanOrEqual(gap, 2, "\(context) : un petit espacement entre le titre et le compteur de \(name)")
            XCTAssertLessThanOrEqual(gap, 10, "\(context) : le compteur de \(name) est juste après son titre")
            XCTAssertLessThanOrEqual(counter.maxX, trailing.minX, "\(context) : le compteur de \(name) n'entre pas dans la colonne du « + »")
            XCTAssertEqual(host.value("inspector-count-\(name)"), "0", "\(context) : le zéro de \(name) est montré")
        }
        if let first = gaps.first { for gap in gaps { XCTAssertEqual(gap, first, accuracy: tolerance, "\(context) : même espacement") } }
        XCTAssertNil(host.marker("inspector-count-keywords"), "\(context) : Mots-clés n'a pas de compteur (aucun calcul ajouté)")
        XCTAssertNil(host.marker("inspector-add-people"), "\(context) : Personnes n'a pas de « + »")

        let add = try frame(host, "inspector-add")
        let keywordAdd = try frame(host, "inspector-keyword-add")
        XCTAssertEqual(add.maxX, try frame(host, "inspector-trailing-column-collections").maxX, accuracy: tolerance, "\(context) : « + » des collections")
        XCTAssertEqual(keywordAdd.maxX, add.maxX, accuracy: tolerance, "\(context) : les deux « + » sont alignés")
        for (plus, name) in [(add, "collections"), (keywordAdd, "keywords")] {
            XCTAssertGreaterThanOrEqual(plus.width, 28 - tolerance, "\(context) : cible du « + » de \(name)")
            XCTAssertGreaterThanOrEqual(plus.height, 28 - tolerance, "\(context) : cible du « + » de \(name)")
            let toggle = try frame(host, "inspector-toggle-\(name)")
            XCTAssertLessThanOrEqual(toggle.maxX, plus.minX + tolerance, "\(context) : le « + » de \(name) est hors de la zone qui déplie")
        }
    }

    private func addKeywords(_ host: InspectorTestHost, to path: String, _ names: [String]) async throws {
        let photoID = try host.bench.id(path)
        let photo = try XCTUnwrap(host.model.photos.first { $0.id == photoID })
        let read = PhotoKeywordRead(
            imageSize: photo.byteSize, imageMTime: photo.modifiedAt.timeIntervalSince1970, imageStatus: .read, sidecars: [],
            keywords: names.enumerated().map { RawKeyword(container: .image, field: .dcSubject, ord: $0.offset, value: $0.element) }
        )
        XCTAssertEqual(try host.model.catalog?.writeKeywordRead(read, forPhoto: photoID), .written)
        try await host.select([path])
        try await InspectorComparisonBench.wait("mots-clés publiés") { host.model.selectedKeywordInfo.state == .withKeywords }
        try await host.settle()
    }

    func testCountersFollowTheirTitleAndPlusKeepsItsColumnClosedAndOpenAtBothWidths() async throws {
        for width in [CGFloat(340), 280] {
            let host = try await InspectorTestHost.make(width: width)
            defer { host.close() }
            try await host.select(["portrait.jpg"])
            try assertRowsShareTheirTrailingColumn(host, "fermées \(Int(width)) pt")
            try assertContentSitsWhereTheMockupPutsIt(host, "fermées \(Int(width)) pt")

            for name in ["keywords", "collections", "people", "technical"] { try await host.click("inspector-toggle-\(name)") }
            try await host.settle()
            for name in sections { XCTAssertEqual(host.value("inspector-row-\(name)"), "ouvert", name) }
            try assertRowsShareTheirTrailingColumn(host, "ouvertes \(Int(width)) pt")
            try assertContentSitsWhereTheMockupPutsIt(host, "ouvertes \(Int(width)) pt")
        }
    }

    func testPillsStayLeftOfThePlusColumnAndLongKeywordsDoNotPushIt() async throws {
        for width in [CGFloat(340), 280] {
            let host = try await InspectorTestHost.make(width: width)
            defer { host.close() }
            let long = "Un mot-clé très long qui ne tiendra jamais dans la ligne fermée de la section"
            try await addKeywords(host, to: "portrait.jpg", [long, "Architecture", "Voyage", "Famille", "Été 2026"])
            XCTAssertEqual(host.value("inspector-row-keywords"), "fermé")
            let trailingColumn = try frame(host, "inspector-trailing-column-keywords")
            let pills = host.markers("inspector-keyword-pill").map(InspectorComparisonBench.frame)
            XCTAssertFalse(pills.isEmpty, "au moins une pastille à \(Int(width)) pt")
            for pill in pills {
                XCTAssertLessThanOrEqual(pill.maxX, trailingColumn.minX + tolerance, "une pastille ne recouvre pas la colonne du « + » à \(Int(width)) pt")
            }
            if let overflow = host.marker("inspector-overflow").map(InspectorComparisonBench.frame) {
                XCTAssertLessThanOrEqual(overflow.maxX, trailingColumn.minX + tolerance, "« +N » reste à gauche à \(Int(width)) pt")
            }
            try assertRowsShareTheirTrailingColumn(host, "pastilles \(Int(width)) pt")
            // Une photo relue sans lecture de personnes affiche un statut à la place du compteur : la colonne reste réservée.
            try assertContentSitsWhereTheMockupPutsIt(host, "pastilles \(Int(width)) pt", requiresPeopleCounter: host.marker("inspector-count-people") != nil)
        }
    }

    func testClickingPlusDoesNotUnfoldTheSection() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        XCTAssertEqual(host.value("inspector-row-keywords"), "fermé")
        let before = try host.snapshotOfFolder()
        try await host.click("inspector-keyword-add")
        try await host.settle()
        XCTAssertTrue(host.model.keywordPickerOpen, "le « + » ouvre bien le choix d'un mot-clé")
        XCTAssertEqual(host.value("inspector-row-keywords"), "fermé", "le « + » ne déplie pas la section")
        XCTAssertEqual(try host.snapshotOfFolder(), before)
        // Le menu « + » des collections ne se pilote pas par événement synthétique ; sa zone est hors de celle du
        // chevron (assertContentSitsWhereTheMockupPutsIt), donc un clic sur lui ne peut pas atteindre le bouton qui déplie.
    }

    func testGroupSelectionKeepsThePlusColumnWithoutACollectionCounter() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg", "paysage.jpg"])
        try assertRowsShareTheirTrailingColumn(host, "sélection multiple")
        XCTAssertNil(host.marker("inspector-count-collections"), "pas de compteur pour un groupe")
        let add = try frame(host, "inspector-add")
        XCTAssertEqual(add.maxX, try frame(host, "inspector-trailing-column-collections").maxX, accuracy: tolerance)
        XCTAssertEqual(add.maxX, try frame(host, "inspector-keyword-add").maxX, accuracy: tolerance)
    }

    func testAccessibilityOfTheRowsIsUnchanged() async throws {
        let host = try await InspectorTestHost.make()
        defer { host.close() }
        try await host.select(["portrait.jpg"])
        XCTAssertEqual(host.label("inspector-add"), "Ajouter à une collection")
        XCTAssertEqual(host.label("inspector-keyword-add"), "Ajouter un mot-clé")
        XCTAssertEqual(host.label("inspector-toggle-collections"), ManualCollectionText.panelTitle)
        XCTAssertEqual(host.value("inspector-toggle-collections"), "fermé")
        XCTAssertEqual(host.label("inspector-count-collections"), "0")
        XCTAssertEqual(host.label("inspector-count-people"), "0")
    }

    /// Mesure sur les pixels rendus : les symboles « + » de Mots-clés et de Collections ont le même centre (à un
    /// dixième de point près), la même taille et la même épaisseur, fermés comme ouverts, à 340 et 280 pt.
    func testPlusGlyphsAreRenderedIdenticallyInTheSameColumn() async throws {
        for width in [CGFloat(340), 280] {
            let host = try await InspectorTestHost.make(width: width, height: 900)
            defer { host.close() }
            try await host.select(["portrait.jpg"])
            for step in ["fermées", "ouvertes"] {
                if step == "ouvertes" {
                    for name in sections { try await host.click("inspector-toggle-\(name)") }
                    try await host.settle()
                }
                let context = "\(step) \(Int(width)) pt"
                let keywords = try glyph(host, "inspector-keyword-add")
                let collections = try glyph(host, "inspector-add")
                XCTAssertEqual(keywords.centreX, collections.centreX, accuracy: 0.1, "\(context) : centres alignés verticalement")
                XCTAssertEqual(keywords.offsetY, collections.offsetY, accuracy: 0.1, "\(context) : même position dans la ligne")
                XCTAssertEqual(keywords.width, collections.width, accuracy: 0.1, "\(context) : même largeur de symbole")
                XCTAssertEqual(keywords.height, collections.height, accuracy: 0.1, "\(context) : même hauteur de symbole")
                XCTAssertEqual(keywords.ink, collections.ink, accuracy: keywords.ink * 0.02, "\(context) : même épaisseur et même teinte")
                let a = try frame(host, "inspector-keyword-add"), b = try frame(host, "inspector-add")
                XCTAssertEqual(a.width, b.width, accuracy: 0.01, "\(context) : même largeur de bouton")
                XCTAssertEqual(a.height, b.height, accuracy: 0.01, "\(context) : même hauteur de bouton")
                XCTAssertEqual(a.midX, b.midX, accuracy: 0.01, "\(context) : mêmes centres de boutons")
                XCTAssertEqual(a.maxX, b.maxX, accuracy: 0.01, "\(context) : même marge droite")
            }
        }
    }

    private struct Glyph { var centreX: CGFloat, offsetY: CGFloat, width: CGFloat, height: CGFloat, ink: CGFloat }

    /// Pixels du symbole dans le cadre du bouton : centre pondéré, boîte englobante et « encre » totale, en points.
    private func glyph(_ host: InspectorTestHost, _ name: String) throws -> Glyph {
        let view: NSView = host.host
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let area = try frame(host, name)
        let scale = CGFloat(rep.pixelsWide) / view.bounds.width
        let top = Int(((view.bounds.height - area.maxY) * scale).rounded()), left = Int((area.minX * scale).rounded())
        let side = Int((area.width * scale).rounded())
        func luma(_ x: Int, _ y: Int) -> CGFloat {
            guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { return 0 }
            return 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent
        }
        let background = luma(left + 1, top + 1)
        var sum: CGFloat = 0, sx: CGFloat = 0, sy: CGFloat = 0
        var minX = Int.max, maxX = Int.min, minY = Int.max, maxY = Int.min
        for y in top..<(top + side) {
            for x in left..<(left + side) {
                let weight = max(luma(x, y) - background, 0)
                guard weight > 0.04 else { continue }
                sum += weight; sx += weight * (CGFloat(x) + 0.5); sy += weight * (CGFloat(y) + 0.5)
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        XCTAssertGreaterThan(sum, 0, "symbole visible : \(name)")
        return Glyph(
            centreX: (sx / sum) / scale,
            offsetY: ((sy / sum) - CGFloat(top)) / scale - area.height / 2,
            width: CGFloat(maxX - minX + 1) / scale, height: CGFloat(maxY - minY + 1) / scale, ink: sum / (scale * scale)
        )
    }

    /// Captures hors écran pour la relecture visuelle (sauté sans la variable) : fermées avec pastilles, puis ouvertes,
    /// à 340 et 280 pt. Ce ne sont pas des essais réels.
    func testWriteAlignmentCaptures() async throws {
        guard let output = ProcessInfo.processInfo.environment["CULLING_INSPECTOR_ALIGNMENT_SNAPSHOT"] else {
            throw XCTSkip("CULLING_INSPECTOR_ALIGNMENT_SNAPSHOT n'est pas défini : aucune capture.")
        }
        let folder = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for width in [CGFloat(340), 280] {
            let host = try await InspectorTestHost.make(width: width, height: 760)
            defer { host.close() }
            try await addKeywords(host, to: "portrait.jpg", ["Architecture", "Voyage", "Famille", "Été 2026"])
            try InspectorComparisonBench.writePNG(of: host.host, to: folder.appendingPathComponent("fermees-\(Int(width)).png"))
            for name in sections { try await host.click("inspector-toggle-\(name)") }
            try await host.settle()
            try InspectorComparisonBench.writePNG(of: host.host, to: folder.appendingPathComponent("ouvertes-\(Int(width)).png"))
        }
    }
}
