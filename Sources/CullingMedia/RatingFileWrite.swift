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
        guard NoteFileTransaction.sauvegardeHorsPhoto(dossier, photo: url) else {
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
        return NoteFileTransaction.executer(
            au: url, original: data, nouveau: nouveau, format: format, sauvegardeDans: dossier,
            journal: journal, noterTemporaire: noterTemporaire, injection: injection,
            constater: { ecrit in
                NotePreservationCheck.constater(avant: data, apres: ecrit, attendu: valeur, relecture: relecture(url))
            }
        )
    }

    /// Rejoue la note et la préservation entre la sauvegarde et les octets actuels.
    /// `noteLue` vient du fichier. Elle n'est pas construite à partir de la demande.
    public static func verifierReprise(sauvegarde: Data, actuel: Data, attendu: ValeurEcrite) -> VerificationReprise {
        let lu = MetadataReader().readImageData(actuel)
        return VerificationReprise(
            constats: NotePreservationCheck.constater(avant: sauvegarde, apres: actuel, attendu: attendu, relecture: lu),
            noteLue: lu
        )
    }

    /// Remet les octets sauvegardés si le fichier est encore celui qui a été écrit.
    /// `noterTemporaire` reçoit l'URL exacte du temporaire, avant sa création.
    public static func restaurer(
        au url: URL, sauvegarde: SauvegardeEcriture, octetsAttendus: Data,
        noterTemporaire: ((URL) throws -> Void)? = nil
    ) -> EtatEcriture {
        NoteFileTransaction.restaurer(
            au: url, sauvegarde: sauvegarde, octetsAttendus: octetsAttendus, noterTemporaire: noterTemporaire
        )
    }

    private static func preparer(_ data: Data, valeur: ValeurEcrite, format: FormatEcriture) throws -> Data {
        switch format {
        case .heic: return try preparerHEIC(data, valeur: valeur)
        case .png: return try PNGNoteWriter.apply(data, stars: valeur.etoiles)
        case .tiff: return try TIFFNoteWriter.apply(data, stars: valeur.etoiles)
        case .jpeg: return try JPEGNoteCodec.preparer(data, valeur: valeur)
        }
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

/// Slice 073 : comparé aux octets déjà lus, sans relire le fichier. Des octets identiques portent la même note.
private func empreinteCorrespond(_ empreinte: EmpreinteFichier, url: URL, data: Data) -> Bool {
    guard let attributs = try? FileManager.default.attributesOfItem(atPath: url.path),
          let taille = attributs[.size] as? NSNumber,
          let date = attributs[.modificationDate] as? Date
    else { return false }
    guard taille.intValue == empreinte.octets, data.count == empreinte.octets,
          abs(date.timeIntervalSince1970 - empreinte.modifiee) < 0.001
    else { return false }
    guard let somme = empreinte.somme else { return true }
    return Data(SHA256.hash(data: data)) == somme
}
