import AppKit
import CullingCore
import CullingMedia

/// Nom de fichier, une ligne alignée sur le bord gauche de la photo.
/// Tronqué au milieu pour garder l'extension. Les clics traversent : la cellule sélectionne.
final class FileNameLabel: NSTextField {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        cell = FlushLabelCell(textCell: "")
        isEditable = false
        isSelectable = false
        isBezeled = false
        drawsBackground = false
        font = .systemFont(ofSize: 11, weight: .regular)
        textColor = Theme.nsTextSecondary
        alignment = .left
        maximumNumberOfLines = 1
        lineBreakMode = .byTruncatingMiddle
        if let cell = cell as? NSTextFieldCell {
            cell.wraps = false
            cell.lineBreakMode = .byTruncatingMiddle
            cell.truncatesLastVisibleLine = true
        }
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Champ sans le retrait interne d'AppKit, pour que le glyphe parte du bord gauche du cadre.
final class FlushLabelCell: NSTextFieldCell {
    override func titleRect(forBounds rect: NSRect) -> NSRect { rect }
    override func drawingRect(forBounds rect: NSRect) -> NSRect { rect }
}

/// Coche, horloge ou croix de la décision, dans un disque plein, à droite de la bande, au bord de la photo.
/// Cadre carré de taille fixe, symbole centré à son échelle naturelle : aucune déformation.
/// Sans décision, la vue est cachée et l'emplacement reste vide. Les clics traversent.
final class DecisionMarkView: NSImageView {
    static let side: CGFloat = GridMetrics.noteBandHeight
    private(set) var decision: PhotoDecision?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        imageScaling = .scaleNone
        imageAlignment = .alignCenter
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override var intrinsicContentSize: NSSize { NSSize(width: Self.side, height: Self.side) }

    func setDecision(_ value: PhotoDecision?) {
        decision = value
        guard let value else {
            isHidden = true
            image = nil
            setAccessibilityLabel(nil)
            return
        }
        image = Self.disc(
            symbol: value.action.symbol,
            discFill: DecisionMarkStyle.nsDisc(value),
            glyphFill: DecisionMarkStyle.nsGlyph(value)
        )
        contentTintColor = nil
        setAccessibilityLabel(DecisionMarkStyle.decisionText(value))
        isHidden = false
    }

    /// Disque 16 pt centré dans le cadre 18 pt ; glyphe teinté, pas de symbole blanc.
    static let discDiameter: CGFloat = 16

    private static func disc(symbol: String, discFill: NSColor, glyphFill: NSColor) -> NSImage {
        let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 9, weight: .heavy))?
            .withSymbolConfiguration(.init(paletteColors: [glyphFill]))
        let canvas = NSSize(width: side, height: side)
        return NSImage(size: canvas, flipped: false) { rect in
            let d = discDiameter
            let circle = NSRect(x: (rect.width - d) / 2, y: (rect.height - d) / 2, width: d, height: d)
            discFill.setFill()
            NSBezierPath(ovalIn: circle).fill()
            if let glyph {
                let g = glyph.size
                glyph.draw(
                    in: NSRect(x: circle.midX - g.width / 2, y: circle.midY - g.height / 2,
                               width: g.width, height: g.height),
                    from: .zero, operation: .sourceOver, fraction: 1
                )
            }
            return true
        }
    }

    var indicator: DecisionIndicator? {
        guard !isHidden, let decision else { return nil }
        return DecisionIndicator(
            symbol: decision.action.symbol, accessibilityLabel: accessibilityLabel() ?? ""
        )
    }
}

/// Cinq étoiles, ou le texte « À vérifier », alignés sur le bord gauche de la photo.
/// Un clic sur une étoile note. Le reste de la bande laisse passer le clic : la cellule sélectionne.
final class NoteBandView: NSView {
    private(set) var shown = NoteBand.stars(0)
    var onStar: ((Int) -> Void)?
    private let stars = (0..<5).map { _ in NSImageView() }
    private let review = NSTextField(labelWithString: PhotoGridChrome.reviewBandLabel)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        for view in stars {
            view.imageScaling = .scaleProportionallyUpOrDown
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        review.cell = FlushLabelCell(textCell: PhotoGridChrome.reviewBandLabel)
        review.font = .systemFont(ofSize: 11, weight: .medium)
        review.textColor = Theme.nsTextSecondary
        review.alignment = .left
        review.isEditable = false
        review.isSelectable = false
        review.isBezeled = false
        review.drawsBackground = false
        review.setAccessibilityElement(false)
        addSubview(review)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        show(.stars(0))
    }

