import CullingMedia
import XCTest
@testable import MediaHubCulling

final class ContentSearchTextTests: XCTestCase {
    func testForbiddenWordsAbsent() {
        let lowered = ContentSearchText.allUserFacingStrings.map { $0.lowercased() }
        for word in ContentSearchText.forbiddenWords {
            XCTAssertFalse(
                lowered.contains { $0.contains(word.lowercased()) },
                "mot interdit « \(word) » trouvé"
            )
        }
    }

    func testNoDecimalProximityScoresInStrings() {
        let pattern = #"\d+[.,]\d+"#
        let regex = try! NSRegularExpression(pattern: pattern)
        for text in ContentSearchText.allUserFacingStrings {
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
            ContentSearchText.searching,
        ]
        XCTAssertEqual(Set(titles).count, titles.count)
    }

    /// Refus d'import (Réglages, « Remplacer le modèle… ») et textes de vérification : « modèle », pas « paquet ».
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