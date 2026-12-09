import CullingCore
import Foundation

/// Lignes du panneau « Détails » des non-analysées ([contracts/interface.md](specs/042-recherche-par-contenu/contracts/interface.md) § 3).
enum ContentSearchDetailsFormatting {
    /// `(nombre formaté, libellé)` pour chaque raison comptée, dans l'ordre du contrat.
    static func rows(coverage: CoverageReport) -> [(String, String)] {
        let pendingCount = count(coverage, reasons: [.pending, .inProgress, .notIndexed])
        let legacyCount = count(coverage, .legacyRecipe)
        let staleCount = count(coverage, .stale)
        let unsupportedCount = count(coverage, .unsupported)
        let failedCount = count(coverage, .failed)
        let coupleDNGCount = count(coverage, .coupleMemberWithoutOwnVector)
        let locale = Locale(identifier: "fr_FR")
        return [
            (legacyCount, ContentSearchText.Details.legacyRecipe),
            (pendingCount, ContentSearchText.Details.pending),
            (staleCount, ContentSearchText.Details.stale),
            (unsupportedCount, ContentSearchText.Details.unsupported),
            (failedCount, ContentSearchText.Details.failed),
            (coupleDNGCount, ContentSearchText.Details.coupleDNG),
        ]
            .filter { $0.0 > 0 }
            .map { count, label in (count.formatted(.number.locale(locale)), label) }
    }

    /// Somme des raisons affichées + éligibles = entrées dans la vue.
    static func displayedIneligibleSum(coverage: CoverageReport) -> Int {
        count(coverage, reasons: [.pending, .inProgress, .notIndexed])
            + count(coverage, .legacyRecipe)
            + count(coverage, .stale)
            + count(coverage, .unsupported)
            + count(coverage, .failed)
            + count(coverage, .coupleMemberWithoutOwnVector)
            + count(coverage, .coveredByJPEG)
            + count(coverage, .missingPhoto)
            + count(coverage, .hiddenLibrary)
            + count(coverage, .otherSpace)
    }

    private static func count(_ coverage: CoverageReport, _ reason: IneligibleReason) -> Int {
        coverage.ineligible[reason] ?? 0
    }

    static func legacyHeaderLines(coverage: CoverageReport) -> [String] {
        let legacy = count(coverage, .legacyRecipe)
        guard legacy > 0 else { return [] }
        return [
            ContentSearchText.Legacy.needsReanalysis,
            ContentSearchText.Legacy.analyzedWithCurrentRecipe(coverage.eligible),
            ContentSearchText.Legacy.stillOnPreviousRecipe(legacy),
        ]
    }

    private static func count(_ coverage: CoverageReport, reasons: [IneligibleReason]) -> Int {
        reasons.reduce(0) { $0 + count(coverage, $1) }
    }
}