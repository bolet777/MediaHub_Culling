import AppKit
import CullingCore
import CullingMedia
import SwiftUI

/// Textes du glissement vers une collection. Purs : aucune fenêtre, aucun catalogue.
enum PhotoDragText {
    static func preview(_ count: Int) -> String {
        count <= 1 ? L10n.text("PhotoDragText.previewOne") : L10n.text("PhotoDragText.previewMany", count)
    }

    static var acceptHint: String { L10n.text("PhotoDragText.acceptHint") }
    static var refuseHint: String { L10n.text("PhotoDragText.refuseHint") }
    static var smartRefusal: String { L10n.text("PhotoDragText.smartRefusal") }
    static var incompatibleRefusal: String { L10n.text("PhotoDragText.incompatibleRefusal") }
    static var incompatibleBanner: String { L10n.text("PhotoDragText.incompatibleBanner") }

    static var fatalInitCoder: String { L10n.text("PhotoDragText.fatalInitCoder") }
}

/// Surbrillance d'une ligne pendant le glissement. L'icône porte l'information ; la couleur la renforce.
enum PhotoDropChrome: Equatable {
    case none, accept, refuse
}

extension View {
    @ViewBuilder
    func photoDropChrome(_ chrome: PhotoDropChrome) -> some View {
        overlay {
            if chrome != .none {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(chrome == .accept ? Theme.copper : Theme.peach, lineWidth: 2)
            }
        }
        .overlay(alignment: .leading) {
            if chrome != .none {
                Image(systemName: chrome == .accept ? "plus.circle.fill" : "nosign")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(chrome == .accept ? Theme.copper : Theme.peach)
                    .padding(.leading, 2)
                    .accessibilityHidden(true)
                    .help(chrome == .accept ? PhotoDragText.acceptHint : PhotoDragText.refuseHint)
            }
        }
        .accessibilityHint(chrome == .accept ? PhotoDragText.acceptHint : (chrome == .refuse ? PhotoDragText.refuseHint : ""))
    }
}

/// Aperçu du glissement : le nombre de photos transportées, lisible sans la couleur.
enum PhotoDragImage {
    static func make(count: Int) -> NSImage {
        let text = PhotoDragText.preview(count)
        let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(calibratedWhite: 0.96, alpha: 1),
        ]
        let textSize = (text as NSString).size(withAttributes: attributes)
        let canvas = NSSize(width: ceil(textSize.width) + 28, height: ceil(textSize.height) + 16)
        let image = NSImage(size: canvas, flipped: false) { rect in
            let box = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 8, yRadius: 8)
            Theme.nsCard.setFill()
            box.fill()
            Theme.nsCopper.setStroke()
            box.lineWidth = 2
            box.stroke()
            let origin = NSPoint(x: 14, y: (rect.height - textSize.height) / 2)
            (text as NSString).draw(at: origin, withAttributes: attributes)
            return true
        }
        return image
    }
}

enum PhotoDragPasteboard {
    static let type = NSPasteboard.PasteboardType("app.mediahub.culling.photo-drag")
}

/// Annonce le type au système. Les identifiants restent dans le modèle : le presse-papiers ne les porte pas.
final class PhotoDragWriter: NSObject, NSPasteboardWriting {
    let count: Int

    init(count: Int) { self.count = count }

    func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        [PhotoDragPasteboard.type]
    }

    func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        type == PhotoDragPasteboard.type ? ["count": count] : nil
    }
}

/// Décalage de défilement quand le pointeur est près d'un bord de la zone visible.
enum SidebarDragScroll {
    static let margin: CGFloat = 36
    static let step: CGFloat = 28

    /// `localY` est dans le clip. Origine en haut si `flipped`, en bas sinon.
    /// Négatif : vers le début du contenu. Positif : vers la fin.
    static func originDelta(localY: CGFloat, height: CGFloat, flipped: Bool) -> CGFloat {
        guard height > margin * 2 else { return 0 }
        let fromTop = flipped ? localY : height - localY
        if fromTop < margin { return -step }
        if fromTop > height - margin { return step }
        return 0
    }

    static func apply(to scrollView: NSScrollView, localY: CGFloat) {
        let clip = scrollView.contentView
        let delta = originDelta(localY: localY, height: clip.bounds.height, flipped: clip.isFlipped)
        guard delta != 0 else { return }
        let documentHeight = scrollView.documentView?.bounds.height ?? 0
        let limit = max(0, documentHeight - clip.bounds.height)
        var origin = clip.bounds.origin
        let next = min(max(0, origin.y + delta), limit)
        guard next != origin.y else { return }
        origin.y = next
        clip.scroll(to: origin)
        scrollView.reflectScrolledClipView(clip)
    }
}

/// Ce qui est sous le pointeur dans la barre. `none` : bibliothèque, personne, période, vide.
enum PhotoDropTarget: Equatable {
    case manual(Int64)
    case smart(Int64)
    case none
}

/// Indication montrée pendant le glissement. L'identifiant est celui de la collection sous le pointeur.
enum PhotoDropCue: Equatable {
    case accept(Int64)
    case refuseSmart(Int64)
    case refuseIncompatible

    var acceptsDrop: Bool {
        if case .accept = self { return true }
        return false
    }
}

