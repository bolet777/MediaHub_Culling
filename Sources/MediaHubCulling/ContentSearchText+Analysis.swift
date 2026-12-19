import CullingCore
import CullingMedia
import Foundation

extension ContentSearchText {
    enum Analysis {
        static var modelUnavailable: String { L10n.text("ContentSearchText.Analysis.modelUnavailable") }
        static var modelUnavailableAccessibility: String {
            L10n.text("ContentSearchText.Analysis.modelUnavailableAccessibility")
        }
        static var catalogUnavailable: String { L10n.text("ContentSearchText.Analysis.catalogUnavailable") }
        static var catalogUnavailableAccessibility: String {
            L10n.text("ContentSearchText.Analysis.catalogUnavailableAccessibility")
        }
        static var libraryAccessLost: String { L10n.text("ContentSearchText.Analysis.libraryAccessLost") }
        static var libraryAccessLostAccessibility: String {
            L10n.text("ContentSearchText.Analysis.libraryAccessLostAccessibility")
        }
        static var libraryOffline: String { L10n.text("ContentSearchText.Analysis.libraryOffline") }
        static var libraryOfflineAccessibility: String {
            L10n.text("ContentSearchText.Analysis.libraryOfflineAccessibility")
        }
        static var autoStartScheduled: String { L10n.text("ContentSearchText.Analysis.autoStartScheduled") }
        static var autoStartAccessibility: String { L10n.text("ContentSearchText.Analysis.autoStartAccessibility") }
        static func autoStartCountdown(seconds: Int) -> String {
            L10n.text("ContentSearchText.Analysis.autoStartCountdown", seconds)
        }
        static var autoStartCancel: String { L10n.text("ContentSearchText.Analysis.autoStartCancel") }
        static var autoStartCancelAccessibility: String {
            L10n.text("ContentSearchText.Analysis.autoStartCancelAccessibility")
        }
        static var etaUnavailable: String { L10n.text("ContentSearchText.Analysis.etaUnavailable") }
        static var etaBeyond24Hours: String { L10n.text("ContentSearchText.Analysis.etaBeyond24Hours") }
        static var completeInView: String { L10n.text("ContentSearchText.Analysis.completeInView") }
        static var completeAccessibility: String { L10n.text("ContentSearchText.Analysis.completeAccessibility") }
        static var notStartedAccessibility: String { L10n.text("ContentSearchText.Analysis.notStartedAccessibility") }

        static func running(done: String, total: String) -> String {
            L10n.text("ContentSearchText.Analysis.running", done, total)
        }
        static var runningUnknownTotal: String { L10n.text("ContentSearchText.Analysis.runningUnknownTotal") }
        static func notStarted(count: Int) -> String {
            notStarted(remaining: count)
        }
        static func notStarted(remaining: Int) -> String {
            let number = remaining.formatted(.number.locale(AppLocale.formatting))
            if remaining > 1 {
                return L10n.text("ContentSearchText.Analysis.notStarted.many", number)
            }
            return L10n.text("ContentSearchText.Analysis.notStarted.one", number)
        }

