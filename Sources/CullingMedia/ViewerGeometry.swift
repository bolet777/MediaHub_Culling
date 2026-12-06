import Foundation

/// Géométrie **pure** de la vue agrandie (slice 009, `data-model.md`, section 2). Aucune dépendance à AppKit :
/// tout se teste sans fenêtre.
///
/// Vocabulaire : `scale` (`b`) est le facteur d'échelle de la mémoire d'affichage de l'écran de la fenêtre
/// (`backingScaleFactor`). Le zoom `z` est le rapport entre des **pixels physiques** à l'écran et des pixels de
/// l'image : **100 % ⇔ z = 1**, un pixel d'image par pixel physique. En points, une image mesure `pixels ÷ b`.
public struct ViewerZone: Equatable, Sendable {
    /// Taille de la zone d'affichage, en points.
    public var width: Double
    public var height: Double
    /// Facteur d'échelle de l'écran (1, 1,5, 2, 3…).
    public var scale: Double

    public init(width: Double, height: Double, scale: Double) {
        self.width = width
        self.height = height
        self.scale = scale
    }

    /// La zone en pixels physiques (arrondie à l'entier inférieur : jamais plus que ce qui existe).
    public var pixelWidth: Double { (width * scale).rounded(.down) }
    public var pixelHeight: Double { (height * scale).rounded(.down) }
}

public struct ViewerPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

public struct ViewerSize: Equatable, Sendable {
    public var width: Double
    public var height: Double
    public init(width: Double, height: Double) { self.width = width; self.height = height }
}

public struct ViewerZoomLimits: Equatable, Sendable {
  public var min: Double
  public var max: Double

  public init(min: Double, max: Double) {
    self.min = min
    self.max = max
  }

  /// Une image plus petite que la zone : un seul niveau (souvent 1), jamais d'intervalle inversé.
  public var isFixed: Bool { min >= max - 1e-12 }
}

public enum ViewerGeometry {
    /// Pas d'un déplacement Maj + flèche, en points (FR-011).
    public static let keyboardStep: Double = 64

    /// Facteur multiplicatif par cran de molette/défilement avec ⌘ (slice 033).
    public static let scrollZoomFactorPerDelta: Double = 0.01

    /// Plafond du grand côté de l'image ajustée, en pixels (FR-007).
    public static let fitDecodeCeiling = 4096

    /// Zoom du mode ajusté : l'image entre dans la zone, **jamais agrandie** au-delà de 100 % (FR-010, I7).
    public static func fitZoom(imageWidth: Int, imageHeight: Int, zone: ViewerZone) -> Double {
        guard imageWidth > 0, imageHeight > 0, zone.pixelWidth > 0, zone.pixelHeight > 0 else { return 1 }
        return min(1, min(zone.pixelWidth / Double(imageWidth), zone.pixelHeight / Double(imageHeight)))
    }

    /// Taille de l'image à l'écran, en points, au zoom donné.
    public static func displaySizeInPoints(imageWidth: Int, imageHeight: Int, zoom: Double, scale: Double) -> ViewerSize {
        ViewerSize(width: Double(imageWidth) * zoom / scale, height: Double(imageHeight) * zoom / scale)
    }

    /// Pourcentage affiché. « 100 » **si et seulement si** `zoom == 1` exactement ; sinon `floor(zoom × 100)`, au
    /// moins 1, et **jamais arrondi vers le haut** jusqu'à 100 (99,6 % s'écrit 99).
    public static func percent(zoom: Double) -> Int {
        if zoom == 1 { return 100 }
        // 1e-9 : 0,29 × 100 vaut 28,999999999999996 en flottant et doit s'écrire 29 ; plafonné à 99 de toute façon.
        return min(99, max(1, Int((zoom * 100 + 1e-9).rounded(.down))))
    }

    /// Multiple de `1 ÷ scale` le plus proche : l'origine de l'image tombe sur la grille des pixels physiques
    /// (sinon un demi-pixel de décalage floute toute l'image, `research.md`, section 2).
    public static func alignedOrigin(_ value: Double, scale: Double) -> Double {
        (value * scale).rounded() / scale
    }

    /// Position du coin haut gauche de l'image dans la zone (en points) :
    /// - sur un axe où l'image **tient**, elle est **centrée** ;
    /// - sinon, bornée pour qu'**aucun vide** ne dépasse l'image (I6) ;
    /// - alignée sur la grille des pixels physiques, **vers l'intérieur** (le bord proche reste ≤ 0, le bord lointain
    ///   reste ≥ la zone).
    public static func clampedOrigin(
        _ origin: ViewerPoint, imageSize: ViewerSize, zoneWidth: Double, zoneHeight: Double, scale: Double
    ) -> ViewerPoint {
        ViewerPoint(
            x: clampedAxis(origin.x, image: imageSize.width, zone: zoneWidth, scale: scale),
            y: clampedAxis(origin.y, image: imageSize.height, zone: zoneHeight, scale: scale)
        )
    }

    private static func clampedAxis(_ value: Double, image: Double, zone: Double, scale: Double) -> Double {
        if image <= zone { return alignedOrigin((zone - image) / 2, scale: scale) }
        let lower = ((zone - image) * scale).rounded(.up) / scale // bord lointain >= zone
        return min(0, max(lower, alignedOrigin(value, scale: scale)))
    }

