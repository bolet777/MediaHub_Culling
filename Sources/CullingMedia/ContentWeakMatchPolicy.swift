import CullingCore
import Foundation

/// Politique pure sur les scores du classement courant (jamais persistée).
public enum ContentWeakMatchPolicy {
    /// Part minimale E/T pour autoriser le bandeau faible ([contracts/interface.md](specs/046-rien-ne-ressort/contracts/interface.md)).
    public static let minimumEligibleShareForWeakBanner: Double = 0.20

    /// Conservé pour tests/repli documentaire ; la production 046 utilise le seuil absolu seul (règle C-S en cosinus).
    public static let minimumEligibleForRelativeGap: Int = 10

    /// τ_s — seuil sur le meilleur cosinus s₁. Provisoire : à revalider sur Librairie_Amateur ([measures.md](specs/046-rien-ne-ressort/measures.md) M3/M4).
    /// Équiv. C-S ≈ p₁ &lt; 0,03 (sigmoïde msiglip) sans lier l'app à logit_scale/logit_bias.
    public static let absoluteBestScoreThreshold: Double = 0.085

    /// Non utilisé en production (C-H1 écarté) ; conservé pour opt-in mesures.
    public static let relativeTop10GapThreshold: Double = 0.0065

  /// Incrémenter à chaque recalibrage ([data-model.md](specs/046-rien-ne-ressort/data-model.md)).
    public static let calibrationRevision = "046-provisoire-2026-12-11"

    /// `scores` = cosinus décroissants (rang 1 en premier). Pure, déterministe.
    public static func evaluate(
        scores: [Double],
        eligibleInView eligible: Int,
        entriesInView total: Int
    ) -> ContentMatchStrength {
        _ = eligible
        _ = total
        guard let s1 = scores.first else { return .weak }
        #if DEBUG
        weakMatchDebugLogIfEnabled(scores: scores, eligible: eligible, total: total, verdict: s1 < absoluteBestScoreThreshold ? .weak : .clear)
        #endif
        return s1 < absoluteBestScoreThreshold ? .weak : .clear
    }

    #if DEBUG
    private static func weakMatchDebugLogIfEnabled(
        scores: [Double],
        eligible: Int,
        total: Int,
        verdict: ContentMatchStrength
    ) {
        guard ProcessInfo.processInfo.environment["MEDIAHUB_WEAK_MATCH_DEBUG"] == "1" else { return }
        let s10 = scores.count >= 10 ? scores[9] : scores.last ?? 0
        let label = verdict == .weak ? "weak" : "clear"
        fputs(
            "weak-match s1=\(String(format: "%.5f", scores[0])) s10=\(String(format: "%.5f", s10)) \(label) E=\(eligible) T=\(total)\n",
            stderr
        )
    }
    #endif
}

/// Fenêtre d'affichage au-delà du cut interne ([data-model.md](specs/046-rien-ne-ressort/data-model.md)).
public struct ContentSearchDisplayWindow: Equatable, Sendable {
    public var rankedLimit: Int
    public var visibleCount: Int
    public var eligibleCount: Int

    public init(eligibleCount: Int, visibleCount: Int, rankedLimit: Int = SearchCut.limit) {
        self.eligibleCount = eligibleCount
        self.rankedLimit = rankedLimit
        self.visibleCount = min(visibleCount, eligibleCount)
    }

    public var canShowMore: Bool {
        visibleCount < min(eligibleCount, rankedCap)
    }

    private var rankedCap: Int {
        eligibleCount
    }

    public mutating func showTwoHundredMore() {
        visibleCount = min(eligibleCount, visibleCount + SearchCut.limit)
    }

    public static func initial(eligible: Int) -> ContentSearchDisplayWindow {
        ContentSearchDisplayWindow(
            eligibleCount: eligible,
            visibleCount: min(eligible, SearchCut.limit)
        )
    }
}

public enum ContentSearchWeakMatchPresentation: Equatable, Sendable {
    public struct Output: Equatable, Sendable {
        public var bannerTitle: String?
        public var bannerSubtitle: String?
        public var showDespiteWeakMatchButton: Bool
        public var gridDimmedForWeakMatch: Bool

        public init(
            bannerTitle: String?,
            bannerSubtitle: String?,
            showDespiteWeakMatchButton: Bool,
            gridDimmedForWeakMatch: Bool
        ) {
            self.bannerTitle = bannerTitle
            self.bannerSubtitle = bannerSubtitle
            self.showDespiteWeakMatchButton = showDespiteWeakMatchButton
            self.gridDimmedForWeakMatch = gridDimmedForWeakMatch
        }
    }

    public static func make(
        matchStrength: ContentMatchStrength,
        coverage: CoverageReport,
        showDespiteWeakMatch: Bool
    ) -> Output {
        let share = coverage.entriesInView > 0
            ? Double(coverage.eligible) / Double(coverage.entriesInView)
            : 0
        let coverageAllowsWeakBanner = share >= ContentWeakMatchPolicy.minimumEligibleShareForWeakBanner

        guard matchStrength == .weak, coverageAllowsWeakBanner else {
            return Output(
                bannerTitle: nil,
                bannerSubtitle: nil,
                showDespiteWeakMatchButton: false,
                gridDimmedForWeakMatch: false
            )
        }

        let dimmed = !showDespiteWeakMatch
        return Output(
            bannerTitle: ContentSearchWeakMatchText.bannerTitle,
            bannerSubtitle: ContentSearchWeakMatchText.bannerSubtitle,
            showDespiteWeakMatchButton: dimmed,
            gridDimmedForWeakMatch: dimmed
        )
    }
}

/// Textes bandeau faible (interface MediaHubCulling les réexporte via ContentSearchText.WeakMatch).
public enum ContentSearchWeakMatchText {
    public static let bannerTitle = "Aucune photo ne ressort nettement pour cette requête."
    public static let bannerSubtitle = "Les photos ci-dessous sont les plus proches de votre description."
    public static let showDespiteButton = "Afficher quand même"
    public static let showDespiteAccessibility = "Afficher quand même les photos les plus proches."
    public static let gridAttenuatedAccessibility = "Résultat atténué"
    public static let showTwoHundredMore = "Afficher 200 de plus"
    public static let showTwoHundredMoreAccessibility = "Afficher deux cents photos de plus par proximité."

    public static var bannerAccessibility: String {
        [bannerTitle, bannerSubtitle].joined(separator: " ")
    }
}