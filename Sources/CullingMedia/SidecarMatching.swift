import CullingCore
import Foundation

/// Rattachement des sidecars `.xmp` aux photos (`contracts/lecture-mots-cles.md`,
/// section 2). Fonction pure : elle ne lit aucun fichier.
///
/// - `nom.ext.xmp` : rattaché à la photo exacte `nom.ext`.
/// - `nom.xmp` : rattaché à la seule photo du dossier de même nom de base ; s'il
///   y en a plusieurs, à aucune, et chacune reçoit un rôle `ambiguous`.
/// - Deux sidecars pour une photo : le plus récent est retenu, l'autre est
///   `superseded` ; à égalité de date, `nom.ext.xmp`.
/// - Un sidecar est cherché dans le dossier de la photo et nulle part ailleurs.
///   Un sidecar sans photo est ignoré. Les noms se comparent en NFC, casse ignorée.
public enum SidecarMatcher {
    public static func attach(photos: [Photo], sidecars: [SidecarFile]) -> [Int64: [SidecarObservation]] {
        struct Entry {
            var file: SidecarFile
            var lowerName: String
        }
        var sidecarsByFolder: [String: [Entry]] = [:]
        for file in sidecars {
            let name = (file.relativePath as NSString).lastPathComponent
            guard !name.hasPrefix("."), name.lowercased().hasSuffix(".xmp") else { continue }
            let folder = (file.relativePath as NSString).deletingLastPathComponent
            sidecarsByFolder[folder, default: []].append(
                Entry(file: file, lowerName: lowered(name))
            )
        }

        var photosByFolder: [String: [Photo]] = [:]
        for photo in photos { photosByFolder[photo.relativeFolder, default: []].append(photo) }

        var result: [Int64: [SidecarObservation]] = [:]
        for (folder, folderPhotos) in photosByFolder {
            guard let entries = sidecarsByFolder[folder], !entries.isEmpty else { continue }
            let byName = Dictionary(entries.map { ($0.lowerName, $0.file) }, uniquingKeysWith: { first, _ in first })

            // Photos du dossier par nom de base (casse et forme Unicode ignorées).
            var photosByBase: [String: [Photo]] = [:]
            for photo in folderPhotos {
                let base = lowered((photo.fileName as NSString).deletingPathExtension)
                photosByBase[base, default: []].append(photo)
            }

            for photo in folderPhotos {
                var candidates: [(SidecarObservation, naming: SidecarNaming)] = []
                var ambiguous: [SidecarObservation] = []

                if let full = byName[lowered(photo.fileName) + ".xmp"] {
                    candidates.append((observation(full, .full, .retained), .full))
                }
                let base = lowered((photo.fileName as NSString).deletingPathExtension)
                if let basename = byName[base + ".xmp"] {
                    let sharing = photosByBase[base] ?? []
                    if sharing.count == 1 {
                        candidates.append((observation(basename, .basename, .retained), .basename))
                    } else if Self.coupleRetainsBasename(sharing), CapturePairing.isJPEG(photo.fileExtension) {
                        // `nom.xmp` reste au JPEG du couple. Il n'est pas une source du DNG.
                        candidates.append((observation(basename, .basename, .retained), .basename))
                    } else if Self.coupleRetainsBasename(sharing) {
                        // Le DNG du couple ne reçoit pas `nom.xmp`.
                    } else {
                        ambiguous.append(observation(basename, .basename, .ambiguous))
                    }
                }

                var observations: [SidecarObservation] = []
                if candidates.count == 2 {
                    // Le plus récent est retenu ; à égalité, `nom.ext.xmp`.
                    let newest = candidates[0].0.mtime >= candidates[1].0.mtime ? 0 : 1
                    for (index, candidate) in candidates.enumerated() {
                        var value = candidate.0
                        value.role = index == newest ? .retained : .superseded
                        observations.append(value)
                    }
                } else {
                    observations = candidates.map(\.0)
                }
                // Un même fichier ne figure qu'une fois (`nom.ext.xmp` n'est pas aussi `nom.xmp`).
                for item in ambiguous where !observations.contains(where: { $0.relativePath == item.relativePath }) {
                    observations.append(item)
                }
                if !observations.isEmpty { result[photo.id] = observations }
            }
        }
        return result
    }

    private static func observation(_ file: SidecarFile, _ naming: SidecarNaming, _ role: SidecarRole) -> SidecarObservation {
        SidecarObservation(
            relativePath: file.relativePath, naming: naming, size: file.size, mtime: file.mtime, role: role
        )
    }

    /// Exactement un JPEG et un DNG, rien d'autre de ce nom.
    private static func coupleRetainsBasename(_ sharing: [Photo]) -> Bool {
        guard sharing.count == 2 else { return false }
        let jpeg = sharing.filter { CapturePairing.isJPEG($0.fileExtension) }
        let dng = sharing.filter { CapturePairing.isDNG($0.fileExtension) }
        return jpeg.count == 1 && dng.count == 1
    }

    private static func lowered(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased().precomposedStringWithCanonicalMapping
    }
}
