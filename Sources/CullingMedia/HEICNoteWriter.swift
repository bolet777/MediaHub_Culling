import CryptoKit
import CullingCore
import Foundation

/// Lecture seule de l'item Exif : porte-t-il `Rating` (0x4746) ou `RatingPercent` (0x4749) ?
/// Dans cette tranche, un Exif porteur d'une note bloque le fichier, comme pour un JPEG. Rien n'y est écrit.
enum HEICExifProbe {
    static func carriesNote(_ item: ArraySlice<UInt8>) throws -> Bool {
        let b = Array(item)
        func refuse(_ detail: String) -> HEICNoteRefusal { HEICNoteRefusal(.exifForm, detail) }
        guard b.count >= 18, Array(b[0..<4]) == [0, 0, 0, 6], Array(b[4..<10]) == Array("Exif".utf8) + [0, 0] else {
            throw refuse("en-tête de l'item Exif non compris")
        }
        let big: Bool
        switch (b[10], b[11]) {
        case (0x4D, 0x4D): big = true
        case (0x49, 0x49): big = false
        default: throw refuse("ordre des octets TIFF non reconnu")
        }
        func u16(_ at: Int) throws -> Int {
            guard at >= 0, at + 2 <= b.count else { throw refuse("lecture hors de l'item") }
            return big ? Int(b[at]) << 8 | Int(b[at + 1]) : Int(b[at + 1]) << 8 | Int(b[at])
        }
        func u32(_ at: Int) throws -> Int {
            guard at >= 0, at + 4 <= b.count else { throw refuse("lecture hors de l'item") }
            return big ? (try u16(at) << 16 | u16(at + 2)) : (try u16(at + 2) << 16 | u16(at))
        }
        guard try u16(12) == 42 else { throw refuse("marque TIFF 42 absente") }
        var queue = [try u32(14)]
        var visited = Set<Int>()
        var found = false
        while !queue.isEmpty {
            let offset = queue.removeFirst()
            guard visited.insert(offset).inserted, visited.count <= 16 else { throw refuse("boucle ou trop d'IFD") }
            let at = 10 + offset
            guard offset >= 8 else { throw refuse("IFD avant l'en-tête") }
            let count = try u16(at)
            guard count > 0, at + 2 + 12 * count + 4 <= b.count else { throw refuse("table d'IFD tronquée") }
            for index in 0..<count {
                let entry = at + 2 + 12 * index
                let tag = try u16(entry)
                if tag == 0x4746 || tag == 0x4749 { found = true }
                if tag == 0x014A { throw refuse("SubIFDs (0x014A) : forme non comprise") }
                if [0x8769, 0x8825, 0xA005].contains(tag) {
                    guard try u16(entry + 2) == 4, try u32(entry + 4) == 1 else { throw refuse("pointeur de sous-IFD non compris") }
                    queue.append(try u32(entry + 8))
                }
            }
            let next = try u32(at + 2 + 12 * count)
            if next != 0 { queue.append(next) }
        }
        return found
    }
}

/// Écriture de la note dans un HEIC de la famille « carte de gain, XMP sans marge » (et dans les formes plus simples
/// que le même contrôle admet). Trois chemins, jamais d'ImageIO, jamais de réencodage :
/// - `inPlace` : l'item XMP garde sa longueur (marge, ou remplacement d'un chiffre) ;
/// - `relocated` : l'item XMP grandit, ses nouveaux octets sont ajoutés à la fin de `mdat`, l'entrée `iloc` pointe vers eux,
///   l'ancienne place est mise à zéro. Aucun autre item ne bouge ;
/// - `created` : l'image principale n'a pas de XMP. Un item est créé (`infe`, `cdsc`, entrée `iloc`), `meta` grandit,
///   tous les décalages `iloc` de `mdat` augmentent de la même valeur.
/// Tout est calculé en mémoire. Un refus ou un autocontrôle qui échoue ne laisse rien à écrire.
enum HEICNoteWriter {
    enum Path: String, Sendable { case unchanged, inPlace, relocated, created }