    private static let starSide: CGFloat = 12
    private static let starGap: CGFloat = 3

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func hitTest(_ point: NSPoint) -> NSView? {
        starRank(at: convert(point, from: superview)) == nil ? nil : self
    }

    override func mouseDown(with event: NSEvent) {
        guard event.clickCount == 1 else { return }
        guard let rank = starRank(at: convert(event.locationInWindow, from: nil)) else { return }
        onStar?(rank)
    }

    /// Rang 1 à 5, ou rien si le point n'est pas sur une étoile affichée.
    func starRank(at point: NSPoint) -> Int? {
        guard case .stars = shown, bounds.contains(point) else { return nil }
        let pitch = Self.starSide + Self.starGap
        let width = 5 * Self.starSide + 4 * Self.starGap
        guard point.x >= 0, point.x < width else { return nil }
        return min(4, Int(point.x / pitch)) + 1
    }

    func starFrame(rank: Int) -> NSRect? {
        guard (1 ... 5).contains(rank), case .stars = shown else { return nil }
        return stars[rank - 1].frame
    }

    override func layout() {
        super.layout()
        let side = Self.starSide
        let gap = Self.starGap
        var x: CGFloat = 0
        let y = (bounds.height - side) / 2
        for view in stars {
            view.frame = NSRect(x: x, y: y, width: side, height: side)
            x += side + gap
        }
        review.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height)
    }

    func show(_ band: NoteBand) {
        shown = band
        setAccessibilityLabel(band.accessibilityLabel)
        switch band {
        case .review:
            stars.forEach { $0.isHidden = true }
            review.isHidden = false
        case let .stars(count):
            review.isHidden = true
            for (index, view) in stars.enumerated() {
                let filled = index < count
                view.isHidden = false
                view.image = NSImage(
                    systemSymbolName: filled ? "star.fill" : "star", accessibilityDescription: nil
                )
                view.contentTintColor = filled ? Theme.nsPeach : Theme.nsCopper
                view.symbolConfiguration = .init(pointSize: 11, weight: .semibold)
            }
        }
        needsLayout = true
    }
}

/// Vignette arrondie, cadre cuivre à la sélection, marque pour une photo
/// illisible ou indisponible. La petite icône de décision est dans la bande.
/// Le grand X de rejet est une couche sur l'image : il ne reçoit aucun clic.
final class TileView: NSView {
    private let imageLayer = CALayer()
    private let rejectInlay = CALayer()
    private var inlayKey = ""
    private let badge = NSImageView()
    private let checkBadge = NSImageView()
    private let coupleBadgeLabel = NSTextField(labelWithString: "")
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
        layer?.borderColor = DecisionMarkStyle.nsSelectionBorder.cgColor
        imageLayer.contentsGravity = .resizeAspectFill
        imageLayer.masksToBounds = true
        imageLayer.zPosition = 0
        layer?.addSublayer(imageLayer)
        installRejectInlay()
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

