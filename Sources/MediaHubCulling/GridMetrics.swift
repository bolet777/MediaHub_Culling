import AppKit
import CullingCore
import CullingMedia

enum GridMove {
    case left, right, up, down

    init?(keyCode: UInt16) {
        switch keyCode {
        case 123: self = .left
        case 124: self = .right
        case 125: self = .down
        case 126: self = .up
        default: return nil
        }
    }
}

enum GridMetrics {
    static let spacing: CGFloat = 14
    static let inset: CGFloat = 24
    static let targetWidth: CGFloat = 190
    /// Nom de fichier sous l'image, serré contre la bande de note. Même hauteur
    /// de bande pour les étoiles et pour « À vérifier ».
    static let fileNameHeight: CGFloat = 14
    static let fileNameGap: CGFloat = 0
    static let noteBandHeight: CGFloat = 18
    static let noteBandGap: CGFloat = 4

    static func columns(forWidth width: CGFloat) -> Int {
        let available = max(width - 2 * inset, targetWidth)
        return max(1, Int(floor((available + spacing) / (targetWidth + spacing))))
    }

    /// Effet réel du réglage « noms sous les vignettes » sur la disposition courante.
    static func layoutShowsFileNames(mode: LibraryDisplayMode, preference: Bool) -> Bool {
        mode == .thumbnails && preference
    }

    static func itemSize(forWidth width: CGFloat, showsFileNames: Bool = true) -> NSSize {
        let available = max(width - 2 * inset, targetWidth)
        let columns = CGFloat(self.columns(forWidth: width))
        let side = floor((available - (columns - 1) * spacing) / columns)
        let image = floor(side * 0.75)
        let nameBlock = showsFileNames ? fileNameHeight + fileNameGap : 0
        return NSSize(
            width: side,
            height: image + noteBandGap + nameBlock + noteBandHeight
        )
    }

    /// Hauteur d'une rangée (cellule + espacement vertical) pour les tolérances d'ancrage.
    static func rowStride(
        forWidth width: CGFloat, displayMode: LibraryDisplayMode, showsFileNames: Bool = true
    ) -> CGFloat {
        let cell = displayMode == .list
            ? PhotoListItem.rowHeight
            : itemSize(forWidth: width, showsFileNames: showsFileNames).height
        return cell + spacing
    }

    static func estimatedItemFrame(
        itemIndex: Int, width: CGFloat, displayMode: LibraryDisplayMode, columns: Int,
        showsFileNames: Bool = true
    ) -> NSRect {
        let topInset: CGFloat = 4
        if displayMode == .list {
            let line = PhotoListItem.rowHeight
            return NSRect(
                x: inset, y: topInset + CGFloat(itemIndex) * line,
                width: max(120, width - inset * 2), height: line
            )
        }
        let cols = max(1, columns)
        let size = itemSize(forWidth: width, showsFileNames: showsFileNames)
        let row = itemIndex / cols
        let col = itemIndex % cols
        let x = inset + CGFloat(col) * (size.width + spacing)
        let y = topInset + CGFloat(row) * (size.height + spacing)
        return NSRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// Indice de la cellule atteinte par une flèche. Sans sélection, toute
    /// flèche choisit la première photo.
    static func target(from current: Int?, move: GridMove, count: Int, columns: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let current, current >= 0, current < count else { return 0 }
        switch move {
        case .left: return max(0, current - 1)
        case .right: return min(count - 1, current + 1)
        case .up: return current - columns >= 0 ? current - columns : current
        case .down:
            if current + columns <= count - 1 { return current + columns }
            // Dernière ligne partielle : on descend sur la dernière photo.
            return current / columns < (count - 1) / columns ? count - 1 : current
        }
    }
}
