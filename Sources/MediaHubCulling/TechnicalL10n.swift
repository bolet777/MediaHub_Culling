import CullingCore
import CullingMedia
import Foundation

/// Textes techniques et construction de `TechnicalPresentation` (traduits via catalogue).
enum TechnicalL10n {
    static let sharpnessSymbol = "scope"
    static let luminanceSymbol = "sun.min"
    static let shadowSymbol = "circle.lefthalf.filled"
    static let highlightSymbol = "circle.righthalf.filled"

    static var title: String { L10n.text("TechnicalCopy.title") }
    static var readAction: String { L10n.text("TechnicalCopy.readAction") }
    static var runningAction: String { L10n.text("TechnicalCopy.runningAction") }
    static var rereadAction: String { L10n.text("TechnicalCopy.rereadAction") }
    static var cancelAction: String { L10n.text("TechnicalCopy.cancelAction") }
    static var detailsTitle: String { L10n.text("TechnicalCopy.detailsTitle") }
    static var waiting: String { L10n.text("TechnicalCopy.waiting") }
    static var absent: String { L10n.text("TechnicalCopy.absent") }
    static var failedLead: String { L10n.text("TechnicalCopy.failedLead") }
    static var stale: String { L10n.text("TechnicalCopy.stale") }
    static var notComparable: String { L10n.text("TechnicalCopy.notComparable") }
    static var automaticToggle: String { L10n.text("TechnicalCopy.automaticToggle") }
    static var automaticHelp: String { L10n.text("TechnicalCopy.automaticHelp") }
    static var sharpnessLabel: String { L10n.text("TechnicalCopy.sharpnessLabel") }
    static var shadowLabel: String { L10n.text("TechnicalCopy.shadowLabel") }
    static var highlightLabel: String { L10n.text("TechnicalCopy.highlightLabel") }
    static var luminanceChipLabel: String { L10n.text("TechnicalChip.luminanceLabel") }

    static var forbiddenWords: [String] { TechnicalForbiddenWords.list }

    static func readingActionTitle(_ action: TechnicalReadingAction) -> String {
        L10n.text(action.localizationKey)
    }

    static func refusal(_ refusal: TechnicalJobRules.Refusal) -> String {
        switch refusal {
        case .empty: return L10n.text("TechnicalCopy.refusal.empty")
        case let .tooMany(count): return L10n.text("TechnicalCopy.refusal.tooMany", count)
        case .alreadyRunning: return L10n.text("TechnicalCopy.refusal.alreadyRunning")
        case .libraryUnavailable: return L10n.text("TechnicalCopy.libraryUnavailable")
        }
    }

    static func progress(done: Int, total: Int) -> String {
        L10n.text("TechnicalCopy.progress", done, total)
    }

    static func failureNotice(code: String?, payload: String?, legacyDetail: String?) -> (notice: String, detail: String?, unsupported: Bool) {
        switch code {
        case "deepColor":
            return (L10n.text("TechnicalCopy.deepColorLimit"), nil, false)
        case "undetermined":
            return (L10n.text("TechnicalCopy.undeterminedLimit"), nil, false)
        case "multipleImages":
            return (L10n.text("TechnicalCopy.multipleImagesLimit"), nil, false)
        case "systemBranch":
            return (L10n.text("TechnicalCopy.systemBranchLimit"), nil, false)
        case "analysisBitmap":
            return (analysisBitmapMessage(payload: payload), nil, false)
        case "hdrRange":
            return (hdrRangeMessage(payload: payload), nil, false)
        case "unsupported":
            return (failedLead, legacyDetail, true)
        case "missing", "unreadable", "tooLarge", "changed":
            return (failedLead, legacyDetail ?? storedRefusal(code), false)
        default:
            let detail = legacyDetail ?? code ?? ""
            return (failedLead, detail.isEmpty ? nil : detail, code == "unsupported")
        }
    }

    private static func storedRefusal(_ code: String?) -> String? {
        guard let code else { return nil }
        switch code {
        case "missing": return L10n.text("TechnicalFailure.missing")
        case "unreadable": return L10n.text("TechnicalFailure.unreadable")
        case "unsupported": return L10n.text("TechnicalFailure.unsupported")
        case "tooLarge": return L10n.text("TechnicalFailure.tooLarge")
        case "changed": return L10n.text("TechnicalFailure.changed")
        default: return nil
        }
    }

    private static func analysisBitmapMessage(payload: String?) -> String {
        let (bits, gain) = parseAnalysisPayload(payload)
        let lead = bits.map { L10n.text("TechnicalCopy.analysisBitmapAnnounced", $0) }
            ?? L10n.text("TechnicalCopy.analysisBitmapLead")
        return gain ? L10n.text("TechnicalCopy.withGainNote", lead) : lead
    }

