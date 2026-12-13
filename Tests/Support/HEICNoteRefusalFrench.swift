import CullingMedia
import Foundation

/// Chaînes françaises historiques des refus HEIC (`CullingMediaTests`, prod → `HEICNoteL10n`).
public enum HEICNoteRefusalFrench {
    public static func messageForCode(_ code: HEICNoteRefusal.Code) -> String {
        switch code {
        case .notHEIF: return "Ce fichier n'est pas un HEIC."
        case .tooLarge: return "Fichier trop volumineux pour une écriture vérifiée."
        case .brands: return "Type de HEIC non pris en charge."
        case .structure, .topLevel, .metaChildren, .locations, .itemInfo:
            return "Structure du conteneur non comprise."
        case .primary, .itemTypes, .properties, .groups:
            return "Ce HEIC contient des éléments qui ne sont pas pris en charge."
        case .depth: return "Couleur au-delà de 8 bits non prise en charge."
        case .xmpAttachment: return "Le XMP de l'image principale n'est pas unique."
        case .xmpShared:
            return "Le XMP de l'image principale est partagé avec une image qui n'en est pas une vue alternative."
        case .xmpForm: return "Le XMP a une forme non comprise."
        case .xmpNote: return "Une note du fichier est écrite sous une forme non comprise."
        case .exifForm: return "L'Exif a une forme non comprise."
        case .exifNote: return "La note Exif n'est pas une valeur modifiable sur place. Rien n'a été écrit."
        case .discordant: return "Les notes du fichier se contredisent. Rien n'a été écrit."
        case .ambiguous: return "Le rattachement de cette note à l'image principale est ambigu. Rien n'a été écrit."
        case .overflow: return "Le fichier est trop grand pour cette écriture."
        case .verification: return "La vérification prévue a échoué avant l'écriture. Rien n'a été écrit."
        }
    }

    public static func message(forLocalizationKey key: String) -> String? {
        guard key.hasPrefix("HEICNoteRefusal."),
              let suffix = key.split(separator: ".").last,
              let code = HEICNoteRefusal.Code(rawValue: String(suffix))
        else { return nil }
        return messageForCode(code)
    }
}