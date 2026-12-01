import CoreGraphics
import Foundation
import ImageIO

/// Formats que l'on sait fabriquer pour les tests.
public enum TestImageFormat {
    case jpeg, png, heic, tiff, gif, webp

    public var typeIdentifier: String {
        switch self {
        case .jpeg: return "public.jpeg"
        case .png: return "public.png"
        case .heic: return "public.heic"
        case .tiff: return "public.tiff"
        case .gif: return "com.compuserve.gif"
        case .webp: return "org.webmproject.webp"
        }
    }

    public var defaultExtension: String {
        switch self {
        case .jpeg: return "jpg"
        case .png: return "png"
        case .heic: return "heic"
        case .tiff: return "tif"
        case .gif: return "gif"
        case .webp: return "webp"
        }
    }
}

public struct FileFingerprint: Equatable, CustomStringConvertible {
    public var size: Int64
    public var modified: Date
    public var description: String { "size=\(size) mtime=\(modified.timeIntervalSince1970)" }
}

/// Dossier de photos synthétiques, créé dans le répertoire temporaire du
/// système, supprimé par `remove()`. Les tests n'ouvrent aucune image réelle.
public final class TemporaryLibrary {
    public let root: URL

    public init(prefix: String = "culling-test") throws {
        let base = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        root = base.appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    /// Dossier choisi par l'appelant, vide ou à créer. Sert à fabriquer à la main
    /// un dossier de fixtures pour l'essai manuel : `remove()` ne doit pas être
    /// appelé sur un tel dossier par un test.
    public init(emptyFolder root: URL) throws {
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory) {
            let content = try FileManager.default.contentsOfDirectory(atPath: root.path)
            guard isDirectory.boolValue, content.isEmpty else { throw TemporaryLibraryError.folderNotEmpty(root.path) }
        }
        self.root = root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    /// Dossier de fixtures **déjà exporté** par l'essai manuel (story 3 : appliquer les
    /// modifications documentées). Ne crée rien ; l'appelant vérifie que le dossier est
    /// bien un export de fixtures. `remove()` ne doit pas être appelé sur un tel dossier.
    public init(existingFolder root: URL) throws {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw TemporaryLibraryError.folderMissing(root.path)
        }
        self.root = root
    }

    public func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    public func url(_ relativePath: String) -> URL {
        root.appendingPathComponent(relativePath)
    }

    // MARK: - Fabrication

    /// Écrit une image synthétique. WebP n'a pas d'encodeur ImageIO : un petit
    /// fichier WebP fixe est écrit à la place (dimensions 1x1).
    @discardableResult
    public func addImage(
        _ relativePath: String, format: TestImageFormat = .jpeg,
        width: Int = 64, height: Int = 48, shade: Double = 0.5
    ) throws -> URL {
        let target = url(relativePath)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        if format == .webp {
            try Self.tinyWebP.write(to: target)
            return target
        }
        let image = try Self.makeImage(width: width, height: height, shade: shade)
        guard let destination = CGImageDestinationCreateWithURL(
            target as CFURL, format.typeIdentifier as CFString, 1, nil
        ) else { throw TemporaryLibraryError.encoderUnavailable(format.typeIdentifier) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw TemporaryLibraryError.encoderUnavailable(format.typeIdentifier)
        }
        return target
    }

    /// Écrit un fichier quelconque (RAW factice, sidecar, JPEG illisible...).
    @discardableResult
    public func addFile(_ relativePath: String, contents: String = "not an image") throws -> URL {
        let target = url(relativePath)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try Data(contents.utf8).write(to: target)
        return target
    }

    /// Dossier du quickstart : 30 photos prises en charge (12 JPEG, 9 PNG,
    /// 4 HEIC, 3 TIFF, 2 GIF) dans `a/` et `b/`, plus un JPEG illisible, un
    /// sidecar et un RAW factice qui ne comptent pas parmi les 30.
    public func populateStandardLibrary() throws {
        for i in 1...12 { try addImage("a/photo-\(String(format: "%02d", i)).jpg", format: .jpeg, shade: Double(i) / 14) }
        for i in 1...9 { try addImage("b/photo-0\(i).png", format: .png, shade: Double(i) / 11) }
        for i in 1...4 { try addImage("a/photo-0\(i).heic", format: .heic, shade: Double(i) / 6) }
        for i in 1...3 { try addImage("b/photo-0\(i).tif", format: .tiff, shade: Double(i) / 5) }
        for i in 1...2 { try addImage("b/photo-0\(i).gif", format: .gif, shade: Double(i) / 4) }
        try addFile("a/broken.jpg")
        try addFile("a/photo-01.jpg.xmp", contents: "sidecar")
        try addFile("b/ignore.cr2", contents: "raw")
    }

    public static let standardLibraryPhotoCount = 30

    // MARK: - Empreinte (SC-005 : aucune écriture dans le dossier)

    /// Nom, taille et date de modification de chaque fichier ET dossier.
    public func snapshot() throws -> [String: FileFingerprint] {
        var result: [String: FileFingerprint] = [:]
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: keys, options: []
        ) else { return result }
        let prefix = root.resolvingSymlinksInPath().path + "/"
        for case let item as URL in enumerator {
            let values = try item.resourceValues(forKeys: Set(keys))
            let path = item.resolvingSymlinksInPath().path
            let relative = path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
            result[relative] = FileFingerprint(
                size: Int64(values.fileSize ?? 0),
                modified: values.contentModificationDate ?? .distantPast
            )
        }
        return result
    }

    // MARK: - Interne

    static func makeImage(width: Int, height: Int, shade: Double) throws -> CGImage {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw TemporaryLibraryError.contextUnavailable }
        context.setFillColor(CGColor(red: shade, green: 0.4, blue: 1 - shade, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
        guard let image = context.makeImage() else { throw TemporaryLibraryError.contextUnavailable }
        return image
    }

    /// WebP sans perte de 1x1 pixel.
    static let tinyWebP = Data(base64Encoded: "UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==")!
}

public enum TemporaryLibraryError: Error {
    case encoderUnavailable(String)
    case contextUnavailable
    case folderNotEmpty(String)
    case folderMissing(String)
    /// Le dossier ne ressemble pas à un export de fixtures, ou a déjà été modifié.
    case notAFixtureFolder(String)
}
