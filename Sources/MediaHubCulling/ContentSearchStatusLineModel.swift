import CullingCore
import CullingMedia
import Foundation

struct ContentSearchStatusLineModel: Equatable {
    enum PrioritySurface: Equatable {
        case line
        case priorityBanner(ErrorKind)
        case weakBanner046(ContentSearchL10n.WeakMatchPresentation)
    }

    enum ErrorKind: Equatable {
        case searchFailed(message: String)
        case modelBlocked
    }

    var surface: PrioritySurface
    var primarySegment: String
    var secondarySegment: String?
    var showsProximitySummary: Bool
    var showsTransientSpinner: Bool
    var actions: [ContentSearchStatusAction]
    var accessibilitySummary: String
}

enum ContentSearchStatusAction: Equatable {
    case pause
    case resume
    case resumeDespiteSystem
    case cancelAutoStart
    case analyze
    case refresh
    case details
    case clearContentSearch
    case openSettings
    case retrySearch
    /// Slice 079 : « Enregistrer comme collection… ».
    case saveAsCollection
}

struct ContentSearchStatusLineInput: Equatable {
    var contentSearch: ContentSearchState
    var coverage: CoverageReport?
    var analysis: ContentSearchAnalysisPresentation?
    var weakMatch: ContentSearchL10n.WeakMatchPresentation?
    var lowSharePercent: Int?
    var refreshOffer: Bool
    var transientExplanation: String?
    var transientShowsSpinner: Bool
    var coverageUnit: String
    var queryTruncated: Bool
    /// Slice 079 : un résultat publié propose « Enregistrer comme collection… » (actif ou non selon l'état).
    var offersSaveAsCollection: Bool = false
}

enum ContentSearchStatusLineComposer {
    static func make(from input: ContentSearchStatusLineInput) -> ContentSearchStatusLineModel? {
        guard input.contentSearch != .inactive else { return nil }

        if case let .failed(message) = input.contentSearch {
            let banner = ContentSearchStatusLineModel.ErrorKind.searchFailed(message: message)
            return ContentSearchStatusLineModel(
                surface: .priorityBanner(banner),
                primarySegment: message.isEmpty ? ContentSearchText.readableFailure(NSError(domain: "test", code: 0)) : message,
                secondarySegment: nil,
                showsProximitySummary: false,
                showsTransientSpinner: false,
                actions: [.clearContentSearch, .retrySearch],
                accessibilitySummary: [message, ContentSearchText.StatusLine.retrySearchAccessibility].joined(separator: " ")
            )
        }

        if input.analysis == .modelUnavailable {
            return ContentSearchStatusLineModel(
                surface: .priorityBanner(.modelBlocked),
                primarySegment: ContentSearchText.StatusLine.modelBlocked,
                secondarySegment: nil,
                showsProximitySummary: false,
                showsTransientSpinner: false,
                actions: [.openSettings],
                accessibilitySummary:
                    "\(ContentSearchText.StatusLine.modelBlocked) \(ContentSearchText.StatusLine.openSettingsAccessibility)"
            )
        }

        let p1a = input.lowSharePercent != nil
        if let weak = input.weakMatch, weak.bannerTitle != nil, !p1a {
            let line = nominalLine(from: input, p1a: false, maskProximitySummary: true)
            return ContentSearchStatusLineModel(
                surface: .weakBanner046(weak),
                primarySegment: line.primarySegment,
                secondarySegment: line.secondarySegment,
                showsProximitySummary: false,
                showsTransientSpinner: line.showsTransientSpinner,
                actions: line.actions,
                accessibilitySummary: line.accessibilitySummary
            )
        }

        let line = nominalLine(from: input, p1a: p1a, maskProximitySummary: false)
        return ContentSearchStatusLineModel(
            surface: .line,
            primarySegment: line.primarySegment,
            secondarySegment: line.secondarySegment,
            showsProximitySummary: line.showsProximitySummary,
            showsTransientSpinner: line.showsTransientSpinner,
            actions: line.actions,
            accessibilitySummary: line.accessibilitySummary
        )
    }

    private struct NominalLine: Equatable {
        var primarySegment: String
        var secondarySegment: String?
        var showsProximitySummary: Bool
        var showsTransientSpinner: Bool
        var actions: [ContentSearchStatusAction]
        var accessibilitySummary: String
    }

