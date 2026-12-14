import CullingMedia
import CullingTestSupport
import XCTest
@testable import MediaHubCulling

final class ContentSearchTextTests: XCTestCase {
    func testActivityLabelsAreDistinctAndDoNotSayRecherche() {
        let exploring = LibraryActivityText.exploring(found: 81_102)
        XCTAssertTrue(exploring.hasPrefix("Exploration de la bibliothèque…"))
        XCTAssertTrue(exploring.hasSuffix("photos trouvées"))
        XCTAssertEqual(LibraryActivityText.exploring(found: 1), "Exploration de la bibliothèque… 1 photo trouvée")
        XCTAssertEqual(LibraryActivityText.exploringTitle, "Exploration de la bibliothèque…")
        XCTAssertEqual(
            LibraryActivityText.exploringPartialCounts,
            "Exploration de la bibliothèque en cours · nombres partiels"
        )
        XCTAssertEqual(ContentSearchText.rankingInProgress, "Classement des photos analysées…")
        XCTAssertEqual(
            ContentSearchText.rankingInProgressAccessibility,
            "Classement des photos analysées en cours"
        )
        XCTAssertEqual(
            ContentSearchText.waitingForExploration,
            "En attente de l'exploration de la bibliothèque"
        )
        XCTAssertEqual(
            ContentSearchText.gridStatus(isRanking: true, explorationRunning: true, photosLoaded: false),
            ContentSearchText.waitingForExploration
        )
        XCTAssertEqual(
            ContentSearchText.gridStatus(isRanking: true, explorationRunning: true, photosLoaded: true),
            ContentSearchText.rankingInProgress
        )
        XCTAssertNil(ContentSearchText.gridStatus(isRanking: false, explorationRunning: true, photosLoaded: false))
        XCTAssertEqual(
            ContentSearchText.Analysis.running(done: "5 248", total: "81 102"),
            "Analyse en cours — 5 248 sur 81 102"
        )
        XCTAssertEqual(ContentSearchText.Analysis.finished, "Analyse terminée")
        XCTAssertTrue(ContentSearchText.Analysis.notStarted(count: 75_854).hasPrefix("Analyse non lancée — "))
        XCTAssertTrue(ContentSearchText.Analysis.notStarted(count: 75_854).hasSuffix("photos restantes"))
        XCTAssertTrue(ContentSearchText.Analysis.notStarted(count: 1).hasSuffix("photo restante"))
        XCTAssertEqual(ContentSearchText.lowSharePercent(eligible: 5_248, inView: 81_102), 6)
        XCTAssertEqual(ContentSearchText.lowSharePercent(eligible: 19, inView: 100), 19)
        XCTAssertNil(ContentSearchText.lowSharePercent(eligible: 20, inView: 100))
        XCTAssertEqual(
            ContentSearchText.lowShareMessage(percent: 6),
            "Seulement 6 % des photos de cette vue sont analysées pour la recherche."
        )
        XCTAssertEqual(ContentSearchText.analyzeButton, "Analyser")
        XCTAssertEqual(
            ContentSearchText.analyzeButtonAccessibility,
            "Lancer l'analyse des photos pas encore analysées dans cette vue"
        )
        let labels = [
            exploring,
            LibraryActivityText.exploringTitle,
            LibraryActivityText.exploringPartialCounts,
            ContentSearchText.rankingInProgress,
            ContentSearchText.rankingInProgressAccessibility,
            ContentSearchText.waitingForExploration,
            ContentSearchText.Analysis.running(done: "1", total: "2"),
            ContentSearchText.Analysis.runningUnknownTotal,
            ContentSearchText.Analysis.notStarted(count: 4),
            ContentSearchText.Analysis.finished,
            ContentSearchText.lowShareMessage(percent: 6),
            ContentSearchText.analyzeButtonAccessibility,
        ]
        let allowsRecherche: Set<String> = [
            ContentSearchText.lowShareMessage(percent: 6),
        ]
        for label in labels {
            if allowsRecherche.contains(label) { continue }
            XCTAssertFalse(
                label.localizedCaseInsensitiveContains("recherche"),
                "le mot Recherche reste dans « \(label) »"
            )
        }
    }

    private var contentSearchUserFacingStrings: [String] {
        ContentSearchText.allUserFacingStrings + ContentSearchTextTestSamples.extraUserFacingStrings
    }

    func testForbiddenWordsAbsent() {
        for lang in ForbiddenJudgementWords.declaredLanguages() {
            L10n.locale = Locale(identifier: lang == "fr" ? "fr_FR" : "en_US")
            let lowered = contentSearchUserFacingStrings.map { $0.lowercased() }
            let percentAllowed: Set<String> = [
                ContentSearchText.lowShareMessage(percent: 6).lowercased(),
                ContentSearchText.Analysis.libraryWideProgress(percent: 12).lowercased(),
            ]
            let forbidden = ForbiddenJudgementWords.words(for: lang, domain: .contentSearch)
            for word in forbidden where word != "%" {
                XCTAssertFalse(
                    lowered.contains { $0.contains(word.lowercased()) },
                    "[\(lang)] mot interdit « \(word) » trouvé"
                )
            }
            for text in lowered where !percentAllowed.contains(text) {
                XCTAssertFalse(text.contains("%"), "[\(lang)] pourcentage hors part analysée : \(text)")
            }
        }
        L10n.resetForTests()
    }

