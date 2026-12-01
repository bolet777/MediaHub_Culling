import AppKit
import CullingCore
import CullingMedia
import SwiftUI

/// Grille `NSCollectionView` (docs/02-architecture.md, section 5) : mémoire
/// stable, sélection et clavier. Les vignettes sont demandées pour les
/// cellules affichées seulement, et annulées quand la cellule disparaît.
///
/// Le comportement (focus, flèches, sélection) vit dans `PhotoGridView`, sans
/// SwiftUI, pour pouvoir être testé hors de la fenêtre.
struct PhotoGrid: NSViewRepresentable {
    let photos: [Photo]
    let libraryID: Int64
    let rootURL: URL?
    let thumbnails: ThumbnailLoader
    /// Change chaque fois que la grille doit reprendre le focus clavier.
    let focusToken: Int
    @Binding var selectedID: Int64?

    func makeNSView(context: Context) -> PhotoGridView {
        PhotoGridView()
    }

    /// La grille prend la place proposée ; sa hauteur de contenu ne compte pas.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PhotoGridView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 480, height: 320))
    }

    func updateNSView(_ nsView: PhotoGridView, context: Context) {
        let binding = $selectedID
        nsView.onSelectionChange = { binding.wrappedValue = $0 }
        nsView.apply(
            photos: photos, libraryID: libraryID, rootURL: rootURL,
            thumbnails: thumbnails, selectedID: selectedID, focusToken: focusToken
        )
    }
}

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

    static func columns(forWidth width: CGFloat) -> Int {
        let available = max(width - 2 * inset, targetWidth)
        return max(1, Int(floor((available + spacing) / (targetWidth + spacing))))
    }

    static func itemSize(forWidth width: CGFloat) -> NSSize {
        let available = max(width - 2 * inset, targetWidth)
        let columns = CGFloat(self.columns(forWidth: width))
        let side = floor((available - (columns - 1) * spacing) / columns)
        return NSSize(width: side, height: floor(side * 0.75))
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

/// `NSCollectionView` qui traite les flèches elle-même : le comportement ne
/// dépend ni d'une sélection préalable, ni de la version de macOS.
final class GridCollectionView: NSCollectionView {
    var onMove: ((GridMove) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        let blocked: NSEvent.ModifierFlags = [.command, .option, .control]
        if let move = GridMove(keyCode: event.keyCode), event.modifierFlags.isDisjoint(with: blocked) {
            onMove?(move)
        } else {
            super.keyDown(with: event)
        }
    }
}

@MainActor
final class PhotoGridView: NSScrollView, NSCollectionViewDataSource, NSCollectionViewDelegateFlowLayout {
    let collectionView = GridCollectionView()
    /// Appelé de façon synchrone à chaque changement de sélection voulu par la
    /// personne (clic ou flèche), jamais pour un changement appliqué par le modèle.
    var onSelectionChange: ((Int64?) -> Void)?

    private(set) var photos: [Photo] = []
    private var libraryID: Int64?
    private var rootURL: URL?
    private var thumbnails: ThumbnailLoader?
    private var lastFocusToken: Int?
    private var isApplying = false

    /// Une grille n'impose aucune taille à SwiftUI : elle remplit la place donnée.
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let layout = GridFlowLayout()
        layout.minimumInteritemSpacing = GridMetrics.spacing
        layout.minimumLineSpacing = GridMetrics.spacing
        layout.sectionInset = NSEdgeInsets(
            top: 4, left: GridMetrics.inset, bottom: 24, right: GridMetrics.inset
        )
        collectionView.collectionViewLayout = layout
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = false
        collectionView.allowsEmptySelection = true
        collectionView.backgroundColors = [.clear]
        collectionView.register(PhotoItem.self, forItemWithIdentifier: PhotoItem.identifier)
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.onMove = { [weak self] in self?.moveSelection($0) }
        documentView = collectionView
        hasVerticalScroller = true
        drawsBackground = false
        borderType = .noBorder
        scrollerStyle = .overlay
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non utilisé") }

    // MARK: Focus

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // À l'ouverture, ou quand la grille apparaît (premières photos trouvées).
        if window != nil { focusSoon() }
    }

    /// Reprend le focus clavier au prochain tour de boucle, une fois la mise à
    /// jour de vue en cours terminée.
    func focusSoon() {
        DispatchQueue.main.async { [weak self] in self?.focusGrid() }
    }

    @discardableResult
    func focusGrid() -> Bool {
        guard let window else { return false }
        if window.firstResponder === collectionView { return true }
        return window.makeFirstResponder(collectionView)
    }

    var hasFocus: Bool { window?.firstResponder === collectionView }

    // MARK: Données

    func apply(
        photos newPhotos: [Photo], libraryID newLibraryID: Int64, rootURL newRoot: URL?,
        thumbnails newThumbnails: ThumbnailLoader, selectedID: Int64?, focusToken: Int
    ) {
        isApplying = true
        defer { isApplying = false }
        thumbnails = newThumbnails
        let rootChanged = rootURL != newRoot
        rootURL = newRoot

        if libraryID != newLibraryID {
            libraryID = newLibraryID
            photos = newPhotos
            collectionView.reloadData()
        } else {
            if photos != newPhotos { update(to: newPhotos) }
            // L'accès au dossier vient de s'ouvrir ou de se fermer : les
            // cellules doivent refaire leur demande de vignette.
            if rootChanged { collectionView.reloadData() }
        }
        applySelection(selectedID)

        if lastFocusToken != focusToken {
            lastFocusToken = focusToken
            focusSoon()
        }
    }

    /// Met la grille à jour par différence : les cellules conservées ne
    /// clignotent pas pendant que la découverte ajoute des photos.
    private func update(to newPhotos: [Photo]) {
        let old = photos
        let difference = newPhotos.map(\.id).difference(from: old.map(\.id))
        var removals: Set<IndexPath> = []
        var insertions: Set<IndexPath> = []
        for change in difference {
            switch change {
            case let .remove(offset, _, _): removals.insert(IndexPath(item: offset, section: 0))
            case let .insert(offset, _, _): insertions.insert(IndexPath(item: offset, section: 0))
            }
        }
        if !difference.isEmpty {
            collectionView.performBatchUpdates {
                photos = newPhotos
                collectionView.deleteItems(at: removals)
                collectionView.insertItems(at: insertions)
            }
        } else {
            photos = newPhotos
        }
        // Même identifiant, état différent (illisible, indisponible, revenue).
        let oldByID = Dictionary(uniqueKeysWithValues: old.map { ($0.id, $0) })
        var changed: Set<IndexPath> = []
        for (index, photo) in newPhotos.enumerated() {
            if let previous = oldByID[photo.id], previous != photo {
                changed.insert(IndexPath(item: index, section: 0))
            }
        }
        if !changed.isEmpty { collectionView.reloadItems(at: changed) }
    }

    // MARK: Sélection

    var selectedID: Int64? {
        collectionView.selectionIndexPaths.first.flatMap { $0.item < photos.count ? photos[$0.item].id : nil }
    }

    private func applySelection(_ id: Int64?) {
        let target: Set<IndexPath>
        if let id, let index = photos.firstIndex(where: { $0.id == id }) {
            target = [IndexPath(item: index, section: 0)]
        } else {
            target = []
        }
        guard collectionView.selectionIndexPaths != target else { return }
        collectionView.selectionIndexPaths = target
    }

    private var columns: Int { GridMetrics.columns(forWidth: collectionView.bounds.width) }

    func moveSelection(_ move: GridMove) {
        let current = collectionView.selectionIndexPaths.first?.item
        guard let index = GridMetrics.target(
            from: current, move: move, count: photos.count, columns: columns
        ) else { return }
        let path = IndexPath(item: index, section: 0)
        if current != index || collectionView.selectionIndexPaths.isEmpty {
            collectionView.selectionIndexPaths = [path]
            publishSelection()
        }
        collectionView.scrollToItems(at: [path], scrollPosition: .nearestVerticalEdge)
    }

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        publishSelection()
    }

    func collectionView(_ collectionView: NSCollectionView, didDeselectItemsAt indexPaths: Set<IndexPath>) {
        publishSelection()
    }

    /// Synchrone : le modèle reflète toujours la sélection la plus récente.
    /// Une publication différée laissait une mise à jour de vue ancienne
    /// annuler une flèche pressée entre-temps.
    private func publishSelection() {
        guard !isApplying else { return }
        onSelectionChange?(selectedID)
    }

    // MARK: Source de données

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        photos.count
    }

    func collectionView(
        _ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath
    ) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: PhotoItem.identifier, for: indexPath)
        guard let cell = item as? PhotoItem, indexPath.item < photos.count, let libraryID else { return item }
        cell.configure(photo: photos[indexPath.item], libraryID: libraryID, rootURL: rootURL, thumbnails: thumbnails)
        return cell
    }

    func collectionView(
        _ collectionView: NSCollectionView, willDisplay item: NSCollectionViewItem,
        forRepresentedObjectAt indexPath: IndexPath
    ) {
        (item as? PhotoItem)?.startLoading()
    }

    func collectionView(
        _ collectionView: NSCollectionView, didEndDisplaying item: NSCollectionViewItem,
        forRepresentedObjectAt indexPath: IndexPath
    ) {
        (item as? PhotoItem)?.cancelLoading()
    }

    func collectionView(
        _ collectionView: NSCollectionView, layout collectionViewLayout: NSCollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> NSSize {
        GridMetrics.itemSize(forWidth: collectionView.bounds.width)
    }
}

