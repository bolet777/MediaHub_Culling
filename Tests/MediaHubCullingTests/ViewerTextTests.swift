@testable import MediaHubCulling
import XCTest

/// Slice 009, T010 : les textes de la vue agrandie, **comme texte** (jamais écoutés avec VoiceOver).
final class ViewerTextTests: XCTestCase {
    private let nbsp = "\u{202F}"

    func testNameAndPositionAndDimensionsFollowTheContract() {
        XCTAssertEqual(ViewerText.nameAndPosition(name: "IMG_1015.jpg", position: 12, count: 240), "IMG_1015.jpg · 12 sur 240")
        XCTAssertEqual(ViewerText.dimensions(width: 6000, height: 4000), "6\(nbsp)000 × 4\(nbsp)000 px")
        XCTAssertEqual(ViewerText.backAccessibility(position: 12, count: 240), "Retour à la grille, photo 12 sur 240")
        XCTAssertEqual(ViewerText.fitted(percent: 38), "Ajusté : 38 %")
    }

    func testEachLevelHasItsOwnIndication() {
        let levels: [ViewerLevel] = [
            .loading, .provisional, .fitted(percent: 38), .scaled(percent: 55), .loadingFull, .actual,
            .actualRefused(pixels: 108_000_000, limit: 100_000_000), .actualFailed, .unreadable,
            .unavailable(denied: false), .gone,
        ]
        let texts = levels.map(ViewerText.indication(for:))
        XCTAssertEqual(Set(texts).count, levels.count, "chaque niveau se dit autrement")
        XCTAssertEqual(ViewerText.indication(for: .provisional), "Vignette provisoire")
        XCTAssertEqual(ViewerText.indication(for: .loadingFull), "Chargement de la pleine résolution…")
        XCTAssertEqual(ViewerText.indication(for: .actual), "100 %")
        XCTAssertEqual(ViewerText.indication(for: .scaled(percent: 55)), "55 %")
    }

    func testOnlyTheActualLevelEverSaysOneHundredPercent() {
        // « Ajusté : 99 % » n'est pas « 100 % » : la mention de 100 % n'existe que pour `actual`.
        for level in [ViewerLevel.provisional, .loading, .loadingFull, .fitted(percent: 99), .scaled(percent: 85), .unreadable, .gone] {
            XCTAssertFalse(ViewerText.indication(for: level).hasPrefix("100"), "\(level)")
        }
        XCTAssertTrue(ViewerText.indication(for: .actual).hasPrefix("100 %"))
    }

    func testRefusalTextGivesRoundedUpPixelsAndRoundedDownLimit() {
        XCTAssertEqual(
            ViewerText.refusedTooLarge(pixels: 108_000_000, limit: 100_000_000),
            "100 % indisponible : image trop grande (108 millions de pixels, limite 100 millions)."
        )
        // 100,4 millions : jamais « 100 millions, limite 100 millions ».
        XCTAssertEqual(
            ViewerText.refusedTooLarge(pixels: 100_400_000, limit: 100_000_000),
            "100 % indisponible : image trop grande (101 millions de pixels, limite 100 millions)."
        )
        XCTAssertTrue(ViewerText.refusedTooLarge(pixels: 2_000_000, limit: 1_000_000).contains("limite 1 million)"))
    }

    func testHelpTextsFollowTheContract() {
        XCTAssertEqual(
            ViewerText.help(for: .fitted(percent: 38)),
            "Image réduite à la taille de la fenêtre. Passez à 100 % (Z) pour examiner les détails."
        )
        XCTAssertEqual(ViewerText.help(for: .actual), "100 % : 1 pixel de l'image = 1 pixel physique de l'écran.")
        XCTAssertEqual(
            ViewerText.help(for: .actual, imageFitsZone: true),
            "100 % : 1 pixel de l'image = 1 pixel physique de l'écran. L'image est plus petite que la zone : elle n'est pas agrandie."
        )
        XCTAssertEqual(ViewerText.help(for: .unavailable(denied: false)), "Photo indisponible : le dossier est absent.")
        XCTAssertEqual(ViewerText.help(for: .unavailable(denied: true)), "Photo indisponible : l'accès au dossier est refusé.")
        XCTAssertEqual(ViewerText.zoomNotice(for: .gone), "Cette photo n'a pas de pleine résolution à afficher.")
        XCTAssertNil(ViewerText.zoomNotice(for: .fitted(percent: 50)))
        XCTAssertEqual(ViewerText.alreadyActual, "Cette photo est déjà à 100 %.")
    }

    func testNoTextEverJudgesThePhoto() {
        var texts: [String] = [
            ViewerText.backToGrid, ViewerText.provisional, ViewerText.loadingFull, ViewerText.actual,
            ViewerText.actualSmallerThanZone, ViewerText.alreadyActual, ViewerText.zoomUnavailable,
            ViewerText.fullFailed, ViewerText.fittedHelp, ViewerText.scaleHelp, ViewerText.loadingFit,
            ViewerText.unreadableTitle, ViewerText.unreadableDetail, ViewerText.unavailableTitle,
            ViewerText.unavailableAbsent, ViewerText.unavailableDenied, ViewerText.goneMessage,
            ViewerText.refusedTooLarge(pixels: 108_000_000, limit: 100_000_000),
            ViewerText.fitted(percent: 38), ViewerText.backAccessibility(position: 1, count: 2),
        ]
        let levels: [ViewerLevel] = [
            .loading, .provisional, .fitted(percent: 38), .loadingFull, .actual, .actualFailed, .unreadable,
            .unavailable(denied: true), .gone,
        ]
        for level in levels {
            texts.append(ViewerText.indication(for: level))
            if let help = ViewerText.help(for: level, imageFitsZone: true) { texts.append(help) }
        }
        for text in texts {
            XCTAssertNil(ViewerText.forbiddenWord(in: text), "mot de jugement dans « \(text) »")
        }
    }

    func testTheForbiddenWordDetectorIsNotBlind() {
        XCTAssertEqual(ViewerText.forbiddenWord(in: "Cette photo est nette"), "nette")
        XCTAssertEqual(ViewerText.forbiddenWord(in: "Le net"), "net")
        XCTAssertEqual(ViewerText.forbiddenWord(in: "Image FLOUE"), "floue")
        XCTAssertEqual(ViewerText.forbiddenWord(in: "Netteté vérifiée"), "netteté vérifiée")
        XCTAssertEqual(ViewerText.forbiddenWord(in: "Rendu HD"), "HD")
        XCTAssertEqual(ViewerText.forbiddenWord(in: "Bonne qualité"), "qualité")
        XCTAssertNil(ViewerText.forbiddenWord(in: "Internet et planète"), "un mot entier, pas un morceau de mot")
    }
}
