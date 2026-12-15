import Foundation

/// État d'une photo (`data-model.md`).
public enum PhotoState: String, Sendable, Equatable {
    /// Fichier accepté et décodable.
    case present
    /// Extension acceptée, mais ImageIO ne produit pas d'image.
    case unreadable
    /// Le dossier de la bibliothèque ne peut pas être relu.
    case unavailable
}

/// Un fichier pris en charge découvert sous une bibliothèque (`src_asset`).
public struct Photo: Sendable, Equatable, Identifiable {
    public var id: Int64
    public var libraryId: Int64
    /// Chemin relatif au dossier, forme NFC, sans barre oblique initiale.
    public var relativePath: String
    public var fileExtension: String
    public var byteSize: Int64
    public var modifiedAt: Date
    public var state: PhotoState

    public init(
        id: Int64,
        libraryId: Int64,
        relativePath: String,
        fileExtension: String,
        byteSize: Int64,
        modifiedAt: Date,
        state: PhotoState
    ) {
        self.id = id
        self.libraryId = libraryId
        self.relativePath = relativePath
        self.fileExtension = fileExtension
        self.byteSize = byteSize
        self.modifiedAt = modifiedAt
        self.state = state
    }

    public var fileName: String {
        (relativePath as NSString).lastPathComponent
    }

    /// Dossier contenant la photo, relatif à la bibliothèque ("" à la racine).
    public var relativeFolder: String {
        (relativePath as NSString).deletingLastPathComponent
    }
}

/// Résultat de la découverte d'un fichier, avant écriture dans le catalogue.
public struct DiscoveredPhoto: Sendable, Equatable {
    public var relativePath: String
    public var fileExtension: String
    public var byteSize: Int64
    public var modifiedAt: Date
    public var state: PhotoState

    public init(
        relativePath: String,
        fileExtension: String,
        byteSize: Int64,
        modifiedAt: Date,
        state: PhotoState
    ) {
        self.relativePath = relativePath
        self.fileExtension = fileExtension
        self.byteSize = byteSize
        self.modifiedAt = modifiedAt
        self.state = state
    }
}

public enum SupportedFormats {
    /// Extensions acceptées, en minuscules (`research.md`, section 4).
    /// Le DNG est accepté. Les autres RAW, les fichiers `.xmp` et les fichiers cachés
    /// n'en font pas partie. Accepter l'extension n'ouvre pas l'écriture du DNG.
    public static let extensions: Set<String> = [
        "jpg", "jpeg", "heic", "heif", "png", "tif", "tiff", "gif", "webp", "dng",
    ]

    public static func isSupported(extension ext: String) -> Bool {
        extensions.contains(ext.lowercased())
    }
}
