import AppKit
import CullingCore
import CullingMedia

// MARK: - Cellule

/// Vignette et ligne de liste : même demande de miniature, même sélection, même annulation hors écran.
protocol GridPhotoCell: NSCollectionViewItem {
    var onStarClick: ((Int) -> Void)? { get set }
    var thumbnailRequest: ThumbnailRequest? { get }
    func configure(
        photo: Photo, libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader?,
        decision: PhotoDecision?, noteKey: Int, role: SelectionRole, grouped: Bool
    )
    func setSelectionRole(_ role: SelectionRole, grouped: Bool)
    func updateDecision(_ decision: PhotoDecision?)
    func updateNote(_ key: Int)
    func setCoupleBadge(_ visible: Bool)
    func startLoading()
    func cancelLoading()
}

/// Ce que la vignette et la ligne ont en commun (slice 064) : sous-vues, demande de miniature, chargement
/// annulable, remise à zéro, voile de décision et libellé accessible. Chaque cellule garde sa disposition,
/// ses compteurs et l'ordre de ses mises à jour.
@MainActor
final class GridCellContent {
    let tile = TileView()
    let caption = FileNameLabel()
    let band = NoteBandView()
    let mark = DecisionMarkView()
    private(set) var photo: Photo?
    private(set) var request: ThumbnailRequest?
    private var thumbnails: ThumbnailLoader?
    private var canDecode = false
    private var loadTask: Task<Void, Never>?
    var role: SelectionRole = .none
    var grouped = false
    private(set) var coupleBadge = false

    /// Photo, demande de miniature, état, nom, pastille et bande. La cellule annule d'abord un chargement en
    /// cours ; chrome de sélection, image et annonce restent à sa charge.
    func bind(
        photo: Photo, libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader?,
        decision: PhotoDecision?, noteKey: Int, in view: NSView
    ) {
        self.photo = photo
        self.thumbnails = thumbnails
        canDecode = rootURL != nil && photo.state == .present
        let file = (rootURL ?? URL(fileURLWithPath: "/")).appendingPathComponent(photo.relativePath)
        request = ThumbnailRequest(
            libraryId: libraryID, relativePath: photo.relativePath, byteSize: photo.byteSize,
            modifiedAt: photo.modifiedAt, fileURL: file
        )
        tile.configure(state: photo.state, toolTip: photo.relativePath)
        caption.stringValue = photo.fileName
        view.toolTip = photo.relativePath
        view.alphaValue = photo.state == .unavailable ? 0.55 : 1
        mark.setDecision(decision)
        band.show(NoteBand(key: noteKey))
    }

    /// Image déjà en mémoire, sinon tuile vide en attendant le chargement.
    func showCachedImage() {
        if let request, let cached = thumbnails?.memoryImage(for: request) {
            GalleryTrace.count(.cellMemoryHit)
            tile.setImage(cached.cgImage)
        } else {
            GalleryTrace.count(.cellMemoryMiss)
            tile.setImage(nil)
        }
    }

    /// Banc 099 : photo affichée et présence de l'image, lues sans rien changer.
    var photoIDForTesting: Int64? { photo?.id }
    var hasImageForTesting: Bool { tile.hasImage }

    func applyChrome(isSelected: Bool) {
        tile.applyChrome(selected: isSelected, role: role, grouped: grouped, fileName: photo?.fileName ?? "")
    }

    func setCoupleBadge(_ visible: Bool) {
        coupleBadge = visible
        tile.setCoupleBadge(visible: visible)
    }

    /// Lance la demande de miniature si la cellule n'a pas d'image. `true` si une demande a été lancée.
    /// `marksUndecodable` : une photo présente dont la miniature échoue reçoit la marque d'erreur.
    @discardableResult
    func startLoading(marksUndecodable: Bool) -> Bool {
        guard loadTask == nil, let photo, let request, let thumbnails, !tile.hasImage else { return false }
        switch photo.state {
        case .unreadable:
            return false
        case .present, .unavailable:
            let allowDecoding = canDecode
            let photoID = photo.id
            loadTask = Task { [weak self] in
                let image = await thumbnails.load(request, allowDecoding: allowDecoding)
                guard !Task.isCancelled, let self, self.photo?.id == photoID else { return }
                if let image {
                    self.tile.setImage(image.cgImage)
                } else if marksUndecodable, photo.state == .present {
                    self.tile.markUndecodable()
                }
                self.applyDecisionPresentation()
                self.loadTask = nil
            }
            return true
        }
    }

