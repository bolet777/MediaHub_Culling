import CoreGraphics
import CryptoKit
import Foundation
import ImageIO

/// Fixtures **synthétiques** de la slice 009 (vue agrandie) : une mire pour le 100 %, deux scènes à texture fine,
/// huit orientations EXIF, des tailles extrêmes, des formats, des fichiers qui échouent. Aucune image réelle n'est
/// lue ni copiée ; tout est fabriqué ici, dans un dossier temporaire. Elles prouvent ce qu'elles contiennent : elles
/// ne disent rien de la forme de vraies photos (couleur, formats, tailles réelles).
public enum ViewerFixtures {
    // MARK: - Noms (`research.md`, section 12)

    public static let mire = "mire-3000x2000.png"
    public static let sharp = "scene-nette.jpg"
    public static let blurred = "scene-floue.jpg"
    public static let tiny = "minuscule-16x16.png"
    public static let panorama = "panorama-9000x1200.jpg"
    public static let portrait = "portrait-1200x9000.jpg"
    public static let large = "grande-8000x6000.jpg"
    public static let empty = "vide-0octet.jpg"
    public static let disguised = "texte-deguise.jpg"
    public static let truncated = "tronquee.jpg"
    public static let toDelete = "a-supprimer.jpg"
    public static let tooLarge = "trop-grande-12000x9000.png"
    public static let tiff = "format.tif"
    public static let gif = "animation.gif"
    public static let heic = "format.heic"
    public static let webp = "format.webp"

    public static func orientationName(_ orientation: Int) -> String { "orient-\(orientation).jpg" }

    /// Dimensions de l'image orientée de chaque fixture d'orientation.
    public static let orientedSize = (width: 600, height: 400)

    /// Dimensions des fixtures nommées (image orientée).
    public static let sizes: [String: (width: Int, height: Int)] = [
        mire: (3000, 2000), sharp: (4000, 3000), blurred: (4000, 3000), tiny: (16, 16),
        panorama: (9000, 1200), portrait: (1200, 9000), large: (8000, 6000), tooLarge: (12000, 9000),
    ]

    public static let tooLargePixels = 12000 * 9000

    /// Couleurs des quatre coins de la lettre-repère (haut gauche, haut droit, bas gauche, bas droit).
    public static let cornerColors: [(r: UInt8, g: UInt8, b: UInt8)] = [
        (230, 30, 30), (30, 200, 30), (30, 30, 230), (230, 220, 30),
    ]

    // MARK: - Dossier de démonstration complet

    public enum Profile {
        /// Les tailles du quickstart (mire 3000 × 2000, scènes 4000 × 3000, 48 Mpx…).
        case demo
        /// Des tailles réduites : mêmes noms, mêmes proportions, quelques ko par fichier (tests).
        case small
    }