        static func pendingInView(count: Int) -> String {
            if count > 1 {
                let number = count.formatted(.number.locale(AppLocale.formatting))
                return L10n.text("ContentSearchText.Analysis.pendingInView.many", number)
            }
            return L10n.text("ContentSearchText.Analysis.pendingInView.one")
        }
        static func runningProgress(done: Int, total: Int, eta: ContentSearchAnalysisETA) -> String {
            let doneText = done.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            let etaPart = eta.phrase
            if case .unavailable = eta {
                return L10n.text("ContentSearchText.Analysis.runningProgress.unavailable", doneText, totalText)
            }
            if case .cappedBeyond24Hours = eta {
                return L10n.text("ContentSearchText.Analysis.runningProgress.beyond24Hours", doneText, totalText)
            }
            return L10n.text("ContentSearchText.Analysis.runningProgress.estimated", doneText, totalText, etaPart)
        }
        static func pausedByUser(done: Int, total: Int) -> String {
            if total > 0 {
                let doneText = done.formatted(.number.locale(AppLocale.formatting))
                let totalText = total.formatted(.number.locale(AppLocale.formatting))
                return L10n.text("ContentSearchText.Analysis.pausedByUser.withProgress", doneText, totalText)
            }
            return paused
        }
        static func etaPhrase(seconds: TimeInterval) -> String {
            let rounded = humanRoundedETA(seconds: seconds)
            if rounded.hours > 0 {
                if rounded.minutes > 0 {
                    return L10n.text(
                        "ContentSearchText.Analysis.etaPhrase.hoursMinutes",
                        rounded.hours,
                        rounded.minutes
                    )
                }
                return L10n.text("ContentSearchText.Analysis.etaPhrase.hoursOnly", rounded.hours)
            }
            if rounded.minutes > 0 { return L10n.text("ContentSearchText.Analysis.etaPhrase.minutes", rounded.minutes) }
            return L10n.text("ContentSearchText.Analysis.etaPhrase.minutes", max(1, rounded.minutes))
        }
        private static func humanRoundedETA(seconds: TimeInterval) -> (hours: Int, minutes: Int) {
            let totalMinutes: Int
            if seconds > 600 {
                totalMinutes = Int(ceil(seconds / 60))
            } else {
                totalMinutes = max(1, Int(ceil(seconds / 60)))
            }
            return (totalMinutes / 60, totalMinutes % 60)
        }
        static func systemPaused(reason: SystemThrottleReason, done: Int?, total: Int?) -> String {
            let reasonText = shortReason(reason)
            guard let done, let total, total > 0 else {
                return L10n.text("ContentSearchText.Analysis.systemPaused.base", reasonText)
            }
            let doneText = done.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            return L10n.text("ContentSearchText.Analysis.systemPaused.withProgress", reasonText, doneText, totalText)
        }
        static func throttledWithReason(reason: SystemThrottleReason, done: Int?, total: Int?) -> String {
            let reasonText = shortReason(reason)
            guard let done, let total, total > 0 else {
                return L10n.text("ContentSearchText.Analysis.throttledWithReason.base", reasonText)
            }
            let doneText = done.formatted(.number.locale(AppLocale.formatting))
            let totalText = total.formatted(.number.locale(AppLocale.formatting))
            return L10n.text(
                "ContentSearchText.Analysis.throttledWithReason.withProgress",
                reasonText,
                doneText,
                totalText
            )
        }
        static func systemPausedAccessibility(reason: SystemThrottleReason) -> String {
            L10n.text("ContentSearchText.Analysis.systemPausedAccessibility", shortReason(reason))
        }
        static func libraryWideProgress(percent: Int) -> String {
            L10n.text("ContentSearchText.Analysis.libraryWideProgress", percent)
        }
        static func libraryWideProgressAccessibility(percent: Int) -> String {
            L10n.text("ContentSearchText.Analysis.libraryWideProgressAccessibility", percent)
        }
        private static func shortReason(_ reason: SystemThrottleReason) -> String {
            switch reason {
            case .thermalFair, .thermalSerious, .thermalCritical, .higherPriorityWork:
                return L10n.text("ContentSearchText.Analysis.shortReason.thermal")
            case .batteryLow:
                return L10n.text("ContentSearchText.Analysis.shortReason.batteryLow")
            case .batteryPolicy:
                return L10n.text("ContentSearchText.Analysis.shortReason.batteryPolicy")
            case .batteryPowerSaving:
                return L10n.text("ContentSearchText.Analysis.shortReason.batteryPowerSaving")
            }
        }
        static var finished: String { L10n.text("ContentSearchText.Analysis.finished") }
        static var paused: String { L10n.text("ContentSearchText.Analysis.paused") }
        static var pausedAccessibility: String { L10n.text("ContentSearchText.Analysis.pausedAccessibility") }
        static var runningAccessibility: String { L10n.text("ContentSearchText.Analysis.runningAccessibility") }
        static var throttled: String { L10n.text("ContentSearchText.Analysis.throttled") }
        static var throttledAccessibility: String { L10n.text("ContentSearchText.Analysis.throttledAccessibility") }
        static var pausedBatteryLow: String { L10n.text("ContentSearchText.Analysis.pausedBatteryLow") }
        static var pausedThermal: String { L10n.text("ContentSearchText.Analysis.pausedThermal") }
        static var pausedBatteryPolicy: String { L10n.text("ContentSearchText.Analysis.pausedBatteryPolicy") }
        static var pausedPowerSaving: String { L10n.text("ContentSearchText.Analysis.pausedPowerSaving") }
        static func pausedProgress(done: String, total: String) -> String {
            L10n.text("ContentSearchText.Analysis.pausedProgress", done, total)
        }
        static var pauseButton: String { L10n.text("ContentSearchText.Analysis.pauseButton") }
        static var pauseButtonAccessibility: String { L10n.text("ContentSearchText.Analysis.pauseButtonAccessibility") }
        static var resumeButton: String { L10n.text("ContentSearchText.Analysis.resumeButton") }
        static var resumeButtonAccessibility: String { L10n.text("ContentSearchText.Analysis.resumeButtonAccessibility") }
        static var resumeDespiteSystemButton: String { L10n.text("ContentSearchText.Analysis.resumeDespiteSystemButton") }
        static var resumeDespiteSystemAccessibility: String {
            L10n.text("ContentSearchText.Analysis.resumeDespiteSystemAccessibility")
        }
        static var resumeDespiteSystemWarning: String {
            L10n.text("ContentSearchText.Analysis.resumeDespiteSystemWarning")
        }

        static func message(for reason: SystemThrottleReason) -> String {
            systemPaused(reason: reason, done: nil, total: nil)
        }
    }

    /// Part des photos analysées dans la vue, en dessous de 20 %. `nil` sinon.
    static func lowSharePercent(eligible: Int, inView total: Int) -> Int? {
        guard total > 0, eligible * 5 < total else { return nil }
        if eligible == 0 { return 0 }
        return max(1, Int((Double(eligible) / Double(total) * 100).rounded()))
    }

    static func lowShareMessage(percent: Int) -> String {
        L10n.text("ContentSearchText.lowShareMessage", percent)
    }
}