    /// `true` si une demande était encore en cours.
    @discardableResult
    func cancelLoading() -> Bool {
        let wasLoading = loadTask != nil
        loadTask?.cancel()
        loadTask = nil
        return wasLoading
    }

    /// Remise à zéro avant réutilisation. Le chargement a déjà été annulé par la cellule.
    func reset(in view: NSView) {
        photo = nil
        request = nil
        role = .none
        grouped = false
        tile.resetPresentationChrome()
        tile.setImage(nil)
        caption.stringValue = ""
        band.onStar = nil
        band.show(.stars(0))
        mark.setDecision(nil)
        view.alphaValue = 1
        view.toolTip = nil
        view.setAccessibilityLabel(nil)
    }

    /// Voile et croix de rejet d'après la décision affichée.
    func applyDecisionPresentation() {
        let state = photo?.state ?? .present
        tile.setPhotoVeil(
            opacity: DecisionMarkStyle.photoVeilOpacity(
                decision: mark.decision, state: state, hasImage: tile.hasImage
            )
        )
        tile.setRejectCross(visible: DecisionMarkStyle.showsRejectCross(decision: mark.decision))
    }

    /// Le fichier peut être ouvert : dossier accessible et photo présente.
    var canReadFile: Bool { canDecode }

    /// Un seul élément accessible par cellule : nom, détails de la ligne (slice 102), couple, note, décision,
    /// sélection.
    func announce(in view: NSView, isSelected: Bool, details: [String] = []) {
        guard let photo else { return }
        var parts = [photo.fileName] + details
        if coupleBadge { parts.append(CoreModelL10n.capturePair(.badge)) }
        parts.append(contentsOf: [
            band.shown.accessibilityLabel,
            DecisionMarkStyle.decisionText(mark.decision),
            DecisionMarkStyle.selectionText(isSelected: isSelected, role: role, grouped: grouped),
        ])
        view.setAccessibilityElement(true)
        view.setAccessibilityLabel(parts.joined(separator: ", "))
        caption.setAccessibilityElement(false)
        band.setAccessibilityElement(false)
        mark.setAccessibilityElement(false)
    }
}

final class PhotoItem: NSCollectionViewItem, GridPhotoCell {
    static let identifier = NSUserInterfaceItemIdentifier("PhotoItem")

    private let content = GridCellContent()

    override func loadView() {
        view = NoteCellView(tile: content.tile, caption: content.caption, band: content.band, mark: content.mark)
    }

    override var isSelected: Bool {
        didSet { content.applyChrome(isSelected: isSelected) }
    }

    /// Nombre de fois où la cellule a été configurée (rechargée) et où sa
    /// pastille a changé. Lus par les tests : changer une décision ne doit
    /// toucher que la pastille de sa propre cellule.
    private(set) var configurationCount = 0
    private(set) var decisionUpdateCount = 0
    private(set) var noteUpdateCount = 0

    /// Pastille actuellement montrée par la cellule, ou `nil` si elle n'en montre pas.
    var decisionIndicator: DecisionIndicator? { content.mark.indicator }
    var noteBand: NoteBand { content.band.shown }
    var onStarClick: ((Int) -> Void)? {
        get { content.band.onStar }
        set { content.band.onStar = newValue }
    }
    var fileNameText: String { content.caption.stringValue }
    var thumbnailRequest: ThumbnailRequest? { content.request }
    /// Cadre de l'image dans la cellule. Le nom puis la bande sont en dessous, sans intersection.
    var imageFrame: NSRect { content.tile.frame }
    var fileNameFrame: NSRect { content.caption.frame }
    var noteFrame: NSRect { content.band.frame }

    /// Rang 1 à 5 si `point` (coordonnées de la cellule) tombe sur une étoile affichée.
    func starRank(at point: NSPoint) -> Int? {
        content.band.starRank(at: content.band.convert(point, from: view))
    }

    func starFrameInCell(rank: Int) -> NSRect? {
        guard let frame = content.band.starFrame(rank: rank) else { return nil }
        return view.convert(frame, from: content.band)
    }

    func syncFileNameVisibility(_ visible: Bool) {
        (view as? NoteCellView)?.showsFileNames = visible
    }

    func decisionBadgeFrameInCell() -> NSRect? {
        content.mark.isHidden ? nil : content.mark.frame
    }

