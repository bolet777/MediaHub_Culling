import AppKit
import CullingCore
import CullingMedia

/// Ligne de la liste, une seule ligne de texte : miniature et nom, date et heure de prise de vue, réglages, format
/// et poids, étoiles, puis l'icône de décision (slice 102). Les métadonnées sont lues pour les lignes affichées
/// seulement, hors du fil principal, et annulées quand la ligne quitte l'écran, comme la miniature.
final class PhotoListItem: NSCollectionViewItem, GridPhotoCell {
    static let identifier = NSUserInterfaceItemIdentifier("PhotoListItem")
    static let rowHeight: CGFloat = 44
    /// Demandes réellement lancées, y compris celles qui ne décodent pas. Les tests bornent ce compte.
    static var startedLoads = 0
    /// Annulations d'une demande encore en cours, quand la ligne quitte l'écran.
    static var cancelledLoads = 0
    /// Lectures de détails lancées (date, réglages). Les tests bornent ce compte.
    static var startedDetailLoads = 0

    private let content = GridCellContent()
    private var detailsLoader: ShootingDetailsLoader?
    private var detailsTask: Task<Void, Never>?
    /// Détails montrés ; `nil` tant qu'ils n'ont pas été lus.
    private(set) var details: ShootingDetails?

    var thumbnailRequest: ThumbnailRequest? { content.request }
    var fileNameText: String { content.caption.stringValue }
    var fileNameLineBreakMode: NSLineBreakMode { content.caption.lineBreakMode }
    var noteBand: NoteBand { content.band.shown }
    var decisionIndicator: DecisionIndicator? { content.mark.indicator }
    var onStarClick: ((Int) -> Void)? {
        get { content.band.onStar }
        set { content.band.onStar = newValue }
    }

    private var row: ListRowView? { view as? ListRowView }

    override func loadView() {
        content.caption.lineBreakMode = .byTruncatingTail
        if let cell = content.caption.cell as? NSTextFieldCell {
            cell.lineBreakMode = .byTruncatingTail
        }
        view = ListRowView(tile: content.tile, caption: content.caption, band: content.band, mark: content.mark)
    }

    func configure(
        photo: Photo, libraryID: Int64, rootURL: URL?, thumbnails: ThumbnailLoader?,
        decision: PhotoDecision?, noteKey: Int, role: SelectionRole = .none, grouped: Bool = false
    ) {
        cancelLoading()
        content.bind(
            photo: photo, libraryID: libraryID, rootURL: rootURL, thumbnails: thumbnails,
            decision: decision, noteKey: noteKey, in: view
        )
        row?.showFile(format: ListRowText.format(photo), size: ListRowText.size(photo))
        showDetails(nil)
        setSelectionRole(role, grouped: grouped)
        content.showCachedImage()
        content.applyDecisionPresentation()
        announce()
    }

    /// Colonnes choisies et lecteur des détails. Appelé après `configure` ; montre les détails déjà en mémoire.
    func attachDetails(_ loader: ShootingDetailsLoader?, columns: Set<LibraryListColumn>) {
        detailsLoader = loader
        row?.columns = columns
        if details == nil, let request = content.request, content.canReadFile,
           let cached = loader?.cached(request) {
            showDetails(cached)
        }
        announce()
    }

    /// Les colonnes choisies changent sur une ligne déjà affichée : disposition et lecture si besoin.
    func setColumns(_ columns: Set<LibraryListColumn>) {
        guard row?.columns != columns else { return }
        row?.columns = columns
        announce()
        startDetailsLoading()
    }

    func setSelectionRole(_ role: SelectionRole, grouped: Bool) {
        content.role = role
        content.grouped = grouped
        content.applyChrome(isSelected: isSelected)
        content.tile.setAccessibilityElement(false)
        announce()
    }

    func updateDecision(_ decision: PhotoDecision?) {
        content.mark.setDecision(decision)
        content.applyDecisionPresentation()
        announce()
    }

    func setCoupleBadge(_ visible: Bool) {
        content.setCoupleBadge(visible)
        announce()
    }

    func updateNote(_ key: Int) {
        content.band.show(NoteBand(key: key))
        announce()
    }

    func startLoading() {
        if content.startLoading(marksUndecodable: false) { PhotoListItem.startedLoads += 1 }
        startDetailsLoading()
    }

    func cancelLoading() {
        if content.cancelLoading() { PhotoListItem.cancelledLoads += 1 }
        detailsTask?.cancel()
        detailsTask = nil
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        cancelLoading()
        content.reset(in: view)
        showDetails(nil)
        row?.showFile(format: "", size: "")
    }

    /// Lit date et réglages si une de leurs colonnes est choisie, que le fichier est lisible et qu'ils manquent.
    private func startDetailsLoading() {
        guard detailsTask == nil, details == nil, let loader = detailsLoader, let request = content.request,
              content.canReadFile, let columns = row?.columns,
              columns.contains(.captureDate) || columns.contains(.settings)
        else { return }
        PhotoListItem.startedDetailLoads += 1
        let photoID = content.photo?.id
        detailsTask = Task { [weak self] in
            let read = await loader.load(request)
            guard !Task.isCancelled, let self, self.content.photo?.id == photoID else { return }
            self.detailsTask = nil
            if let read {
                self.showDetails(read)
                self.announce()
            }
        }
    }