    func testNoDecimalProximityScoresInStrings() {
        let pattern = #"\d+[.,]\d+"#
        let regex = try! NSRegularExpression(pattern: pattern)
        for text in contentSearchUserFacingStrings {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            XCTAssertNil(regex.firstMatch(in: text, range: range), "nombre décimal dans « \(text) »")
        }
    }

    func testEachPanelStateHasDistinctCopy() {
        let titles = [
            ContentSearchText.Panel.noModelTitle,
            ContentSearchText.Panel.verifyingTitle,
            ContentSearchText.Panel.embeddedDamagedTitle,
            ContentSearchText.Panel.importingTitle,
            ContentSearchText.Panel.importFailedTitle,
            ContentSearchText.Panel.damagedTitle,
            ContentSearchText.Panel.analyzeTitle,
            ContentSearchText.Panel.nothingInViewTitle,
            ContentSearchText.Panel.tooLargeTitle,
            ContentSearchText.Panel.offlineTitle,
            ContentSearchText.preparingModel,
            ContentSearchText.rankingInProgress,
        ]
        XCTAssertEqual(Set(titles).count, titles.count)
    }

    /// Refus d'import (Réglages, « Remplacer le modèle… ») et textes de vérification : « modèle », pas « paquet ».
    func testStatusLineAndDetailsCopyForSlice047() {
        XCTAssertEqual(ContentSearchText.limitsFieldAccessibility, "Limites de la recherche par contenu")
        XCTAssertEqual(ContentSearchText.Details.analyzed, "analysées")
        XCTAssertEqual(ContentSearchText.Details.pending, "pas encore analysées")
        XCTAssertEqual(ContentSearchText.Details.limitsLink, "Limites de la recherche…")
        XCTAssertEqual(ContentSearchText.Details.analysisSettingsLink, "Réglages d'analyse…")
        XCTAssertEqual(ContentSearchText.StatusLine.detailsMenu, "Détails ▾")
        XCTAssertEqual(
            ContentSearchText.Header.detailsAccessibility,
            "Détails de l'analyse et de la couverture"
        )
        let zoneStrings = [
            ContentSearchText.lowShareMessage(percent: 6),
            ContentSearchText.Analysis.running(done: "1", total: "9"),
            ContentSearchText.Analysis.finished,
            ContentSearchText.Header.truncated(showing: 200, eligible: 300, total: 400, unit: "photos"),
        ]
        for text in zoneStrings {
            XCTAssertFalse(text.localizedCaseInsensitiveContains("non analysées"), text)
            XCTAssertFalse(text.localizedCaseInsensitiveContains("restantes"), text)
        }
    }

    func testImportRefusalAndVerificationCopySaysModele() {
        XCTAssertEqual(
            ContentSearchText.importRefusalMessage(.manifestMissing),
            "Ce dossier ne contient pas un modèle complet."
        )
        XCTAssertEqual(
            ContentSearchText.importRefusalMessage(.manifestInvalid("illisible")),
            "Ce dossier ne contient pas un modèle complet."
        )
        XCTAssertEqual(
            ContentSearchText.importRefusalMessage(.artifactPathNotConfined("../hors")),
            "Le dossier du modèle contient un chemin qui sort du dossier. Il n'est pas importé."
        )
        XCTAssertEqual(
            ContentSearchText.importRefusalMessage(.compiledModelSymlinkEscape("lien")),
            "Le dossier du modèle contient un chemin qui sort du dossier. Il n'est pas importé."
        )

        let refusals: [SemanticModelImportRefusal] = [
            .manifestMissing,
            .manifestInvalid("illisible"),
            .artifactMissing("poids"),
            .artifactHashMismatch("poids"),
            .artifactPathNotConfined("../hors"),
            .compiledModelTreeIncomplete("arbre"),
            .compiledModelSymlinkEscape("lien"),
            .vectorSpaceMismatch,
            .pairingMismatch,
            .legacyImageRecipe,
            .insufficientDisk(requiredBytes: 2_000_000),
            .selfCheckFailed,
            .modelLoadFailed,
            .cancelled,
        ]
        let verification = [
            ContentSearchText.Panel.verifyingTitle,
            ContentSearchText.Panel.verifyingBody,
            ContentSearchText.Panel.verifyingAccessibility,
            ContentSearchText.Panel.embeddedDamagedTitle,
            ContentSearchText.Panel.damagedTitle,
            ContentSearchText.Panel.damagedBody,
            ContentSearchText.Panel.importFailedTitle,
        ]
        for text in refusals.map(ContentSearchText.importRefusalMessage) + verification {
            XCTAssertFalse(
                text.localizedCaseInsensitiveContains("paquet"),
                "« paquet » dans « \(text) »"
            )
        }
    }
}