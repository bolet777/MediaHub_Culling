import CullingCore
import Foundation

/// Relecture des photos affichées. Un `stat` par photo, puis la note de celles
/// qui ont changé et de celles qui sont au premier plan. Aucun parcours du dossier.
public enum DisplayedMetadataRead {
    public struct Outcome: Equatable, Sendable {
        /// Présent quand la taille, la date ou la lisibilité a changé.
        public var discovered: DiscoveredPhoto?
        public var rating: FileRatingRead?

        public init(discovered: DiscoveredPhoto?, rating: FileRatingRead?) {
            self.discovered = discovered
            self.rating = rating
        }
    }

    public static func collect(photos: [Photo], focused: Set<Int64>, root: URL, peers: [Photo]) -> [Int64: Outcome] {
        var stats: [Int64: FileStat] = [:]
        var sidecarFiles: [SidecarFile] = []
        var seenSidecar = Set<String>()
        for photo in photos {
            let url = root.appendingPathComponent(photo.relativePath)
            guard let stat = FileStat(url: url) else { continue }
            stats[photo.id] = stat
            for relative in sidecarPaths(of: photo) {
                guard seenSidecar.insert(relative).inserted else { continue }
                guard let sidecar = FileStat(url: root.appendingPathComponent(relative)) else { continue }
                sidecarFiles.append(SidecarFile(relativePath: relative, size: sidecar.size, mtime: sidecar.mtime))
            }
        }
        let attached = SidecarMatcher.attach(photos: peers, sidecars: sidecarFiles)
        let reader = MetadataReader()
        var result: [Int64: Outcome] = [:]
        for photo in photos {
            guard let stat = stats[photo.id] else { continue }
            let identityChanged = stat.size != photo.byteSize
                || abs(stat.mtime - photo.modifiedAt.timeIntervalSince1970) >= 0.001
            let focusedPhoto = focused.contains(photo.id)
            guard identityChanged || focusedPhoto else { continue }
            let url = root.appendingPathComponent(photo.relativePath)
            let readable = ImageDecoder.isReadable(url)
            let state: PhotoState = readable ? .present : .unreadable
            let discovered: DiscoveredPhoto? = (identityChanged || state != photo.state)
                ? DiscoveredPhoto(
                    relativePath: photo.relativePath, fileExtension: photo.fileExtension,
                    byteSize: stat.size, modifiedAt: Date(timeIntervalSince1970: stat.mtime), state: state
                )
                : nil
            let image = reader.readImage(at: url, fileExtension: photo.fileExtension)
            var sidecarToken: ExternalRatingToken?
            var sidecarFailed = false
            var sawSidecar = false
            for observation in attached[photo.id] ?? [] where observation.role == .retained {
                sawSidecar = true
                let sidecarURL = root.appendingPathComponent(observation.relativePath)
                if let token = reader.readSidecarRating(at: sidecarURL) {
                    sidecarToken = token
                    sidecarFailed = token == .unreadable
                } else {
                    sidecarToken = .unreadable
                    sidecarFailed = true
                }
            }
            let rating = FileRatingRead(
                imageToken: image.rating ?? (image.status == .unreadable ? .unreadable : .absent),
                imageFailed: image.status == .unreadable,
                sidecarToken: sawSidecar ? sidecarToken : nil,
                sidecarFailed: sidecarFailed
            )
            result[photo.id] = Outcome(discovered: discovered, rating: rating)
        }
        return result
    }

    /// `nom.ext.xmp` et `nom.xmp`, dans le dossier de la photo seulement.
    static func sidecarPaths(of photo: Photo) -> [String] {
        let full = photo.relativePath + ".xmp"
        let base = (photo.relativePath as NSString).deletingPathExtension + ".xmp"
        return full.caseInsensitiveCompare(base) == .orderedSame ? [full] : [full, base]
    }
}
