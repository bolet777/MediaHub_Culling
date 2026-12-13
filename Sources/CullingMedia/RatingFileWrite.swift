import CullingCore
import CryptoKit
import Foundation
import ImageIO

/// Écriture de la note dans un JPEG, un HEIC, un PNG ou un TIFF classique pris en charge.
/// Rien n'est réencodé. DNG, GIF, WebP et RAW ne sont pas écrits.
public enum RatingFileWrite {
    /// Extensions dont l'écriture est proposée. Le format réel est décidé sur les octets au moment de l'écriture.
    public static func extensionEcrivable(_ extensionNom: String) -> Bool {
        ["jpg", "jpeg", "heic", "heif", "png", "tif", "tiff"].contains(extensionNom.lowercased())
    }

    public static func observer(_ url: URL) -> EmpreinteFichier? {
        guard let attributs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let taille = attributs[.size] as? NSNumber,
              let date = attributs[.modificationDate] as? Date,
              let data = try? Data(contentsOf: url)
        else { return nil }
        let note = MetadataReader().readImage(at: url, fileExtension: url.pathExtension).rating ?? .unreadable
        return EmpreinteFichier(
            octets: taille.intValue, modifiee: date.timeIntervalSince1970,
            somme: Data(SHA256.hash(data: data)), note: note
        )
    }

    /// Note lue dans des octets déjà en mémoire, avec le lecteur de l'application.
    static func noteDesOctets(_ data: Data) -> ExternalRatingToken {
        MetadataReader().readImageData(data)
    }

    /// Seconde lecture livrée : le même lecteur ImageIO que l'application. ExifTool n'est pas appelé.
    public static func relectureApplication(_ url: URL) -> ExternalRatingToken {
        MetadataReader().readImage(at: url, fileExtension: url.pathExtension).rating ?? .unreadable
    }

    /// Écrit `valeur` si le fichier est encore `empreinte` et si le JPEG peut garder son contenu compressé.
    /// `relecture` est la seconde lecture de la note. Dans l'application, c'est `relectureApplication`.
    /// `dossier` reçoit la sauvegarde, hors du dossier de la photo.
    /// Le remplacement pose un fichier temporaire dans le même dossier, puis le retire.
    /// `journal` est appelé après la sauvegarde et avant le remplacement.
    /// `noterTemporaire` reçoit l'URL exacte du temporaire, avant sa création.
    public static func ecrire(
        au url: URL,
        valeur: ValeurEcrite,
        sauvegardeDans dossier: URL,
        empreinte: EmpreinteFichier,
        relecture: (URL) -> ExternalRatingToken,
        journal: ((URL, Data) throws -> Void)? = nil,
        noterTemporaire: ((URL) throws -> Void)? = nil,
        injection: InjectionEcriture = .aucune
    ) -> BilanEcriture {
        let extensionNom = url.pathExtension
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            let classe = EcritureDiagnostic.classify(error)
            return bilan(etat: .echec(classe.reason), format: nil, constats: .nonVerifies, diagnostic: classe.detail)
        }
        let detecte = formatDe(extensionNom, data: data)
        guard let format = detecte, format.ecritLaNote else {
            return bilan(etat: .echec(.formatRefused), format: detecte, constats: .nonVerifies)
        }
        guard empreinteCorrespond(empreinte, url: url, data: data) else {
            return bilan(etat: .echec(.externalChange), format: format, constats: .nonVerifies)
        }
        guard sauvegardeHorsPhoto(dossier, photo: url) else {
            return bilan(etat: .echec(.access), format: format, constats: .nonVerifies)
        }
        let nouveau: Data
        do {
            nouveau = try preparer(data, valeur: valeur, format: format)
        } catch let refus as HEICNoteRefusal {
            return bilan(etat: .echec(refus.echec), format: format, constats: .nonVerifies, diagnostic: refus.code.localizationKey)
        } catch let erreur as EcritureFailure {
            return bilan(etat: .echec(erreur), format: format, constats: .nonVerifies)
        } catch {
            return bilan(etat: .echec(.unreadable), format: format, constats: .nonVerifies)
        }

