import CullingCore
import CullingMedia
import Foundation

/// Lignes opt-in slice 046 (hors `Sources/`, mesures seulement).
public enum ContentWeakMatchMeasureSupport {
    public enum LabelKind: String, Sendable {
        case positive
        case negative
        case ambiguous
        case unlabeled
    }

    public enum CandidateRule: String, CaseIterable, Sendable {
        case cA1 = "C-A1"
        case cA2 = "C-A2"
        case cR1 = "C-R1"
        case cR2 = "C-R2"
        case cR3 = "C-R3"
        case cH1 = "C-H1"
        case cH2 = "C-H2"
        /// z₁ normalisé sur tous les scores éligibles de la vue.
        case cZ = "C-Z"
        /// C-Z + écart z₁−z₁₀ (analogue C-H1).
        case cZH = "C-ZH"
        /// sigmoïde SigLIP sur s₁ (cosinus L2).
        case cS = "C-S"
    }

    /// Règles comparées pour la recommandation outillage (hors PORTE T004).
    public static let primaryComparisonRules: [CandidateRule] = [.cH1, .cZ, .cZH, .cS]

    public struct RuleContext: Sendable {
        public var scoresDescending: [Double]
        public var eligible: Int
        public var s1: Double
        public var gap1_10: Double
        public var z1: Double
        public var z10: Double
        public var p1: Double

        public init(
            scoresDescending: [Double],
            eligible: Int,
            s1: Double,
            gap1_10: Double,
            z1: Double,
            z10: Double,
            p1: Double
        ) {
            self.scoresDescending = scoresDescending
            self.eligible = eligible
            self.s1 = s1
            self.gap1_10 = gap1_10
            self.z1 = z1
            self.z10 = z10
            self.p1 = p1
        }
    }

    struct RankedHit: Sendable {
        var relativePath: String
        var score: Float
        var rank: Int
    }

    public struct QueryMeasureRow: Sendable {
        public var query: String
        public var labelKind: LabelKind
        public var eligible: Int
        public var entriesInView: Int
        public var k: Int
        public var scoresDescending: [Double]
        public var top50Paths: [String]
        public var s1: Double
        public var s10: Double
        public var s50: Double
        public var s200: Double
        public var medianTopK: Double
        public var stdevTopK: Double
        public var gap1_10: Double
        public var muQ: Double
        public var sigmaQ: Double
        public var z1: Double
        public var z10: Double
        public var p1: Double
        public var ruleWeak: [CandidateRule: Bool]

        public init(
            query: String,
            labelKind: LabelKind,
            eligible: Int,
            entriesInView: Int,
            k: Int,
            scoresDescending: [Double],
            top50Paths: [String],
            s1: Double,
            s10: Double,
            s50: Double,
            s200: Double,
            medianTopK: Double,
            stdevTopK: Double,
            gap1_10: Double,
            muQ: Double,
            sigmaQ: Double,
            z1: Double,
            z10: Double,
            p1: Double,
            ruleWeak: [CandidateRule: Bool]
        ) {
            self.query = query
            self.labelKind = labelKind
            self.eligible = eligible
            self.entriesInView = entriesInView
            self.k = k
            self.scoresDescending = scoresDescending
            self.top50Paths = top50Paths
            self.s1 = s1
            self.s10 = s10
            self.s50 = s50
            self.s200 = s200
            self.medianTopK = medianTopK
            self.stdevTopK = stdevTopK
            self.gap1_10 = gap1_10
            self.muQ = muQ
            self.sigmaQ = sigmaQ
            self.z1 = z1
            self.z10 = z10
            self.p1 = p1
            self.ruleWeak = ruleWeak
        }
    }

    public struct ProbeThresholds: Sendable {
        public var tauAbs: Double
        public var tauGap: Double
        public var tauRatio: Double
        public var tauStep: Double
        public var tauZ: Double
        public var tauZGap: Double
        public var tauP: Double
        public var negativeMedianS1: Double
        public var note: String

        public init(
            tauAbs: Double,
            tauGap: Double,
            tauRatio: Double,
            tauStep: Double,
            tauZ: Double,
            tauZGap: Double,
            tauP: Double,
            negativeMedianS1: Double,
            note: String
        ) {
            self.tauAbs = tauAbs
            self.tauGap = tauGap
            self.tauRatio = tauRatio
            self.tauStep = tauStep
            self.tauZ = tauZ
            self.tauZGap = tauZGap
            self.tauP = tauP
            self.negativeMedianS1 = negativeMedianS1
            self.note = note
        }
    }