    private static func hdrRangeMessage(payload: String?) -> String {
        let gain = payload == "1"
        let lead = L10n.text("TechnicalCopy.hdrRangeLimit")
        return gain ? L10n.text("TechnicalCopy.withGainNote", lead) : lead
    }

    private static func parseAnalysisPayload(_ payload: String?) -> (bits: Int?, gain: Bool) {
        guard let payload, !payload.isEmpty else { return (nil, false) }
        let parts = payload.split(separator: "|", maxSplits: 1).map(String.init)
        let bits = parts.first.flatMap { $0.isEmpty ? nil : Int($0) }
        let gain = parts.count > 1 && parts[1] == "1"
        return (bits, gain)
    }

    static func sharpnessChip(_ badge: TechnicalChipRules.SharpnessBadge) -> String {
        switch badge {
        case .unevaluated: return L10n.text("TechnicalChip.sharpness.unevaluated")
        case .unavailable: return L10n.text("TechnicalChip.sharpness.unavailable")
        }
    }

    static func luminanceChip(_ badge: TechnicalChipRules.LuminanceBadge) -> String {
        switch badge {
        case .dark: return L10n.text("TechnicalChip.luminance.dark")
        case .middle: return L10n.text("TechnicalChip.luminance.middle")
        case .bright: return L10n.text("TechnicalChip.luminance.bright")
        }
    }

    static func toneChip(_ badge: TechnicalChipRules.ToneBadge) -> String {
        switch badge {
        case .none: return L10n.text("TechnicalChip.tone.none")
        case .few: return L10n.text("TechnicalChip.tone.few")
        case .some: return L10n.text("TechnicalChip.tone.some")
        case .large: return L10n.text("TechnicalChip.tone.large")
        }
    }

    static func varianceDetail(_ fact: TechnicalChipRules.VarianceFact) -> String {
        if fact.usable, let value = fact.value {
            return L10n.text("TechnicalCopy.varianceLine", compact(value))
        }
        return L10n.text("TechnicalCopy.varianceUnavailable")
    }

    static func percent(_ proportion: Double) -> String {
        let tenths = (proportion * 1000).rounded() / 10
        let digits = abs(tenths - tenths.rounded()) < 0.001 ? 0 : 1
        let number = tenths.formatted(.number.precision(.fractionLength(digits)).locale(AppLocale.formatting))
        return L10n.text("TechnicalCopy.percent", number)
    }

    static func compact(_ value: Double) -> String {
        let upper = value >= 100 ? 0 : 3
        return value.formatted(.number.precision(.fractionLength(0...upper)).locale(AppLocale.formatting))
    }

    static func luminanceValue(_ value: Double) -> String { format(value) }

    private static func format(_ value: Double) -> String {
        let digits = value >= 100 ? 0 : 3
        return value.formatted(.number.precision(.fractionLength(digits)).locale(AppLocale.formatting))
    }

    static func analyzedSize(width: Int, height: Int) -> String {
        L10n.text("TechnicalCopy.analyzedSize", width, height)
    }

    static func orientation(tag: Int?, applied: Bool) -> String {
        if applied, let tag {
            return L10n.text("TechnicalCopy.orientationApplied", tag)
        }
        return L10n.text("TechnicalCopy.orientationNone")
    }

    static func formula(_ formulaID: String) -> String {
        L10n.text("TechnicalCopy.formula", formulaID)
    }

    static func parameters(_ parameterID: String) -> String {
        L10n.text("TechnicalCopy.parameters", parameterID)
    }

    static func summary(sharpness label: String) -> String {
        L10n.text("TechnicalCopy.summarySharpness", label)
    }
}

