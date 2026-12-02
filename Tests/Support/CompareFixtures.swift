import CoreGraphics
import Foundation
import ImageIO

/// Fixtures **synthétiques** de la slice 010 (comparer deux prises) : des prises « proches », des tailles et des
/// orientations différentes, des voisines distinguables, des fichiers qui échouent et deux grandes images pour le
/// budget mémoire. Elles **réutilisent** `ViewerFixtures` (009) pour la fabrication et l'empreinte. Aucune image
/// réelle n'est lue ni copiée ; tout est écrit dans un dossier temporaire.
///
/// Elles prouvent ce qu'elles contiennent : elles ne disent rien de la forme de vraies photos (couleur, formats,
/// tailles réelles). Les deux grandes images ne sont écrites **que** sur demande (`writeLarge`, étape `grandes`).
public enum CompareFixtures {
    // MARK: - Noms (`research.md`, section 9)

    public static let closeSharp = "prise-1a.jpg"
    public static let closeSoft = "prise-1b.jpg"
    public static let sizeLarge = "prise-2a.jpg"
    public static let sizeSmall = "prise-2b.jpg"
    public static let landscape = "prise-3a.jpg"
    public static let portraitExif6 = "prise-3b.jpg"
    public static let neighbours = ["prise-4a.jpg", "prise-4b.jpg", "prise-4c.jpg", "prise-4d.jpg", "prise-4e.jpg"]
    public static let unreadable = "prise-5-illisible.jpg"
    public static let readable = "prise-5-ok.jpg"
    public static let toDelete = "prise-5-a-supprimer.jpg"
    public static let largeA = "grande-6a.png"
    public static let largeB = "grande-6b.png"

    /// Dimensions des grandes images (48 et 56 millions de pixels : 48 + 56 = 104 > 100 du budget partagé).
    public static let largeASize = (width: 8000, height: 6000)
    public static let largeBSize = (width: 8000, height: 7000)

    /// Taille **orientée** de `prise-3b.jpg` en profil `demo` (stockée 2000 × 1500, EXIF 6, affichée en portrait).
    public static let portraitSize = (width: 1500, height: 2000)

    public enum Profile {
        /// Les tailles du quickstart.
        case demo
        /// Mêmes noms et mêmes proportions, dix fois plus petites : quelques ko par fichier (tests).
        case small
    }

    /// Dimensions d'une fixture selon le profil (image **orientée**).
    public static func size(of name: String, profile: Profile) -> (width: Int, height: Int) {
        let base: (Int, Int)
        switch name {
        case closeSharp, closeSoft, sizeLarge, landscape: base = (4000, 3000)
        case sizeSmall: base = (2400, 1800)
        case portraitExif6: base = portraitSize
        case largeA: base = (largeASize.width, largeASize.height)
        case largeB: base = (largeBSize.width, largeBSize.height)
        default: base = (400, 300)
        }
        guard profile == .small else { return base }
        return (max(16, base.0 / 10), max(16, base.1 / 10))
    }

    /// Noms que `populate` écrit toujours (sans les deux grandes images).
    public static var alwaysWrittenNames: [String] {
        [closeSharp, closeSoft, sizeLarge, sizeSmall, landscape, portraitExif6] + neighbours + [unreadable, readable, toDelete]
    }

    // MARK: - Dossier de démonstration