    /// Origine qui place le point visé (`aim`, normalisé dans [0, 1]²) **au centre de la zone**, puis bornée.
    public static func origin(
        forAim aim: ViewerPoint, imageSize: ViewerSize, zoneWidth: Double, zoneHeight: Double, scale: Double
    ) -> ViewerPoint {
        let x = min(1, max(0, aim.x)), y = min(1, max(0, aim.y))
        let wanted = ViewerPoint(x: zoneWidth / 2 - x * imageSize.width, y: zoneHeight / 2 - y * imageSize.height)
        return clampedOrigin(wanted, imageSize: imageSize, zoneWidth: zoneWidth, zoneHeight: zoneHeight, scale: scale)
    }

    /// Le point de l'image (normalisé) qui se trouve au centre de la zone pour cette origine.
    public static func aimAtCenter(
        origin: ViewerPoint, imageSize: ViewerSize, zoneWidth: Double, zoneHeight: Double
    ) -> ViewerPoint {
        guard imageSize.width > 0, imageSize.height > 0 else { return ViewerPoint(x: 0.5, y: 0.5) }
        return ViewerPoint(
            x: min(1, max(0, (zoneWidth / 2 - origin.x) / imageSize.width)),
            y: min(1, max(0, (zoneHeight / 2 - origin.y) / imageSize.height))
        )
    }

    /// Point visé (normalisé) sous un point de la zone, quand l'image est dessinée à `origin` avec `imageSize`.
    public static func aim(
        atZonePoint point: ViewerPoint, origin: ViewerPoint, imageSize: ViewerSize
    ) -> ViewerPoint {
        guard imageSize.width > 0, imageSize.height > 0 else { return ViewerPoint(x: 0.5, y: 0.5) }
        return ViewerPoint(
            x: min(1, max(0, (point.x - origin.x) / imageSize.width)),
            y: min(1, max(0, (point.y - origin.y) / imageSize.height))
        )
    }

    /// Grand côté, en pixels, à demander pour l'image ajustée : celui de l'image **au zoom ajusté**, jamais plus que
    /// l'original ni que le plafond. Égal au grand côté de l'original ⇔ l'image est décodée **sans réduction**.
    public static func fitDecodeMaxPixel(imageWidth: Int, imageHeight: Int, zone: ViewerZone, ceiling: Int = fitDecodeCeiling) -> Int {
        let longSide = max(imageWidth, imageHeight)
        guard longSide > 0 else { return 1 }
        let zoom = fitZoom(imageWidth: imageWidth, imageHeight: imageHeight, zone: zone)
        let wanted = Int((Double(longSide) * zoom).rounded(.up))
        return max(1, min(longSide, ceiling, wanted))
    }

    // MARK: - Zoom continu (slice 033)

    public static func zoomLimits(imageWidth: Int, imageHeight: Int, zone: ViewerZone) -> ViewerZoomLimits {
        let minZoom = fitZoom(imageWidth: imageWidth, imageHeight: imageHeight, zone: zone)
        return ViewerZoomLimits(min: minZoom, max: 1)
    }

    public static func clampedZoom(_ zoom: Double, limits: ViewerZoomLimits) -> Double {
        if limits.isFixed { return limits.min }
        return min(limits.max, max(limits.min, zoom))
    }

    /// Pincement trackpad : `magnification` est le delta AppKit du geste en cours.
    public static func zoomAfterMagnification(current: Double, magnification: Double, limits: ViewerZoomLimits) -> Double {
        guard !limits.isFixed else { return limits.min }
        let proposed = current * (1 + magnification)
        return clampedZoom(proposed, limits: limits)
    }

    /// ⌘ + défilement : `deltaY` > 0 fait normalement reculer le contenu ; ici on zoome **dans** l'autre sens.
    public static func zoomAfterScrollDelta(current: Double, deltaY: Double, limits: ViewerZoomLimits) -> Double {
        guard !limits.isFixed else { return limits.min }
        let factor = exp(-scrollZoomFactorPerDelta * deltaY)
        return clampedZoom(current * factor, limits: limits)
    }

    public static func canPan(imageWidth: Int, imageHeight: Int, zoom: Double, zone: ViewerZone) -> Bool {
        let size = displaySizeInPoints(imageWidth: imageWidth, imageHeight: imageHeight, zoom: zoom, scale: zone.scale)
        return size.width > zone.width + 1e-9 || size.height > zone.height + 1e-9
    }

    /// Garde le point image sous `anchorInZone` quand le zoom passe de `previousZoom` à `newZoom`.
    public static func originPreservingAnchor(
        anchorInZone: ViewerPoint,
        previousOrigin: ViewerPoint,
        previousZoom: Double,
        newZoom: Double,
        imageWidth: Int,
        imageHeight: Int,
        zone: ViewerZone
    ) -> ViewerPoint {
        let oldSize = displaySizeInPoints(
            imageWidth: imageWidth, imageHeight: imageHeight, zoom: previousZoom, scale: zone.scale
        )
        let newSize = displaySizeInPoints(
            imageWidth: imageWidth, imageHeight: imageHeight, zoom: newZoom, scale: zone.scale
        )
        let aimPoint = aim(atZonePoint: anchorInZone, origin: previousOrigin, imageSize: oldSize)
        let wanted = ViewerPoint(
            x: anchorInZone.x - aimPoint.x * newSize.width,
            y: anchorInZone.y - aimPoint.y * newSize.height
        )
        return clampedOrigin(
            wanted, imageSize: newSize, zoneWidth: zone.width, zoneHeight: zone.height, scale: zone.scale
        )
    }
}
