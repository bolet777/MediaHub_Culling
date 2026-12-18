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

    static func failures(_ count: Int) -> String {
        if count == 0 { return L10n.text("PickSyncText.failureCount.zero", L10n.number(count)) }
        return L10n.plural("PickSyncText.failureCount", count: count, arguments: L10n.number(count))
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

    static func make(_ status: PickPhotoStatus) -> PickNotice? {
        switch status.relation {
        case .synced, .needsWrite:
            if status.relation == .needsWrite {
                return PickNotice(
                    text: L10n.text("PickNotice.decisionCullingNEstPasEncore"),
                    primary: L10n.text("PickNotice.enregistrerDansImage")
                )
            }
            return nil
        case .offerWrite:
            return PickNotice(
                text: L10n.text("PickNotice.cetteDecisionEstDansCullingAbsente"),
                primary: L10n.text("PickNotice.enregistrerDansImage")
            )
        case .invalid:
            return PickNotice(
                text: L10n.text("PickNotice.valeurDigikamPicklabelDansImageN"),
                primary: L10n.text("PickNotice.enregistrerDansImage")
            )
        case .unsupported:
            return PickNotice(
                text: L10n.text("PickNotice.formatNEstPasModifieDecision"),
                primary: nil
            )
        case .unreadable:
            return PickNotice(
                text: L10n.text("PickNotice.imageNPasPuEtreLue"),
                primary: nil
            )
        case .writeFailed:
            return PickNotice(
                text: L10n.text("PickNotice.ecritureDansImageEchoueDecisionCulling", PickSyncText.failure(status.failure)),
                primary: L10n.text("PickNotice.reessayer")
            )
        }
    }
}