    /// Écrit toutes les fixtures sauf les deux grandes images. Renvoie les noms écrits.
    @discardableResult
    public static func populate(_ library: TemporaryLibrary, profile: Profile = .demo) throws -> [String] {
        let sharpSize = size(of: closeSharp, profile: profile)
        let sharp = try makeDetailedScene(width: sharpSize.width, height: sharpSize.height)
        try ViewerFixtures.write(sharp, to: library.url(closeSharp), type: "public.jpeg")
        try ViewerFixtures.write(try makeSoftened(sharp, shift: profile == .demo ? 3 : 1), to: library.url(closeSoft), type: "public.jpeg")

        // Tailles différentes : la même scène, réduite (pourcentages ajustés différents).
        let large = size(of: sizeLarge, profile: profile), small = size(of: sizeSmall, profile: profile)
        try ViewerFixtures.write(try makeDetailedScene(width: large.width, height: large.height), to: library.url(sizeLarge), type: "public.jpeg")
        try ViewerFixtures.write(try makeDetailedScene(width: small.width, height: small.height), to: library.url(sizeSmall), type: "public.jpeg")

        // Orientations : un paysage, et un portrait **stocké** couché (EXIF 6) dont la lettre « F » est debout à l'écran.
        let flat = size(of: landscape, profile: profile)
        try ViewerFixtures.write(try makeDetailedScene(width: flat.width, height: flat.height), to: library.url(landscape), type: "public.jpeg")
        let portrait = size(of: portraitExif6, profile: profile)
        let upright = try makeUprightF(width: portrait.width, height: portrait.height)
        try ViewerFixtures.write(
            try ViewerFixtures.storedImage(for: upright, orientation: 6), to: library.url(portraitExif6), type: "public.jpeg",
            orientation: 6, quality: 1.0
        )

        // Voisines : un nombre de barres distinct (a = 1 … e = 5), petites.
        let near = size(of: neighbours[0], profile: profile)
        for (index, name) in neighbours.enumerated() {
            try ViewerFixtures.write(try makeBars(count: index + 1, width: near.width, height: near.height), to: library.url(name), type: "public.jpeg")
        }

        // Échecs : un fichier de 0 octet, un bon, un qui sera supprimé par l'étape `disparition`.
        try Data().write(to: library.url(unreadable))
        try ViewerFixtures.write(try makeBars(count: 3, width: near.width, height: near.height), to: library.url(readable), type: "public.jpeg")
        try ViewerFixtures.write(try makeBars(count: 4, width: near.width, height: near.height), to: library.url(toDelete), type: "public.jpeg")
        return alwaysWrittenNames
    }

    // MARK: - Étapes de la démonstration (`--compare-move`)

    public enum MoveStep: String { case disparition, grandes }

