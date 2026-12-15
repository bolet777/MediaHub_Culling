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

    /// Slice 072 : aucun fichier annexe n'est lu ; la note est celle de l'image.
    /// `peers` reste dans la signature pour les appelants ; il ne sert plus.
    public static func collect(photos: [Photo], focused: Set<Int64>, root: URL, peers: [Photo]) -> [Int64: Outcome] {
        let reader = MetadataReader()
        var result: [Int64: Outcome] = [:]
        for photo in photos {
            let url = root.appendingPathComponent(photo.relativePath)
            guard let stat = FileStat(url: url) else { continue }
            let identityChanged = stat.size != photo.byteSize
                || abs(stat.mtime - photo.modifiedAt.timeIntervalSince1970) >= 0.001
            let focusedPhoto = focused.contains(photo.id)
            guard identityChanged || focusedPhoto else { continue }
            let readable = ImageDecoder.isReadable(url)
            let state: PhotoState = readable ? .present : .unreadable
            let discovered: DiscoveredPhoto? = (identityChanged || state != photo.state)
                ? DiscoveredPhoto(
                    relativePath: photo.relativePath, fileExtension: photo.fileExtension,
                    byteSize: stat.size, modifiedAt: Date(timeIntervalSince1970: stat.mtime), state: state
                )
                : nil
            let image = reader.readImage(at: url, fileExtension: photo.fileExtension)
            let rating = FileRatingRead(
                imageToken: image.rating ?? (image.status == .unreadable ? .unreadable : .absent),
                imageFailed: image.status == .unreadable,
                sidecarToken: nil,
                sidecarFailed: false
            )
            result[photo.id] = Outcome(discovered: discovered, rating: rating)
        }
        return result
    }
}
