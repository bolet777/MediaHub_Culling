import CoreGraphics
import Foundation

/// Grand X « bronze incrusté » des vignettes rejetées (slice 038, variante 3).
/// Une seule silhouette, peinte une fois : le croisement n'est pas plus opaque que les bras.
/// Le dessin ne lit pas la photo. Grille et liste partagent cette image.
enum RejectCrossInlay {
    /// Bronze plus sombre : à 0,13 il disparaissait sur un tronc clair déjà voilé à 0,50.
    static let bodyHex: UInt32 = 0x5C4034
    static let shadowHex: UInt32 = 0x2A1C16
    static let highlightHex: UInt32 = 0xE4D0C0
    /// Opacité du corps, la même au centre des bras et au croisement.
    static let bodyOpacity: CGFloat = 0.50
    /// Part du bord intérieur tirée vers le bronze sombre. Ne relève pas l'alpha.
    static let shadowMix: CGFloat = 0.72
    /// Part du liseré extérieur tirée vers le bronze clair. Ne relève pas l'alpha.
    static let highlightMix: CGFloat = 0.22
    /// Épaisseur du bras, en part du petit côté. Les bouts arrondis vont jusqu'aux coins.
    static let strokeFraction: CGFloat = 0.26
    static let minStroke: CGFloat = 4

    struct Metrics: Equatable {
        var stroke: CGFloat
    }

    static func metrics(width: CGFloat, height: CGFloat) -> Metrics {
        let side = max(0, min(width, height))
        return Metrics(stroke: max(minStroke, side * strokeFraction))
    }

    /// Image du seul effet, déjà découpée dans le rectangle arrondi. `scale` est le facteur d'écran.
    static func image(width: CGFloat, height: CGFloat, scale: CGFloat, cornerRadius: CGFloat) -> CGImage? {
        guard width >= 2, height >= 2, scale > 0 else { return nil }
        let pixelW = max(1, Int((width * scale).rounded()))
        let pixelH = max(1, Int((height * scale).rounded()))
        let radius = min(max(0, cornerRadius), min(width, height) / 2)
        let key = "\(pixelW)x\(pixelH)/\(Int((radius * scale * 10).rounded()))" as NSString
        if let cached = cache.object(forKey: key) { return cached.image }

        let stroke = metrics(width: width, height: height).stroke
        guard let mask = coverageMask(
            pixelWidth: pixelW, pixelHeight: pixelH, scale: scale, stroke: stroke, cornerRadius: radius
        ) else { return nil }

        let strokePx = stroke * scale
        let wideRadius = max(1, Int((strokePx * 0.075).rounded()))
        let tightRadius = max(1, wideRadius / 3)
        let wide = boxBlur(mask, width: pixelW, height: pixelH, radius: wideRadius)
        let tight = boxBlur(mask, width: pixelW, height: pixelH, radius: tightRadius)
        guard let rendered = compose(
            mask: mask, wide: wide, tight: tight, pixelWidth: pixelW, pixelHeight: pixelH
        ) else { return nil }
        cache.setObject(CacheBox(rendered), forKey: key)
        return rendered
    }

    private static func coverageMask(
        pixelWidth: Int,
        pixelHeight: Int,
        scale: CGFloat,
        stroke: CGFloat,
        cornerRadius: CGFloat
    ) -> [UInt8]? {
        let count = pixelWidth * pixelHeight
        guard let context = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: pixelWidth,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        context.interpolationQuality = .high
        context.setStrokeColor(gray: 1, alpha: 1)
        context.setLineWidth(stroke * scale)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        let radiusPx = min(cornerRadius * scale, min(CGFloat(pixelWidth), CGFloat(pixelHeight)) / 2)
        let clip = CGPath(
            roundedRect: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight),
            cornerWidth: radiusPx,
            cornerHeight: radiusPx,
            transform: nil
        )
        context.addPath(clip)
        context.clip()