    func configure(
        photo: Photo, libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader?,
        decision: PhotoDecision? = nil, noteKey: Int = 0,
        role: SelectionRole = .none, grouped: Bool = false
    ) {
        let trace = GalleryTrace.begin(.cellConfigure)
        defer { GalleryTrace.end(trace) }
        cancelLoading()
        configurationCount += 1
        content.bind(
            photo: photo, libraryID: libraryID, rootURL: rootURL, thumbnails: thumbnails,
            decision: decision, noteKey: noteKey, in: view
        )
        content.role = role
        content.grouped = grouped
        content.applyChrome(isSelected: isSelected)
        content.showCachedImage()
        content.applyDecisionPresentation()
        announce()
    }

    func setSelectionRole(_ role: SelectionRole, grouped: Bool) {
        content.role = role
        content.grouped = grouped
        content.applyChrome(isSelected: isSelected)
        announce()
    }

    func setCoupleBadge(_ visible: Bool) {
        content.setCoupleBadge(visible)
        announce()
    }

    /// Change l'icône de décision, sans toucher à la vignette ni à la sélection.
    func updateDecision(_ decision: PhotoDecision?) {
        guard content.mark.decision != decision else { return }
        decisionUpdateCount += 1
        content.mark.setDecision(decision)
        content.applyDecisionPresentation()
        announce()
    }

    /// Change la bande, sans recharger la vignette ni la sélection.
    func updateNote(_ key: Int) {
        let next = NoteBand(key: key)
        guard content.band.shown != next else { return }
        noteUpdateCount += 1
        content.band.show(next)
    }

    func startLoading() {
        content.startLoading(marksUndecodable: true)
    }

    func cancelLoading() {
        content.cancelLoading()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        cancelLoading()
        content.reset(in: view)
    }

    private func announce() {
        content.announce(in: view, isSelected: isSelected)
    }

    /// Lecture des tests (voile, cadre) et du banc 099 (photo affichée, image présente).
    var photoVeilOpacityForTesting: CGFloat { content.tile.photoVeilOpacityForTesting }
    var photoIDForTesting: Int64? { content.photoIDForTesting }
    var hasImageForTesting: Bool { content.hasImageForTesting }
    var selectionBorderWidthForTesting: CGFloat { content.tile.selectionBorderWidthForTesting }

    func applyThumbnailForTesting(_ image: CGImage?) {
        content.tile.setImage(image)
        content.applyDecisionPresentation()
    }
}

/// Ce que dit la pastille d'une vignette : son symbole et son libellé
/// d'accessibilité (la couleur n'est qu'un renfort).
struct DecisionIndicator: Equatable {
    var symbol: String
    var accessibilityLabel: String
}

/// Image au-dessus, nom de fichier, puis bande de note. Ni le nom ni la bande ne couvrent la photo.
/// Le nom et les étoiles partent du bord gauche de la photo. L'icône de décision reste au bord droit.
final class NoteCellView: NSView {
    let tile: TileView
    let caption: FileNameLabel
    let band: NoteBandView
    let mark: DecisionMarkView
    /// Présentation seule : le nom reste dans le libellé accessible de la vignette.
    var showsFileNames = true {
        didSet { guard oldValue != showsFileNames else { return }; needsLayout = true }
    }

    init(tile: TileView, caption: FileNameLabel, band: NoteBandView, mark: DecisionMarkView) {
        self.tile = tile
        self.caption = caption
        self.band = band
        self.mark = mark
        super.init(frame: .zero)
        addSubview(tile)
        addSubview(caption)
        addSubview(band)
        addSubview(mark)
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func layout() {
        super.layout()
        let bandHeight = GridMetrics.noteBandHeight
        let nameHeight = showsFileNames ? GridMetrics.fileNameHeight : 0
        let nameGap = showsFileNames ? GridMetrics.fileNameGap : 0
        let imageGap = GridMetrics.noteBandGap
        let belowImage = bandHeight + nameGap + nameHeight + imageGap
        let imageHeight = max(0, bounds.height - belowImage)
        band.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bandHeight)
        caption.isHidden = !showsFileNames
        if showsFileNames {
            caption.frame = NSRect(
                x: 0, y: bandHeight + nameGap, width: bounds.width, height: nameHeight
            )
        } else {
            caption.frame = .zero
        }
        tile.frame = NSRect(x: 0, y: belowImage, width: bounds.width, height: imageHeight)
        // Collé au bord droit de la photo, centré verticalement dans la bande.
        let side = DecisionMarkView.side
        mark.frame = NSRect(
            x: bounds.width - side, y: (bandHeight - side) / 2, width: side, height: side
        )
    }
}