        let sauvegardeURL = dossier.appendingPathComponent("\(UUID().uuidString).octets")
        do {
            try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
            try data.write(to: sauvegardeURL, options: .atomic)
        } catch {
            return bilan(etat: .echec(.access), format: format, constats: .nonVerifies)
        }
        let sauvegarde = SauvegardeEcriture(emplacement: sauvegardeURL, restaurable: false)
        if let journal {
            do {
                try journal(sauvegardeURL, nouveau)
            } catch {
                try? FileManager.default.removeItem(at: sauvegardeURL)
                return bilan(etat: .echec(.access), format: format, constats: .nonVerifies)
            }
        }
        if injection == .avantRemplacement {
            return bilan(etat: .echec(.interrupted), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
        }
        if case let .pendantPreparation(intrus) = injection {
            try? intrus.write(to: url, options: .atomic)
        }
        switch lireOctets(url) {
        case .illisible:
            return bilan(etat: .echec(.unreadable), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
        case let .octets(relu):
            guard relu == data else {
                return bilan(etat: .echec(.externalChange), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
            }
        }

        let remplace = remplacer(url, par: nouveau, noter: noterTemporaire)
        guard remplace == nil else {
            return bilan(
                etat: .echec(remplace?.reason ?? .unreadable), format: format, constats: .nonVerifies,
                sauvegarde: sauvegarde, diagnostic: remplace?.detail
            )
        }
        if injection == .apresRemplacement {
            let refus = restaurerAutomatique(url, depuis: sauvegardeURL, attendus: nouveau)
            return bilan(
                etat: .echec(refus ?? .interrupted), format: format, constats: .nonVerifies, sauvegarde: sauvegarde
            )
        }
        if case let .remplacementExterne(intrus) = injection {
            _ = remplacer(url, par: intrus)
        }
        if injection == .lectureImpossible {
            try? FileManager.default.removeItem(at: url)
        }

        guard case let .octets(ecrit) = lireOctets(url) else {
            return bilan(etat: .echec(.unreadable), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
        }
        guard ecrit == nouveau else {
            return bilan(etat: .echec(.externalChange), format: format, constats: .nonVerifies, sauvegarde: sauvegarde)
        }
        if case let .pendantRelecture(intrus) = injection {
            try? intrus.write(to: url, options: .atomic)
        }
        let constats = constater(avant: data, apres: ecrit, attendu: valeur, relecture: relecture(url))
        switch lireOctets(url) {
        case .illisible:
            return bilan(etat: .echec(.unreadable), format: format, constats: constats, sauvegarde: sauvegarde)
        case let .octets(confirmation):
            guard confirmation == ecrit else {
                return bilan(etat: .echec(.externalChange), format: format, constats: constats, sauvegarde: sauvegarde)
            }
            if constats.autorisentVerification {
                var conservee = sauvegarde
                conservee.restaurable = true
                return bilan(
                    etat: EtatEcriture(kind: .verified, failureReason: nil),
                    format: format, constats: constats, sauvegarde: conservee
                )
            }
            let refus = restaurerAutomatique(url, depuis: sauvegardeURL, attendus: ecrit)
            return bilan(
                etat: .echec(refus ?? .preservation), format: format, constats: constats, sauvegarde: sauvegarde
            )
        }
    }

    /// Rejoue la note et la préservation entre la sauvegarde et les octets actuels.
    /// `noteLue` vient du fichier. Elle n'est pas construite à partir de la demande.
    public static func verifierReprise(sauvegarde: Data, actuel: Data, attendu: ValeurEcrite) -> VerificationReprise {
        let lu = MetadataReader().readImageData(actuel)
        return VerificationReprise(
            constats: constater(avant: sauvegarde, apres: actuel, attendu: attendu, relecture: lu),
            noteLue: lu
        )
    }

    /// Remet les octets sauvegardés si le fichier est encore celui qui a été écrit.
    /// `noterTemporaire` reçoit l'URL exacte du temporaire, avant sa création.
    public static func restaurer(
        au url: URL, sauvegarde: SauvegardeEcriture, octetsAttendus: Data,
        noterTemporaire: ((URL) throws -> Void)? = nil
    ) -> EtatEcriture {
        guard sauvegarde.restaurable,
              let backup = try? Data(contentsOf: sauvegarde.emplacement),
              let actuel = try? Data(contentsOf: url),
              actuel == octetsAttendus
        else { return .echec(.externalChange) }
        guard remettre(url, depuis: sauvegarde.emplacement, noter: noterTemporaire) == nil else { return .echec(.access) }
        guard (try? Data(contentsOf: url)) == backup else { return .echec(.access) }
        return EtatEcriture(kind: .local, failureReason: nil)
    }

    private static func preparer(_ data: Data, valeur: ValeurEcrite, format: FormatEcriture) throws -> Data {
        switch format {
        case .heic: return try preparerHEIC(data, valeur: valeur)
        case .png: return try PNGNoteWriter.apply(data, stars: valeur.etoiles)
        case .tiff: return try TIFFNoteWriter.apply(data, stars: valeur.etoiles)
        case .jpeg: break
        }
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

/// HEIC : calcul en mémoire, puis autocontrôle octet par octet. Rien n'est écrit si l'un ou l'autre refuse.
/// Une structure non comprise, ou une note Exif qui n'est pas une valeur entière déjà en place, reste un refus de structure.
private func preparerHEIC(_ data: Data, valeur: ValeurEcrite) throws -> Data {
    do {
        let sortie = try HEICNoteWriter.apply(data, stars: valeur.etoiles)
        guard HEICNoteWriter.verify(before: data, output: sortie, stars: valeur.etoiles).isEmpty else {
            throw EcritureFailure.preservation
        }
        return Data(sortie.data)
    } catch let refus as HEICNoteRefusal {
        throw refus
    }
}

public struct ValeurEcrite: Equatable, Sendable {
    /// `nil` : « Sans note ». Jamais 0 ni −1.
    public var etoiles: Int?

    public init?(etoiles: Int?) {
        if let etoiles, !(1 ... 5).contains(etoiles) { return nil }
        self.etoiles = etoiles
    }
}

public struct EtatEcriture: Equatable, Sendable {
    public var kind: Kind
    public var failureReason: EcritureFailure?
    public var diagnostic: String?

    public enum Kind: String, Equatable, Sendable {
        case local, pending, verified, failed
    }

    public init(kind: Kind, failureReason: EcritureFailure?, diagnostic: String? = nil) {
        self.kind = kind
        self.failureReason = kind == .failed ? failureReason : nil
        self.diagnostic = kind == .failed ? diagnostic : nil
    }

    static func echec(_ raison: EcritureFailure) -> EtatEcriture {
        EtatEcriture(kind: .failed, failureReason: raison)
    }
}

public enum EcritureFailure: String, Equatable, Sendable, Error {
    case formatRefused, externalChange, preservation, unreadable, interrupted, access
    case structure, missing, readOnly, locked
}

public enum EcritureDiagnostic {
    public static func classify(_ error: Error) -> (reason: EcritureFailure, detail: String) {
        let ns = error as NSError
        let detail = "\(ns.domain) \(ns.code) — \(ns.localizedDescription)"
        if ns.domain != NSPOSIXErrorDomain, let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
            let inner = classify(underlying)
            if inner.reason != .unreadable { return (inner.reason, detail) }
        }
        if ns.domain == NSPOSIXErrorDomain {
            switch ns.code {
            case Int(POSIXError.EACCES.rawValue), Int(POSIXError.EPERM.rawValue): return (.locked, detail)
            case Int(POSIXError.EROFS.rawValue): return (.readOnly, detail)
            case Int(POSIXError.ENOENT.rawValue): return (.missing, detail)
            default: return (.unreadable, detail)
            }
        }
        if ns.domain == NSCocoaErrorDomain {
            switch ns.code {
            case NSFileWriteNoPermissionError, NSFileReadNoPermissionError: return (.locked, detail)
            case NSFileWriteVolumeReadOnlyError: return (.readOnly, detail)
            case NSFileNoSuchFileError, NSFileReadNoSuchFileError: return (.missing, detail)
            default: return (.unreadable, detail)
            }
        }
        return (.unreadable, detail)
    }
}

public struct EmpreinteFichier: Equatable, Sendable {
    public var octets: Int
    public var modifiee: TimeInterval
    public var somme: Data
    public var note: ExternalRatingToken
}

public enum FormatEcriture: String, Equatable, Sendable {
    case jpeg, png, heic, tiff

    var ecritLaNote: Bool { true }
}

public struct PreuveFormat: Equatable, Sendable {
    public var format: FormatEcriture
    public var acceptee: Bool
}

public struct ConstatPreservation: Equatable, Sendable {
    public var note: Constat
    public var pixels: Constat
    public var contenuCompresse: Constat
    public var imagesAuxiliaires: Constat
    public var metadonneesEtrangeres: Constat

    public enum Constat: String, Equatable, Sendable {
        case identique, modifie, nonVerifie
    }

    static let nonVerifies = ConstatPreservation(
        note: .nonVerifie, pixels: .nonVerifie, contenuCompresse: .nonVerifie,
        imagesAuxiliaires: .nonVerifie, metadonneesEtrangeres: .nonVerifie
    )

    var autorisentVerification: Bool {
        note == .identique && pixels == .identique && contenuCompresse == .identique
            && imagesAuxiliaires == .identique && metadonneesEtrangeres == .identique
    }
}

public struct SauvegardeEcriture: Equatable, Sendable {
    public var emplacement: URL
    public var restaurable: Bool
}

public struct BilanEcriture: Equatable, Sendable {
    public var etat: EtatEcriture
    public var preuve: PreuveFormat?
    public var constats: ConstatPreservation
    public var sauvegarde: SauvegardeEcriture?
    /// Détail technique quand la cause précise n'est pas établie, ou le message du système.
    public var diagnostic: String?
}

public enum InjectionEcriture: Equatable, Sendable {
    case aucune
    case avantRemplacement
    case apresRemplacement
    /// Le fichier change après le remplacement. La sauvegarde n'est pas réécrite par-dessus.
    case remplacementExterne(Data)
    /// Le fichier change après la préparation et la sauvegarde, avant le remplacement.
    case pendantPreparation(Data)
    /// Le fichier change après la relecture des octets préparés, avant la conclusion.
    case pendantRelecture(Data)
    /// Le fichier disparaît avant la relecture. Aucune sauvegarde n'est réécrite.
    case lectureImpossible
}

public struct VerificationReprise: Equatable, Sendable {
    public var constats: ConstatPreservation
    public var noteLue: ExternalRatingToken
}

private func bilan(
    etat: EtatEcriture, format: FormatEcriture?, constats: ConstatPreservation,
    sauvegarde: SauvegardeEcriture? = nil, diagnostic: String? = nil
) -> BilanEcriture {
    let preuve = format.map { PreuveFormat(format: $0, acceptee: etat.kind == .verified && constats.autorisentVerification) }
    return BilanEcriture(etat: etat, preuve: preuve, constats: constats, sauvegarde: sauvegarde, diagnostic: diagnostic)
}

private func formatDe(_ extensionNom: String, data: Data) -> FormatEcriture? {
    let ext = extensionNom.lowercased()
    let ferme = [
        "dng", "gif", "webp", "cr2", "cr3", "nef", "nrw", "arw", "raf", "orf", "rw2",
        "pef", "srw", "x3f", "3fr", "fff", "mef", "raw",
    ]
    if ferme.contains(ext) { return nil }
    if HEICNotePreservation.estHEIC(data), !["png", "tif", "tiff"].contains(ext) { return .heic }
    switch ext {
    case "png": return .png
    case "tif", "tiff": return .tiff
    case "heic", "heif": return .heic
    case "jpg", "jpeg": return .jpeg
    default:
        if HEICNotePreservation.estHEIC(data) { return .heic }
        if data.starts(with: Data([0xFF, 0xD8])) { return .jpeg }
        if data.starts(with: Data([0x89, 0x50, 0x4E, 0x47])) { return .png }
        if data.prefix(2) == Data("II".utf8) || data.prefix(2) == Data("MM".utf8) { return .tiff }
        return nil
    }
}

private func empreinteCorrespond(_ empreinte: EmpreinteFichier, url: URL, data: Data) -> Bool {
    guard let actuel = RatingFileWrite.observer(url) else { return false }
    return actuel.octets == empreinte.octets
        && abs(actuel.modifiee - empreinte.modifiee) < 0.001
        && actuel.somme == empreinte.somme
        && actuel.note == empreinte.note
        && actuel.octets == data.count
}

private func sauvegardeHorsPhoto(_ dossier: URL, photo: URL) -> Bool {
    let photoDir = photo.deletingLastPathComponent().standardizedFileURL.path
    let backup = dossier.standardizedFileURL.path
    return backup != photoDir && !backup.hasPrefix(photoDir + "/")
}

private struct RemplacementEchec {
    var reason: EcritureFailure
    var detail: String
}

private func remplacer(_ url: URL, par data: Data, noter: ((URL) throws -> Void)? = nil) -> RemplacementEchec? {
    let temporaire = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).culling-tmp")
    do {
        if let noter { try noter(temporaire) }
        try data.write(to: temporaire, options: .atomic)
        _ = try FileManager.default.replaceItemAt(url, withItemAt: temporaire)
        return nil
    } catch {
        if FileManager.default.fileExists(atPath: temporaire.path) {
            try? FileManager.default.removeItem(at: temporaire)
        }
        let classe = EcritureDiagnostic.classify(error)
        return RemplacementEchec(reason: classe.reason, detail: classe.detail)
    }
}

/// Restaure seulement si une lecture fraîche retrouve exactement `attendus`.
/// Une lecture impossible ne réécrit rien.
private func restaurerAutomatique(_ url: URL, depuis sauvegarde: URL, attendus: Data) -> EcritureFailure? {
    guard let backup = try? Data(contentsOf: sauvegarde) else { return .access }
    guard let actuel = try? Data(contentsOf: url) else { return .unreadable }
    guard actuel == attendus else { return .externalChange }
    guard remplacer(url, par: backup) == nil else { return .access }
    guard (try? Data(contentsOf: url)) == backup else { return .access }
    return nil
}

private enum LectureOctets {
    case octets(Data)
    case illisible
}

private func lireOctets(_ url: URL) -> LectureOctets {
    guard let data = try? Data(contentsOf: url) else { return .illisible }
    return .octets(data)
}

@discardableResult
private func remettre(_ url: URL, depuis sauvegarde: URL, noter: ((URL) throws -> Void)? = nil) -> EcritureFailure? {
    guard let data = try? Data(contentsOf: sauvegarde) else { return .access }
    return remplacer(url, par: data, noter: noter)?.reason
}

private struct SegmentJPEG {
    var brut: Data
    var estXMP: Bool
    var xmpEtendu: Bool
    var exifContientUneNote: Bool
    var paquet: String?
}

private func segmentsJPEG(_ data: Data) throws -> [SegmentJPEG] {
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
            let debutScan = index
            while index < data.count {
                if data[index] == 0xFF {
                    let suivant = index + 1 < data.count ? data[index + 1] : 0
                    if suivant == 0x00 || (0xD0 ... 0xD7).contains(suivant) {
                        index += 2
                        continue
                    }
                    break
                }
                index += 1
            }
            segments.append(SegmentJPEG(
                brut: data.subdata(in: debut ..< index), estXMP: false, xmpEtendu: false,
                exifContientUneNote: false, paquet: nil
            ))
            _ = debutScan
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

struct ChampNote {
    enum Role { case xmp, microsoft, acdsee, bloque }
    var role: Role
    var valeur: String
}

func champsDeNote(_ texte: String) throws -> [ChampNote] {
    try analyser(texte).champs
}

/// Le rôle vient de l'URI en portée, pas du nom du préfixe.
private func role(nom: String, uri: String?) -> ChampNote.Role? {
    if nom.caseInsensitiveCompare("RatingPercent") == .orderedSame { return .bloque }
    guard nom.caseInsensitiveCompare("rating") == .orderedSame else { return nil }
    guard let uri else { return .bloque }
    if estEspaceNoteXMP(uri) { return .xmp }
    if estEspaceMicrosoft(uri) { return .microsoft }
    if estEspaceACDSee(uri) { return .acdsee }
    return .bloque
}

func retirerChampsDeNote(_ texte: String) -> String {
    var resultat = texte
    let motifs = [
        "<([A-Za-z0-9]+):(RatingPercent|Rating|rating)([^>]*)>([^<]*)</\\1:\\2>",
        "<([A-Za-z0-9]+):(RatingPercent|Rating|rating)([^>]*)/>",
        "\\s([A-Za-z0-9]+):(RatingPercent|Rating|rating)=([\"'])[^\"']*\\3",
    ]
    for motif in motifs {
        guard let expression = try? NSRegularExpression(pattern: motif) else { continue }
        let ns = resultat as NSString
        resultat = expression.stringByReplacingMatches(
            in: resultat, range: NSRange(location: 0, length: ns.length), withTemplate: ""
        )
    }
    return resultat
}

private let espaceNoteXMP = "http://ns.adobe.com/xap/1.0/"
private let espaceRDF = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
private let espaceACDSee = "http://ns.acdsee.com/iptc/1.0/"

private func estMemeEspace(_ uri: String, _ attendu: String) -> Bool {
    let sans = attendu.hasSuffix("/") ? String(attendu.dropLast()) : attendu
    return uri == sans || uri == sans + "/"
}

private func estEspaceNoteXMP(_ uri: String) -> Bool { estMemeEspace(uri, espaceNoteXMP) }
private func estEspaceMicrosoft(_ uri: String) -> Bool { estMemeEspace(uri, espaceMicrosoftPhoto) }
private func estEspaceACDSee(_ uri: String) -> Bool { estMemeEspace(uri, espaceACDSee) }
private func estEspaceRDF(_ uri: String) -> Bool { uri == espaceRDF }

private struct PorteeXML {
    var prefixes: [String: String] = [:]
    var defaut = ""

    func enEntrant(_ declarations: [(prefixe: String?, uri: String)]) -> PorteeXML {
        var copie = self
        for declaration in declarations {
            if let prefixe = declaration.prefixe { copie.prefixes[prefixe] = declaration.uri }
            else { copie.defaut = declaration.uri }
        }
        return copie
    }

    func uri(duPrefixe prefixe: String) -> String? { prefixes[prefixe] }

    func uri(element prefixe: String?) -> String {
        if let prefixe { return prefixes[prefixe] ?? "" }
        return defaut
    }
}

private struct DescriptionXMP {
    var nom: String
    var finOuverture: String.Index
    var autofermante: Bool
    var declarationLocale: Bool
    var prefixeLocal: String?
    var contientNote: Bool
    var debut: String.Index
    var fin: String.Index
    var portee: PorteeXML
    var porteuse: Bool
    var coquille: Bool
}

private struct AnalyseXMP {
    var champs: [ChampNote] = []
    var descriptions: [DescriptionXMP] = []
    var finRDF: String.Index?
    var prefixeRDF = ""
    var porteeRDF = PorteeXML()
}

private struct CadreXML {
    var description: Int?
    var rdf: Bool
    var portee: PorteeXML
    var note: (role: ChampNote.Role, debut: String.Index)?
}

private func analyser(_ texte: String) throws -> AnalyseXMP {
    var resultat = AnalyseXMP()
    var pile: [CadreXML] = []
    var portee = PorteeXML()
    var index = texte.startIndex
    while index < texte.endIndex {
        guard let crochet = texte[index...].firstIndex(of: "<") else { break }
        let suivant = texte.index(after: crochet)
        guard suivant < texte.endIndex else { throw EcritureFailure.unreadable }
        let marque = texte[suivant]
        if marque == "?" || marque == "!" {
            index = try finSpecifique(texte, depuis: suivant)
            continue
        }
        if marque == "/" {
            guard let fin = finDeBalise(dans: texte, depuis: suivant) else { throw EcritureFailure.unreadable }
            if let cadre = pile.popLast() {
                if let numero = cadre.description {
                    resultat.descriptions[numero].fin = fin
                    let contenu = texte[resultat.descriptions[numero].finOuverture ..< crochet]
                    resultat.descriptions[numero].porteuse = resultat.descriptions[numero].coquille
                        && !contenu.contains("<")
                        && contenu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                if cadre.rdf { resultat.finRDF = crochet }
                if let note = cadre.note {
                    let brut = texte[note.debut ..< crochet]
                    let valeur = brut.contains("<") ? "invalide" : brut.trimmingCharacters(in: .whitespacesAndNewlines)
                    resultat.champs.append(ChampNote(role: brut.contains("<") ? .bloque : note.role, valeur: valeur))
                    if note.role == .xmp, let numero = pile.last(where: { $0.description != nil })?.description {
                        resultat.descriptions[numero].contientNote = true
                    }
                }
            }
            portee = pile.last?.portee ?? PorteeXML()
            index = fin
            continue
        }
        guard let balise = lireBalise(dans: texte, depuis: crochet) else { throw EcritureFailure.unreadable }
        let interieure = portee.enEntrant(balise.declarations)
        let uriElement = interieure.uri(element: balise.nom.prefixe)
        let coquille = coquilleDeNote(balise, portee: interieure)
        let nomQualifie = balise.nom.prefixe.map { "\($0):\(balise.nom.local)" } ?? balise.nom.local
        let estDescription = balise.nom.local == "Description" && estEspaceRDF(uriElement)
        let estRDF = balise.nom.local == "RDF" && estEspaceRDF(uriElement)
        var contientNote = false
        for attribut in balise.attributs {
            guard let role = role(nom: attribut.nom, uri: interieure.uri(duPrefixe: attribut.prefixe)) else { continue }
            resultat.champs.append(ChampNote(role: role, valeur: attribut.valeur))
            if role == .xmp { contientNote = true }
        }
        if estRDF {
            resultat.prefixeRDF = balise.nom.prefixe ?? ""
            resultat.porteeRDF = interieure
        }
        if estDescription {
            let locale = balise.declarations.first { $0.prefixe != nil && estEspaceNoteXMP($0.uri) }
            resultat.descriptions.append(DescriptionXMP(
                nom: nomQualifie, finOuverture: balise.fin, autofermante: balise.vide,
                declarationLocale: locale != nil, prefixeLocal: locale?.prefixe, contientNote: contientNote,
                debut: crochet, fin: balise.fin, portee: interieure,
                porteuse: balise.vide && coquille && !contientNote, coquille: coquille
            ))
        } else if let role = role(nom: balise.nom.local, uri: uriElement) {
            if balise.vide {
                resultat.champs.append(ChampNote(role: role, valeur: ""))
                if role == .xmp, let numero = pile.last(where: { $0.description != nil })?.description {
                    resultat.descriptions[numero].contientNote = true
                }
            } else {
                pile.append(CadreXML(description: nil, rdf: false, portee: interieure, note: (role, balise.fin)))
                portee = interieure
                index = balise.fin
                continue
            }
        }
        if !balise.vide, estDescription || estRDF || (!estDescription && role(nom: balise.nom.local, uri: uriElement) == nil) {
            let numero = estDescription ? resultat.descriptions.count - 1 : nil
            pile.append(CadreXML(description: numero, rdf: estRDF, portee: interieure, note: nil))
            portee = interieure
        }
        index = balise.fin
    }
    return resultat
}

private struct BaliseXML {
    var nom: (prefixe: String?, local: String)
    var declarations: [(prefixe: String?, uri: String)]
    var attributs: [(prefixe: String, nom: String, valeur: String)]
    var fin: String.Index
    var vide: Bool
}

private func lireBalise(dans texte: String, depuis crochet: String.Index) -> BaliseXML? {
    var index = texte.index(after: crochet)
    guard let nom = lireNom(dans: texte, index: &index) else { return nil }
    var declarations: [(prefixe: String?, uri: String)] = []
    var attributs: [(prefixe: String, nom: String, valeur: String)] = []
    while index < texte.endIndex {
        while index < texte.endIndex, texte[index].isWhitespace { index = texte.index(after: index) }
        guard index < texte.endIndex else { return nil }
        if texte[index] == "/" {
            let apres = texte.index(after: index)
            guard apres < texte.endIndex, texte[apres] == ">" else { return nil }
            return BaliseXML(nom: nom, declarations: declarations, attributs: attributs, fin: texte.index(after: apres), vide: true)
        }
        if texte[index] == ">" {
            return BaliseXML(nom: nom, declarations: declarations, attributs: attributs, fin: texte.index(after: index), vide: false)
        }
        guard let attribut = lireNom(dans: texte, index: &index) else { return nil }
        while index < texte.endIndex, texte[index].isWhitespace { index = texte.index(after: index) }
        guard index < texte.endIndex, texte[index] == "=" else { return nil }
        index = texte.index(after: index)
        while index < texte.endIndex, texte[index].isWhitespace { index = texte.index(after: index) }
        guard index < texte.endIndex else { return nil }
        let guillemet = texte[index]
        guard guillemet == "\"" || guillemet == "'" else { return nil }
        index = texte.index(after: index)
        guard let ferme = texte[index...].firstIndex(of: guillemet) else { return nil }
        let valeur = String(texte[index ..< ferme])
        index = texte.index(after: ferme)
        if attribut.local == "xmlns", attribut.prefixe == nil {
            declarations.append((nil, valeur))
        } else if attribut.prefixe == "xmlns" {
            declarations.append((attribut.local, valeur))
        } else if let prefixe = attribut.prefixe {
            attributs.append((prefixe, attribut.local, valeur))
        }
    }
    return nil
}

private func lireJeton(dans texte: String, index: inout String.Index) -> String? {
    guard index < texte.endIndex, texte[index].isLetter || texte[index] == "_" else { return nil }
    let debut = index
    index = texte.index(after: index)
    while index < texte.endIndex {
        let caractere = texte[index]
        if caractere.isLetter || caractere.isNumber || caractere == "_" || caractere == "-" || caractere == "." {
            index = texte.index(after: index)
        } else { break }
    }
    let lu = String(texte[debut ..< index])
    return lu.isEmpty ? nil : lu
}

private func lireNom(dans texte: String, index: inout String.Index) -> (prefixe: String?, local: String)? {
    guard let premier = lireJeton(dans: texte, index: &index) else { return nil }
    if index < texte.endIndex, texte[index] == ":" {
        index = texte.index(after: index)
        guard let local = lireJeton(dans: texte, index: &index) else { return nil }
        return (premier, local)
    }
    return (nil, premier)
}

private func finSpecifique(_ texte: String, depuis suivant: String.Index) throws -> String.Index {
    if texte[suivant...].hasPrefix("!--") {
        guard let fin = texte.range(of: "-->", range: suivant ..< texte.endIndex) else { throw EcritureFailure.unreadable }
        return fin.upperBound
    }
    if texte[suivant...].hasPrefix("![CDATA[") {
        guard let fin = texte.range(of: "]]>", range: suivant ..< texte.endIndex) else { throw EcritureFailure.unreadable }
        return fin.upperBound
    }
    guard let fin = finDeBalise(dans: texte, depuis: suivant) else { throw EcritureFailure.unreadable }
    return fin
}

private func insererNote(_ etoiles: Int, microsoft: Bool, acdsee: Bool, dans texte: String) throws -> String {
    let analyse = try analyser(texte)
    if let description = descriptionAppropriee(analyse.descriptions), let prefixe = description.prefixeLocal {
        let balises = "<\(prefixe):Rating>\(etoiles)</\(prefixe):Rating>"
            + controles(etoiles, microsoft: microsoft, acdsee: acdsee, portee: description.portee)
        var resultat = texte
        if description.autofermante {
            let barre = texte.index(description.finOuverture, offsetBy: -2)
            guard texte[barre] == "/" else { throw EcritureFailure.unreadable }
            let fermeture = ">\(balises)</\(description.nom)>"
            resultat.replaceSubrange(barre ..< description.finOuverture, with: fermeture)
        } else {
            resultat.insert(contentsOf: balises, at: description.finOuverture)
        }
        return resultat
    }
    guard let finRDF = analyse.finRDF else { throw EcritureFailure.unreadable }
    let prefixe = prefixeNote(analyse.porteeRDF)
    let nom = analyse.prefixeRDF.isEmpty ? "Description" : "\(analyse.prefixeRDF):Description"
    let bloc = "<\(nom) rdf:about=\"\" xmlns:\(prefixe)=\"\(espaceNoteXMP)\"><\(prefixe):Rating>\(etoiles)</\(prefixe):Rating>\(controles(etoiles, microsoft: microsoft, acdsee: acdsee, portee: analyse.porteeRDF))</\(nom)>"
    var resultat = texte
    resultat.insert(contentsOf: bloc, at: finRDF)
    return resultat
}

/// Description qui déclare elle-même l'URI de la note. À défaut, une description neuve porte cette déclaration.
private func descriptionAppropriee(_ descriptions: [DescriptionXMP]) -> DescriptionXMP? {
    let locales = descriptions.filter(\.declarationLocale)
    if let porteuse = locales.first(where: \.contientNote) { return porteuse }
    return locales.first
}

private func controles(_ etoiles: Int, microsoft: Bool, acdsee: Bool, portee: PorteeXML) -> String {
    var texte = ""
    if microsoft {
        texte += elementNote(
            nom: "Rating", valeur: "\(pourcentageMicrosoft(etoiles))", portee: portee,
            prefere: ["MicrosoftPhoto"], uri: espaceMicrosoftPhoto
        )
    }
    if acdsee {
        texte += elementNote(
            nom: "rating", valeur: "\(etoiles)", portee: portee,
            prefere: ["acdsee"], uri: "http://ns.acdsee.com/iptc/1.0/"
        )
    }
    return texte
}

private func elementNote(nom: String, valeur: String, portee: PorteeXML, prefere: [String], uri: String) -> String {
    if let prefixe = prefixeLie(uri, dans: portee, prefere: prefere) {
        return "<\(prefixe):\(nom)>\(valeur)</\(prefixe):\(nom)>"
    }
    let prefixe = prefixeLibre(prefere, dans: portee)
    return "<\(prefixe):\(nom) xmlns:\(prefixe)=\"\(uri)\">\(valeur)</\(prefixe):\(nom)>"
}

private func prefixeNote(_ portee: PorteeXML) -> String {
    if let lie = prefixeLie(espaceNoteXMP, dans: portee, prefere: ["xmp", "xap"]) { return lie }
    return prefixeLibre(["xmp", "xap", "note"], dans: portee)
}

private func prefixeLie(_ uri: String, dans portee: PorteeXML, prefere: [String]) -> String? {
    let lies = portee.prefixes.filter { estMemeEspace($0.value, uri) }.map(\.key)
    for nom in prefere where lies.contains(nom) { return nom }
    return lies.sorted().first
}

private func prefixeLibre(_ preferes: [String], dans portee: PorteeXML) -> String {
    for nom in preferes where portee.prefixes[nom] == nil { return nom }
    return "note"
}

private func finDeBalise(dans texte: String, depuis debut: String.Index) -> String.Index? {
    var guillemet: Character?
    var index = debut
    while index < texte.endIndex {
        let caractere = texte[index]
        if let ouvert = guillemet {
            if caractere == ouvert { guillemet = nil }
        } else if caractere == "\"" || caractere == "'" {
            guillemet = caractere
        } else if caractere == ">" {
            return texte.index(after: index)
        }
        index = texte.index(after: index)
    }
    return nil
}

/// URI du schéma Microsoft Photo 1.0, sans barre finale.
/// ExifTool l'enregistre ainsi (`XMP.pm`). Une barre finale est une URI incorrecte.
let espaceMicrosoftPhoto = "http://ns.microsoft.com/photo/1.0"

/// Un index MPF porte des positions absolues. Allonger le paquet XMP les casserait.
/// Un JPEG progressif n'a pas cet index : ses scans sont recopiés et comparés.
private func varianteJPEGNonVerifiee(_ segments: [SegmentJPEG]) -> Bool {
    let mpf = Data("MPF\0".utf8)
    return segments.contains { segment in
        segment.brut.count > 4 + mpf.count && segment.brut[1] == 0xE2
            && segment.brut.dropFirst(4).starts(with: mpf)
    }
}

private func pourcentageMicrosoft(_ etoiles: Int) -> Int {
    switch etoiles {
    case 1: return 1
    case 2: return 25
    case 3: return 50
    case 4: return 75
    case 5: return 99
    default: return 0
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

private func constater(
    avant: Data, apres: Data, attendu: ValeurEcrite, relecture: ExternalRatingToken
) -> ConstatPreservation {
    let lu = MetadataReader().readImageData(apres)
    let note: ConstatPreservation.Constat
    if lu == relecture, attenduCorrespond(attendu, lu) { note = .identique }
    else { note = .modifie }
    if PNGNoteWriter.preserved(avant, apres) != nil, avant.starts(with: Data([0x89, 0x50, 0x4E, 0x47])) {
        let png = PNGNoteWriter.preserved(avant, apres)
        return ConstatPreservation(
            note: note,
            pixels: pixelsIdentiques(avant, apres) ? .identique : .modifie,
            contenuCompresse: png?.compress == true ? .identique : .modifie,
            imagesAuxiliaires: png?.auxiliary == true ? .identique : .modifie,
            metadonneesEtrangeres: png?.foreign == true ? .identique : .modifie
        )
    }
    if avant.prefix(2) == Data("II".utf8) || avant.prefix(2) == Data("MM".utf8) {
        let garde = TIFFNoteWriter.preserved(avant, apres)
        return ConstatPreservation(
            note: note,
            pixels: pixelsIdentiques(avant, apres) ? .identique : .modifie,
            contenuCompresse: garde ? .identique : .modifie,
            imagesAuxiliaires: garde ? .identique : .modifie,
            metadonneesEtrangeres: garde ? .identique : .modifie
        )
    }
    if HEICNotePreservation.estHEIC(avant) || HEICNotePreservation.estHEIC(apres) {
        let heic = HEICNotePreservation.constater(avant: avant, apres: apres)
        return ConstatPreservation(
            note: note,
            pixels: pixelsIdentiques(avant, apres) ? .identique : .modifie,
            contenuCompresse: heic.contenuCompresse,
            imagesAuxiliaires: heic.imagesAuxiliaires,
            metadonneesEtrangeres: heic.metadonneesEtrangeres
        )
    }
    let compresses = entropie(avant).flatMap { gauche in entropie(apres).map { (gauche, $0) } }
    let images = compteImages(avant).flatMap { gauche in compteImages(apres).map { (gauche, $0) } }
    let etrangeres = horsNote(avant).flatMap { gauche in horsNote(apres).map { (gauche, $0) } }
    return ConstatPreservation(
        note: note,
        pixels: pixelsIdentiques(avant, apres) ? .identique : .modifie,
        contenuCompresse: compresses.map { $0.0 == $0.1 ? .identique : .modifie } ?? .nonVerifie,
        imagesAuxiliaires: images.map { $0.0 == $0.1 ? .identique : .modifie } ?? .nonVerifie,
        metadonneesEtrangeres: etrangeres.map { $0.0 == $0.1 ? .identique : .modifie } ?? .nonVerifie
    )
}

private func attenduCorrespond(_ valeur: ValeurEcrite, _ token: ExternalRatingToken) -> Bool {
    switch valeur.etoiles {
    case nil: return token == .absent || token == .zero
    case let etoiles?: return token == .stars(etoiles)
    }
}

private func pixelsIdentiques(_ avant: Data, _ apres: Data) -> Bool {
    guard let gauche = bitmap(avant), let droite = bitmap(apres) else { return false }
    return gauche == droite
}

private func bitmap(_ data: Data) -> Data? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return nil }
    let largeur = image.width
    let hauteur = image.height
    guard largeur > 0, hauteur > 0 else { return nil }
    var pixels = Data(count: largeur * hauteur * 4)
    let réussi = pixels.withUnsafeMutableBytes { brut -> Bool in
        guard let contexte = CGContext(
            data: brut.baseAddress, width: largeur, height: hauteur, bitsPerComponent: 8,
            bytesPerRow: largeur * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        contexte.draw(image, in: CGRect(x: 0, y: 0, width: largeur, height: hauteur))
        return true
    }
    return réussi ? pixels : nil
}

private func entropie(_ data: Data) -> Data? {
    guard let segments = try? segmentsJPEG(data) else { return nil }
    var scans = Data()
    for segment in segments where segment.brut.count > 4 && segment.brut[1] == 0xDA {
        let longueur = Int(segment.brut[2]) << 8 | Int(segment.brut[3])
        guard segment.brut.count >= 2 + longueur else { return nil }
        scans.append(segment.brut.dropFirst(2 + longueur))
    }
    return scans
}

private func compteImages(_ data: Data) -> Int? {
    guard let segments = try? segmentsJPEG(data) else { return nil }
    return segments.filter { $0.brut.count > 1 && $0.brut[1] == 0xDA }.count
}

/// Segments autres que le XMP standard, puis le texte XMP privé de la note.
/// Une enveloppe créée pour porter seulement la note ne compte pas comme métadonnée étrangère.
private func horsNote(_ data: Data) -> Data? {
    guard let segments = try? segmentsJPEG(data) else { return nil }
    var resultat = Data()
    var texte = ""
    for segment in segments {
        if segment.estXMP, let paquet = segment.paquet {
            texte += retirerChampsDeNote(paquet)
        } else if !segment.estXMP {
            resultat.append(segment.brut)
        }
    }
    resultat.append(Data(normaliserPaquetEtranger(texte).utf8))
    return resultat
}

func normaliserPaquetEtranger(_ texte: String) -> String {
    if texte.isEmpty || texte == retirerChampsDeNote(paquetNote(1)) { return "" }
    let sans = retirerPorteuses(texte)
    if sans == retirerPorteuses(retirerChampsDeNote(paquetNote(1))) { return "" }
    return sans
}

/// Une description créée seulement pour porter la note ne compte pas comme métadonnée étrangère.
private func retirerPorteuses(_ texte: String) -> String {
    guard let porteuses = try? analyser(texte).descriptions.filter(\.porteuse), !porteuses.isEmpty else { return texte }
    var resultat = texte
    for description in porteuses.sorted(by: { $0.debut > $1.debut }) {
        guard description.debut < description.fin else { continue }
        resultat.removeSubrange(description.debut ..< description.fin)
    }
    return resultat
}

private func coquilleDeNote(_ balise: BaliseXML, portee: PorteeXML) -> Bool {
    let declarations = balise.declarations.allSatisfy { declaration in
        guard declaration.prefixe != nil else { return false }
        return estEspaceNoteXMP(declaration.uri) || estEspaceRDF(declaration.uri)
    }
    let attributs = balise.attributs.allSatisfy { attribut in
        attribut.nom == "about" && estEspaceRDF(portee.uri(duPrefixe: attribut.prefixe) ?? "")
    }
    return declarations && attributs && balise.declarations.contains { $0.prefixe != nil && estEspaceNoteXMP($0.uri) }
}

private func paquetNote(_ etoiles: Int) -> String {
    """
    <?xpacket begin="" id="W5M0MpCehiHzreSzNTczkc9d"?>\
    <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
    <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/">\
    <xmp:Rating>\(etoiles)</xmp:Rating></rdf:Description></rdf:RDF></x:xmpmeta>\
    <?xpacket end="w"?>
    """
}

private extension MetadataReader {
    func readImageData(_ data: Data) -> ExternalRatingToken {
        let extensionNom: String
        if HEICNotePreservation.estHEIC(data) { extensionNom = "heic" }
        else if data.starts(with: Data([0x89, 0x50, 0x4E, 0x47])) { extensionNom = "png" }
        else if data.prefix(2) == Data("II".utf8) || data.prefix(2) == Data("MM".utf8) { extensionNom = "tif" }
        else { extensionNom = "jpg" }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("culling-note-\(UUID().uuidString).\(extensionNom)")
        defer { try? FileManager.default.removeItem(at: url) }
        guard (try? data.write(to: url)) != nil else { return .unreadable }
        return readImage(at: url, fileExtension: extensionNom).rating ?? .unreadable
    }
}
