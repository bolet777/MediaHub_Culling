import Foundation

/// Textes visibles de la recherche image→image (slice 059).
enum SimilarPhotoSearchText {
    static var contextMenuTitle: String {
        L10n.text("SimilarPhotoSearch.contextMenuTitle")
    }

    static func chipTitle(fileName: String) -> String {
        let limit = 40
        let shortened = fileName.count > limit
            ? String(fileName.prefix(limit)) + "…"
            : fileName
        return L10n.text("SimilarPhotoSearch.chipTitle", shortened)
    }

    static func chipAccessibilityLabel(fileName: String) -> String {
        L10n.text("SimilarPhotoSearch.chipAccessibilityLabel", fileName)
    }

    static var searching: String {
        L10n.text("SimilarPhotoSearch.searching")
    }

    static func resultCount(_ count: Int) -> String {
        let number = L10n.number(count)
        return count == 1
            ? L10n.text("SimilarPhotoSearch.resultCount.one", number)
            : L10n.text("SimilarPhotoSearch.resultCount.many", number)
    }

    static var partialCoverage: String {
        L10n.text("SimilarPhotoSearch.partialCoverage")
    }

    static var noComparableCandidate: String {
        L10n.text("SimilarPhotoSearch.noComparableCandidate")
    }

    static var referenceNeedsAnalysis: String {
        L10n.text("SimilarPhotoSearch.referenceNeedsAnalysis")
    }

    static var openAnalysis: String {
        L10n.text("SimilarPhotoSearch.openAnalysis")
    }

    static var failed: String {
        L10n.text("SimilarPhotoSearch.failed")
    }
}