    /// Écrit toutes les fixtures sauf `trop-grande-12000x9000.png` (étape `grande`). Les formats dont l'encodeur
    /// manque (HEIC) sont sautés et renvoyés dans la liste, pour que l'appelant le **dise**.
    @discardableResult
    public static func populate(_ library: TemporaryLibrary, profile: Profile = .demo) throws -> [String] {
        var skipped: [String] = []
        let divisor = profile == .demo ? 1 : 10
        func scaled(_ size: (width: Int, height: Int)) -> (Int, Int) {
            (max(16, size.width / divisor), max(16, size.height / divisor))
        }
        let m = scaled(sizes[mire]!)
        try write(makeMire(width: m.0, height: m.1), to: library.url(mire), type: "public.png")
        let s = scaled(sizes[sharp]!)
        let sharpImage = try makeScene(width: s.0, height: s.1)
        try write(sharpImage, to: library.url(sharp), type: "public.jpeg")
        try write(try makeBlurred(sharpImage), to: library.url(blurred), type: "public.jpeg")
        for orientation in 1...8 {
            try writeOriented(orientation, to: library.url(orientationName(orientation)))
        }
        try write(makeFlat(width: 16, height: 16, shade: 0.4), to: library.url(tiny), type: "public.png")
        let p = scaled(sizes[panorama]!)
        try write(makeFlat(width: p.0, height: p.1, shade: 0.55, gradient: true), to: library.url(panorama), type: "public.jpeg")
        let t = scaled(sizes[portrait]!)
        try write(makeFlat(width: t.0, height: t.1, shade: 0.35, gradient: true), to: library.url(portrait), type: "public.jpeg")
        let l = scaled(sizes[large]!)
        try write(makeFlat(width: l.0, height: l.1, shade: 0.6, gradient: true), to: library.url(large), type: "public.jpeg")

        try write(makeScene(width: 640, height: 480), to: library.url(tiff), type: "public.tiff")
        try writeAnimatedGIF(to: library.url(gif))
        do {
            try write(makeScene(width: 640, height: 480), to: library.url(heic), type: "public.heic")
        } catch {
            skipped.append("\(heic) : encodeur HEIC indisponible sur ce système")
        }
        try Data(base64Encoded: "UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==")!.write(to: library.url(webp))

        try Data().write(to: library.url(empty))
        try Data("Ceci est du texte, pas une image JPEG.\n".utf8).write(to: library.url(disguised))
        let whole = try jpegData(makeScene(width: 1200, height: 900))
        try whole.prefix(whole.count * 4 / 10).write(to: library.url(truncated))
        try write(makeFlat(width: 400, height: 300, shade: 0.5), to: library.url(toDelete), type: "public.jpeg")
        return skipped
    }

    /// Noms des fichiers que `populate` écrit toujours (HEIC peut manquer).
    public static var alwaysWrittenNames: [String] {
        [mire, sharp, blurred, tiny, panorama, portrait, large, tiff, gif, webp, empty, disguised, truncated, toDelete]
            + (1...8).map(orientationName)
    }

    // MARK: - Étapes de la démonstration (`--viewer-move`)

    public enum MoveStep: String { case disparition, grande }

    /// Applique **une seule fois** une étape au dossier de démonstration. Refuse sans rien écrire : marqueur absent
    /// ou d'un autre contenu, dossier ou fichier cible qui est un lien symbolique, `.mediahub` présent, étape déjà
    /// appliquée. Ne supprime jamais un dossier ; `disparition` ne supprime que `a-supprimer.jpg`.
    public static func moveForDemo(_ library: TemporaryLibrary, step: MoveStep) throws {
        let fm = FileManager.default
        func refuse(_ reason: String) -> TemporaryLibraryError { .notAFixtureFolder("\(library.root.path) : \(reason)") }
        // Même garde que les autres étapes de démonstration : dossier temporaire, marqueur du script, pas de lien
        // symbolique, pas de `.mediahub`.
        try KeywordFixtures.requireDemoFolder(library)
        func isLink(_ url: URL) -> Bool { (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true }
        switch step {
        case .disparition:
            let target = library.url(toDelete)
            guard !isLink(target) else { throw refuse("\(toDelete) est un lien symbolique") }
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: target.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
                throw refuse("\(toDelete) manque (étape déjà appliquée ?)")
            }
            try fm.removeItem(at: target)
        case .grande:
            let target = library.url(tooLarge)
            guard !isLink(target), !fm.fileExists(atPath: target.path) else {
                throw refuse("\(tooLarge) existe déjà (étape déjà appliquée ?)")
            }
            try writeTooLarge(to: target)
        }
    }

    public static let demoChanges: [MoveStep: String] = [
        .disparition: "\(toDelete) est supprimé",
        .grande: "\(tooLarge) (108 millions de pixels) est ajouté",
    ]

    /// Image grise de 12 000 × 9 000 (108 Mpx, 8 bits) : dépasse le plafond de 100 millions de pixels.
    public static func writeTooLarge(to url: URL) throws {
        try write(makeGray(width: 12000, height: 9000), to: url, type: "public.png")
    }

    // MARK: - Fabrication des images

