import CullingCore
import Foundation
import ImageIO

/// Constat de préservation après écriture de la note (slice 069) : note, pixels, contenu compressé,
/// images auxiliaires, métadonnées étrangères. Aucune sauvegarde ni aucun remplacement ici.
enum NotePreservationCheck {
    static func constater(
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

    private static func attenduCorrespond(_ valeur: ValeurEcrite, _ token: ExternalRatingToken) -> Bool {
        switch valeur.etoiles {
        case nil: return token == .absent || token == .zero
        case let etoiles?: return token == .stars(etoiles)
        }
    }

    private static func pixelsIdentiques(_ avant: Data, _ apres: Data) -> Bool {
        guard let gauche = bitmap(avant), let droite = bitmap(apres) else { return false }
        return gauche == droite
    }

    private static func bitmap(_ data: Data) -> Data? {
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

    private static func entropie(_ data: Data) -> Data? {
        guard let segments = try? segmentsJPEG(data) else { return nil }
        var scans = Data()
        for segment in segments where segment.brut.count > 4 && segment.brut[1] == 0xDA {
            let longueur = Int(segment.brut[2]) << 8 | Int(segment.brut[3])
            guard segment.brut.count >= 2 + longueur else { return nil }
            scans.append(segment.brut.dropFirst(2 + longueur))
        }
        return scans
    }

    private static func compteImages(_ data: Data) -> Int? {
        guard let segments = try? segmentsJPEG(data) else { return nil }
        return segments.filter { $0.brut.count > 1 && $0.brut[1] == 0xDA }.count
    }

    /// Segments autres que le XMP standard, puis le texte XMP privé de la note.
    /// Une enveloppe créée pour porter seulement la note ne compte pas comme métadonnée étrangère.
    private static func horsNote(_ data: Data) -> Data? {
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
}

extension MetadataReader {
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