    private static func nominalLine(
        from input: ContentSearchStatusLineInput,
        p1a: Bool,
        maskProximitySummary: Bool
    ) -> NominalLine {
        switch input.contentSearch {
        case .preparing, .searching:
            let text = input.transientExplanation ?? ContentSearchText.preparingModel
            let label = text == ContentSearchText.rankingInProgress
                ? ContentSearchText.rankingInProgressAccessibility
                : text
            return NominalLine(
                primarySegment: text,
                secondarySegment: nil,
                showsProximitySummary: false,
                showsTransientSpinner: input.transientShowsSpinner,
                actions: transientActions(),
                accessibilitySummary: label
            )
        case .refused:
            return NominalLine(
                primarySegment: input.transientExplanation ?? "",
                secondarySegment: nil,
                showsProximitySummary: false,
                showsTransientSpinner: false,
                actions: [],
                accessibilitySummary: input.transientExplanation ?? ""
            )
        case let .result(_, coverage, _, _, _):
            return resultLine(
                coverage: coverage,
                input: input,
                p1a: p1a,
                maskProximitySummary: maskProximitySummary
            )
        case .inactive, .failed:
            return NominalLine(
                primarySegment: "",
                secondarySegment: nil,
                showsProximitySummary: false,
                showsTransientSpinner: false,
                actions: [],
                accessibilitySummary: ""
            )
        }
    }

    private static func resultLine(
        coverage: CoverageReport,
        input: ContentSearchStatusLineInput,
        p1a: Bool,
        maskProximitySummary: Bool
    ) -> NominalLine {
        var primary: String
        var secondary: String?
        var showsSummary = false
        var actions: [ContentSearchStatusAction] = []

        if p1a, let percent = input.lowSharePercent {
            primary = ContentSearchText.lowShareMessage(percent: percent)
        } else if let analysis = input.analysis {
            primary = analysisLinePrimary(analysis: analysis, coverage: coverage, p1a: false)
            secondary = analysisLineSecondary(analysis: analysis, hasProximitySummary: !maskProximitySummary)
        } else {
            primary = ""
        }

        if !p1a, !maskProximitySummary {
            if let summary = proximitySummary(coverage: coverage, unit: input.coverageUnit) {
                if primary.isEmpty {
                    primary = summary
                } else if secondary == nil {
                    secondary = primary
                    primary = summary
                }
                showsSummary = true
            }
        }

        if input.queryTruncated {
            if primary.isEmpty {
                primary = ContentSearchText.truncatedDescription
            } else {
                primary = "\(primary) \(ContentSearchText.truncatedDescription)"
            }
        }

        actions.append(contentsOf: analysisActions(analysis: input.analysis, p1a: p1a))
        if input.refreshOffer {
            actions.append(.refresh)
        }
        if input.offersSaveAsCollection {
            actions.append(.saveAsCollection)
        }
        if !actions.contains(.details) {
            actions.append(.details)
        }
        actions.append(.clearContentSearch)
        actions = dedupeActions(actions)

        let spoken = spokenSummary(
            primary: primary,
            secondary: secondary,
            actions: actions,
            analysis: input.analysis
        )
        return NominalLine(
            primarySegment: primary,
            secondarySegment: secondary,
            showsProximitySummary: showsSummary,
            showsTransientSpinner: false,
            actions: actions,
            accessibilitySummary: spoken
        )
    }

    private static func proximitySummary(coverage: CoverageReport, unit: String) -> String? {
        guard coverage.entriesInView > 0 else { return nil }
        if coverage.shown < coverage.eligible {
            return ContentSearchText.Header.truncated(
                showing: coverage.shown,
                eligible: coverage.eligible,
                total: coverage.entriesInView,
                unit: unit
            )
        }
        return ContentSearchText.Header.allRanked(
            eligible: coverage.eligible,
            total: coverage.entriesInView,
            unit: unit
        )
    }

    private static func analysisLinePrimary(
        analysis: ContentSearchAnalysisPresentation,
        coverage: CoverageReport,
        p1a: Bool
    ) -> String {
        switch analysis {
        case .libraryOffline:
            return ContentSearchText.Analysis.libraryOffline
        case .autoStartPending(let seconds):
            if let seconds, seconds > 0 {
                return ContentSearchText.Analysis.autoStartCountdown(seconds: seconds)
            }
            return ContentSearchText.Analysis.autoStartScheduled
        case .notStarted(let remaining):
            if p1a { return ContentSearchText.lowShareMessage(percent: inputPercent(coverage)) }
            return ContentSearchText.Analysis.pendingInView(count: remaining)
        case .running(let done, let total, _):
            return ContentSearchText.Analysis.running(
                done: done.formatted(.number.locale(AppLocale.formatting)),
                total: total.formatted(.number.locale(AppLocale.formatting))
            )
        case .pausedByUser(let done, let total):
            return ContentSearchText.Analysis.pausedByUser(done: done, total: total)
        case .systemCondition(let reason, let running, let done, let total):
            if running {
                return ContentSearchText.Analysis.throttledWithReason(reason: reason, done: done, total: total)
            }
            return ContentSearchText.Analysis.systemPaused(reason: reason, done: done, total: total)
        case .complete:
            return ""
        case .modelUnavailable:
            return ""
        }
    }