        let bounds = CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight)
        let inset = stroke * scale * 0.42
        for (start, end) in diagonals(in: bounds, inset: inset) {
            context.move(to: start)
            context.addLine(to: end)
        }
        context.strokePath()

        guard let data = context.data else { return nil }
        return Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: count))
    }

    private static func diagonals(in rect: CGRect, inset: CGFloat) -> [(CGPoint, CGPoint)] {
        let pairs = [
            (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY)),
            (CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY)),
        ]
        return pairs.map { start, end in
            let dx = end.x - start.x
            let dy = end.y - start.y
            let length = max(hypot(dx, dy), 0.001)
            let ux = dx / length
            let uy = dy / length
            let pull = min(inset, length / 2 - 0.5)
            return (
                CGPoint(x: start.x + ux * pull, y: start.y + uy * pull),
                CGPoint(x: end.x - ux * pull, y: end.y - uy * pull)
            )
        }
    }

    private static func compose(
        mask: [UInt8],
        wide: [UInt8],
        tight: [UInt8],
        pixelWidth: Int,
        pixelHeight: Int
    ) -> CGImage? {
        let body = channels(bodyHex)
        let shadow = channels(shadowHex)
        let highlight = channels(highlightHex)
        let bodyA = Float(bodyOpacity)
        let shadowStrength = Float(shadowMix)
        let highlightStrength = Float(highlightMix)
        var bytes = [UInt8](repeating: 0, count: pixelWidth * pixelHeight * 4)
        for index in 0 ..< (pixelWidth * pixelHeight) {
            let coverage = Float(mask[index]) / 255
            if coverage < 0.004 { continue }
            let shadowBand = min(1, max(0, coverage - Float(wide[index]) / 255) * 2.8)
            let lightBand = min(1, max(0, coverage - Float(tight[index]) / 255) * 3.4)
            var red = body.0
            var green = body.1
            var blue = body.2
            let darken = shadowBand * shadowStrength * (1 - lightBand)
            red = red * (1 - darken) + shadow.0 * darken
            green = green * (1 - darken) + shadow.1 * darken
            blue = blue * (1 - darken) + shadow.2 * darken
            let lighten = lightBand * highlightStrength
            red = red * (1 - lighten) + highlight.0 * lighten
            green = green * (1 - lighten) + highlight.1 * lighten
            blue = blue * (1 - lighten) + highlight.2 * lighten
            let alpha = bodyA * coverage
            let offset = index * 4
            bytes[offset] = byte(red * alpha)
            bytes[offset + 1] = byte(green * alpha)
            bytes[offset + 2] = byte(blue * alpha)
            bytes[offset + 3] = byte(alpha)
        }
        return bytes.withUnsafeMutableBytes { raw -> CGImage? in
            guard let context = CGContext(
                data: raw.baseAddress,
                width: pixelWidth,
                height: pixelHeight,
                bitsPerComponent: 8,
                bytesPerRow: pixelWidth * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else { return nil }
            return context.makeImage()
        }
    }

    private static func channels(_ hex: UInt32) -> (Float, Float, Float) {
        (
            Float((hex >> 16) & 0xFF) / 255,
            Float((hex >> 8) & 0xFF) / 255,
            Float(hex & 0xFF) / 255
        )
    }

    private static func byte(_ value: Float) -> UInt8 {
        UInt8(min(255, max(0, Int((value * 255).rounded()))))
    }

    /// Deux passages en boîte. Assez doux pour un liseré, sans filtre sur la photo.
    private static func boxBlur(_ source: [UInt8], width: Int, height: Int, radius: Int) -> [UInt8] {
        guard radius > 0, width > 0, height > 0 else { return source }
        var horizontal = [UInt8](repeating: 0, count: width * height)
        var output = [UInt8](repeating: 0, count: width * height)
        let window = radius * 2 + 1
        for y in 0 ..< height {
            var sum = 0
            let row = y * width
            for x in -radius ... radius {
                sum += Int(source[row + min(width - 1, max(0, x))])
            }
            for x in 0 ..< width {
                horizontal[row + x] = UInt8(sum / window)
                let leave = x - radius
                let enter = x + radius + 1
                sum -= Int(source[row + min(width - 1, max(0, leave))])
                sum += Int(source[row + min(width - 1, max(0, enter))])
            }
        }
        for x in 0 ..< width {
            var sum = 0
            for y in -radius ... radius {
                sum += Int(horizontal[min(height - 1, max(0, y)) * width + x])
            }
            for y in 0 ..< height {
                output[y * width + x] = UInt8(sum / window)
                let leave = y - radius
                let enter = y + radius + 1
                sum -= Int(horizontal[min(height - 1, max(0, leave)) * width + x])
                sum += Int(horizontal[min(height - 1, max(0, enter)) * width + x])
            }
        }
        return output
    }

    private static let cache: NSCache<NSString, CacheBox> = {
        let cache = NSCache<NSString, CacheBox>()
        cache.countLimit = 16
        return cache
    }()

    private final class CacheBox: NSObject {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }
}
