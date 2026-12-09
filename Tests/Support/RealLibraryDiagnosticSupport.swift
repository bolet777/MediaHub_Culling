import Foundation
import ImageIO

/// Empreinte lecture seule d'un dossier de photos (chemin relatif → taille|mtime).
public enum RealLibraryFolderSnapshot: Equatable {
    public static func capture(root: URL) throws -> [String: String] {
        var result: [String: String] = [:]
        let rootPath = root.path
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return result }
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
            if values.isDirectory == true { continue }
            let relative = url.path.hasPrefix(rootPath)
                ? String(url.path.dropFirst(rootPath.count).trimmingCharacters(in: CharacterSet(charactersIn: "/")))
                : url.lastPathComponent
            let mtime = values.contentModificationDate?.timeIntervalSince1970 ?? 0
            result[relative] = "\(values.fileSize ?? -1)|\(mtime)"
        }
        return result
    }

    public static func digest(_ snapshot: [String: String]) -> String {
        snapshot.keys.sorted().map { key in "\(key)=\((snapshot[key] ?? ""))" }.joined(separator: "\n")
    }
}

public enum RealLibraryDiagnosticSeed {
    public static let sampleSeed: UInt64 = 0x0420_2026_1209
    public static let defaultSampleCount = 200
    public static let defaultHEICSampleCount = 64
    public static let heicSampleSeed: UInt64 = 0x0420_4845_4943
}

public struct SplitMix64RNG: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_498BB8C9BCE2
        return z ^ (z >> 31)
    }
}

public enum RealLibraryEXIFOrientation {
    public static func read(from url: URL) -> Int {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let value = props[kCGImagePropertyOrientation] as? UInt32
        else { return 1 }
        return Int(value)
    }
}

/// Vignette redressée (EXIF appliqué) pour mesure opt-in uniquement — pas utilisée en production.
public enum RealLibraryOrientedThumbnail {
    public static func writeUprightPNG(source: URL, in directory: URL) -> URL? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 8_192,
            kCGImageSourceShouldCache: false,
        ]
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary)
        else { return nil }
        let dest = directory.appendingPathComponent("upright-\(UUID().uuidString).png")
        guard let destination = CGImageDestinationCreateWithURL(dest as CFURL, "public.png" as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return dest
    }
}

public enum RealLibraryDiagnosticPaths {
    public static func repoRoot(fromTestFile: URL) -> URL {
        fromTestFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    public static var pythonEncoderScript: URL {
        repoRoot(fromTestFile: URL(fileURLWithPath: #filePath))
            .appendingPathComponent(
                "specs/042-recherche-par-contenu/outils/encoder-images-reference-diagnostic.py"
            )
    }

    /// Interpréteur du POC étape 2 (coremltools, référence diagnostic image).
    public static var defaultPOCPython: URL {
        URL(fileURLWithPath: "/Volumes/Photos/_DevTools/_poc-recherche-semantique/etape-2/venv/bin/python")
    }
}