    private static func analysisLineSecondary(
        analysis: ContentSearchAnalysisPresentation,
        hasProximitySummary: Bool
    ) -> String? {
        switch analysis {
        case .complete:
            return ContentSearchText.Analysis.finished
        case .running, .pausedByUser, .systemCondition, .autoStartPending, .notStarted:
            if hasProximitySummary { return nil }
            return nil
        case .libraryOffline, .modelUnavailable:
            return nil
        }
    }

    private static func analysisActions(
        analysis: ContentSearchAnalysisPresentation?,
        p1a: Bool
    ) -> [ContentSearchStatusAction] {
        guard let analysis else {
            if p1a { return [.analyze] }
            return []
        }
        var actions: [ContentSearchStatusAction] = []
        if analysis.showsAutoStartCancelButton { actions.append(.cancelAutoStart) }
        if analysis.showsPauseButton { actions.append(.pause) }
        if analysis.showsResumeButton { actions.append(.resume) }
        if analysis.showsResumeDespiteSystemButton { actions.append(.resumeDespiteSystem) }
        if analysis.showsAnalyzeButton || p1a { actions.append(.analyze) }
        if case .notStarted = analysis, !p1a { actions.append(.analyze) }
        return actions
    }

    private static func transientActions() -> [ContentSearchStatusAction] {
        [.details, .clearContentSearch]
    }

    private static func dedupeActions(_ actions: [ContentSearchStatusAction]) -> [ContentSearchStatusAction] {
        var seen = Set<ContentSearchStatusAction>()
        return actions.filter { seen.insert($0).inserted }
    }

    private static func inputPercent(_ coverage: CoverageReport) -> Int {
        ContentSearchText.lowSharePercent(eligible: coverage.eligible, inView: coverage.entriesInView) ?? 0
    }

    private static func spokenSummary(
        primary: String,
        secondary: String?,
        actions: [ContentSearchStatusAction],
        analysis: ContentSearchAnalysisPresentation?
    ) -> String {
        var parts: [String] = []
        if !primary.isEmpty { parts.append(primary) }
        if let secondary, !secondary.isEmpty { parts.append(secondary) }
        if let analysis { parts.append(analysis.accessibilityLabel) }
        for action in actions {
            parts.append(accessibilityLabel(for: action))
        }
        return parts.joined(separator: " ")
    }

    static func accessibilityLabel(for action: ContentSearchStatusAction) -> String {
        switch action {
        case .pause:
            return ContentSearchText.Analysis.pauseButtonAccessibility
        case .resume:
            return ContentSearchText.Analysis.resumeButtonAccessibility
        case .resumeDespiteSystem:
            return ContentSearchText.Analysis.resumeDespiteSystemAccessibility
        case .cancelAutoStart:
            return ContentSearchText.Analysis.autoStartCancelAccessibility
        case .analyze:
            return ContentSearchText.analyzeButtonAccessibility
        case .refresh:
            return ContentSearchText.Header.refreshButton
        case .details:
            return ContentSearchText.Header.detailsAccessibility
        case .clearContentSearch:
            return ContentSearchText.StatusLine.clearContentSearchAccessibility
        case .openSettings:
            return ContentSearchText.StatusLine.openSettingsAccessibility
        case .retrySearch:
            return ContentSearchText.StatusLine.retrySearchAccessibility
        case .saveAsCollection:
            return ContentSearchText.StatusLine.saveAsCollectionAccessibility
        }
    }
}

extension AppModel {
    var contentSearchStatusLineModel: ContentSearchStatusLineModel? {
        guard isContentSearchActive else { return nil }
        let queryTruncated: Bool
        if case let .result(query, _, _, _, _) = contentSearch {
            queryTruncated = query.truncated
        } else {
            queryTruncated = contentSearchController?.activeQueryTruncated == true
        }
        let lowShare: Int?
        if case let .result(_, coverage, _, _, _) = contentSearch {
            lowShare = ContentSearchText.lowSharePercent(eligible: coverage.eligible, inView: coverage.entriesInView)
        } else {
            lowShare = nil
        }
        let transientExplanation: String?
        let transientSpinner: Bool
        switch contentSearch {
        case .preparing, .searching:
            transientExplanation = contentSearchGridExplanation
            transientSpinner = true
        default:
            transientExplanation = nil
            transientSpinner = false
        }
        let input = ContentSearchStatusLineInput(
            contentSearch: contentSearch,
            coverage: contentSearchController?.lastCoverage,
            analysis: contentSearchAnalysisPresentation,
            weakMatch: contentSearchWeakMatchPresentation.map(ContentSearchL10n.WeakMatchPresentation.init),
            lowSharePercent: lowShare,
            refreshOffer: contentSearchNewlyAnalyzedPresentation != nil,
            transientExplanation: transientExplanation,
            transientShowsSpinner: transientSpinner,
            coverageUnit: contentSearchCoverageUnit,
            queryTruncated: queryTruncated,
            offersSaveAsCollection: { if case .result = contentSearch { return true } else { return false } }()
        )
        return ContentSearchStatusLineComposer.make(from: input)
    }
}