    public enum FixtureError: Error { case context, encoder(String) }

    /// Mire : fond uni, règle graduée tous les 100 px, carré de 200 × 200 px, damier d'un pixel, lignes d'un pixel.
    public static func makeMire(width: Int, height: Int) throws -> CGImage {
        let context = try bitmap(width: width, height: height)
        context.setShouldAntialias(false)
        fill(context, gray: 0.82, width: width, height: height, flippedY: true)
        // Coordonnées « haut gauche » : on convertit en bas-gauche à chaque rectangle.
        func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ r: Double, _ g: Double, _ b: Double) {
            context.setFillColor(CGColor(red: r, green: g, blue: b, alpha: 1))
            context.fill(CGRect(x: x, y: height - y - h, width: w, height: h))
        }
        // Règle : une graduation tous les 100 px (plus longue tous les 500).
        for x in stride(from: 0, to: width, by: 100) {
            rect(x, 0, 2, x % 500 == 0 ? 60 : 30, 0.1, 0.1, 0.1)
        }
        for y in stride(from: 0, to: height, by: 100) {
            rect(0, y, y % 500 == 0 ? 60 : 30, 2, 0.1, 0.1, 0.1)
        }
        // Carré de 200 × 200 px (bord de 4 px, intérieur clair).
        let sx = min(300, max(0, width / 2 - 100)), sy = min(300, max(0, height / 2 - 100))
        rect(sx, sy, 200, 200, 0.8, 0.1, 0.1)
        rect(sx + 4, sy + 4, 192, 192, 0.97, 0.95, 0.85)
        // Damier d'un pixel à droite du carré, lignes alternées d'un pixel au-dessous.
        let cx = sx + 240, cy = sy
        for y in 0..<100 {
            for x in stride(from: y % 2, to: 200, by: 2) { rect(cx + x, cy + y, 1, 1, 0, 0, 0) }
        }
        for line in 0..<100 where line % 2 == 0 { rect(cx, cy + 120 + line, 200, 1, 0.05, 0.2, 0.6) }
        // Coins marqués : quatre carrés de 40 px aux couleurs des repères.
        let corners: [(Int, Int)] = [(0, 0), (width - 40, 0), (0, height - 40), (width - 40, height - 40)]
        for (index, origin) in corners.enumerated() {
            let c = cornerColors[index]
            rect(origin.0, origin.1, 40, 40, Double(c.r) / 255, Double(c.g) / 255, Double(c.b) / 255)
        }
        guard let image = context.makeImage() else { throw FixtureError.context }
        return image
    }

    /// Scène à texture fine : rayures d'un pixel de teintes variées (une photo nette en comporte de pareilles).
    public static func makeScene(width: Int, height: Int) throws -> CGImage {
        let context = try bitmap(width: width, height: height)
        context.setShouldAntialias(false)
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 40) / Double(1 << 24)
        }
        fill(context, gray: 0.5, width: width, height: height, flippedY: false)
        for x in 0..<width {
            let shade = 0.25 + 0.5 * next()
            context.setFillColor(CGColor(red: shade, green: 0.3 + 0.4 * next(), blue: 1 - shade, alpha: 1))
            context.fill(CGRect(x: x, y: 0, width: 1, height: height))
        }
        for y in stride(from: 0, to: height, by: 2) {
            context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
            context.fill(CGRect(x: 0, y: y, width: width, height: 1))
        }
        guard let image = context.makeImage() else { throw FixtureError.context }
        return image
    }

    /// Même scène, adoucie : réduite puis ré-agrandie avec interpolation.
    public static func makeBlurred(_ image: CGImage) throws -> CGImage {
        let smallWidth = max(8, image.width / 8), smallHeight = max(8, image.height / 8)
        let small = try bitmap(width: smallWidth, height: smallHeight)
        small.interpolationQuality = .high
        small.draw(image, in: CGRect(x: 0, y: 0, width: smallWidth, height: smallHeight))
        guard let reduced = small.makeImage() else { throw FixtureError.context }
        let big = try bitmap(width: image.width, height: image.height)
        big.interpolationQuality = .high
        big.draw(reduced, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let result = big.makeImage() else { throw FixtureError.context }
        return result
    }

    /// Image unie, ou un dégradé horizontal doux (compressible : les très grandes images restent petites).
    public static func makeFlat(width: Int, height: Int, shade: Double, gradient: Bool = false) throws -> CGImage {
        let context = try bitmap(width: width, height: height)
        fill(context, gray: shade, width: width, height: height, flippedY: false)
        if gradient {
            let space = CGColorSpaceCreateDeviceRGB()
            let colors = [
                CGColor(red: shade, green: 0.3, blue: 0.8, alpha: 1), CGColor(red: 0.9, green: shade, blue: 0.2, alpha: 1),
            ] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                context.drawLinearGradient(g, start: .zero, end: CGPoint(x: width, y: 0), options: [])
            }
        }
        guard let image = context.makeImage() else { throw FixtureError.context }
        return image
    }

    /// Gris 8 bits, dégradé : 108 Mpx de 108 Mo en mémoire.
    public static func makeGray(width: Int, height: Int) throws -> CGImage {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { throw FixtureError.context }
        let colors = [CGColor(gray: 0.2, alpha: 1), CGColor(gray: 0.8, alpha: 1)] as CFArray
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: colors, locations: [0, 1]) {
            context.drawLinearGradient(g, start: .zero, end: CGPoint(x: width, y: 0), options: [])
        }
        guard let image = context.makeImage() else { throw FixtureError.context }
        return image
    }

    // MARK: - Lettre-repère et orientations

    /// Image **debout** de 600 × 400 : un « F » asymétrique sur fond clair, un carré de couleur à chaque coin.
    public static func makeUpright() throws -> CGImage {
        let (width, height) = orientedSize
        let context = try bitmap(width: width, height: height)
        context.setShouldAntialias(false)
        fill(context, gray: 0.9, width: width, height: height, flippedY: false)
        func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ gray: Double) {
            context.setFillColor(CGColor(gray: gray, alpha: 1))
            context.fill(CGRect(x: x, y: height - y - h, width: w, height: h))
        }
        rect(220, 80, 40, 240, 0.1) // tige
        rect(220, 80, 160, 40, 0.1) // barre du haut
        rect(220, 180, 110, 40, 0.1) // barre du milieu
        for (index, origin) in [(0, 0), (width - 60, 0), (0, height - 60), (width - 60, height - 60)].enumerated() {
            let c = cornerColors[index]
            context.setFillColor(CGColor(red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255, alpha: 1))
            context.fill(CGRect(x: origin.0, y: height - origin.1 - 60, width: 60, height: 60))
        }
        guard let image = context.makeImage() else { throw FixtureError.context }
        return image
    }

    /// Pixels **stockés** d'une image dont l'affichage orienté (EXIF `orientation`) donne `upright` : l'inverse de la
    /// transformation. Les dimensions stockées sont échangées pour 5 à 8.
    public static func storedImage(for upright: CGImage, orientation: Int) throws -> CGImage {
        let w = upright.width, h = upright.height
        let swaps = orientation >= 5
        let storedWidth = swaps ? h : w, storedHeight = swaps ? w : h
        let source = try pixels(of: upright)
        var out = [UInt8](repeating: 0, count: storedWidth * storedHeight * 4)
        for y in 0..<h {
            for x in 0..<w {
                let (sx, sy): (Int, Int)
                switch orientation {
                case 1: (sx, sy) = (x, y)
                case 2: (sx, sy) = (w - 1 - x, y)
                case 3: (sx, sy) = (w - 1 - x, h - 1 - y)
                case 4: (sx, sy) = (x, h - 1 - y)
                case 5: (sx, sy) = (y, x)
                case 6: (sx, sy) = (y, w - 1 - x)
                case 7: (sx, sy) = (h - 1 - y, w - 1 - x)
                default: (sx, sy) = (h - 1 - y, x)
                }
                let from = (y * w + x) * 4, to = (sy * storedWidth + sx) * 4
                for c in 0..<4 { out[to + c] = source[from + c] }
            }
        }
        return try image(fromRGBA: out, width: storedWidth, height: storedHeight)
    }

    public static func writeOriented(_ orientation: Int, to url: URL) throws {
        let stored = try storedImage(for: makeUpright(), orientation: orientation)
        try write(stored, to: url, type: "public.jpeg", orientation: orientation, quality: 1.0)
    }

    // MARK: - Écriture

    public static func write(
        _ image: @autoclosure () throws -> CGImage, to url: URL, type: String,
        orientation: Int? = nil, quality: Double = 0.9
    ) throws {
        let image = try image()
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type as CFString, 1, nil) else {
            throw FixtureError.encoder(type)
        }
        var properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        if let orientation { properties[kCGImagePropertyOrientation] = orientation }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw FixtureError.encoder(type) }
    }

    public static func jpegData(_ image: @autoclosure () throws -> CGImage) throws -> Data {
        let image = try image()
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else {
            throw FixtureError.encoder("public.jpeg")
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw FixtureError.encoder("public.jpeg") }
        return data as Data
    }

    /// GIF animé de trois images (rouge, vert, bleu) : la première image est celle qu'on montre.
    public static func writeAnimatedGIF(to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, 3, nil) else {
            throw FixtureError.encoder("com.compuserve.gif")
        }
        CGImageDestinationSetProperties(destination, [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0],
        ] as CFDictionary)
        for index in 0..<3 {
            let context = try bitmap(width: 120, height: 80)
            let c = cornerColors[index]
            context.setFillColor(CGColor(red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
            guard let frame = context.makeImage() else { throw FixtureError.context }
            CGImageDestinationAddImage(destination, frame, [
                kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.2],
            ] as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { throw FixtureError.encoder("com.compuserve.gif") }
    }

    // MARK: - Lecture d'un pixel et empreinte

    /// Pixel (x, y) d'une image, origine en haut à gauche, en RGBA 8 bits non prémultiplié (fixtures opaques).
    public static func pixel(of image: CGImage, x: Int, y: Int) throws -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        let p = try pixels(of: image)
        let o = (y * image.width + x) * 4
        return (p[o], p[o + 1], p[o + 2], p[o + 3])
    }

    /// Tous les pixels, RGBA 8 bits, ligne par ligne depuis le haut.
    public static func pixels(of image: CGImage) throws -> [UInt8] {
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { throw FixtureError.context }
        return data
    }

    public static func image(fromRGBA bytes: [UInt8], width: Int, height: Int) throws -> CGImage {
        var bytes = bytes
        let image: CGImage? = bytes.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )?.makeImage()
        }
        guard let image else { throw FixtureError.context }
        return image
    }

    /// Empreinte d'un dossier : chemin **et** contenu (SHA-256) de chaque fichier. Deux empreintes égales ⇔ aucun
    /// fichier créé, supprimé ni modifié (SC-005).
    public static func contentFingerprint(of folder: URL) throws -> [String: String] {
        var result: [String: String] = [:]
        let prefix = folder.resolvingSymlinksInPath().path + "/"
        guard let enumerator = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: []
        ) else { return result }
        for case let item as URL in enumerator {
            let path = item.resolvingSymlinksInPath().path
            let relative = path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
            if (try item.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true {
                result[relative] = SHA256.hash(data: try Data(contentsOf: item)).map { String(format: "%02x", $0) }.joined()
            } else {
                result[relative] = "dossier"
            }
        }
        return result
    }

    // MARK: - Interne

    private static func bitmap(width: Int, height: Int) throws -> CGContext {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw FixtureError.context }
        return context
    }

    private static func fill(_ context: CGContext, gray: Double, width: Int, height: Int, flippedY: Bool) {
        context.setFillColor(CGColor(gray: gray, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }
}
