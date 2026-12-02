import CoreGraphics
import CullingCore
import Foundation
import ImageIO

/// Fixtures de la slice 011 : photos synthétiques numérotées, catalogue temporaire,
/// empreinte du dossier et relevé des décisions et appartenances. Aucune photo réelle.
public enum SelectionFixtures {
    public static let photoCount = 36
    public static let toDelete = "vue-37-a-supprimer.jpg"

    public static func name(_ index: Int) -> String {
        String(format: "vue-%02d.jpg", index)
    }

    public static var demoNames: [String] {
        (1...photoCount).map(name) + [toDelete]
    }

    /// Écrit `vue-01` … `vue-36` et `vue-37-a-supprimer`. Le numéro et une couleur sont dessinés.
    @discardableResult
    public static func populate(_ library: TemporaryLibrary) throws -> [String] {
        for index in 1...photoCount {
            try KeywordFixtures.write(try jpeg(number: index), to: name(index), in: library)
        }
        try KeywordFixtures.write(try jpeg(number: 37), to: toDelete, in: library)
        return demoNames
    }

    /// Supprime `vue-37-a-supprimer.jpg` une seule fois. Refuse avant d'écrire si le dossier n'est pas une démonstration.
    public static func moveForDemo(_ library: TemporaryLibrary) throws {
        try KeywordFixtures.requireDemoFolder(library)
        let url = library.url(toDelete)
        guard !KeywordFixtures.isSymbolicLink(url) else {
            throw TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : \(toDelete) est un lien symbolique")
        }
        guard KeywordFixtures.isRegularFile(url) else {
            throw TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : \(toDelete) manque (étape déjà appliquée ?)")
        }
        try FileManager.default.removeItem(at: url)
    }

    public static func fingerprint(of folder: URL) throws -> [String: String] {
        try ViewerFixtures.contentFingerprint(of: folder)
    }

    /// Catalogue temporaire de `count` photos, décisions variées, une collection manuelle des trois premières.
    public static func makeCatalog(count: Int) throws -> PreparedSelectionCatalog {
        let store = try TestCatalog()
        let library = try store.addLibrary(name: "Sélection")
        let photos = try store.insertPhotos(count, inLibrary: library.id)
        let date = Date(timeIntervalSince1970: 1_700_000_500)
        for (index, photo) in photos.enumerated() {
            let decision: PhotoDecision?
            switch index % 4 {
            case 0: decision = .keep
            case 1: decision = .maybe
            case 2: decision = .reject
            default: decision = nil
            }
            if let decision { try store.catalog.setDecision(decision, forPhoto: photo.id, at: date) }
        }
        let collection = try store.catalog.createManualCollection(
            libraryID: library.id, name: "Essai", addingPhotoID: photos.first?.id, at: date
        )
        if photos.count > 1 {
            _ = try store.catalog.addPhoto(photos[1].id, toCollection: collection.id, at: date)
        }
        if photos.count > 2 {
            _ = try store.catalog.addPhoto(photos[2].id, toCollection: collection.id, at: date)
        }
        return PreparedSelectionCatalog(store: store, library: library, photos: photos, collectionID: collection.id)
    }

    public static func decisionDump(at url: URL) throws -> [[String]] {
        try TestCatalog.rawQuery(
            "SELECT asset_id, flag, updated_at, lib_id, rel_path FROM cull_decision ORDER BY asset_id",
            at: url
        )
    }

    public static func memberDump(at url: URL) throws -> [[String]] {
        try TestCatalog.rawQuery(
            "SELECT collection_id, asset_id, added_at, rel_path FROM cull_member ORDER BY collection_id, asset_id",
            at: url
        )
    }

    /// JPEG 160×120 : fond coloré selon le numéro, chiffres blancs.
    public static func jpeg(number: Int) throws -> Data {
        let width = 160
        let height = 120
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw TemporaryLibraryError.contextUnavailable }
        let hue = CGFloat(number % 12) / 12
        context.setFillColor(CGColor(red: hue, green: 0.45, blue: 1 - hue * 0.6, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        let tens = number / 10
        let ones = number % 10
        draw(tens, in: context, origin: CGPoint(x: 28, y: 36), scale: 8)
        draw(ones, in: context, origin: CGPoint(x: 88, y: 36), scale: 8)
        guard let image = context.makeImage() else { throw TemporaryLibraryError.contextUnavailable }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else {
            throw TemporaryLibraryError.encoderUnavailable("public.jpeg")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw TemporaryLibraryError.encoderUnavailable("public.jpeg")
        }
        return data as Data
    }

    private static let glyphs = [
        ["111", "101", "101", "101", "111"],
        ["010", "110", "010", "010", "111"],
        ["111", "001", "111", "100", "111"],
        ["111", "001", "111", "001", "111"],
        ["101", "101", "111", "001", "001"],
        ["111", "100", "111", "001", "111"],
        ["111", "100", "111", "101", "111"],
        ["111", "001", "010", "010", "010"],
        ["111", "101", "111", "101", "111"],
        ["111", "101", "111", "001", "111"],
    ]

    private static func draw(_ digit: Int, in context: CGContext, origin: CGPoint, scale: CGFloat) {
        let rows = glyphs[digit]
        for (row, pattern) in rows.enumerated() {
            for (column, bit) in pattern.enumerated() where bit == "1" {
                let rect = CGRect(
                    x: origin.x + CGFloat(column) * scale,
                    y: origin.y + CGFloat(rows.count - 1 - row) * scale,
                    width: scale - 1, height: scale - 1
                )
                context.fill(rect)
            }
        }
    }
}

public struct PreparedSelectionCatalog {
    public var store: TestCatalog
    public var library: Bibliotheque
    public var photos: [Photo]
    public var collectionID: Int64

    public func remove() { store.remove() }
}