/// Recalcule la taille des cellules quand la fenêtre change de largeur.
final class GridFlowLayout: NSCollectionViewFlowLayout {
    override func shouldInvalidateLayout(forBoundsChange newBounds: NSRect) -> Bool {
        newBounds.width != collectionView?.bounds.width || super.shouldInvalidateLayout(forBoundsChange: newBounds)
    }
}

// MARK: - Cellule

final class PhotoItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("PhotoItem")

    private let tile = TileView()
    private var photo: Photo?
    private var canDecode = false
    private var request: ThumbnailRequest?
    private var thumbnails: ThumbnailLoader?
    private var loadTask: Task<Void, Never>?

    override func loadView() {
        view = tile
    }

    override var isSelected: Bool {
        didSet { tile.setSelected(isSelected) }
    }

    func configure(photo: Photo, libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader?) {
        cancelLoading()
        self.photo = photo
        self.thumbnails = thumbnails
        canDecode = rootURL != nil && photo.state == .present
        let file = (rootURL ?? URL(fileURLWithPath: "/")).appendingPathComponent(photo.relativePath)
        request = ThumbnailRequest(
            libraryId: libraryID, relativePath: photo.relativePath, byteSize: photo.byteSize,
            modifiedAt: photo.modifiedAt, fileURL: file
        )
        tile.configure(state: photo.state, toolTip: photo.relativePath)
        tile.setSelected(isSelected)
        if let request, let cached = thumbnails?.memoryImage(for: request) {
            tile.setImage(cached.cgImage)
        } else {
            tile.setImage(nil)
        }
    }

    func startLoading() {
        guard loadTask == nil, let photo, let request, let thumbnails, !tile.hasImage else { return }
        switch photo.state {
        case .unreadable:
            return
        case .present, .unavailable:
            let allowDecoding = canDecode
            let photoID = photo.id
            loadTask = Task { [weak self] in
                let image = await thumbnails.load(request, allowDecoding: allowDecoding)
                guard !Task.isCancelled, let self, self.photo?.id == photoID else { return }
                if let image {
                    self.tile.setImage(image.cgImage)
                } else if photo.state == .present {
                    self.tile.markUndecodable()
                }
                self.loadTask = nil
            }
        }
    }

    func cancelLoading() {
        loadTask?.cancel()
        loadTask = nil
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        cancelLoading()
        photo = nil
        request = nil
        tile.setImage(nil)
    }
}

