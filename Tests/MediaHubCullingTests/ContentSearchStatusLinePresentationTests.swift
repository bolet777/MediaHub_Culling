import CullingCore
import CullingMedia
@testable import MediaHubCulling
import XCTest

final class ContentSearchStatusLinePresentationTests: XCTestCase {
    private func coverage(eligible: Int, total: Int, shown: Int? = nil) -> CoverageReport {
        CoverageReport(
            entriesInView: total,
            eligible: eligible,
            shown: shown ?? min(eligible, SearchCut.limit)
        )
    }

    private func resultInput(
        coverage: CoverageReport,
        analysis: ContentSearchAnalysisPresentation? = nil,
        weak: ContentSearchL10n.WeakMatchPresentation? = nil,
        truncated: Bool = false
    ) -> ContentSearchStatusLineInput {
        let query = ContentQuery(text: "test", truncated: truncated, generation: 1)
        let low = ContentSearchText.lowSharePercent(eligible: coverage.eligible, inView: coverage.entriesInView)
        return ContentSearchStatusLineInput(
            contentSearch: .result(
                query: query,
                coverage: coverage,
                matchStrength: .clear,
                newlyAnalyzedSinceQuery: 0,
                showDespiteWeakMatch: false
            ),
            coverage: coverage,
            analysis: analysis,
            weakMatch: weak,
            lowSharePercent: low,
            refreshOffer: false,
            transientExplanation: nil,
            transientShowsSpinner: false,
            coverageUnit: "photos",
            queryTruncated: truncated
        )
    }

    func testV04701_ClearResultCompleteHalfCoverage() {
        let cov = coverage(eligible: 50, total: 100, shown: 40)
        let input = resultInput(coverage: cov, analysis: .complete)
        let model = ContentSearchStatusLineComposer.make(from: input)
        let summary = ContentSearchText.Header.truncated(showing: 40, eligible: 50, total: 100, unit: "photos")
        XCTAssertEqual(model?.primarySegment, summary)
        XCTAssertEqual(model?.secondarySegment, ContentSearchText.Analysis.finished)
        XCTAssertTrue(model?.actions.contains(.details) == true)
        XCTAssertTrue(model?.actions.contains(.clearContentSearch) == true)
        XCTAssertTrue(model?.showsProximitySummary == true)
    }

    func testV04702_RunningShowsPauseAndDetails() {
        let cov = coverage(eligible: 80, total: 100)
        let input = resultInput(
            coverage: cov,
            analysis: .running(done: 3, total: 10, eta: .unavailable)
        )
        let model = ContentSearchStatusLineComposer.make(from: input)
        XCTAssertTrue(model?.actions.contains(.pause) == true)
        XCTAssertTrue(model?.actions.contains(.details) == true)
        let progress = model?.secondarySegment ?? model?.primarySegment ?? ""
        XCTAssertTrue(progress.contains("Analyse en cours") == true)
    }

    func testV04704_UserPauseResume() {
        let cov = coverage(eligible: 80, total: 100)
        let input = resultInput(coverage: cov, analysis: .pausedByUser(done: 2, total: 9))
        let model = ContentSearchStatusLineComposer.make(from: input)
        XCTAssertTrue(model?.actions.contains(.resume) == true)
    }

    func testV04705_SystemPauseResumeDespite() {
        let cov = coverage(eligible: 80, total: 100)
        let input = resultInput(
            coverage: cov,
            analysis: .systemCondition(reason: .batteryLow, running: false, done: 1, total: 9)
        )
        let model = ContentSearchStatusLineComposer.make(from: input)
        XCTAssertTrue(model?.actions.contains(.resumeDespiteSystem) == true)
    }

    func testV04706_LowShareFusionHidesProximitySummary() {
        let cov = coverage(eligible: 6, total: 100)
        let input = resultInput(coverage: cov, analysis: .notStarted(remaining: 94))
        let model = ContentSearchStatusLineComposer.make(from: input)
        XCTAssertEqual(model?.primarySegment, ContentSearchText.lowShareMessage(percent: 6))
        XCTAssertFalse(model?.showsProximitySummary == true)
        XCTAssertFalse(model?.primarySegment.contains("plus proches") == true)
        XCTAssertTrue(model?.actions.contains(.analyze) == true)
    }

    func testV04707_WeakBannerMasksProximityOnLine() {
        let cov = coverage(eligible: 80, total: 100)
        let weak = ContentSearchL10n.WeakMatchPresentation(
            ContentSearchWeakMatchPresentation.Output(
                bannerTitle: .bannerTitle,
                bannerSubtitle: .bannerSubtitle,
                showDespiteWeakMatchButton: true,
                gridDimmedForWeakMatch: true
            )
        )
        let input = resultInput(coverage: cov, analysis: .complete, weak: weak)
        let model = ContentSearchStatusLineComposer.make(from: input)
        if case .weakBanner046 = model?.surface {} else {
            XCTFail("bandeau 046 attendu")
        }
        XCTAssertFalse(model?.showsProximitySummary == true)
        XCTAssertFalse(model?.primarySegment.contains("plus proches") == true)
    }