enum TechnicalPresentationBuilder {
    static func make(
        record: TechnicalRecord?, waiting: Bool, fileSize: Int64?, fileMTime: TimeInterval?,
        acceptableParameterIDs: Set<String>? = nil
    ) -> TechnicalPresentation {
        if waiting {
            return status(TechnicalL10n.waiting, alert: false)
        }
        guard let record else {
            return status(TechnicalL10n.absent, alert: false)
        }
        guard let fileSize, let fileMTime,
              TechnicalJobRules.sameFile(size: record.inputSize, mtime: record.inputMTime, fileSize: fileSize, fileMTime: fileMTime)
        else {
            return status(TechnicalL10n.stale, alert: true)
        }
        switch record.state {
        case .failed:
            let described = TechnicalL10n.failureNotice(
                code: record.errorCode, payload: record.errorText, legacyDetail: legacyFailureDetail(record)
            )
            return status(described.notice, detail: described.detail, alert: true, unsupported: described.unsupported)
        case .ready:
            guard let mean = record.meanLuminance, let shadow = record.shadowProportion,
                  let highlight = record.highlightProportion,
                  let width = record.analyzedWidth, let height = record.analyzedHeight,
                  let luminanceBadge = TechnicalChipRules.luminanceBadge(mean),
                  let shadowBadge = TechnicalChipRules.toneBadge(shadow),
                  let highlightBadge = TechnicalChipRules.toneBadge(highlight)
            else {
                return status(TechnicalL10n.failedLead, alert: true)
            }
            if let acceptableParameterIDs, !acceptableParameterIDs.contains(record.parameterID) {
                return status(TechnicalL10n.stale, alert: true)
            }
            let sharpness = TechnicalChipRules.sharpnessBadge(record.laplacianVariance)
            var details: [String] = []
            if TechnicalChipRules.varianceIsUsable(record.laplacianVariance) {
                details.append(L10n.text("TechnicalChip.sharpnessAvailableLimit"))
            }
            details.append(contentsOf: [
                TechnicalL10n.varianceDetail(TechnicalChipRules.varianceFact(record.laplacianVariance)),
                L10n.text("TechnicalCopy.sharpnessCaption"),
                L10n.text("TechnicalChip.luminanceLimit"),
                L10n.text("TechnicalCopy.luminanceLine", TechnicalL10n.luminanceValue(mean)),
                L10n.text("TechnicalCopy.luminanceCaption"),
                L10n.text("TechnicalChip.toneLimit"),
                L10n.text("TechnicalCopy.shadowLine", TechnicalL10n.percent(shadow)),
                L10n.text("TechnicalCopy.shadowCaption"),
                L10n.text("TechnicalCopy.highlightLine", TechnicalL10n.percent(highlight)),
                L10n.text("TechnicalCopy.highlightCaption"),
                TechnicalL10n.analyzedSize(width: width, height: height),
                TechnicalL10n.orientation(tag: record.orientationTag, applied: record.orientationApplied),
                TechnicalL10n.formula(record.formulaID),
                TechnicalL10n.parameters(record.parameterID),
                L10n.text("TechnicalChip.versionLine"),
            ])
            if record.parameterID == TechnicalReading.heifParameterID || AnalysisRenderPolicy.isRenderIdentifier(record.parameterID) {
                details.append(L10n.text("TechnicalCopy.heifNotJpeg"))
            }
            if AnalysisRenderPolicy.isRenderIdentifier(record.parameterID) {
                details.append(L10n.text("TechnicalCopy.analysisRenderScope"))
            }
            details.append(L10n.text("TechnicalReading.statement"))
            let sharpnessLabel = TechnicalL10n.sharpnessChip(sharpness)
            return TechnicalPresentation(
                rows: [
                    TechnicalMeasureRow(symbol: TechnicalL10n.sharpnessSymbol, label: L10n.text("TechnicalCopy.sharpnessLabel"), value: sharpnessLabel),
                    TechnicalMeasureRow(symbol: TechnicalL10n.luminanceSymbol, label: L10n.text("TechnicalChip.luminanceLabel"), value: TechnicalL10n.luminanceChip(luminanceBadge)),
                    TechnicalMeasureRow(symbol: TechnicalL10n.shadowSymbol, label: L10n.text("TechnicalCopy.shadowLabel"), value: TechnicalL10n.toneChip(shadowBadge)),
                    TechnicalMeasureRow(symbol: TechnicalL10n.highlightSymbol, label: L10n.text("TechnicalCopy.highlightLabel"), value: TechnicalL10n.toneChip(highlightBadge)),
                ],
                notice: nil, noticeDetail: nil,
                details: details,
                showsNumbers: true,
                summary: TechnicalL10n.summary(sharpness: sharpnessLabel),
                noticeIsAlert: false
            )
        }
    }

    private static func legacyFailureDetail(_ record: TechnicalRecord) -> String? {
        guard let raw = record.errorText, !raw.isEmpty, !raw.contains("|") else { return nil }
        return raw
    }

    private static func status(
        _ notice: String, detail: String? = nil, alert: Bool, unsupported: Bool = false
    ) -> TechnicalPresentation {
        TechnicalPresentation(
            rows: [], notice: notice, noticeDetail: detail, details: [],
            showsNumbers: false, summary: notice, noticeIsAlert: alert,
            noticeMarksUnsupportedFormat: unsupported
        )
    }
}