        checkBadge.imageScaling = .scaleNone
        checkBadge.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))
        checkBadge.contentTintColor = Theme.nsPeach
        checkBadge.translatesAutoresizingMaskIntoConstraints = false
        checkBadge.isHidden = true
        addSubview(checkBadge)
        coupleBadgeLabel.stringValue = CoreModelL10n.capturePair(.badge)
        coupleBadgeLabel.font = .systemFont(ofSize: 9, weight: .semibold)
        coupleBadgeLabel.textColor = Theme.nsPeach
        coupleBadgeLabel.isHidden = true
        coupleBadgeLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(coupleBadgeLabel)
        NSLayoutConstraint.activate([
            checkBadge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            checkBadge.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            checkBadge.widthAnchor.constraint(equalToConstant: 16),
            checkBadge.heightAnchor.constraint(equalToConstant: 16),
            coupleBadgeLabel.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            coupleBadgeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
        ])
    }

    func setCoupleBadge(visible: Bool) {
        coupleBadgeLabel.isHidden = !visible
    }

    required init?(coder: NSCoder) { fatalError(PhotoGridChrome.fatalInitCoder) }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.frame = bounds
        if !rejectInlay.isHidden { updateRejectInlay() }
        raiseBadgesAboveRejectCross()
        CATransaction.commit()
    }

    func configure(state: PhotoState, toolTip: String) {
        self.state = state
        self.toolTip = toolTip
        updateBadge()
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
        applyChrome(selected: value, role: value ? .primary : .none, grouped: false, fileName: "")
    }

    /// Anneau épais pour la principale, anneau fin et coche pour les autres d'un groupe.
    /// Une seule photo garde l'anneau épais, sans coche ni libellé supplémentaire.
    func setPhotoVeil(opacity: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.opacity = Float(opacity)
        CATransaction.commit()
    }

    /// Croix centrée, visible seulement pour un rejet. Aucune vue : les clics traversent.
    func setRejectCross(visible: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if visible { updateRejectInlay() }
        rejectInlay.isHidden = !visible
        CATransaction.commit()
    }

    func resetPresentationChrome() {
        setPhotoVeil(opacity: 1)
        setRejectCross(visible: false)
        coupleBadgeLabel.isHidden = true
        applyChrome(selected: false, role: .none, grouped: false, fileName: "")
    }

    var photoVeilOpacityForTesting: CGFloat { CGFloat(imageLayer.opacity) }
    var rejectCrossVisibleForTesting: Bool { !rejectInlay.isHidden }
    var rejectCrossStrokeForTesting: CGFloat {
        RejectCrossInlay.metrics(width: bounds.width, height: bounds.height).stroke
    }
    /// L'opacité du calque reste 1 : le voile de la photo ne s'applique pas une seconde fois.
    var rejectCrossLayerOpacityForTesting: CGFloat { CGFloat(rejectInlay.opacity) }
    var rejectInlayForTesting: CGImage? {
        guard let contents = rejectInlay.contents else { return nil }
        let ref = contents as CFTypeRef
        guard CFGetTypeID(ref) == CGImage.typeID else { return nil }
        return (ref as! CGImage)
    }
    var imageContentsForTesting: CGImage? {
        guard let contents = imageLayer.contents else { return nil }
        let ref = contents as CFTypeRef
        guard CFGetTypeID(ref) == CGImage.typeID else { return nil }
        return (ref as! CGImage)
    }
    var selectionBorderWidthForTesting: CGFloat { layer?.borderWidth ?? 0 }

    func applyChrome(selected: Bool, role: SelectionRole, grouped: Bool, fileName: String) {
        self.selected = selected
        let inGroup = selected && grouped && role != .none
        let secondary = inGroup && role == .selected
        let width: CGFloat = selected ? (secondary ? 1 : 3) : 0
        layer?.borderWidth = width
        if width > 0 {
            layer?.borderColor = DecisionMarkStyle.nsSelectionBorder.cgColor
        }
        checkBadge.isHidden = !secondary
        if inGroup, role == .primary {
            setAccessibilityLabel(L10n.text("PhotoGrid.accessibility.primary", fileName))
        } else if secondary {
            setAccessibilityLabel(L10n.text("PhotoGrid.accessibility.selected", fileName))
        } else {
            setAccessibilityLabel(nil)
        }
    }

    private func installRejectInlay() {
        rejectInlay.contentsGravity = .resize
        rejectInlay.isHidden = true
        rejectInlay.opacity = 1
        rejectInlay.zPosition = 1
        layer?.addSublayer(rejectInlay)
    }

    /// Recalcule le filigrane seulement quand la taille change. Pas de filtre sur la photo.
    private func updateRejectInlay() {
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        let radius = layer?.cornerRadius ?? 10
        let key = "\(bounds.width)x\(bounds.height)@\(scale)r\(radius)"
        rejectInlay.frame = bounds
        rejectInlay.contentsScale = scale
        guard key != inlayKey else { return }
        rejectInlay.contents = RejectCrossInlay.image(
            width: bounds.width, height: bounds.height, scale: scale, cornerRadius: radius
        )
        inlayKey = key
    }

    private func raiseBadgesAboveRejectCross() {
        for view in [badge, checkBadge, coupleBadgeLabel] {
            view.layer?.zPosition = 5
        }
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