/// Vignette arrondie, anneau pêche à la sélection, marque pour une photo
/// illisible ou indisponible.
final class TileView: NSView {
    private let imageLayer = CALayer()
    private let badge = NSImageView()
    private var state: PhotoState = .present
    private var selected = false
    var hasImage: Bool { imageLayer.contents != nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = Theme.nsCard.cgColor
        layer?.borderColor = Theme.nsPeach.cgColor
        imageLayer.contentsGravity = .resizeAspectFill
        imageLayer.masksToBounds = true
        layer?.addSublayer(imageLayer)
        badge.imageScaling = .scaleProportionallyUpOrDown
        badge.contentTintColor = Theme.nsPeach
        badge.translatesAutoresizingMaskIntoConstraints = false
        addSubview(badge)
        NSLayoutConstraint.activate([
            badge.centerXAnchor.constraint(equalTo: centerXAnchor),
            badge.centerYAnchor.constraint(equalTo: centerYAnchor),
            badge.widthAnchor.constraint(equalToConstant: 30),
            badge.heightAnchor.constraint(equalToConstant: 30),
        ])
        badge.isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non utilisé") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.frame = bounds
        CATransaction.commit()
    }

    func configure(state: PhotoState, toolTip: String) {
        self.state = state
        self.toolTip = toolTip
        updateBadge()
        alphaValue = state == .unavailable ? 0.55 : 1
    }

    func setImage(_ image: CGImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contents = image
        CATransaction.commit()
        updateBadge()
    }

    func markUndecodable() {
        badge.image = symbol("exclamationmark.triangle")
        badge.isHidden = false
    }

    func setSelected(_ value: Bool) {
        selected = value
        layer?.borderWidth = value ? 3 : 0
    }

    private func updateBadge() {
        switch state {
        case .unreadable:
            badge.image = symbol("exclamationmark.triangle")
            badge.isHidden = false
        case .unavailable:
            badge.image = symbol("externaldrive.badge.xmark")
            badge.isHidden = hasImage
        case .present:
            badge.isHidden = true
        }
    }

    private func symbol(_ name: String) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 24, weight: .light))
    }
}
