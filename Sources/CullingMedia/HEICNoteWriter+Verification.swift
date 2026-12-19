import CryptoKit
import CullingCore
import Foundation

extension HEICNoteWriter {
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
        if output.path == .relocated, output.cleared.isEmpty { failures.append("l'ancienne place du XMP n'est pas à zéro") }
        for cleared in output.cleared where cleared.upperBound > new.count || !new[cleared].allSatisfy({ $0 == 0 }) {
            failures.append("l'ancienne place du XMP n'est pas à zéro")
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
            let beforePayload = a.payload(of: item.id).map(Array.init)
            let afterPayload = b.payload(of: item.id).map(Array.init)
            if item.type == "Exif" {
                if scope(of: item.id, in: a) == .primary {
                    let same = beforePayload.map { left in afterPayload.map { HEICExifNote.equivalent(left, $0) } ?? false } ?? false
                    if !same || before.length != after.length { failures.append("item \(item.id) : octets modifiés") }
                } else if beforePayload != afterPayload || before.length != after.length {
                    failures.append("item \(item.id) : octets modifiés")
                }
                continue
            }
            if item.type == "mime", item.contentType == "application/rdf+xml" {
                let same = scope(of: item.id, in: a) == .primary
                    ? (beforePayload == afterPayload || Self.sameSemantics(beforePayload, afterPayload))
                    : beforePayload == afterPayload
                if !same { failures.append("item \(item.id) : octets modifiés") }
                continue
            }
            let same = beforePayload == afterPayload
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
        for item in b.items where item.type == "Exif" && scope(of: item.id, in: a) == .primary {
            guard let payload = b.payload(of: item.id) else { failures.append("item Exif \(item.id) illisible"); continue }
            do {
                for token in try HEICExifNote.tokens(Array(payload)) {
                    if let stars {
                        if token != .stars(stars) { failures.append("note Exif \(token.code), attendue \(stars)") }
                    } else if token != .zero {
                        failures.append("note Exif \(token.code), attendue zéro")
                    }
                }
            } catch {
                failures.append("relecture Exif : \(error)")
            }
        }
        return failures
    }

    private static func sameSemantics(_ left: [UInt8]?, _ right: [UInt8]?) -> Bool {
        guard let left, let right, let one = try? HEICNoteXMP.semantic(left), let two = try? HEICNoteXMP.semantic(right) else { return false }
        return one == two
    }
}
