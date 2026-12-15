import CullingCore
import Foundation

/// Codec JPEG de la note : segments, paquet XMP standard, reconstruction (slice 069).
/// Aucun accès disque : reçoit des octets, rend des octets ou un refus.
enum JPEGNoteCodec {
    static func preparer(_ data: Data, valeur: ValeurEcrite) throws -> Data {
        guard data.starts(with: Data([0xFF, 0xD8])) else { throw EcritureFailure.unreadable }
        let segments = try segmentsJPEG(data)
        if segments.filter(\.estXMP).count > 1 || segments.contains(where: \.xmpEtendu) {
            throw EcritureFailure.structure
        }
        if segments.contains(where: { $0.exifContientUneNote }) { throw EcritureFailure.structure }
        if varianteJPEGNonVerifiee(segments) { throw EcritureFailure.structure }
        guard let paquet = try paquetEditable(segments) else { throw EcritureFailure.unreadable }
        if paquet.bloque { throw EcritureFailure.structure }
        let token = ExternalRatingRules.token(xmp: paquet.xmp, microsoft: paquet.microsoft, acdsee: paquet.acdsee)
        switch token {
        case .contradictory, .invalid, .unreadable, .unsupported:
            throw EcritureFailure.structure
        case .absent, .stars, .zero, .rejected:
            break
        }
        let modifie = try paquet.enAppliquant(valeur)
        let charge = Data("http://ns.adobe.com/xap/1.0/\0".utf8).count + Data(modifie.utf8).count + 2
        if !modifie.isEmpty, charge > Int(UInt16.max) { throw EcritureFailure.preservation }
        return reconstruire(segments, paquet: modifie)
    }
}

struct SegmentJPEG {
    var brut: Data
    var estXMP: Bool
    var xmpEtendu: Bool
    var exifContientUneNote: Bool
    var paquet: String?
}

func segmentsJPEG(_ data: Data) throws -> [SegmentJPEG] {
    var segments: [SegmentJPEG] = []
    var index = 0
    func byte() throws -> UInt8 {
        guard index < data.count else { throw EcritureFailure.unreadable }
        let valeur = data[index]
        index += 1
        return valeur
    }
    guard try byte() == 0xFF, try byte() == 0xD8 else { throw EcritureFailure.unreadable }
    segments.append(SegmentJPEG(brut: Data([0xFF, 0xD8]), estXMP: false, xmpEtendu: false, exifContientUneNote: false, paquet: nil))
    while index < data.count {
        guard try byte() == 0xFF else { throw EcritureFailure.unreadable }
        var marqueur = try byte()
        while marqueur == 0xFF { marqueur = try byte() }
        if marqueur == 0xD9 {
            segments.append(SegmentJPEG(brut: Data([0xFF, 0xD9]), estXMP: false, xmpEtendu: false, exifContientUneNote: false, paquet: nil))
            guard index == data.count else { throw EcritureFailure.unreadable }
            return segments
        }
        if marqueur == 0x01 || (0xD0 ... 0xD7).contains(marqueur) {
            segments.append(SegmentJPEG(brut: Data([0xFF, marqueur]), estXMP: false, xmpEtendu: false, exifContientUneNote: false, paquet: nil))
            continue
        }
        let longueur = Int(try byte()) << 8 | Int(try byte())
        guard longueur >= 2, index + longueur - 2 <= data.count else { throw EcritureFailure.unreadable }
        let debut = index - 4
        let charge = data.subdata(in: index ..< index + longueur - 2)
        index += longueur - 2
        if marqueur == 0xDA {
            index = finDuScan(data, depuis: index)
            segments.append(SegmentJPEG(
                brut: data.subdata(in: debut ..< index), estXMP: false, xmpEtendu: false,
                exifContientUneNote: false, paquet: nil
            ))
            continue
        }
        let brut = data.subdata(in: debut ..< index)
        let xmp = charge.starts(with: Data("http://ns.adobe.com/xap/1.0/\0".utf8))
        let etendu = charge.starts(with: Data("http://ns.adobe.com/xmp/extension/\0".utf8))
        let exif = charge.starts(with: Data("Exif\0\0".utf8)) && exifContientNote(charge)
        let paquet = xmp ? String(data: charge.dropFirst(Data("http://ns.adobe.com/xap/1.0/\0".utf8).count), encoding: .utf8) : nil
        if xmp, paquet == nil { throw EcritureFailure.unreadable }
        segments.append(SegmentJPEG(brut: brut, estXMP: xmp, xmpEtendu: etendu, exifContientUneNote: exif, paquet: paquet))
    }
    throw EcritureFailure.unreadable
}

