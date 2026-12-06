import CullingCore
import Foundation

enum PickSyncStatus: Equatable {
    case idle
    case running(done: Int, total: Int)
}

enum PickSyncText {
    static func progress(done: Int, total: Int) -> String {
        guard total > 0 else { return "Vérification des décisions dans les images…" }
        return "Vérification des décisions dans les images… \(done) sur \(total)"
    }

    static func conflicts(_ count: Int) -> String {
        count == 1 ? "1 conflit entre l'image et Culling" : "\(count) conflits entre l'image et Culling"
    }

    static func failures(_ count: Int) -> String {
        count == 1
            ? "1 décision n'a pas pu être écrite dans l'image"
            : "\(count) décisions n'ont pas pu être écrites dans l'image"
    }

    static func decisionName(_ decision: PhotoDecision?) -> String {
        switch decision {
        case nil: return "Sans décision"
        case .keep?: return "Conserver"
        case .maybe?: return "À revoir"
        case .reject?: return "Rejeter"
        }
    }

    static func fileName(_ label: PickFileLabel?) -> String {
        switch label {
        case nil, .absent?: return "absente"
        case .none?: return "Sans décision (0)"
        case .reject?: return "Rejeter"
        case .review?: return "À revoir"
        case .keep?: return "Conserver"
        case .invalid?: return "illisible"
        }
    }

    static func failure(_ code: String?) -> String {
        switch code {
        case "formatRefused": return "format non pris en charge"
        case "externalChange": return "le fichier a changé pendant l'écriture"
        case "preservation": return "l'image n'a pas pu être modifiée sans toucher au reste"
        case "interrupted": return "écriture interrompue"
        case "access": return "accès refusé"
        default: return "lecture impossible"
        }
    }
}

struct PickNotice: Equatable {
    var text: String
    var primary: String?
    var secondary: String?

    static func make(_ status: PickPhotoStatus) -> PickNotice? {
        switch status.relation {
        case .synced, .needsWrite:
            if status.relation == .needsWrite {
                return PickNotice(
                    text: "La décision de Culling n'est pas encore celle de l'image.",
                    primary: "Enregistrer dans l'image", secondary: nil
                )
            }
            return nil
        case .offerWrite:
            return PickNotice(
                text: "Cette décision est dans Culling et absente de l'image.",
                primary: "Enregistrer dans l'image", secondary: nil
            )
        case .conflict:
            return PickNotice(
                text: "L'image indique « \(PickSyncText.fileName(status.fileLabel)) ». Culling a une autre décision. Rien n'a été choisi à votre place.",
                primary: "Garder Culling", secondary: "Prendre celle de l'image"
            )
        case .invalid:
            return PickNotice(
                text: "La valeur digiKam:PickLabel dans l'image n'est pas 0, 1, 2 ou 3. La décision de Culling est conservée.",
                primary: "Enregistrer dans l'image", secondary: nil
            )
        case .unsupported:
            return PickNotice(
                text: "Ce format n'est pas modifié. La décision reste dans Culling.",
                primary: nil, secondary: nil
            )
        case .unreadable:
            return PickNotice(
                text: "L'image n'a pas pu être lue. La décision de Culling est conservée.",
                primary: nil, secondary: nil
            )
        case .writeFailed:
            return PickNotice(
                text: "L'écriture dans l'image a échoué (\(PickSyncText.failure(status.failure))). La décision de Culling est conservée.",
                primary: "Réessayer", secondary: nil
            )
        }
    }
}
