import Combine
import CullingCore
import CullingMedia
import Foundation

/// Chantier D1 : bilan d'écriture par fichier après un geste sur un couple, et clause des fichiers concernés ajoutée
/// aux confirmations. `AppModel` dit quel couple est visé et quels fichiers sont concernés ; ce type garde le reste.
@MainActor
final class CoupleWriteReportModel: ObservableObject {
    /// Ce que dit un bilan d'écriture par fichier.
    enum WriteReportCategory: Equatable, Sendable { case note }

    /// Bilan par membre après un geste sur un couple. Jamais « le couple est écrit ».
    @Published private(set) var memberWriteReport: String?
    /// Catégorie du bilan : il reste associé à la note (FR-033). Une décision ou un geste sur les mots-clés
    /// n'en produit pas, et un bilan de note n'est jamais affiché comme celui d'une autre catégorie.
    @Published private(set) var memberWriteReportCategory: WriteReportCategory?
    /// Ajouté aux confirmations existantes quand elles visent les deux fichiers d'un couple.
    @Published private(set) var concernedFilesClause: String = ""
    private var coupleWriteJPEG: Int64?
    private var coupleWriteDNG: Int64?

    /// Bilan de la **note** d'un couple dont `memberIDs` sont les fichiers ; `nil` pour un autre couple.
    func noteReport(forCoupleMembers memberIDs: [Int64]) -> String? {
        guard memberWriteReportCategory == .note, let report = memberWriteReport,
              let jpeg = coupleWriteJPEG, memberIDs.contains(jpeg) else { return nil }
        return report
    }

    /// Un geste de décision ou de mots-clés ne produit aucun bilan de note.
    func disarm() {
        coupleWriteJPEG = nil
        coupleWriteDNG = nil
        memberWriteReport = nil
        memberWriteReportCategory = nil
    }

    /// Le geste vise ce couple (JPEG puis DNG), ou aucun : le bilan suivra l'écriture du JPEG.
    func arm(couple: (jpeg: Int64, dng: Int64)?, fileWrites: [Int64: FileWriteRecord]) {
        guard let couple else {
            disarm()
            return
        }
        coupleWriteJPEG = couple.jpeg
        coupleWriteDNG = couple.dng
        publish(fileWrites: fileWrites)
    }

    func publish(fileWrites: [Int64: FileWriteRecord]) {
        guard let jpeg = coupleWriteJPEG, let dng = coupleWriteDNG else { return }
        // Slice 071 : un bilan par fichier seulement si l'écriture du JPEG a échoué.
        guard let record = fileWrites[jpeg], record.kind == .failed, record.failureReason != .formatRefused else {
            memberWriteReport = nil
            memberWriteReportCategory = nil
            return
        }
        let jpegState = CoupleMemberFileState.refused(FileWriteCopy.failed(record.failureReason ?? .formatRefused))
        let report = CoupleWriteReport.outcome(
            jpegID: jpeg, jpeg: jpegState, dngID: dng, dng: .localOnly
        )
        memberWriteReport = CoreModelL10n.coupleWriteReport(report.reportKind)
        memberWriteReportCategory = .note
    }

    func setConcernedFilesClause(_ clause: String) {
        concernedFilesClause = clause
    }
}