/// Slice 073 : fin des données compressées d'un scan, cherchée dans le tampon brut (`memchr`).
/// Même règle qu'avant : `FF 00` et `FF D0`–`FF D7` restent dans le scan ; tout autre `FF` le termine.
private func finDuScan(_ data: Data, depuis debut: Int) -> Int {
    data.withUnsafeBytes { brut -> Int in
        guard let base = brut.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return debut }
        let fin = brut.count
        var index = debut
        while index < fin {
            guard let trouve = memchr(base + index, 0xFF, fin - index) else { return fin }
            index = base.distance(to: trouve.assumingMemoryBound(to: UInt8.self))
            let suivant = index + 1 < fin ? base[index + 1] : 0
            if suivant == 0x00 || (0xD0 ... 0xD7).contains(suivant) {
                index += 2
                continue
            }
            return index
        }
        return fin
    }
}

private func exifContientNote(_ charge: Data) -> Bool {
    let entete = Data("Exif\0\0".utf8)
    guard charge.starts(with: entete), charge.count >= entete.count + 8 else { return false }
    let tiff = charge.dropFirst(entete.count)
    let ordre = tiff.prefix(2)
    let petit = ordre.elementsEqual(Data("II".utf8))
    guard petit || ordre.elementsEqual(Data("MM".utf8)) else { return true }
    func u16(_ position: Int) -> UInt16? {
        guard position >= 0, position + 2 <= tiff.count else { return nil }
        let a = UInt16(tiff[tiff.index(tiff.startIndex, offsetBy: position)])
        let b = UInt16(tiff[tiff.index(tiff.startIndex, offsetBy: position + 1)])
        return petit ? a | (b << 8) : (a << 8) | b
    }
    func u32(_ position: Int) -> UInt32? {
        guard let premier = u16(position), let second = u16(position + 2) else { return nil }
        if petit { return UInt32(premier) | (UInt32(second) << 16) }
        return (UInt32(premier) << 16) | UInt32(second)
    }
    guard u16(2) == 42, let debut = u32(4) else { return true }
    var vus = Set<Int>()
    var file = [Int(debut)]
    while let position = file.popLast() {
        guard vus.insert(position).inserted, let compte = u16(position) else { return true }
        if vus.count > 8 { return true }
        for entree in 0 ..< Int(compte) {
            let place = position + 2 + entree * 12
            guard let balise = u16(place), let type = u16(place + 2), let nombre = u32(place + 4) else { return true }
            if balise == 0x4746 || balise == 0x4749 { return true }
            if balise == 0x8769, type == 4, nombre == 1, let sous = u32(place + 8) {
                file.append(Int(sous))
            }
        }
        let suivant = position + 2 + Int(compte) * 12
        if let prochain = u32(suivant), prochain != 0 { file.append(Int(prochain)) }
    }
    return false
}

struct PaquetEditable {
    var texte: String?
    var xmp: String?
    var microsoft: String?
    var acdsee: String?
    var bloque: Bool
    var indexSegment: Int?

    func enAppliquant(_ valeur: ValeurEcrite) throws -> String {
        let texte = self.texte
        if valeur.etoiles == nil, xmp == nil, microsoft == nil, acdsee == nil {
            return texte ?? ""
        }
        if var courant = texte {
            courant = retirerChampsDeNote(courant)
            if let etoiles = valeur.etoiles {
                courant = try insererNote(etoiles, microsoft: microsoft != nil, acdsee: acdsee != nil, dans: courant)
            }
            return courant
        }
        guard let etoiles = valeur.etoiles else { return "" }
        return paquetNote(etoiles)
    }
}

