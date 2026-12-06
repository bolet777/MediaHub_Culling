import Foundation
import ImageIO

/// Contrôles de préservation d'un HEIC avant/après écriture, faits à partir des seuls octets des deux fichiers.
/// Ils servent à l'écriture, à la reprise après interruption et à la restauration : aucun ne dépend de la voie d'écriture.
/// Un fichier qui ne se relit pas donne « non vérifié », jamais « identique ».
enum HEICNotePreservation {
    struct Constats: Equatable {
        var contenuCompresse: ConstatPreservation.Constat
        var imagesAuxiliaires: ConstatPreservation.Constat
        var metadonneesEtrangeres: ConstatPreservation.Constat

        static let nonVerifies = Constats(contenuCompresse: .nonVerifie, imagesAuxiliaires: .nonVerifie, metadonneesEtrangeres: .nonVerifie)
    }

    static func estHEIC(_ data: Data) -> Bool {
        data.count >= 12 && data[data.startIndex + 4..<data.startIndex + 8] == Data("ftyp".utf8)
    }

    private static let imageTypes: Set<String> = ["hvc1", "grid", "tmap"]

    static func constater(avant: Data, apres: Data) -> Constats {
        guard let a = try? HEICContainer.parse(avant), let b = try? HEICContainer.parse(apres) else { return .nonVerifies }
        return Constats(
            contenuCompresse: compressed(a, b) ? .identique : .modifie,
            imagesAuxiliaires: auxiliary(a, b, avant: avant, apres: apres) ? .identique : .modifie,
            metadonneesEtrangeres: foreign(a, b) ? .identique : .modifie
        )
    }

    /// Chaque image (tuile, grille, carte de gain `tmap`, vignette) garde ses octets et sa méthode de stockage.
    private static func compressed(_ a: HEICContainer, _ b: HEICContainer) -> Bool {
        let left = a.items.filter { imageTypes.contains($0.type) }
        let right = b.items.filter { imageTypes.contains($0.type) }
        guard Set(left.map(\.id)) == Set(right.map(\.id)) else { return false }
        for item in left {
            guard let other = b.item(item.id), other.type == item.type,
                  let before = a.location(of: item.id), let after = b.location(of: item.id), before.method == after.method,
                  let x = a.payload(of: item.id), let y = b.payload(of: item.id), Array(x) == Array(y) else { return false }
        }
        if let x = a.idat, let y = b.idat { return Array(a.bytes[x.payload]) == Array(b.bytes[y.payload]) }
        return (a.idat == nil) == (b.idat == nil)
    }

    /// Références entre images, groupes de vues alternatives, cartes de gain décodées par le système.
    private static func auxiliary(_ a: HEICContainer, _ b: HEICContainer, avant: Data, apres: Data) -> Bool {
        func key(_ reference: HEICContainer.Reference) -> String { "\(reference.type):\(reference.from)>\(reference.to)" }
        let linksA = Set(a.references.filter { $0.type != "cdsc" }.map(key))
        let linksB = Set(b.references.filter { $0.type != "cdsc" }.map(key))
        guard linksA == linksB, a.altr == b.altr, a.primary == b.primary else { return false }
        let describesA = Set(a.references.filter { $0.type == "cdsc" }.map(key))
        let describesB = Set(b.references.filter { $0.type == "cdsc" }.map(key))
        guard describesA.isSubset(of: describesB), describesB.count - describesA.count <= 1 else { return false }
        return gainMap(avant) == gainMap(apres)
    }

    /// Octets décodés de la carte de gain, vides s'il n'y en a pas, `nil` si le système ne lit pas le fichier.
    static func gainMap(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        guard let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeHDRGainMap) as? [CFString: Any],
              let bytes = info[kCGImageAuxiliaryDataInfoData] as? Data else { return Data() }
        return bytes
    }

    /// Tout ce qui n'est ni la note ni une image : marques, boîtes de `meta` autres que le catalogue des items,
    /// Exif, autres items XMP, propriétés du XMP de l'image principale hors note.
    private static func foreign(_ a: HEICContainer, _ b: HEICContainer) -> Bool {
        guard a.major == b.major, a.compatible == b.compatible else { return false }
        for type in ["hdlr", "dinf", "pitm", "iprp", "grpl"] {
            let left = a.children.first { $0.type == type }, right = b.children.first { $0.type == type }
            switch (left, right) {
            case (nil, nil): continue
            case let (x?, y?): if Array(a.bytes[x.start..<x.end]) != Array(b.bytes[y.start..<y.end]) { return false }
            default: return false
            }
        }
        // Les deux fichiers doivent se relire : un XMP principal qui n'est plus unique est une différence.
        // `try?` aplatirait « pas d'XMP » et « refus » : le refus est donc testé à part.
        let targetA: HEICContainer.Item?, targetB: HEICContainer.Item?
        do { targetA = try HEICNoteWriter.xmpTarget(a); targetB = try HEICNoteWriter.xmpTarget(b) } catch { return false }
        let others = { (c: HEICContainer, target: HEICContainer.Item?) in c.items.filter { !imageTypes.contains($0.type) && $0.id != target?.id } }
        let left = others(a, targetA), right = others(b, targetB)
        guard Set(left.map(\.id)) == Set(right.map(\.id)) else { return false }
        for item in left {
            guard let other = b.item(item.id), other.type == item.type, other.contentType == item.contentType,
                  let x = a.payload(of: item.id), let y = b.payload(of: item.id) else { return false }
            let leftBytes = Array(x), rightBytes = Array(y)
            if item.type == "Exif" {
                if HEICNoteWriter.scope(of: item.id, in: a) == .primary {
                    if !HEICExifNote.equivalent(leftBytes, rightBytes) { return false }
                } else if leftBytes != rightBytes { return false }
                continue
            }
            if item.type == "mime", item.contentType == "application/rdf+xml" {
                if HEICNoteWriter.scope(of: item.id, in: a) != .primary {
                    if leftBytes != rightBytes { return false }
                    continue
                }
                if leftBytes == rightBytes { continue }
                guard let one = try? HEICNoteXMP.semantic(leftBytes), let two = try? HEICNoteXMP.semantic(rightBytes), one == two else { return false }
                continue
            }
            if leftBytes != rightBytes { return false }
        }
        switch (targetA, targetB) {
        case (nil, nil): return true
        case (_?, nil): return false
        case let (x?, y?):
            guard let r = a.mdatRange(of: x.id), let s = b.mdatRange(of: y.id),
                  let one = try? HEICNoteXMP.semantic(Array(a.bytes[r])), let two = try? HEICNoteXMP.semantic(Array(b.bytes[s])) else { return false }
            return one == two
        case let (nil, y?):
            guard let s = b.mdatRange(of: y.id), let two = try? HEICNoteXMP.semantic(Array(b.bytes[s])),
                  let reference = try? HEICNoteXMP.semantic(HEICNoteXMP.newItem(rating: 1)) else { return false }
            return two == reference
        }
    }
}