    struct Output {
        var data: [UInt8]
        var path: Path
        /// Item XMP écrit (créé pour `created`).
        var target: Int?
        /// Octets insérés, en positions d'avant écriture.
        var insertions: [(at: Int, length: Int)] = []
        /// Octets d'avant écriture qui ont le droit de changer : champs de taille, de compte, de décalage, ancienne place du XMP.
        var patched: [Range<Int>] = []
        /// Octets ajoutés à la fin du fichier.
        var appended = 0
    }

    // MARK: Admission

    /// Item XMP de l'image principale, ou nil s'il n'y en a pas. Refus si deux, ou s'il vise une image qui n'est pas
    /// une vue alternative (`altr`) de l'image principale.
    static func xmpTarget(_ container: HEICContainer) throws -> HEICContainer.Item? {
        let xmps = container.items.filter { $0.type == "mime" && $0.contentType == "application/rdf+xml" }
        var attached: [HEICContainer.Item] = []
        for xmp in xmps {
            let targets = container.references.filter { $0.type == "cdsc" && $0.from == xmp.id }.flatMap(\.to)
            if targets.contains(container.primary) { attached.append(xmp) }
        }
        guard attached.count <= 1 else { throw HEICNoteRefusal(.xmpAttachment, "\(attached.count) items XMP visent l'image principale") }
        guard let xmp = attached.first else { return nil }
        let targets = Set(container.references.filter { $0.type == "cdsc" && $0.from == xmp.id }.flatMap(\.to))
        let mates = Set(container.altr.filter { $0.contains(container.primary) }.flatMap { $0 })
        let strangers = targets.subtracting([container.primary]).subtracting(mates)
        guard strangers.isEmpty else { throw HEICNoteRefusal(.xmpShared, "l'item XMP vise aussi \(strangers.count) image(s) hors du groupe de l'image principale") }
        return xmp
    }

    static func checkExif(_ container: HEICContainer) throws {
        for item in container.items where item.type == "Exif" {
            guard let payload = container.payload(of: item.id) else { throw HEICNoteRefusal(.exifForm, "item Exif illisible") }
            if try HEICExifProbe.carriesNote(payload) { throw HEICNoteRefusal(.exifNote, "Rating ou RatingPercent dans l'Exif") }
        }
    }

    /// Note lue dans l'XMP de l'image principale : `.absent` s'il n'y a pas d'XMP pour elle.
    static func readNote(_ data: Data) throws -> ExternalRatingToken {
        let container = try HEICContainer.parse(data)
        guard let xmp = try xmpTarget(container), let range = container.mdatRange(of: xmp.id) else { return .absent }
        return try HEICNoteXMP.readToken(Array(container.bytes[range]))
    }

    // MARK: Écriture

    static func apply(_ data: Data, stars: Int?) throws -> Output {
        if let stars, !(1...5).contains(stars) { throw HEICNoteRefusal(.xmpNote, "note hors de 1 à 5") }
        let container = try HEICContainer.parse(data)
        try checkExif(container)
        let bytes = container.bytes
        guard let xmp = try xmpTarget(container) else {
            guard let stars else { return Output(data: bytes, path: .unchanged, target: nil) }
            return try create(container, stars: stars)
        }
        guard let range = container.mdatRange(of: xmp.id), let location = container.location(of: xmp.id) else {
            throw HEICNoteRefusal(.xmpForm, "l'item XMP n'est pas dans mdat")
        }
        let item = Array(bytes[range])
        let edited = try HEICNoteXMP.edit(item, rating: stars)
        if edited == item { return Output(data: bytes, path: .unchanged, target: xmp.id) }
        var out = bytes
        if edited.count == item.count {
            out.replaceSubrange(range, with: edited)
            return Output(data: out, path: .inPlace, target: xmp.id, patched: [range])
        }
        precondition(edited.count > item.count)
        for index in range { out[index] = 0 }
        let newOffset = out.count
        guard newOffset + edited.count < 1 << 32 else { throw HEICNoteRefusal(.overflow, "décalage au-delà de 4 Gio") }
        out.append(contentsOf: edited)
        HEICBytes.put(&out, location.offsetAt..<(location.offsetAt + 4), newOffset)
        HEICBytes.put(&out, location.lengthAt..<(location.lengthAt + 4), edited.count)
        let sizeField = try patchMdatSize(&out, container.mdat, grow: edited.count, shift: 0)
        return Output(
            data: out, path: .relocated, target: xmp.id,
            patched: [range, location.offsetAt..<(location.offsetAt + 4), location.lengthAt..<(location.lengthAt + 4)] + sizeField,
            appended: edited.count
        )
    }