private func paquetEditable(_ segments: [SegmentJPEG]) throws -> PaquetEditable? {
    let index = segments.firstIndex(where: \.estXMP)
    guard let index else {
        return PaquetEditable(texte: nil, xmp: nil, microsoft: nil, acdsee: nil, bloque: false, indexSegment: nil)
    }
    guard let texte = segments[index].paquet else { return nil }
    let champs = try champsDeNote(texte)
    func discordant(_ role: ChampNote.Role) -> Bool {
        Set(champs.filter { $0.role == role }.map(\.valeur)).count > 1
    }
    if champs.contains(where: { $0.role == .bloque }) || discordant(.xmp) || discordant(.microsoft) || discordant(.acdsee) {
        return PaquetEditable(texte: texte, xmp: nil, microsoft: nil, acdsee: nil, bloque: true, indexSegment: index)
    }
    return PaquetEditable(
        texte: texte,
        xmp: champs.first { $0.role == .xmp }?.valeur,
        microsoft: champs.first { $0.role == .microsoft }?.valeur,
        acdsee: champs.first { $0.role == .acdsee }?.valeur,
        bloque: false,
        indexSegment: index
    )
}

/// Un index MPF porte des positions absolues. Allonger le paquet XMP les casserait.
/// Un JPEG progressif n'a pas cet index : ses scans sont recopiés et comparés.
private func varianteJPEGNonVerifiee(_ segments: [SegmentJPEG]) -> Bool {
    let mpf = Data("MPF\0".utf8)
    return segments.contains { segment in
        segment.brut.count > 4 + mpf.count && segment.brut[1] == 0xE2
            && segment.brut.dropFirst(4).starts(with: mpf)
    }
}

/// Remplace le paquet XMP standard d'un JPEG sans regarder la note. Les mots-clés s'en servent.
enum JPEGStandardPacket {
    static func replace(_ data: Data, edit: (String?) throws -> String) throws -> Data {
        guard data.starts(with: Data([0xFF, 0xD8])) else { throw EcritureFailure.unreadable }
        let segments = try segmentsJPEG(data)
        if segments.filter(\.estXMP).count > 1 || segments.contains(where: \.xmpEtendu) {
            throw EcritureFailure.structure
        }
        if varianteJPEGNonVerifiee(segments) { throw EcritureFailure.structure }
        let actuel = segments.first(where: \.estXMP)?.paquet
        let modifie = try edit(actuel)
        if modifie == (actuel ?? "") { return data }
        let charge = Data("http://ns.adobe.com/xap/1.0/\0".utf8).count + Data(modifie.utf8).count + 2
        if !modifie.isEmpty, charge > Int(UInt16.max) { throw EcritureFailure.preservation }
        return reconstruire(segments, paquet: modifie)
    }
}

private func reconstruire(_ segments: [SegmentJPEG], paquet: String) -> Data {
    var resultat = Data()
    let dejaPresent = segments.contains(where: \.estXMP)
    var insere = false
    for segment in segments {
        if segment.estXMP {
            if !insere, !paquet.isEmpty {
                resultat.append(segmentXMP(paquet))
                insere = true
            }
            continue
        }
        resultat.append(segment.brut)
        if !dejaPresent, !insere, segment.brut == Data([0xFF, 0xD8]), !paquet.isEmpty {
            resultat.append(segmentXMP(paquet))
            insere = true
        }
    }
    return resultat
}

private func segmentXMP(_ paquet: String) -> Data {
    let charge = Data("http://ns.adobe.com/xap/1.0/\0".utf8) + Data(paquet.utf8)
    var segment = Data([0xFF, 0xE1])
    let longueur = UInt16(charge.count + 2)
    segment.append(UInt8(longueur >> 8))
    segment.append(UInt8(longueur & 0xFF))
    segment.append(charge)
    return segment
}