    private func showDetails(_ value: ShootingDetails?) {
        details = value
        row?.showDetails(
            date: value?.captured.flatMap(ListRowText.captureDate) ?? "",
            settings: value.map(ListRowText.settings) ?? []
        )
    }

    private func announce() {
        content.announce(in: view, isSelected: isSelected, details: row?.spokenDetails ?? [])
    }

    var photoVeilOpacityForTesting: CGFloat { content.tile.photoVeilOpacityForTesting }
    var selectionBorderWidthForTesting: CGFloat { content.tile.selectionBorderWidthForTesting }

    func applyThumbnailForTesting(_ image: CGImage?) {
        content.tile.setImage(image)
        content.applyDecisionPresentation()
    }
}

/// Une ligne. Colonnes à largeur fixe depuis le bord droit (`ListRowLayout`) ; le nom prend le reste. Une
/// fenêtre étroite masque d'abord le poids, puis les réglages.
final class ListRowView: NSView {
    let tile: TileView
    let caption: FileNameLabel
    let band: NoteBandView
    let mark: DecisionMarkView
    let dateLabel = ListMetaLabel(alignment: .left)
    /// Focale, ouverture, vitesse, ISO.
    let settingLabels: [ListMetaLabel] = [
        ListMetaLabel(alignment: .right), ListMetaLabel(alignment: .left),
        ListMetaLabel(alignment: .right), ListMetaLabel(alignment: .right),
    ]
    let formatLabel = ListMetaLabel(alignment: .left)
    let sizeLabel = ListMetaLabel(alignment: .right)
    var columns = LibraryListColumns.all {
        didSet { if oldValue != columns { needsLayout = true } }
    }

    /// Champs montrés à la largeur actuelle.
    var shownFields: Set<ListRowField> { ListRowLayout.fields(visible: columns, width: bounds.width) }

    init(tile: TileView, caption: FileNameLabel, band: NoteBandView, mark: DecisionMarkView) {
        self.tile = tile
        self.caption = caption
        self.band = band
        self.mark = mark
        super.init(frame: .zero)
        for subview: NSView in [tile, caption, dateLabel] + settingLabels + [formatLabel, sizeLabel, band, mark] {
            addSubview(subview)
        }
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    func showFile(format: String, size: String) {
        formatLabel.stringValue = format
        sizeLabel.stringValue = size
    }

    func showDetails(date: String, settings: [String]) {
        dateLabel.stringValue = date
        for (index, label) in settingLabels.enumerated() {
            label.stringValue = index < settings.count ? settings[index] : ""
        }
    }

    /// Textes des colonnes choisies, pour le libellé accessible de la ligne. Indépendant de la largeur.
    var spokenDetails: [String] {
        var parts: [String] = []
        if columns.contains(.captureDate) { parts.append(dateLabel.stringValue) }
        if columns.contains(.settings) {
            parts.append(settingLabels.map(\.stringValue).filter { !$0.isEmpty }.joined(separator: " "))
        }
        if columns.contains(.formatSize) { parts += [formatLabel.stringValue, sizeLabel.stringValue] }
        return parts.filter { !$0.isEmpty }
    }

    override func layout() {
        super.layout()
        let m = ListRowMetrics.self
        let fields = shownFields
        let midY = bounds.midY
        let textHeight = GridMetrics.fileNameHeight
        func place(_ view: NSView, x: CGFloat, width: CGFloat, height: CGFloat = textHeight) {
            view.frame = NSRect(x: x, y: midY - height / 2, width: width, height: height)
        }

        tile.frame = NSRect(x: m.pad, y: midY - m.thumb / 2, width: m.thumb, height: m.thumb)
        let markSide = DecisionMarkView.side
        var right = bounds.width - m.pad - markSide
        place(mark, x: right, width: markSide, height: markSide)

        band.isHidden = !fields.contains(.stars)
        if fields.contains(.stars) {
            right -= m.markGap + m.stars
            place(band, x: right, width: m.stars, height: GridMetrics.noteBandHeight)
        }

        formatLabel.isHidden = !fields.contains(.format)
        sizeLabel.isHidden = !fields.contains(.size)
        if fields.contains(.format) {
            right -= m.columnGap
            if fields.contains(.size) {
                right -= m.size
                place(sizeLabel, x: right, width: m.size)
                right -= m.innerGap
            }
            right -= m.format
            place(formatLabel, x: right, width: m.format)
        }

        let showsSettings = fields.contains(.settings)
        settingLabels.forEach { $0.isHidden = !showsSettings }
        if showsSettings {
            right -= m.columnGap + m.settings
            var x = right
            for (label, width) in zip(settingLabels, m.settingWidths) {
                place(label, x: x, width: width)
                x += width + m.innerGap
            }
        }

        dateLabel.isHidden = !fields.contains(.date)
        if fields.contains(.date) {
            right -= m.columnGap + m.date
            place(dateLabel, x: right, width: m.date)
        }

        let captionX = m.pad + m.thumb + m.thumbGap
        place(caption, x: captionX, width: max(0, right - m.columnGap - captionX))
    }
}
