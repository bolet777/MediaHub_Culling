import CullingMedia
import Foundation

/// États agrégés S0–S6 + attente démarrage auto ([contracts/etat-analyse.md](../../specs/044-analyse-arriere-plan/contracts/etat-analyse.md)).
enum ContentSearchAnalysisPresentation: Equatable {
    case modelUnavailable
    case libraryOffline
    case autoStartPending(secondsRemaining: Int?)
    case notStarted(remaining: Int)
    case running(done: Int, total: Int, eta: ContentSearchAnalysisETA)
    case pausedByUser(done: Int, total: Int)
    case systemCondition(reason: SystemThrottleReason, running: Bool, done: Int?, total: Int?)
    case complete

    struct Input {
        var contentSearchActive: Bool
        var modelReady: Bool
        var libraryOnline: Bool
        var userPaused: Bool
        var autoAnalyzeEnabled: Bool
        var autoStartSecondsRemaining: Int?
        var indexingPhase: SemanticIndexingStatus.Phase
        var systemPauseReason: SystemThrottleReason?
        var systemThrottleReason: SystemThrottleReason?
        var progressSnapshot: (done: Int, total: Int)?
        var remainingInView: Int?
        var eta: ContentSearchAnalysisETA
    }

    static func make(from input: Input) -> ContentSearchAnalysisPresentation? {
        guard input.contentSearchActive else { return nil }
        if !input.modelReady { return .modelUnavailable }
        if !input.libraryOnline { return .libraryOffline }

        if input.userPaused {
            let snap = input.progressSnapshot
            return .pausedByUser(done: snap?.done ?? 0, total: snap?.total ?? 0)
        }

        if let pause = input.systemPauseReason {
            let snap = input.progressSnapshot
            return .systemCondition(
                reason: pause,
                running: false,
                done: snap?.done,
                total: snap?.total
            )
        }

        switch input.indexingPhase {
        case let .running(done, total), let .encoding(_, done, total):
            if let throttle = input.systemThrottleReason {
                return .systemCondition(reason: throttle, running: true, done: done, total: total)
            }
            return .running(done: done, total: total, eta: input.eta)
        case .idle:
            if let remaining = input.autoStartSecondsRemaining, input.autoAnalyzeEnabled, (input.remainingInView ?? 0) > 0 {
                return .autoStartPending(secondsRemaining: remaining > 0 ? remaining : nil)
            }
            if let remaining = input.remainingInView, remaining > 0 {
                return .notStarted(remaining: remaining)
            }
            return .complete
        }
    }

    var primaryStatusText: String {
        switch self {
        case .modelUnavailable:
            return ContentSearchText.Analysis.modelUnavailable
        case .libraryOffline:
            return ContentSearchText.Analysis.libraryOffline
        case let .autoStartPending(seconds):
            if let seconds, seconds > 0 {
                return ContentSearchText.Analysis.autoStartCountdown(seconds: seconds)
            }
            return ContentSearchText.Analysis.autoStartScheduled
        case let .notStarted(remaining):
            return ContentSearchText.Analysis.notStarted(remaining: remaining)
        case let .running(done, total, eta):
            return ContentSearchText.Analysis.runningProgress(done: done, total: total, eta: eta)
        case let .pausedByUser(done, total):
            return ContentSearchText.Analysis.pausedByUser(done: done, total: total)
        case let .systemCondition(reason, running, done, total):
            if running {
                return ContentSearchText.Analysis.throttledWithReason(reason: reason, done: done, total: total)
            }
            return ContentSearchText.Analysis.systemPaused(reason: reason, done: done, total: total)
        case .complete:
            return ContentSearchText.Analysis.completeInView
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .running:
            return ContentSearchText.Analysis.runningAccessibility
        case .pausedByUser:
            return ContentSearchText.Analysis.pausedAccessibility
        case let .systemCondition(reason, running, _, _):
            return running
                ? ContentSearchText.Analysis.throttledAccessibility
                : ContentSearchText.Analysis.systemPausedAccessibility(reason: reason)
        case .autoStartPending:
            return ContentSearchText.Analysis.autoStartAccessibility
        case .notStarted:
            return ContentSearchText.Analysis.notStartedAccessibility
        case .complete:
            return ContentSearchText.Analysis.completeAccessibility
        case .modelUnavailable:
            return ContentSearchText.Analysis.modelUnavailableAccessibility
        case .libraryOffline:
            return ContentSearchText.Analysis.libraryOfflineAccessibility
        }
    }

    var showsAnalyzeButton: Bool {
        switch self {
        case .notStarted, .autoStartPending:
            return true
        case .libraryOffline, .modelUnavailable, .complete:
            return false
        case .pausedByUser, .systemCondition, .running:
            return false
        }
    }

    var showsPauseButton: Bool {
        if case .running = self { return true }
        if case let .systemCondition(_, running, _, _) = self, running { return true }
        return false
    }

    var showsResumeButton: Bool {
        if case .pausedByUser = self { return true }
        return false
    }

    var showsResumeDespiteSystemButton: Bool {
        if case let .systemCondition(_, running, _, _) = self, !running { return true }
        return false
    }

    var showsAutoStartCancelButton: Bool {
        if case let .autoStartPending(seconds) = self, let seconds, seconds > 0 { return true }
        return false
    }

    var suppressesLowShareAndNotAnalyzedLines: Bool {
        switch self {
        case .modelUnavailable, .libraryOffline:
            return false
        default:
            return true
        }
    }
}

enum ContentSearchAnalysisETA: Equatable {
    case unavailable
    case cappedBeyond24Hours
    case seconds(TimeInterval)

    static let maxDisplaySeconds: TimeInterval = 24 * 3600

    static func from(estimatedSeconds: TimeInterval?) -> ContentSearchAnalysisETA {
        guard let estimatedSeconds else { return .unavailable }
        if estimatedSeconds > maxDisplaySeconds { return .cappedBeyond24Hours }
        return .seconds(estimatedSeconds)
    }

    var phrase: String {
        switch self {
        case .unavailable:
            return ContentSearchText.Analysis.etaUnavailable
        case .cappedBeyond24Hours:
            return ContentSearchText.Analysis.etaBeyond24Hours
        case let .seconds(value):
            return ContentSearchText.Analysis.etaPhrase(seconds: value)
        }
    }
}