    func testV04708_LowShareSuppressesWeakBannerSurface() {
        let cov = coverage(eligible: 5, total: 100)
        let weak = ContentSearchL10n.WeakMatchPresentation(
            ContentSearchWeakMatchPresentation.Output(
                bannerTitle: .bannerTitle,
                bannerSubtitle: nil,
                showDespiteWeakMatchButton: true,
                gridDimmedForWeakMatch: true
            )
        )
        let input = resultInput(coverage: cov, weak: weak)
        let model = ContentSearchStatusLineComposer.make(from: input)
        XCTAssertEqual(model?.surface, .line)
        XCTAssertNil(ContentSearchWeakMatchPresentation.make(
            matchStrength: .weak,
            coverage: cov,
            showDespiteWeakMatch: false
        ).bannerTitle)
    }

    func testV04709_ModelBlockedBannerReplacesLine() {
        let input = ContentSearchStatusLineInput(
            contentSearch: .searching,
            coverage: nil,
            analysis: .modelUnavailable,
            weakMatch: nil,
            lowSharePercent: nil,
            refreshOffer: false,
            transientExplanation: ContentSearchText.rankingInProgress,
            transientShowsSpinner: true,
            coverageUnit: "photos",
            queryTruncated: false
        )
        let model = ContentSearchStatusLineComposer.make(from: input)
        if case .priorityBanner(.modelBlocked) = model?.surface {} else {
            XCTFail("bandeau modèle attendu")
        }
        XCTAssertEqual(model?.actions, [.openSettings])
    }

    func testV04710_FailedShowsBannerActions() {
        let input = ContentSearchStatusLineInput(
            contentSearch: .failed("La recherche n'a pas abouti."),
            coverage: nil,
            analysis: nil,
            weakMatch: nil,
            lowSharePercent: nil,
            refreshOffer: false,
            transientExplanation: nil,
            transientShowsSpinner: false,
            coverageUnit: "photos",
            queryTruncated: false
        )
        let model = ContentSearchStatusLineComposer.make(from: input)
        XCTAssertTrue(model?.actions.contains(.retrySearch) == true)
        XCTAssertTrue(model?.actions.contains(.clearContentSearch) == true)
    }

    func testV04711_AutoStartCancelAction() {
        let cov = coverage(eligible: 80, total: 100)
        let input = resultInput(coverage: cov, analysis: .autoStartPending(secondsRemaining: 30))
        let model = ContentSearchStatusLineComposer.make(from: input)
        let countdown = ContentSearchText.Analysis.autoStartCountdown(seconds: 30)
        let combined = [model?.primarySegment, model?.secondarySegment].compactMap { $0 }.joined(separator: " ")
        XCTAssertTrue(combined.contains(countdown), combined)
        XCTAssertTrue(model?.actions.contains(.cancelAutoStart) == true)
    }

    func testV04712_RefreshOfferOnLine() {
        var input = resultInput(coverage: coverage(eligible: 80, total: 100), analysis: .complete)
        input.refreshOffer = true
        let model = ContentSearchStatusLineComposer.make(from: input)
        XCTAssertTrue(model?.actions.contains(.refresh) == true)
    }

    func testV04713_TruncatedQueryMention() {
        let input = resultInput(coverage: coverage(eligible: 80, total: 100), analysis: .complete, truncated: true)
        let model = ContentSearchStatusLineComposer.make(from: input)
        XCTAssertTrue(model?.primarySegment.contains(ContentSearchText.truncatedDescription) == true)
    }

    func testForbiddenCombinationWeakBannerAndLowShareMessage() {
        let cov = coverage(eligible: 6, total: 100)
        let weak = ContentSearchL10n.WeakMatchPresentation(
            ContentSearchWeakMatchPresentation.Output(
                bannerTitle: .bannerTitle,
                bannerSubtitle: nil,
                showDespiteWeakMatchButton: true,
                gridDimmedForWeakMatch: true
            )
        )
        let input = resultInput(coverage: cov, weak: weak)
        let model = ContentSearchStatusLineComposer.make(from: input)
        if case .weakBanner046 = model?.surface {
            XCTFail("P1a et bandeau 046 ne doivent pas coexister")
        }
    }

    func testVoiceOverLabelsForActions() {
        XCTAssertEqual(
            ContentSearchStatusLineComposer.accessibilityLabel(for: .details),
            ContentSearchText.Header.detailsAccessibility
        )
        XCTAssertEqual(
            ContentSearchStatusLineComposer.accessibilityLabel(for: .clearContentSearch),
            ContentSearchText.StatusLine.clearContentSearchAccessibility
        )
    }
}