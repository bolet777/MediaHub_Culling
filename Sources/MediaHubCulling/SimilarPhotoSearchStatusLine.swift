import CullingCore
import SwiftUI

struct SimilarPhotoSearchStatusLine: View {
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 8) {
            if isSearching {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
                    .frame(width: 14, height: 14)
            }
            Text(primaryText)
                .lineLimit(2)
            if showsPartialCoverage {
                Text(SimilarPhotoSearchText.partialCoverage)
                    .lineLimit(2)
            }
            if showsAnalysisAction {
                Button(SimilarPhotoSearchText.openAnalysis) {
                    model.openAnalysisForSimilarPhotoReference()
                }
                .buttonStyle(.borderless)
                .focusable(false)
                .popover(
                    isPresented: model.contentSearchState.detailsPresentedBinding,
                    arrowEdge: .bottom
                ) {
                    ContentSearchDetailsPopover(model: model)
                }
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Theme.textSecondary)
        .background(
            LayoutMarker(name: "similar-photo-status-line", label: primaryText)
        )
        .accessibilityElement(children: .combine)
    }

    private var primaryText: String {
        switch model.similarPhotoSearchState {
        case .resolvingReference, .searching:
            return SimilarPhotoSearchText.searching
        case let .result(_, coverage, _):
            return SimilarPhotoSearchText.resultCount(coverage.shown)
        case .referenceNeedsAnalysis:
            return SimilarPhotoSearchText.referenceNeedsAnalysis
        case .noComparableCandidate:
            return SimilarPhotoSearchText.noComparableCandidate
        case .failed:
            return SimilarPhotoSearchText.failed
        case .inactive:
            return ""
        }
    }

    private var isSearching: Bool {
        switch model.similarPhotoSearchState {
        case .resolvingReference, .searching: return true
        default: return false
        }
    }

    private var showsPartialCoverage: Bool {
        let coverage: CoverageReport
        switch model.similarPhotoSearchState {
        case let .result(_, value, _), let .noComparableCandidate(_, value, _):
            coverage = value
        default:
            return false
        }
        return coverage.eligible < coverage.entriesInView
    }

    private var showsAnalysisAction: Bool {
        switch model.similarPhotoSearchState {
        case .referenceNeedsAnalysis, .noComparableCandidate:
            return true
        default:
            return false
        }
    }
}
