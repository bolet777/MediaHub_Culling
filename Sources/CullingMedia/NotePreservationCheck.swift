import CullingCore
import Foundation
import ImageIO

/// Constat de préservation après écriture de la note (slice 069) : note, pixels, contenu compressé,
/// images auxiliaires, métadonnées étrangères. Aucune sauvegarde ni aucun remplacement ici.
/// Slice 073 : les pixels ne sont plus décodés. Rien n'est réencodé ; des données compressées, des images
/// auxiliaires et des métadonnées hors note identiques octet par octet donnent les mêmes pixels.
/// Chaque côté d'un JPEG n'est analysé qu'une fois.
enum NotePreservationCheck {
    static func constater(
        avant: Data, apres: Data, attendu: ValeurEcrite, relecture: ExternalRatingToken
    ) -> ConstatPreservation {
        let lu = MetadataReader().readImageData(apres)
        let note: ConstatPreservation.Constat
        if lu == relecture, attenduCorrespond(attendu, lu) { note = .identique }
        else { note = .modifie }
        if avant.starts(with: Data([0x89, 0x50, 0x4E, 0x47])), let png = PNGNoteWriter.preserved(avant, apres) {
            return constat(
                note: note, contenuCompresse: png.compress ? .identique : .modifie,
                imagesAuxiliaires: png.auxiliary ? .identique : .modifie,
                metadonneesEtrangeres: png.foreign ? .identique : .modifie
            )
        }
        if avant.prefix(2) == Data("II".utf8) || avant.prefix(2) == Data("MM".utf8) {
            let garde: ConstatPreservation.Constat = TIFFNoteWriter.preserved(avant, apres) ? .identique : .modifie
            return constat(note: note, contenuCompresse: garde, imagesAuxiliaires: garde, metadonneesEtrangeres: garde)
        }
        if HEICNotePreservation.estHEIC(avant) || HEICNotePreservation.estHEIC(apres) {
            let heic = HEICNotePreservation.constater(avant: avant, apres: apres)
            return constat(
                note: note, contenuCompresse: heic.contenuCompresse,
                imagesAuxiliaires: heic.imagesAuxiliaires, metadonneesEtrangeres: heic.metadonneesEtrangeres
            )
        }
        guard let gauche = try? segmentsJPEG(avant), let droite = try? segmentsJPEG(apres) else {
            return constat(note: note, contenuCompresse: .nonVerifie, imagesAuxiliaires: .nonVerifie, metadonneesEtrangeres: .nonVerifie)
        }
        func compare<T: Equatable>(_ mesure: ([SegmentJPEG]) -> T?) -> ConstatPreservation.Constat {
            guard let a = mesure(gauche), let b = mesure(droite) else { return .nonVerifie }
            return a == b ? .identique : .modifie
        }
        return constat(
            note: note, contenuCompresse: compare(entropie), imagesAuxiliaires: compare(compteImages),
            metadonneesEtrangeres: compare(horsNote)
        )
    }

    /// Pixels identiques seulement si tout ce qui les porte est identique octet par octet.
    private static func constat(
        note: ConstatPreservation.Constat, contenuCompresse: ConstatPreservation.Constat,
        imagesAuxiliaires: ConstatPreservation.Constat, metadonneesEtrangeres: ConstatPreservation.Constat
    ) -> ConstatPreservation {
        let parties = [contenuCompresse, imagesAuxiliaires, metadonneesEtrangeres]
        let pixels: ConstatPreservation.Constat
        if parties.allSatisfy({ $0 == .identique }) { pixels = .identique }
        else if parties.contains(.modifie) { pixels = .modifie }
        else { pixels = .nonVerifie }
        return ConstatPreservation(
            note: note, pixels: pixels, contenuCompresse: contenuCompresse,
            imagesAuxiliaires: imagesAuxiliaires, metadonneesEtrangeres: metadonneesEtrangeres
        )
    }

    private static func attenduCorrespond(_ valeur: ValeurEcrite, _ token: ExternalRatingToken) -> Bool {
        switch valeur.etoiles {
        case nil: return token == .absent || token == .zero
        case let etoiles?: return token == .stars(etoiles)
        }
    }

    private static func entropie(_ segments: [SegmentJPEG]) -> Data? {
        var scans = Data()
        for segment in segments where segment.brut.count > 4 && segment.brut[1] == 0xDA {
            let longueur = Int(segment.brut[2]) << 8 | Int(segment.brut[3])
            guard segment.brut.count >= 2 + longueur else { return nil }
            scans.append(segment.brut.dropFirst(2 + longueur))
        }
        return scans
    }

    private static func compteImages(_ segments: [SegmentJPEG]) -> Int? {
        return segments.filter { $0.brut.count > 1 && $0.brut[1] == 0xDA }.count
    }

    /// Segments autres que le XMP standard, puis le texte XMP privé de la note.
    /// Une enveloppe créée pour porter seulement la note ne compte pas comme métadonnée étrangère.
    private static func horsNote(_ segments: [SegmentJPEG]) -> Data? {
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
}

extension MetadataReader {
    /// Note d'octets en mémoire, par les mêmes règles que `readImage(at:)` (slice 073 : sans fichier temporaire).
    /// Image illisible : `unreadable`. HEIC : la note convenue du conteneur l'emporte sur celle d'ImageIO.
    func readImageData(_ data: Data) -> ExternalRatingToken {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0
        else { return .unreadable }
        let typeIdentifier = CGImageSourceGetType(source) as String?
        var rating = CGImageSourceCopyMetadataAtIndex(source, 0, nil).map { RatingMetadata.token(in: $0) } ?? .absent
        let heif = HEICNotePreservation.estHEIC(data)
            || Self.isHEIFFamily(extension: "", typeIdentifier: typeIdentifier)
        if heif, data.count <= HEICContainer.maxBytes {
            do { rating = try HEICNoteWriter.readAgreed(data) }
            catch { if (try? HEICContainer.parse(data)) != nil { rating = .unreadable } }
        }
        return rating
    }
}
