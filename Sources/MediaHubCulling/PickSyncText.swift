import CullingCore
import Foundation

enum PickSyncStatus: Equatable {
    case idle
    case running(done: Int, total: Int)
}

enum PickSyncText {
    static func progress(done: Int, total: Int) -> String {
        guard total > 0 else { return L10n.text("PickSyncText.verificationDecisionsDansImages") }
        return L10n.text("PickSyncText.progress.counted", L10n.number(done), L10n.number(total))
    }

    static func conflicts(_ count: Int) -> String {
        if count == 0 { return L10n.text("PickSyncText.conflictCount.zero", L10n.number(count)) }
        return L10n.plural("PickSyncText.conflictCount", count: count, arguments: L10n.number(count))
    }

    static func failures(_ count: Int) -> String {
        if count == 0 { return L10n.text("PickSyncText.failureCount.zero", L10n.number(count)) }
        return L10n.plural("PickSyncText.failureCount", count: count, arguments: L10n.number(count))
    }

    static func decisionName(_ decision: PhotoDecision?) -> String {
        switch decision {
        case nil: return L10n.text("PickSyncText.sansDecision")
        case .keep?: return L10n.text("PickSyncText.conserver")
        case .maybe?: return L10n.text("PickSyncText.revoir")
        case .reject?: return L10n.text("PickSyncText.rejeter")
        }
    }

    static func fileName(_ label: PickFileLabel?) -> String {
        switch label {
        case nil, .absent?: return L10n.text("PickSyncText.absente")
        case .none?: return L10n.text("PickSyncText.sansDecision0")
        case .reject?: return L10n.text("PickSyncText.rejeter")
        case .review?: return L10n.text("PickSyncText.revoir")
        case .keep?: return L10n.text("PickSyncText.conserver")
        case .invalid?: return L10n.text("PickSyncText.illisible")
        }
    }

    static func failure(_ code: String?) -> String {
        switch code {
        case "formatRefused": return L10n.text("PickSyncText.formatNonPrisCharge")
        case "externalChange": return L10n.text("PickSyncText.fichierChangePendantEcriture")
        case "preservation": return L10n.text("PickSyncText.imageNPasPuEtreModifiee")
        case "interrupted": return L10n.text("PickSyncText.ecritureInterrompue")
        case "access": return L10n.text("PickSyncText.accesRefuse")
        default: return L10n.text("PickSyncText.lectureImpossible")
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
                    text: L10n.text("PickNotice.decisionCullingNEstPasEncore"),
                    primary: L10n.text("PickNotice.enregistrerDansImage"), secondary: nil
                )
            }
            return nil
        case .offerWrite:
            return PickNotice(
                text: L10n.text("PickNotice.cetteDecisionEstDansCullingAbsente"),
                primary: L10n.text("PickNotice.enregistrerDansImage"), secondary: nil
            )
        case .conflict:
            return PickNotice(
                text: L10n.text("PickNotice.imageIndiqueCullingAutreDecisionRien", PickSyncText.fileName(status.fileLabel)),
                primary: L10n.text("PickNotice.garderCulling"), secondary: L10n.text("PickNotice.prendreCelleImage")
            )
        case .invalid:
            return PickNotice(
                text: L10n.text("PickNotice.valeurDigikamPicklabelDansImageN"),
                primary: L10n.text("PickNotice.enregistrerDansImage"), secondary: nil
            )
        case .unsupported:
            return PickNotice(
                text: L10n.text("PickNotice.formatNEstPasModifieDecision"),
                primary: nil, secondary: nil
            )
        case .unreadable:
            return PickNotice(
                text: L10n.text("PickNotice.imageNPasPuEtreLue"),
                primary: nil, secondary: nil
            )
        case .writeFailed:
            return PickNotice(
                text: L10n.text("PickNotice.ecritureDansImageEchoueDecisionCulling", PickSyncText.failure(status.failure)),
                primary: L10n.text("PickNotice.reessayer"), secondary: nil
            )
        }
    }
}