    /// Applique **une seule fois** une étape au dossier de démonstration. Refuse sans rien écrire : marqueur absent
    /// ou d'un autre contenu, dossier ou fichier cible qui est un lien symbolique, `.mediahub` présent, étape déjà
    /// appliquée. Ne supprime jamais un dossier ; `disparition` ne supprime que `prise-5-a-supprimer.jpg`.
    public static func moveForDemo(_ library: TemporaryLibrary, step: MoveStep) throws {
        let fm = FileManager.default
        func refuse(_ reason: String) -> TemporaryLibraryError { .notAFixtureFolder("\(library.root.path) : \(reason)") }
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
        case .grandes:
            let targets = [library.url(largeA), library.url(largeB)]
            for target in targets {
                guard !isLink(target), !fm.fileExists(atPath: target.path) else {
                    throw refuse("\(target.lastPathComponent) existe déjà (étape déjà appliquée ?)")
                }
            }
            try writeLarge(to: library)
        }
    }

    public static let demoChanges: [MoveStep: String] = [
        .disparition: "\(toDelete) est supprimé",
        .grandes: "\(largeA) (48 millions de pixels) et \(largeB) (56 millions) sont ajoutés",
    ]

    /// Écrit **les deux** grandes images (plates, donc compactes sur le disque). Jamais appelée par la suite ordinaire.
    public static func writeLarge(to library: TemporaryLibrary) throws {
        try autoreleasepool {
            try ViewerFixtures.write(
                ViewerFixtures.makeFlat(width: largeASize.width, height: largeASize.height, shade: 0.4, gradient: true),
                to: library.url(largeA), type: "public.png"
            )
        }
        try autoreleasepool {
            try ViewerFixtures.write(
                ViewerFixtures.makeFlat(width: largeBSize.width, height: largeBSize.height, shade: 0.55, gradient: true),
                to: library.url(largeB), type: "public.png"
            )
        }
    }

    // MARK: - Empreinte et pixel repère

    /// Empreinte d'un dossier : chemin **et** contenu (SHA-256) de chaque fichier. Deux empreintes égales ⇔ aucun
    /// fichier créé, supprimé ni modifié (SC-008).
    public static func fingerprint(of folder: URL) throws -> [String: String] {
        try ViewerFixtures.contentFingerprint(of: folder)
    }

    /// Pixel repère (x, y) d'une image, origine en haut à gauche.
    public static func pixel(of image: CGImage, x: Int, y: Int) throws -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        try ViewerFixtures.pixel(of: image, x: x, y: y)
    }

    // MARK: - Fabrication

    /// Scène à texture fine (celle de la 009) **plus** un petit motif de détail : un damier d'un pixel, au centre.
    public static func makeDetailedScene(width: Int, height: Int) throws -> CGImage {
        let scene = try ViewerFixtures.makeScene(width: width, height: height)
        let context = try bitmap(width: width, height: height)
        context.draw(scene, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.setShouldAntialias(false)
        let side = max(8, min(64, min(width, height) / 8))
        let left = width / 2 - side / 2, top = height / 2 - side / 2
        for y in 0..<side {
            for x in stride(from: y % 2, to: side, by: 2) {
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fill(CGRect(x: left + x, y: height - top - y - 1, width: 1, height: 1))
            }
        }
        guard let image = context.makeImage() else { throw ViewerFixtures.FixtureError.context }
        return image
    }

    /// La même prise, **adoucie** (réduite puis ré-agrandie) et décalée de `shift` pixels.
    public static func makeSoftened(_ image: CGImage, shift: Int) throws -> CGImage {
        let soft = try ViewerFixtures.makeBlurred(image)
        let context = try bitmap(width: image.width, height: image.height)
        context.interpolationQuality = .none
        context.draw(soft, in: CGRect(x: shift, y: -shift, width: image.width, height: image.height))
        guard let result = context.makeImage() else { throw ViewerFixtures.FixtureError.context }
        return result
    }

    /// Image **debout** `width × height` : un « F » asymétrique sur fond clair, un carré de couleur à chaque coin.
    public static func makeUprightF(width: Int, height: Int) throws -> CGImage {
        let context = try bitmap(width: width, height: height)
        context.setShouldAntialias(false)
        context.setFillColor(CGColor(gray: 0.9, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
            context.setFillColor(CGColor(gray: 0.1, alpha: 1))
            context.fill(CGRect(x: x, y: height - y - h, width: w, height: h))
        }
        let unit = max(2, min(width, height) / 10)
        let left = width / 3, top = height / 5
        rect(left, top, unit, 6 * unit) // tige
        rect(left, top, 4 * unit, unit) // barre du haut
        rect(left, top + 2 * unit + unit / 2, 3 * unit, unit) // barre du milieu
        let corner = max(2, unit)
        for (index, origin) in [(0, 0), (width - corner, 0), (0, height - corner), (width - corner, height - corner)].enumerated() {
            let c = ViewerFixtures.cornerColors[index]
            context.setFillColor(CGColor(red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255, alpha: 1))
            context.fill(CGRect(x: origin.0, y: height - origin.1 - corner, width: corner, height: corner))
        }
        guard let image = context.makeImage() else { throw ViewerFixtures.FixtureError.context }
        return image
    }

    /// Petite image reconnaissable : `count` barres verticales sur fond uni.
    public static func makeBars(count: Int, width: Int, height: Int) throws -> CGImage {
        let context = try bitmap(width: width, height: height)
        context.setShouldAntialias(false)
        context.setFillColor(CGColor(gray: 0.85, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let barWidth = max(2, width / 14)
        for index in 0..<count {
            let x = (index * 2 + 1) * barWidth
            context.setFillColor(CGColor(gray: 0.1, alpha: 1))
            context.fill(CGRect(x: x, y: height / 5, width: barWidth, height: height * 3 / 5))
        }
        guard let image = context.makeImage() else { throw ViewerFixtures.FixtureError.context }
        return image
    }

    private static func bitmap(width: Int, height: Int) throws -> CGContext {
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw ViewerFixtures.FixtureError.context }
        return context
    }
}