/// Couvre la barre latérale pendant un glissement. Hors glissement, les clics la traversent.
struct SidebarDragSurface: NSViewRepresentable {
    var model: AppModel

    func makeNSView(context: Context) -> SidebarDragView {
        let view = SidebarDragView()
        view.model = model
        return view
    }

    func updateNSView(_ view: SidebarDragView, context: Context) {
        view.model = model
    }
}

final class SidebarDragView: NSView {
    weak var model: AppModel?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([PhotoDragPasteboard.type])
    }

    required init?(coder: NSCoder) { fatalError(PhotoDragText.fatalInitCoder) }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }

    override func isAccessibilityElement() -> Bool { false }

    override func accessibilityIdentifier() -> String { "sidebar-drag-surface" }

    /// Hors glissement, la vue n'existe pas pour les clics : la barre reste utilisable.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let dragging = readModel { $0.photoDrag.count != nil } ?? false
        guard dragging else { return nil }
        return bounds.contains(point) ? self : nil
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        applyDrag(at: sender.draggingLocation)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        applyDrag(at: sender.draggingLocation)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        updateModel { $0.photoDrag.clearTarget() }
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        performDrop(at: sender.draggingLocation)
    }

    /// Met à jour la cible puis fait défiler si le pointeur est près d'un bord.
    @discardableResult
    func applyDrag(at windowPoint: NSPoint) -> NSDragOperation {
        let operation = updateCue(at: windowPoint)
        scrollSidebar(at: windowPoint)
        return operation
    }

    func scrollSidebar(at windowPoint: NSPoint) {
        guard let scrollView = sidebarScrollView() else { return }
        let local = scrollView.contentView.convert(windowPoint, from: nil)
        SidebarDragScroll.apply(to: scrollView, localY: local.y)
    }

    @discardableResult
    func performDrop(at windowPoint: NSPoint) -> Bool {
        switch resolvedTarget(at: windowPoint) {
        case let .manual(id):
            return readModel { $0.dropDraggedPhotos(on: id) } ?? false
        case let .smart(id):
            updateModel { $0.refusePhotoDrop(.smart(id)) }
            return false
        case .none:
            updateModel { $0.refusePhotoDrop(.none) }
            return false
        }
    }

    private func updateCue(at windowPoint: NSPoint) -> NSDragOperation {
        let target = resolvedTarget(at: windowPoint)
        updateModel { $0.setPhotoDropTarget(target) }
        let accepts = readModel { $0.photoDrag.cue?.acceptsDrop == true } ?? false
        if case .manual = target, accepts { return .copy }
        return []
    }

    func resolvedTarget(at windowPoint: NSPoint) -> PhotoDropTarget {
        guard readModel({ $0.photoDrag.count != nil }) == true,
              let root = sidebarScrollView()?.documentView ?? window?.contentView else {
            return .none
        }
        var match: (kind: String, name: String, area: CGFloat)?
        func walk(_ view: NSView) {
            if !view.isHidden, let marker = view as? LayoutMarker.MarkerView {
                let kind = marker.accessibilityIdentifier()
                if kind == "sidebar-manual-row" || kind == "sidebar-smart-row" {
                    let local = marker.convert(windowPoint, from: nil)
                    if marker.bounds.contains(local), let name = marker.accessibilityLabel(), !name.isEmpty {
                        let area = marker.bounds.width * marker.bounds.height
                        if match == nil || area < match!.area {
                            match = (kind == "sidebar-manual-row" ? "manual" : "smart", name, area)
                        }
                    }
                }
            }
            for subview in view.subviews { walk(subview) }
        }
        walk(root)
        guard let match else { return .none }
        if match.kind == "manual", let id = readModel({ $0.manualCollectionID(named: match.name) }) ?? nil {
            return .manual(id)
        }
        if match.kind == "smart", let id = readModel({ $0.smartCollectionID(named: match.name) }) ?? nil {
            return .smart(id)
        }
        return .none
    }

    private func updateModel(_ body: @MainActor (AppModel) -> Void) {
        guard let model else { return }
        MainActor.assumeIsolated { body(model) }
    }

    private func readModel<T>(_ body: @MainActor (AppModel) -> T) -> T? {
        guard let model else { return nil }
        return MainActor.assumeIsolated { body(model) }
    }

    /// Le défilement de la barre, pas celui de la grille. L'overlay n'est pas toujours
    /// dans la vue qui défile : on reconnaît la barre aux lignes qu'elle contient.
    func sidebarScrollView() -> NSScrollView? {
        if let scroll = enclosingScrollView, scroll.documentView.map(containsSidebarRow) == true { return scroll }
        guard let root = window?.contentView, let marker = firstSidebarMarker(in: root) else { return nil }
        return marker.enclosingScrollView
    }

    private func firstSidebarMarker(in view: NSView) -> NSView? {
        if let marker = view as? LayoutMarker.MarkerView {
            let name = marker.accessibilityIdentifier()
            if name == "sidebar-library-row" || name == "sidebar-manual-row" { return marker }
        }
        for subview in view.subviews {
            if let found = firstSidebarMarker(in: subview) { return found }
        }
        return nil
    }

    private func containsSidebarRow(_ view: NSView) -> Bool {
        firstSidebarMarker(in: view) != nil
    }
}