    /// Met à jour la taille de `mdat`. Taille ouverte (0) : rien à faire. `shift` : position de `mdat` déjà déplacée.
    private static func patchMdatSize(_ out: inout [UInt8], _ mdat: HEICBox, grow: Int, shift: Int) throws -> [Range<Int>] {
        var cursor = HEICCursor(out, (mdat.start + shift)..<(mdat.start + shift + 8))
        let size32 = try cursor.take(4)
        if size32 == 0 { return [] }
        let field: Range<Int> = size32 == 1 ? (mdat.start + shift + 8)..<(mdat.start + shift + 16) : (mdat.start + shift)..<(mdat.start + shift + 4)
        let old = HEICBytes.get(out, field)
        if size32 != 1, old + grow >= 1 << 32 { throw HEICNoteRefusal(.overflow, "taille de mdat au-delà de 4 Gio") }
        HEICBytes.put(&out, field, old + grow)
        return [size32 == 1 ? (mdat.start + 8)..<(mdat.start + 16) : mdat.start..<(mdat.start + 4)]
    }

    private static func create(_ container: HEICContainer, stars: Int) throws -> Output {
        guard let iref = container.iref else { throw HEICNoteRefusal(.structure, "iref absente : rattachement impossible") }
        let bytes = container.bytes
        let newID = (container.items.map(\.id).max() ?? 0) + 1
        let infeVersion = container.items.map(\.version).max() ?? 2
        guard infeVersion == 3 || newID <= 0xFFFF else { throw HEICNoteRefusal(.overflow, "identifiant d'item au-delà de 65535") }
        let idWidth = infeVersion == 2 ? 2 : 4
        let refWidth = container.irefVersion == 0 ? 2 : 4
        guard refWidth == 4 || (newID <= 0xFFFF && container.primary <= 0xFFFF) else { throw HEICNoteRefusal(.overflow, "identifiant d'item au-delà de 65535") }
        let mime = Array("application/rdf+xml".utf8) + [0]
        var infe: [UInt8] = Array("infe".utf8) + [UInt8(infeVersion), 0, 0, 0] + HEICBytes.be(newID, width: idWidth) + [0, 0]
        infe += Array("mime".utf8) + [0] + mime
        infe = HEICBytes.be(infe.count + 4, width: 4) + infe
        var cdsc: [UInt8] = Array("cdsc".utf8) + HEICBytes.be(newID, width: refWidth) + HEICBytes.be(1, width: 2) + HEICBytes.be(container.primary, width: refWidth)
        cdsc = HEICBytes.be(cdsc.count + 4, width: 4) + cdsc
        let item = HEICNoteXMP.newItem(rating: stars)
        let entryLength = container.ilocVersion == 1 ? 16 : 14
        let growth = infe.count + cdsc.count + entryLength
        let newOffset = bytes.count + growth
        guard newOffset + item.count < 1 << 32 else { throw HEICNoteRefusal(.overflow, "décalage au-delà de 4 Gio") }
        var entry = HEICBytes.be(newID, width: 2) + (container.ilocVersion == 1 ? HEICBytes.be(0, width: 2) : [])
        entry += HEICBytes.be(0, width: 2) + HEICBytes.be(1, width: 2)
        entry += HEICBytes.be(newOffset, width: 4) + HEICBytes.be(item.count, width: 4)

        let insertions: [(at: Int, bytes: [UInt8])] = [
            (container.iinf.end, infe), (iref.end, cdsc), (container.iloc.end, entry),
        ].sorted { $0.at < $1.at }
        guard Set(insertions.map(\.at)).count == 3 else { throw HEICNoteRefusal(.structure, "boîtes iinf, iref et iloc contiguës sans ordre exploitable") }
        func mapped(_ position: Int) -> Int { position + insertions.filter { $0.at <= position }.reduce(0) { $0 + $1.bytes.count } }

        var out: [UInt8] = []
        out.reserveCapacity(bytes.count + growth + item.count)
        var cursor = 0
        for insertion in insertions {
            out += bytes[cursor..<insertion.at]
            out += insertion.bytes
            cursor = insertion.at
        }
        out += bytes[cursor...]
        out += item

        var patched: [Range<Int>] = []
        func bump(_ field: Range<Int>, by delta: Int) {
            let target = mapped(field.lowerBound)..<(mapped(field.lowerBound) + field.count)
            HEICBytes.put(&out, target, HEICBytes.get(out, target) + delta)
            patched.append(field)
        }
        bump(try HEICBoxes.sizeField(bytes, container.meta), by: growth)
        bump(try HEICBoxes.sizeField(bytes, container.iinf), by: infe.count)
        bump(try HEICBoxes.sizeField(bytes, iref), by: cdsc.count)
        bump(try HEICBoxes.sizeField(bytes, container.iloc), by: entryLength)
        let iinfCount = (container.iinf.payload.lowerBound + 4)..<(container.iinf.payload.lowerBound + 4 + (container.iinfVersion == 0 ? 2 : 4))
        if container.iinfVersion == 0, HEICBytes.get(bytes, iinfCount) >= 0xFFFF { throw HEICNoteRefusal(.overflow, "compteur iinf plein") }
        bump(iinfCount, by: 1)
        bump(container.ilocCountAt..<(container.ilocCountAt + 2), by: 1)
        for location in container.locations where location.method == 0 {
            bump(location.offsetAt..<(location.offsetAt + 4), by: growth)
        }
        let mdatField = try patchMdatSize(&out, container.mdat, grow: item.count, shift: growth)
        return Output(
            data: out, path: .created, target: newID,
            insertions: insertions.map { ($0.at, $0.bytes.count) },
            patched: patched + mdatField, appended: item.count
        )
    }