    public struct ThresholdSweepRow: Sendable {
        public var rule: CandidateRule
        public var quantileLabel: String
        public var threshold: Double
        public var falseNothing: Double
        public var falseSomething: Double
    }

    public struct FalseRates: Sendable {
        public var falseNothing: [CandidateRule: Double]
        public var falseSomething: [CandidateRule: Double]
        public var positiveLabeled: Int
        public var negativeLabeled: Int
    }

    struct LabeledPhotoRank: Sendable {
        var relativePath: String
        var rank: Int?
    }

    struct RankingOutput: Sendable {
        var rows: [QueryMeasureRow]
        var topPathsByQuery: [String: [RankedHit]]
        var positiveLabelRanks: [String: [LabeledPhotoRank]]
        var coverageFraction: Double
        var analyzedEligible: Int
        var totalEntries: Int
        var vectorSpaceID: String
        var probe: ProbeThresholds
        var falseRates: FalseRates?
        var thresholdSweeps: [ThresholdSweepRow]
        var recommendedRule: String
        var labelsProvisional: Bool
    }

    public static func resolveLabelsPath(explicit: String?) -> (path: String, provisional: Bool) {
        let repo = WeakMatchRealLibrarySession.repoRoot()
        if let explicit, !explicit.isEmpty {
            return (explicit, explicit.contains("provisoires"))
        }
        let preferred = repo.appendingPathComponent("specs/046-rien-ne-ressort/outils/labels-046-testmediahub.json")
        if FileManager.default.fileExists(atPath: preferred.path) {
            return (preferred.path, false)
        }
        let prov = repo.appendingPathComponent("specs/046-rien-ne-ressort/outils/labels-provisoires-046.json")
        return (prov.path, true)
    }

    // MARK: - Labels

    static func loadLabels(from path: String?) -> [String: [String]]? {
        guard let path, !path.isEmpty else { return nil }
        let url = URL(fileURLWithPath: path)
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: [String]]
        else { return nil }
        return json
    }

    static func labelKind(query: String, labels: [String: [String]]?) -> LabelKind {
        guard let labels else { return .unlabeled }
        guard let expected = labels[query] else { return .unlabeled }
        return expected.isEmpty ? .negative : .positive
    }

    static func defaultQueries() -> [String] {
        [
            "chien", "chat", "plage", "neige", "voiture", "bébé",
            "gâteau d'anniversaire", "montagne", "coucher de soleil",
            "repas au restaurant", "fleurs", "vélo",
            "éléphant", "hélicoptère", "pyramide", "astronaute",
        ]
    }

    static func loadQueries(from file: URL?) throws -> [String] {
        if let file {
            let text = try String(contentsOf: file, encoding: .utf8)
            let lines = text.split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !$0.hasPrefix("#") }
            if !lines.isEmpty { return lines }
        }
        return defaultQueries()
    }

    // MARK: - Ranking

    static func rankQueries(
        queries: [String],
        connection: WeakMatchRealLibrarySession.Connection,
        packageRoot: URL,
        labels: [String: [String]]?
    ) async throws -> RankingOutput {
        try await WeakMatchRealLibrarySession.ensureV2IndexIfNeeded(
            connection: connection,
            packageRoot: packageRoot
        )
        let bundle = try SemanticModelBundle.loadProductionImageWeights(from: packageRoot)
        let space = bundle.vectorSpace
        let textBundle = try SemanticTextBundle.load(from: packageRoot, pairedImageSpace: space)
        let textEncoder = try CoreMLSemanticTextEncoder(bundle: textBundle, clock: SteppingSemanticTextEncoderClock())
        let tokenizer = try await MSigLIPTokenizer.load(from: textBundle)

        let catalog = connection.catalog
        let library = connection.library
        let libraryRoot = connection.libraryRoot
        let photos = try catalog.photos(inLibrary: library.id)
            .sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
        let pairs = try catalog.capturePairs(inLibrary: library.id)
        let entries = BrowsePublication.entries(orderedPhotos: photos, pairs: pairs)
        let photosByID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        let context = SemanticEmbeddingServeContext(
            activeVectorSpaceID: space.id,
            visibleLibraryIDs: [library.id]
        )
        let catalogInstanceID = try catalog.catalogInstanceID()
        let index = try SemanticIndex.openOrCreate(catalog: catalog, activeVectorSpace: space)
        defer { try? index.shutDown() }
        let token = try index.corpusInvalidationToken(libraryID: library.id, vectorSpaceID: space.id)
        let corpus = try SemanticSearchCorpus.build(
            index: index,
            catalogInstanceID: catalogInstanceID,
            libraryID: library.id,
            vectorSpace: space
        )

        var rows: [QueryMeasureRow] = []
        var topByQuery: [String: [RankedHit]] = [:]
        var positiveLabelRanks: [String: [LabeledPhotoRank]] = [:]

        let allowedRows = try eligibleRowSet(
            entries: entries,
            corpus: corpus,
            index: index,
            photosByID: photosByID,
            context: context
        )

        for query in queries {
            let ids = try tokenizer.encode(query).ids
            let queryVector = try await textEncoder.encode(ids: ids)
            let (ranked, coverage) = try ContentRanking.rank(
                entries: entries,
                corpus: corpus,
                index: index,
                photosByID: photosByID,
                pairs: pairs,
                queryVector: queryVector,
                context: context,
                space: space
            )
            let scores = ranked.map { Double($0.score) }
            let stats = scoreFeatures(scores: scores, eligible: coverage.eligible)
            let fullScan = ExactScan.topK(
                corpus: corpus,
                query: queryVector,
                allowedRows: allowedRows,
                k: coverage.eligible
            )
            let corpusScores = fullScan.map { Double($0.score) }
            let corpusMuSigma = meanAndPopulationStdev(corpusScores)
            let z1 = normalizedZ(score: stats.s1, mean: corpusMuSigma.mean, stdev: corpusMuSigma.stdev)
            let z10 = normalizedZ(score: stats.s10, mean: corpusMuSigma.mean, stdev: corpusMuSigma.stdev)
            let p1 = MSigLIPSigmoidCalibration.probability(cosine: stats.s1)
            let pathAt: (RankedEntry) -> String? = { entry in
                photosByID[entry.entryIdentity]?.relativePath
            }
            let hits: [RankedHit] = ranked.prefix(30).enumerated().compactMap { offset, entry in
                guard let rel = pathAt(entry) else { return nil }
                return RankedHit(relativePath: rel, score: entry.score, rank: offset + 1)
            }
            let top50 = ranked.prefix(50).compactMap { pathAt($0) }
            topByQuery[query] = hits
            if let labels, let expected = labels[query], !expected.isEmpty {
                var rankByPath: [String: Int] = [:]
                for (offset, entry) in ranked.enumerated() {
                    if let rel = pathAt(entry) { rankByPath[rel] = offset + 1 }
                }
                positiveLabelRanks[query] = expected.map { LabeledPhotoRank(relativePath: $0, rank: rankByPath[$0]) }
            }
            let ruleWeak = CandidateRule.allCases.reduce(into: [:]) { dict, rule in
                dict[rule] = false
            }
            rows.append(
                QueryMeasureRow(
                    query: query,
                    labelKind: labelKind(query: query, labels: labels),
                    eligible: coverage.eligible,
                    entriesInView: coverage.entriesInView,
                    k: scores.count,
                    scoresDescending: scores,
                    top50Paths: top50,
                    s1: stats.s1,
                    s10: stats.s10,
                    s50: stats.s50,
                    s200: stats.s200,
                    medianTopK: stats.median,
                    stdevTopK: stats.stdev,
                    gap1_10: stats.gap1_10,
                    muQ: corpusMuSigma.mean,
                    sigmaQ: corpusMuSigma.stdev,
                    z1: z1,
                    z10: z10,
                    p1: p1,
                    ruleWeak: ruleWeak
                )
            )
            _ = token
            _ = libraryRoot
        }

        let totalE = rows.first?.eligible ?? 0
        let totalT = rows.first?.entriesInView ?? 0
        let frac = totalT > 0 ? Double(totalE) / Double(totalT) : 0
        let probe = makeProbeThresholds(from: rows)
        for index in rows.indices {
            let features = rows[index]
            let ctx = RuleContext(
                scoresDescending: features.scoresDescending,
                eligible: features.eligible,
                s1: features.s1,
                gap1_10: features.gap1_10,
                z1: features.z1,
                z10: features.z10,
                p1: features.p1
            )
            for rule in CandidateRule.allCases {
                rows[index].ruleWeak[rule] = evaluateWeak(rule: rule, context: ctx, probe: probe)
            }
        }
        let rates = falseRates(rows: rows, labels: labels)
        let sweeps = thresholdSweeps(rows: rows, labels: labels)
        let recommended = recommendRule(rows: rows, labels: labels, probe: probe, rates: rates)
        return RankingOutput(
            rows: rows,
            topPathsByQuery: topByQuery,
            positiveLabelRanks: positiveLabelRanks,
            coverageFraction: frac,
            analyzedEligible: totalE,
            totalEntries: totalT,
            vectorSpaceID: space.id,
            probe: probe,
            falseRates: rates,
            thresholdSweeps: sweeps,
            recommendedRule: recommended,
            labelsProvisional: false
        )
    }

    private static func eligibleRowSet(
        entries: [BrowseEntry],
        corpus: SemanticSearchCorpus,
        index: SemanticIndex,
        photosByID: [Int64: Photo],
        context: SemanticEmbeddingServeContext
    ) throws -> Set<Int> {
        var allowed = Set<Int>()
        for entry in entries {
            let photo = photosByID[entry.identity]
            guard try index.servedEmbeddingRecord(
                assetID: entry.identity, context: context, photoInCatalog: photo
            ) != nil,
                let row = corpus.rowIndex(assetID: entry.identity)
            else { continue }
            allowed.insert(row)
        }
        return allowed
    }

    private static func meanAndPopulationStdev(_ values: [Double]) -> (mean: Double, stdev: Double) {
        guard !values.isEmpty else { return (0, 0) }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)
        return (mean, sqrt(variance))
    }

    private static func normalizedZ(score: Double, mean: Double, stdev: Double) -> Double {
        guard stdev > 1e-12 else { return 0 }
        return (score - mean) / stdev
    }

    private struct ScoreFeatures {
        var s1: Double
        var s10: Double
        var s50: Double
        var s200: Double
        var median: Double
        var stdev: Double
        var gap1_10: Double
    }

    private static func scoreFeatures(scores: [Double], eligible: Int) -> ScoreFeatures {
        let sorted = scores
        func at(_ rank: Int) -> Double {
            guard !sorted.isEmpty else { return 0 }
            let idx = min(max(rank - 1, 0), sorted.count - 1)
            return sorted[idx]
        }
        let s1 = at(1)
        let s10 = at(min(10, max(1, sorted.count)))
        let s50 = at(min(50, max(1, sorted.count)))
        let s200 = at(min(200, max(1, sorted.count)))
        let median: Double = {
            guard !sorted.isEmpty else { return 0 }
            let m = sorted.count / 2
            if sorted.count % 2 == 1 { return sorted[m] }
            return (sorted[m - 1] + sorted[m]) / 2
        }()
        let mean = sorted.isEmpty ? 0 : sorted.reduce(0, +) / Double(sorted.count)
        let variance = sorted.isEmpty ? 0 : sorted.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(sorted.count)
        let gap = s1 - s10
        _ = eligible
        return ScoreFeatures(s1: s1, s10: s10, s50: s50, s200: s200, median: median, stdev: sqrt(variance), gap1_10: gap)
    }

    // MARK: - Rules (provisional τ for comparison only)

    static func makeProbeThresholds(from rows: [QueryMeasureRow]) -> ProbeThresholds {
        let negS1 = rows.filter { $0.labelKind == .negative }.map(\.s1)
        let negGaps = rows.filter { $0.labelKind == .negative && $0.eligible >= 10 }.map(\.gap1_10)
        let sortedNeg = negS1.sorted()
        let tauAbs: Double = {
            guard !sortedNeg.isEmpty else { return 0.15 }
            let idx = min(sortedNeg.count - 1, Int(Double(sortedNeg.count - 1) * 0.95))
            return sortedNeg[idx]
        }()
        let tauGap: Double = {
            guard !negGaps.isEmpty else { return 0.01 }
            let sorted = negGaps.sorted()
            let idx = min(sorted.count - 1, Int(Double(sorted.count - 1) * 0.95))
            return sorted[idx]
        }()
        let negZ1 = rows.filter { $0.labelKind == .negative }.map(\.z1)
        let negZGap = rows.filter { $0.labelKind == .negative && $0.eligible >= 10 }.map { $0.z1 - $0.z10 }
        let negP1 = rows.filter { $0.labelKind == .negative }.map(\.p1)
        let tauZ = quantile(negZ1, q: 0.95, fallback: 0.5)
        let tauZGap = quantile(negZGap, q: 0.95, fallback: 0.1)
        let tauP = quantile(negP1, q: 0.95, fallback: 0.01)
        let medianNeg = sortedNeg.isEmpty ? tauAbs : sortedNeg[sortedNeg.count / 2]
        return ProbeThresholds(
            tauAbs: tauAbs,
            tauGap: tauGap,
            tauRatio: 1.05,
            tauStep: 0.002,
            tauZ: tauZ,
            tauZGap: tauZGap,
            tauP: tauP,
            negativeMedianS1: medianNeg,
            note: "PROVISOIRES — comparaison des règles seulement ; ne pas figer τ_abs/τ_gap/τ_z/τ_p"
        )
    }

    private static func quantile(_ values: [Double], q: Double, fallback: Double) -> Double {
        guard !values.isEmpty else { return fallback }
        let sorted = values.sorted()
        let idx = min(sorted.count - 1, Int(Double(sorted.count - 1) * q))
        return sorted[idx]
    }

    public static func evaluateWeak(
        rule: CandidateRule,
        context: RuleContext,
        probe: ProbeThresholds
    ) -> Bool {
        let scores = context.scoresDescending
        guard !scores.isEmpty else { return true }
        let s1 = context.s1
        let eligible = context.eligible
        let k = scores.count
        _ = k
        let gap = context.gap1_10
        let zGap = context.z1 - context.z10
        let useRelative = eligible >= 10 && k >= 2
        let sortedForMed = scores.sorted()
        let sMed: Double = {
            guard !sortedForMed.isEmpty else { return 0 }
            let m = sortedForMed.count / 2
            if sortedForMed.count % 2 == 1 { return sortedForMed[m] }
            return (sortedForMed[m - 1] + sortedForMed[m]) / 2
        }()
        let ratio = sMed == 0 ? 0 : s1 / sMed

        switch rule {
        case .cA1:
            return s1 < probe.tauAbs
        case .cA2:
            return s1 < probe.tauAbs && s1 < probe.negativeMedianS1 - 0.01
        case .cR1:
            guard useRelative else { return s1 < probe.tauAbs }
            return gap < probe.tauGap
        case .cR2:
            guard useRelative else { return s1 < probe.tauAbs }
            return ratio < probe.tauRatio
        case .cR3:
            guard scores.count >= 3 else { return s1 < probe.tauAbs }
            var maxStep = 0.0
            for i in 0 ..< scores.count - 1 {
                maxStep = max(maxStep, scores[i] - scores[i + 1])
            }
            return maxStep < probe.tauStep
        case .cH1:
            if eligible < 10 { return s1 < probe.tauAbs }
            return s1 < probe.tauAbs || gap < probe.tauGap
        case .cH2:
            if eligible < 10 { return s1 < probe.tauAbs }
            return s1 < probe.tauAbs && gap < probe.tauGap
        case .cZ:
            return context.z1 < probe.tauZ
        case .cZH:
            if eligible < 10 { return context.z1 < probe.tauZ }
            return context.z1 < probe.tauZ || zGap < probe.tauZGap
        case .cS:
            return context.p1 < probe.tauP
        }
    }

    private static func thresholdSweeps(
        rows: [QueryMeasureRow],
        labels: [String: [String]]?
    ) -> [ThresholdSweepRow] {
        guard let labels else { return [] }
        let quantiles: [(String, Double)] = [("P90", 0.90), ("P95", 0.95), ("P99", 0.99)]
        var result: [ThresholdSweepRow] = []
        for rule in primaryComparisonRules {
            let values: [Double]
            switch rule {
            case .cH1: values = rows.filter { $0.labelKind == .negative }.map(\.s1)
            case .cZ, .cZH: values = rows.filter { $0.labelKind == .negative }.map(\.z1)
            case .cS: values = rows.filter { $0.labelKind == .negative }.map(\.p1)
            default: values = []
            }
            for (label, q) in quantiles {
                var probe = makeProbeThresholds(from: rows)
                let threshold: Double
                switch rule {
                case .cH1:
                    threshold = quantile(values, q: q, fallback: probe.tauAbs)
                    probe.tauAbs = threshold
                case .cZ, .cZH:
                    threshold = quantile(values, q: q, fallback: probe.tauZ)
                    probe.tauZ = threshold
                    probe.tauZGap = quantile(
                        rows.filter { $0.labelKind == .negative && $0.eligible >= 10 }.map { $0.z1 - $0.z10 },
                        q: q,
                        fallback: probe.tauZGap
                    )
                case .cS:
                    threshold = quantile(values, q: q, fallback: probe.tauP)
                    probe.tauP = threshold
                default:
                    continue
                }
                var patched = rows
                for index in patched.indices {
                    let ctx = RuleContext(
                        scoresDescending: patched[index].scoresDescending,
                        eligible: patched[index].eligible,
                        s1: patched[index].s1,
                        gap1_10: patched[index].gap1_10,
                        z1: patched[index].z1,
                        z10: patched[index].z10,
                        p1: patched[index].p1
                    )
                    patched[index].ruleWeak[rule] = evaluateWeak(rule: rule, context: ctx, probe: probe)
                }
                guard let rates = falseRates(rows: patched, labels: labels) else { continue }
                result.append(
                    ThresholdSweepRow(
                        rule: rule,
                        quantileLabel: label,
                        threshold: threshold,
                        falseNothing: rates.falseNothing[rule] ?? 0,
                        falseSomething: rates.falseSomething[rule] ?? 0
                    )
                )
            }
        }
        return result
    }

    private static func recommendRule(
        rows: [QueryMeasureRow],
        labels: [String: [String]]?,
        probe: ProbeThresholds,
        rates: FalseRates?
    ) -> String {
        guard labels != nil, let rates, rates.positiveLabeled > 0 else {
            return "**non concluant** (étiquettes positives absentes ou provisoires) — attendre `labels-046-testmediahub.json` validé"
        }
        var best: (rule: CandidateRule, cost: Double)?
        for rule in primaryComparisonRules {
            let fn = rates.falseNothing[rule] ?? 1
            let fs = rates.falseSomething[rule] ?? 1
            let cost = fn + fs
            if best == nil || cost < best!.cost { best = (rule, cost) }
        }
        guard let best else { return "**indéterminé**" }
        let fn = rates.falseNothing[best.rule] ?? 0
        let fs = rates.falseSomething[best.rule] ?? 0
        let nPos = rates.positiveLabeled
        let nNeg = rates.negativeLabeled
        var text = "Piste **\(best.rule.rawValue)** à τ probe (FNR=\(fmt(fn)), FPR=\(fmt(fs))) "
        text += "sur \(nPos) positive(s), \(nNeg) négative(s) étiquetées — "
        if nPos < 5 {
            text += "**échantillon positif trop petit pour conclure** ; "
        }
        text += "ne pas figer τ ni `calibrationRevision` (PORTE T004)."
        if best.rule == .cZ || best.rule == .cZH {
            text += " C-Z normalise le plateau homogène (plage/neige)."
        }
        if best.rule == .cS {
            text += " C-S ancre sur calibration HF (voir outils/calibration-sigmoid-msiglip.md)."
        }
        return text
    }

    public static func falseRates(
        rows: [QueryMeasureRow],
        labels: [String: [String]]?
    ) -> FalseRates? {
        guard let labels else { return nil }
        var positives = 0
        var negatives = 0
        var falseNothing: [CandidateRule: (num: Int, den: Int)] = [:]
        var falseSomething: [CandidateRule: (num: Int, den: Int)] = [:]
        for rule in CandidateRule.allCases {
            falseNothing[rule] = (0, 0)
            falseSomething[rule] = (0, 0)
        }

        for row in rows {
            guard labels[row.query] != nil else { continue }
            let expected = labels[row.query] ?? []
            let isPositive = !expected.isEmpty
            if isPositive { positives += 1 } else { negatives += 1 }
            let top50 = Set(row.top50Paths)
            for rule in CandidateRule.allCases {
                let weak = row.ruleWeak[rule] ?? false
                if isPositive {
                    let anyInTop50 = expected.contains { top50.contains($0) }
                    if anyInTop50 {
                        falseNothing[rule]?.den += 1
                        if weak { falseNothing[rule]?.num += 1 }
                    }
                } else {
                    falseSomething[rule]?.den += 1
                    if !weak { falseSomething[rule]?.num += 1 }
                }
            }
        }

        func rate(_ pair: (num: Int, den: Int)?) -> Double {
            guard let pair, pair.den > 0 else { return 0 }
            return Double(pair.num) / Double(pair.den)
        }

        return FalseRates(
            falseNothing: CandidateRule.allCases.reduce(into: [:]) { $0[$1] = rate(falseNothing[$1]) },
            falseSomething: CandidateRule.allCases.reduce(into: [:]) { $0[$1] = rate(falseSomething[$1]) },
            positiveLabeled: positives,
            negativeLabeled: negatives
        )
    }

    // MARK: - Reporting

    static func formatLog(
        output: RankingOutput,
        libraryRoot: URL,
        packageRoot: URL,
        labelsPath: String?,
        gitRev: String
    ) -> String {
        var lines: [String] = []
        lines.append("slice=046-weak-match-measures")
        lines.append("library=\(libraryRoot.path)")
        lines.append("package=\(packageRoot.path)")
        lines.append("vectorSpace=\(output.vectorSpaceID)")
        lines.append("E=\(output.analyzedEligible) T=\(output.totalEntries) E/T=\(String(format: "%.4f", output.coverageFraction))")
        lines.append("git=\(gitRev)")
        if let labelsPath { lines.append("labels=\(labelsPath)") }
        lines.append(
            "probe_tau_abs=\(fmt(output.probe.tauAbs)) probe_tau_gap=\(fmt(output.probe.tauGap)) "
                + "tau_z=\(fmt(output.probe.tauZ)) tau_p=\(fmt(output.probe.tauP))"
        )
        lines.append(output.probe.note)
        lines.append("")
        lines.append(
            "query\tkind\tmu_q\tsigma_q\tz1\tz10\tp1\ts1\tgap1-10\t"
                + primaryComparisonRules.map(\.rawValue).joined(separator: "\t")
        )
        for row in output.rows {
            let flags = primaryComparisonRules.map { row.ruleWeak[$0] == true ? "weak" : "clear" }.joined(separator: "\t")
            lines.append(
                "\(row.query)\t\(row.labelKind.rawValue)\t\(fmt(row.muQ))\t\(fmt(row.sigmaQ))\t"
                    + "\(fmt(row.z1))\t\(fmt(row.z10))\t\(fmt(row.p1))\t\(fmt(row.s1))\t\(fmt(row.gap1_10))\t\(flags)"
            )
        }
        if !output.positiveLabelRanks.isEmpty {
            lines.append("")
            lines.append("positive_label_ranks")
            for query in output.positiveLabelRanks.keys.sorted() {
                for item in output.positiveLabelRanks[query] ?? [] {
                    let rank = item.rank.map(String.init) ?? "missing"
                    lines.append("\(query)\t\(item.relativePath)\t\(rank)")
                }
            }
        }
        if let rates = output.falseRates {
            lines.append("")
            lines.append("FPR_FNR_probe (étiquettes présentes ; top-50 positif simplifié si liste non vide)")
            for rule in CandidateRule.allCases {
                lines.append(
                    "\(rule.rawValue) faux_rien=\(fmt(rates.falseNothing[rule] ?? 0)) "
                        + "faux_quelquechose=\(fmt(rates.falseSomething[rule] ?? 0))"
                )
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func gitRevision(repoRoot: URL) -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        proc.arguments = ["git", "-C", repoRoot.path, "rev-parse", "--short", "HEAD"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return "unknown" }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "unknown"
        } catch {
            return "unknown"
        }
    }

    static func measuresMarkdownDraft(
        output: RankingOutput,
        libraryRoot: URL,
        packageRoot: URL,
        labelsPath: String?,
        labelsProvisional: Bool,
        gitRev: String,
        machine: String,
        dateISO: String
    ) -> String {
        var lines: [String] = []
        lines.append("## Conditions (TestMediaHubCulling — première moitié)")
        lines.append("")
        lines.append("- Date d’exécution : \(dateISO)")
        lines.append("- Code : `\(gitRev)` + outillage slice 046 non commité")
        lines.append("- Machine : \(machine)")
        lines.append("- Bibliothèque (court terme) : `\(libraryRoot.path)`")
        lines.append("- Paquet modèle : `\(packageRoot.path)`")
        lines.append("- Espace actif : `\(output.vectorSpaceID)`")
        let labelStatus = labelsProvisional ? "**PROVISOIRES** (fichier test absent)" : "export utilisateur (non validées PORTE)"
        lines.append("- Étiquettes : `\(labelsPath ?? "—")` — \(labelStatus)")
        lines.append("- Sigmoïde C-S : [outils/calibration-sigmoid-msiglip.md](outils/calibration-sigmoid-msiglip.md)")
        lines.append("- \(output.probe.note)")
        lines.append(
            "- τ probe (non figés) : τ_abs≈\(fmt(output.probe.tauAbs)), τ_gap≈\(fmt(output.probe.tauGap)), "
                + "τ_z≈\(fmt(output.probe.tauZ)), τ_p≈\(fmt(output.probe.tauP))"
        )
        lines.append("")
        lines.append("## M1 — Corpus de requêtes")
        lines.append("")
        lines.append("| Catégorie | Nombre | Liste (extrait) |")
        lines.append("|-----------|--------|-----------------|")
        let pos = output.rows.filter { $0.labelKind == .positive }
        let neg = output.rows.filter { $0.labelKind == .negative }
        lines.append("| Positives étiquetées | \(pos.count) | \(pos.prefix(6).map(\.query).joined(separator: ", ")) |")
        lines.append("| Négatives | \(neg.count) | \(neg.prefix(6).map(\.query).joined(separator: ", ")) |")
        lines.append("")
        lines.append("## M2 — Distribution des scores (par requête)")
        lines.append("")
        lines.append("| Requête | Type | μ_q | σ_q | z₁ | z₁₀ | p₁ | s₁ | gap₁₋₁₀ | C-H1 | C-Z | C-S |")
        lines.append("|---------|------|-----|-----|-----|------|-----|-----|--------|------|-----|-----|")
        for row in output.rows {
            let h1 = row.ruleWeak[.cH1] == true ? "weak" : "clear"
            let z = row.ruleWeak[.cZ] == true ? "weak" : "clear"
            let s = row.ruleWeak[.cS] == true ? "weak" : "clear"
            lines.append(
                "| \(row.query) | \(row.labelKind.rawValue) | \(fmt(row.muQ)) | \(fmt(row.sigmaQ)) | "
                    + "\(fmt(row.z1)) | \(fmt(row.z10)) | \(fmt(row.p1)) | \(fmt(row.s1)) | \(fmt(row.gap1_10)) | "
                    + "\(h1) | \(z) | \(s) |"
            )
        }
        lines.append("")
        lines.append("## M3 — Comparaison C-H1 / C-Z / C-ZH / C-S (τ probe P95 négatives)")
        lines.append("")
        lines.append("| Règle | Faux « rien » (FNR) | Faux « quelque chose » (FPR) |")
        lines.append("|-------|---------------------|------------------------------|")
        if let rates = output.falseRates {
            for rule in primaryComparisonRules {
                lines.append(
                    "| \(rule.rawValue) | \(fmt(rates.falseNothing[rule] ?? 0)) | \(fmt(rates.falseSomething[rule] ?? 0)) |"
                )
            }
        } else {
            lines.append("| — | — | — |")
        }
        lines.append("")
        lines.append("### M3b — Balayage quantiles (négatives)")
        lines.append("")
        lines.append("| Règle | Quantile | Seuil τ | FNR | FPR |")
        lines.append("|-------|----------|---------|-----|-----|")
        for sweep in output.thresholdSweeps {
            lines.append(
                "| \(sweep.rule.rawValue) | \(sweep.quantileLabel) | \(fmt(sweep.threshold)) | "
                    + "\(fmt(sweep.falseNothing)) | \(fmt(sweep.falseSomething)) |"
            )
        }
        lines.append("")
        lines.append(
            "*Balayage M3b : seuils τ fixés par quantiles des **négatives** ; FNR/FPR dans le tableau "
                + "recalculés sur positifs et négatives étiquetés — ne pas retenir un τ sur le FPR seul.*"
        )
        lines.append("")
        if !output.positiveLabelRanks.isEmpty {
            lines.append("### M3d — Rang des photos étiquetées (requêtes positives)")
            lines.append("")
            lines.append("| Requête | Chemin relatif | Rang (1 = meilleur) |")
            lines.append("|---------|----------------|---------------------|")
            for query in output.positiveLabelRanks.keys.sorted() {
                for item in output.positiveLabelRanks[query] ?? [] {
                    let rankCell = item.rank.map { String($0) } ?? "hors corpus éligible"
                    lines.append("| \(query) | `\(item.relativePath)` | \(rankCell) |")
                }
            }
            lines.append("")
        }
        lines.append("### M3c — Recommandation outillage (non PORTE T004)")
        lines.append("")
        lines.append(output.recommendedRule)
        lines.append("")
        lines.append("## M5 — Comparatif bibliothèques (extrait)")
        lines.append("")
        lines.append("| Bibliothèque | Photos | % analysé v2 | Commentaire |")
        lines.append("|--------------|--------|--------------|-------------|")
        let pct = output.coverageFraction * 100
        lines.append(
            "| TestMediaHubCulling | \(output.totalEntries) | \(String(format: "%.1f", pct)) % | outillage T002 |"
        )
        return lines.joined(separator: "\n") + "\n"
    }

    private static func fmt(_ value: Double) -> String { String(format: "%.5f", value) }
}