    // MARK: Vérification

    /// Autocontrôle indépendant de la voie d'écriture : budget d'octets, puis structure relue.
    /// Retourne les écarts, vide si tout est conforme. Rien ne dit que la relecture est indépendante de l'analyseur :
    /// c'est le même. Le budget d'octets, lui, ne dépend d'aucune interprétation.
    static func verify(before: Data, output: Output, stars: Int?) -> [String] {
        var failures: [String] = []
        let old = [UInt8](before)
        let new = output.data
        let inserted = output.insertions.reduce(0) { $0 + $1.length }
        if new.count != old.count + inserted + output.appended { failures.append("longueur \(new.count), attendue \(old.count + inserted + output.appended)") }

        // Budget d'octets : tout octet d'avant hors des zones prévues se retrouve à sa place, décalé des insertions.
        func mapped(_ position: Int) -> Int { position + output.insertions.filter { $0.at <= position }.reduce(0) { $0 + $1.length } }
        var allowed = IndexSet()
        for range in output.patched where !range.isEmpty { allowed.insert(integersIn: range) }
        var outside = 0
        for index in 0..<old.count where !allowed.contains(index) {
            let place = mapped(index)
            if place >= new.count || new[place] != old[index] { outside += 1 }
        }
        if outside > 0 { failures.append("\(outside) octet(s) modifiés hors des zones prévues") }
        if output.path == .relocated, let first = output.patched.first {
            if !new[first].allSatisfy({ $0 == 0 }) { failures.append("l'ancienne place du XMP n'est pas à zéro") }
        }
        if output.path == .unchanged, new != old { failures.append("fichier modifié alors qu'aucune écriture n'était due") }

        // Structure relue.
        guard let a = try? HEICContainer.parse(before), let b = try? HEICContainer.parse(Data(new)) else {
            return failures + ["le fichier écrit ne se relit pas comme un HEIC admis"]
        }
        if a.major != b.major || a.compatible != b.compatible { failures.append("marques ftyp modifiées") }
        if a.primary != b.primary { failures.append("image principale changée") }
        if a.top.map(\.type) != b.top.map(\.type) { failures.append("boîtes de premier niveau changées") }
        for (left, right) in zip(a.children, b.children) {
            if left.type != right.type { failures.append("ordre des boîtes de meta changé"); break }
            if !["iinf", "iref", "iloc"].contains(left.type), Array(old[left.start..<left.end]) != Array(new[right.start..<right.end]) {
                failures.append("boîte \(left.type) modifiée")
            }
        }
        let extra = output.path == .created ? 1 : 0
        if b.items.count != a.items.count + extra { failures.append("nombre d'items \(b.items.count), attendu \(a.items.count + extra)") }
        for item in a.items {
            guard let other = b.item(item.id), other.type == item.type, other.contentType == item.contentType,
                  Array(old[item.box.start..<item.box.end]) == Array(new[other.box.start..<other.box.end]) else {
                failures.append("item \(item.id) : déclaration modifiée"); continue
            }
            guard let before = a.location(of: item.id), let after = b.location(of: item.id), before.method == after.method else {
                failures.append("item \(item.id) : emplacement modifié"); continue
            }
            if item.id == output.target { continue }
            let same = a.payload(of: item.id).map(Array.init) == b.payload(of: item.id).map(Array.init)
            if !same || before.length != after.length { failures.append("item \(item.id) : octets modifiés") }
            if before.method == 1 && before.offset != after.offset { failures.append("item \(item.id) : décalage idat modifié") }
        }
        for reference in a.references where !b.references.contains(where: { $0.type == reference.type && $0.from == reference.from && $0.to == reference.to }) {
            failures.append("référence \(reference.type) \(reference.from) perdue")
        }
        if b.references.count != a.references.count + extra { failures.append("nombre de références changé") }
        if a.altr != b.altr { failures.append("groupes altr changés") }
        if a.propertyTypes != b.propertyTypes { failures.append("propriétés changées") }

        // Note écrite, et XMP hors note identique.
        let expected: ExternalRatingToken = stars.map { .stars($0) } ?? .absent
        do {
            let found = try xmpTarget(b)?.id
            guard let target = output.target ?? found, let range = b.mdatRange(of: target) else {
                if expected != .absent { failures.append("aucun XMP pour l'image principale après écriture") }
                return failures
            }
            let written = Array(b.bytes[range])
            let token = try HEICNoteXMP.readToken(written)
            if token != expected { failures.append("note relue \(token.code), attendue \(expected.code)") }
            if output.path != .created, let beforeRange = a.mdatRange(of: target) {
                if try HEICNoteXMP.semantic(Array(a.bytes[beforeRange])) != HEICNoteXMP.semantic(written) { failures.append("propriétés XMP hors note modifiées") }
            }
        } catch let refusal as HEICNoteRefusal {
            failures.append("relecture du XMP : \(refusal.detail)")
        } catch {
            failures.append("relecture du XMP : \(error)")
        }
        return failures
    }
}
