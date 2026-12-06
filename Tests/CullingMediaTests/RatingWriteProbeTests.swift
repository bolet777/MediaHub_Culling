import CullingCore
import CullingMedia
import CullingTestSupport
import XCTest

/// Essai d'écriture sur des JPEG synthétiques temporaires. Aucune photo personnelle.
final class RatingWriteProbeTests: XCTestCase {
    private let exiftool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")
    private var dernierExif = ""

    override func setUp() {
        super.setUp()
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: exiftool.path))
    }

    func testValeurEcriteRefuseZeroRejetEtHorsEchelle() {
        XCTAssertNil(ValeurEcrite(etoiles: 0))
        XCTAssertNil(ValeurEcrite(etoiles: -1))
        XCTAssertNil(ValeurEcrite(etoiles: 6))
        XCTAssertNil(ValeurEcrite(etoiles: nil)?.etoiles)
        XCTAssertEqual(ValeurEcrite(etoiles: 1)?.etoiles, 1)
        XCTAssertEqual(ValeurEcrite(etoiles: 5)?.etoiles, 5)
    }

    func testJPEGSansXMPRecoitQuatreEtoiles() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try KeywordFixtures.jpeg()
        let url = try KeywordFixtures.write(avant, to: "nu.jpeg", in: banc.photos)
        let bilan = try banc.ecrire(url, 4, relecture: tokenExifTool)
        try assertVerifie(bilan, avant: avant, url: url)
        XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "jpeg").rating, .stars(4))
        XCTAssertEqual(tokenExifTool(url), .stars(4))
    }

    func testXMPEtrangerEtContenuCompresseSurvivent() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let extra = """
        <dc:creator><rdf:Seq><rdf:li>PersonneSynthetique</rdf:li></rdf:Seq></dc:creator>\
        <exif:ISOSpeedRatings><rdf:Seq><rdf:li>400</rdf:li></rdf:Seq></exif:ISOSpeedRatings>\
        <Iptc4xmpCore:Location>LieuSynthetique</Iptc4xmpCore:Location>
        """
        var avant = try KeywordFixtures.jpeg(
            xmp: XMPFields(dcSubject: ["Architecture"], extra: extra), iptc: ["MotIPTC"]
        )
        avant = Data(avant.prefix(2)) + exifAPP1(note: nil) + avant.dropFirst(2)
        let url = try KeywordFixtures.write(avant, to: "etranger.jpg", in: banc.photos)
        let bilan = try banc.ecrire(url, 5, relecture: tokenExifTool)
        try assertVerifie(bilan, avant: avant, url: url)
        let apres = try Data(contentsOf: url)
        for texte in ["Architecture", "PersonneSynthetique", "ISOSpeedRatings", "LieuSynthetique", "MotIPTC"] {
            XCTAssertNotNil(apres.range(of: Data(texte.utf8)), texte)
        }
        XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "jpg").rating, .stars(5))
        XCTAssertTrue(apres.range(of: Data("Exif\0\0".utf8)) != nil)
        let lu = MetadataReader().readImage(at: url, fileExtension: "jpg")
        XCTAssertTrue(lu.keywords.contains { $0.value == "Architecture" })
    }

    func testChampsConcordantsSuiventLaNouvelleNote() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try jpegNote("""
        <xmp:Rating>3</xmp:Rating>\
        <MicrosoftPhoto:Rating>50</MicrosoftPhoto:Rating>\
        <acdsee:rating xmlns:acdsee="http://ns.acdsee.com/iptc/1.0/">3</acdsee:rating>
        """)
        let url = try KeywordFixtures.write(avant, to: "accord.jpg", in: banc.photos)
        XCTAssertEqual(tokenExifTool(url), .stars(3))
        let bilan = try banc.ecrire(url, 1, relecture: tokenExifTool)
        try assertVerifie(bilan, avant: avant, url: url)
        let apres = try Data(contentsOf: url)
        XCTAssertNotNil(apres.range(of: Data("<xmp:Rating>1</xmp:Rating>".utf8)))
        XCTAssertNotNil(apres.range(of: Data("<MicrosoftPhoto:Rating>1</MicrosoftPhoto:Rating>".utf8)))
        XCTAssertNotNil(apres.range(of: Data("<acdsee:rating xmlns:acdsee=\"http://ns.acdsee.com/iptc/1.0/\">1</acdsee:rating>".utf8)))
        XCTAssertEqual(tokenExifTool(url), .stars(1))
        XCTAssertEqual(pourcentageMicrosoftExif(url), 1)
        XCTAssertFalse(LectureExif.partagee.dernier.contains("incorrect URI"))
    }

    func testPourcentageMicrosoftSuitLesEtoiles() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let pourcentages = [1: 1, 2: 25, 3: 50, 4: 75, 5: 99]
        for etoiles in 1 ... 5 {
            let attendu = try XCTUnwrap(pourcentages[etoiles])
            let avant = try jpegNote("""
            <xmp:Rating>3</xmp:Rating>\
            <MicrosoftPhoto:Rating xmlns:MicrosoftPhoto="http://ns.microsoft.com/photo/1.0">50</MicrosoftPhoto:Rating>
            """)
            let url = try KeywordFixtures.write(avant, to: "pourcent-\(etoiles).jpg", in: banc.photos)
            let bilan = try banc.ecrire(url, etoiles, relecture: tokenExifTool)
            try assertVerifie(bilan, avant: avant, url: url)
            XCTAssertEqual(pourcentageMicrosoftExif(url), attendu, "\(etoiles) étoiles")
            XCTAssertEqual(tokenExifTool(url), .stars(etoiles))
            XCTAssertFalse(LectureExif.partagee.dernier.contains("incorrect URI"))
        }
    }

    func testAttributExistantDevientUnElement() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try jpegNote("<rdf:Description rdf:about=\"\" xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\" xmp:Rating=\"2\">")
        // Le paquet des fixtures a déjà une Description : l'attribut est ajouté sur la première.
        let url = try KeywordFixtures.write(avant, to: "attribut.jpg", in: banc.photos)
        let bilan = try banc.ecrire(url, 5, relecture: tokenExifTool)
        try assertVerifie(bilan, avant: avant, url: url)
        let apres = try Data(contentsOf: url)
        XCTAssertNil(apres.range(of: Data("xmp:Rating=\"2\"".utf8)))
        XCTAssertNotNil(apres.range(of: Data("<xmp:Rating>5</xmp:Rating>".utf8)))
    }

    func testPlusieursDescriptionsPrefixeEtDeclaration() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let premiere = "<rdf:Description rdf:about=\"\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:subject><rdf:Bag><rdf:li>MotStable</rdf:li></rdf:Bag></dc:subject></rdf:Description>"
        let suivante = "<rdf:Description rdf:about=\"\" xmlns:photoshop=\"http://ns.adobe.com/photoshop/1.0/\"><photoshop:Credit>CreditStable</photoshop:Credit></rdf:Description>"
        let element = premiere + "<rdf:Description rdf:about=\"\" xmlns:photo=\"http://ns.adobe.com/xap/1.0/\"><photo:Rating>3</photo:Rating></rdf:Description>" + suivante
        let attribut = premiere + "<rdf:Description rdf:about=\"\" xmlns:etoile=\"http://ns.adobe.com/xap/1.0/\" etoile:Rating='2'></rdf:Description>" + suivante
        let absent = premiere + suivante
        let heritee = "<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\" xmlns:photo=\"http://ns.adobe.com/xap/1.0/\"><rdf:Description rdf:about=\"\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:subject><rdf:Bag><rdf:li>MotStable</rdf:li></rdf:Bag></dc:subject></rdf:Description><rdf:Description rdf:about=\"\"><photo:Rating>1</photo:Rating></rdf:Description></rdf:RDF>"

        let avantElement = try jpegAvecPaquet(enveloppe(element))
        let urlElement = try KeywordFixtures.write(avantElement, to: "descriptions.jpg", in: banc.photos)
        let bilanElement = try banc.ecrire(urlElement, 4, relecture: tokenExifTool)
        try assertVerifie(bilanElement, avant: avantElement, url: urlElement)
        let apresElement = try Data(contentsOf: urlElement)
        XCTAssertNotNil(apresElement.range(of: Data(premiere.utf8)))
        XCTAssertNotNil(apresElement.range(of: Data(suivante.utf8)))
        XCTAssertNotNil(apresElement.range(of: Data("<photo:Rating>4</photo:Rating>".utf8)))
        XCTAssertNil(apresElement.range(of: Data("<xmp:Rating>".utf8)))
        XCTAssertEqual(tokenExifTool(urlElement), .stars(4))
        XCTAssertEqual(MetadataReader().readImage(at: urlElement, fileExtension: "jpg").rating, .stars(4))

        let avantAttribut = try jpegAvecPaquet(enveloppe(attribut))
        let urlAttribut = try KeywordFixtures.write(avantAttribut, to: "attribut-local.jpg", in: banc.photos)
        let bilanAttribut = try banc.ecrire(urlAttribut, 5, relecture: tokenExifTool)
        try assertVerifie(bilanAttribut, avant: avantAttribut, url: urlAttribut)
        let apresAttribut = try Data(contentsOf: urlAttribut)
        XCTAssertNotNil(apresAttribut.range(of: Data(premiere.utf8)))
        XCTAssertNotNil(apresAttribut.range(of: Data(suivante.utf8)))
        XCTAssertNil(apresAttribut.range(of: Data("etoile:Rating=".utf8)))
        XCTAssertNotNil(apresAttribut.range(of: Data("<etoile:Rating>5</etoile:Rating>".utf8)))
        XCTAssertEqual(tokenExifTool(urlAttribut), .stars(5))

        let avantAbsent = try jpegAvecPaquet(enveloppe(absent))
        let urlAbsent = try KeywordFixtures.write(avantAbsent, to: "sans-declaration.jpg", in: banc.photos)
        let bilanAbsent = try banc.ecrire(urlAbsent, 4, relecture: tokenExifTool)
        try assertVerifie(bilanAbsent, avant: avantAbsent, url: urlAbsent)
        let apresAbsent = try Data(contentsOf: urlAbsent)
        XCTAssertNotNil(apresAbsent.range(of: Data(premiere.utf8)))
        XCTAssertNotNil(apresAbsent.range(of: Data(suivante.utf8)))
        XCTAssertNotNil(apresAbsent.range(of: Data("xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\"".utf8)))
        XCTAssertEqual(tokenExifTool(urlAbsent), .stars(4))
        XCTAssertEqual(MetadataReader().readImage(at: urlAbsent, fileExtension: "jpg").rating, .stars(4))

        let avantHeritee = try jpegAvecPaquet(paquetXMP(heritee))
        let urlHeritee = try KeywordFixtures.write(avantHeritee, to: "heritee.jpg", in: banc.photos)
        let bilanHeritee = try banc.ecrire(urlHeritee, 2, relecture: tokenExifTool)
        try assertVerifie(bilanHeritee, avant: avantHeritee, url: urlHeritee)
        let apresHeritee = try Data(contentsOf: urlHeritee)
        XCTAssertNotNil(apresHeritee.range(of: Data(premiere.utf8)))
        XCTAssertEqual(tokenExifTool(urlHeritee), .stars(2))
        XCTAssertEqual(MetadataReader().readImage(at: urlHeritee, fileExtension: "jpg").rating, .stars(2))
    }

    func testChampsDiscordantsEtRatingEXIFRefusentSansEcrire() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let base = try KeywordFixtures.jpeg()
        func insere(_ segment: Data) -> Data { Data(base.prefix(2)) + segment + base.dropFirst(2) }
        let cas: [(String, Data)] = [
            ("microsoft.jpg", try jpegNote("<xmp:Rating>4</xmp:Rating><MicrosoftPhoto:Rating>1</MicrosoftPhoto:Rating>")),
            ("acdsee.jpg", try jpegNote("<xmp:Rating>3</xmp:Rating><acdsee:rating xmlns:acdsee=\"http://ns.acdsee.com/iptc/1.0/\">1</acdsee:rating>")),
            ("deux.jpg", try jpegNote("<xmp:Rating>2</xmp:Rating><xmp:Rating>4</xmp:Rating>")),
            ("invalide.jpg", try jpegNote("<xmp:Rating>non</xmp:Rating>")),
            ("pourcentage.jpg", try jpegNote("<xmp:Rating>3</xmp:Rating><xmp:RatingPercent>50</xmp:RatingPercent>")),
            ("inconnu.jpg", try jpegNote("<foo:Rating>3</foo:Rating>")),
            ("exif.jpg", insere(exifAPP1(note: 4))),
            ("exif-pourcent.jpg", insere(exifAPP1(note: nil, percent: 75))),
            ("etendu.jpg", insere(segmentEtendu())),
            ("double-xmp.jpg", insere(segmentXMP("<xmp:Rating>1</xmp:Rating>") + segmentXMP("<xmp:Rating>2</xmp:Rating>"))),
            ("deux-scans.jpg", secondScan(base)),
            ("mpf.jpg", insere(segmentMPF())),
        ]
        for (nom, avant) in cas {
            let url = try KeywordFixtures.write(avant, to: nom, in: banc.photos)
            let bilan = try banc.ecrire(url, 5, relecture: tokenExifTool)
            if nom == "deux-scans.jpg" {
                XCTAssertEqual(bilan.etat.kind, .verified, "\(bilan.etat) \(bilan.constats)")
                XCTAssertEqual(tokenExifTool(url), .stars(5))
                continue
            }
            try assertInchange(bilan, raison: .structure, avant: avant, url: url)
            let effacement = try banc.ecrire(url, nil, relecture: tokenExifTool)
            try assertInchange(effacement, raison: .structure, avant: avant, url: url)
        }
    }

    func testEffacementRetireLesChampsConcordantsEtGardeLeReste() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try jpegNote("""
        <dc:subject><rdf:Bag><rdf:li>Architecture</rdf:li></rdf:Bag></dc:subject>\
        <xmp:Rating>4</xmp:Rating><MicrosoftPhoto:Rating>75</MicrosoftPhoto:Rating>\
        <acdsee:rating xmlns:acdsee="http://ns.acdsee.com/iptc/1.0/">4</acdsee:rating>
        """)
        let url = try KeywordFixtures.write(avant, to: "efface.jpg", in: banc.photos)
        let bilan = try banc.ecrire(url, nil, relecture: tokenExifTool)
        try assertVerifie(bilan, avant: avant, url: url)
        let apres = try Data(contentsOf: url)
        XCTAssertNotNil(apres.range(of: Data("Architecture".utf8)))
        XCTAssertNil(apres.range(of: Data("xmp:Rating".utf8)))
        XCTAssertNil(apres.range(of: Data("MicrosoftPhoto:Rating".utf8)))
        XCTAssertNil(apres.range(of: Data("acdsee:rating".utf8)))
        XCTAssertEqual(MetadataReader().readImage(at: url, fileExtension: "jpg").rating, .absent)
        XCTAssertEqual(tokenExifTool(url), .absent)
    }

    func testEffacementSansNoteLaisseLesOctetsIdentiques() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let sans = try KeywordFixtures.jpeg()
        let avec = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]))
        for (nom, avant) in [("sans.jpg", sans), ("avec.jpg", avec)] {
            let url = try KeywordFixtures.write(avant, to: nom, in: banc.photos)
            let bilan = try banc.ecrire(url, nil, relecture: tokenExifTool)
            try assertVerifie(bilan, avant: avant, url: url)
            XCTAssertEqual(try Data(contentsOf: url), avant)
            XCTAssertEqual(tokenExifTool(url), .absent)
        }
    }

    func testZeroEtRejetSontRemplacesSansEcrireUnRejet() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let zero = try jpegNote("<xmp:Rating>0</xmp:Rating>")
        let urlZero = try KeywordFixtures.write(zero, to: "zero.jpg", in: banc.photos)
        XCTAssertEqual(MetadataReader().readImage(at: urlZero, fileExtension: "jpg").rating, .zero)
        let ecrit = try banc.ecrire(urlZero, 2, relecture: tokenExifTool)
        try assertVerifie(ecrit, avant: zero, url: urlZero)
        XCTAssertEqual(tokenExifTool(urlZero), .stars(2))

        let rejet = try jpegNote("<xmp:Rating>-1</xmp:Rating>")
        let urlRejet = try KeywordFixtures.write(rejet, to: "rejet.jpg", in: banc.photos)
        let efface = try banc.ecrire(urlRejet, nil, relecture: tokenExifTool)
        try assertVerifie(efface, avant: rejet, url: urlRejet)
        let apres = try Data(contentsOf: urlRejet)
        XCTAssertNil(apres.range(of: Data("-1".utf8)))
        XCTAssertNil(apres.range(of: Data("<xmp:Rating>".utf8)))
        XCTAssertEqual(tokenExifTool(urlRejet), .absent)

        // Constitution 2.9.0 : un champ Microsoft présent avec un rejet XMP est une divergence.
        // Ce n'est pas digiKam:PickLabel. Le fichier ne doit pas être réécrit.
        let divergent = try jpegNote("<xmp:Rating>-1</xmp:Rating><MicrosoftPhoto:Rating>-1</MicrosoftPhoto:Rating>")
        let urlDivergent = try KeywordFixtures.write(divergent, to: "divergent.jpg", in: banc.photos)
        let refuse = try banc.ecrire(urlDivergent, nil, relecture: tokenExifTool)
        try assertInchange(refuse, raison: .structure, avant: divergent, url: urlDivergent)
    }

    func testPNGIsWrittenAndAPlainHEICStaysUntouched() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let png = try KeywordFixtures.plainImage(type: "public.png")
        let urlPNG = try KeywordFixtures.write(png, to: "note.png", in: banc.photos)
        let bilanPNG = try banc.ecrire(urlPNG, 4, relecture: tokenExifTool)
        XCTAssertEqual(bilanPNG.etat.kind, .verified, "\(bilanPNG.etat) \(bilanPNG.constats)")
        XCTAssertEqual(bilanPNG.preuve?.format, .png)
        XCTAssertEqual(tokenExifTool(urlPNG), .stars(4))
        XCTAssertEqual(RatingFileWrite.relectureApplication(urlPNG), .stars(4))

        let heic: Data
        do { heic = try KeywordFixtures.plainImage(type: "public.heic") }
        catch { throw XCTSkip("encodeur HEIC indisponible") }
        let urlHEIC = try KeywordFixtures.write(heic, to: "refus.heic", in: banc.photos)
        let bilanHEIC = try banc.ecrire(urlHEIC, 4, relecture: tokenExifTool)
        try assertInchange(bilanHEIC, raison: .structure, avant: heic, url: urlHEIC)
        XCTAssertEqual(bilanHEIC.preuve?.format, .heic)
        XCTAssertEqual(bilanHEIC.preuve?.acceptee, false)
    }

    func testIllisibleEtSauvegardeMalPlacee() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = Data("pas un jpeg".utf8)
        let url = try KeywordFixtures.write(avant, to: "casse.jpg", in: banc.photos)
        let bilan = try banc.ecrire(url, 3, relecture: tokenExifTool)
        try assertInchange(bilan, raison: .unreadable, avant: avant, url: url)

        let photo = try KeywordFixtures.write(try KeywordFixtures.jpeg(), to: "place.jpg", in: banc.photos)
        let octets = try Data(contentsOf: photo)
        let empreinte = try XCTUnwrap(RatingFileWrite.observer(photo))
        let refuse = RatingFileWrite.ecrire(
            au: photo, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 3)),
            sauvegardeDans: banc.photos.root, empreinte: empreinte, relecture: tokenExifTool
        )
        try assertInchange(refuse, raison: .access, avant: octets, url: photo)
    }

    func testChangementExterneEtInterruption() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try KeywordFixtures.jpeg(xmp: XMPFields(extra: "<xmp:Rating>2</xmp:Rating>"))
        let url = try KeywordFixtures.write(avant, to: "externe.jpg", in: banc.photos)
        let empreinte = try XCTUnwrap(RatingFileWrite.observer(url))
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 10)], ofItemAtPath: url.path
        )
        let date = RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 5)),
            sauvegardeDans: banc.sauvegardes.root, empreinte: empreinte, relecture: tokenExifTool
        )
        try assertInchange(date, raison: .externalChange, avant: avant, url: url)

        let modifie = avant + Data([0x00])
        try modifie.write(to: url)
        let contenu = RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: 5)),
            sauvegardeDans: banc.sauvegardes.root, empreinte: empreinte, relecture: tokenExifTool
        )
        try assertInchange(contenu, raison: .externalChange, avant: modifie, url: url)

        try avant.write(to: url)
        let avantCoupure = try banc.ecrire(url, 5, relecture: tokenExifTool, injection: .avantRemplacement)
        XCTAssertEqual(avantCoupure.etat.failureReason, .interrupted)
        XCTAssertEqual(try Data(contentsOf: url), avant)
        let copie = try XCTUnwrap(avantCoupure.sauvegarde)
        XCTAssertFalse(copie.restaurable)
        XCTAssertFalse(copie.emplacement.path.hasPrefix(banc.photos.root.path))
        XCTAssertEqual(try Data(contentsOf: copie.emplacement), avant)

        let apresCoupure = try banc.ecrire(url, 5, relecture: tokenExifTool, injection: .apresRemplacement)
        XCTAssertEqual(apresCoupure.etat.failureReason, .interrupted)
        XCTAssertEqual(apresCoupure.sauvegarde?.restaurable, false)
        XCTAssertEqual(try Data(contentsOf: url), avant)
        try assertDossierPropre(banc.photos.root)
    }

    func testRestaurationEtRemplacementSuccessif() throws {
        let banc = try Banc()
        defer { banc.remove() }
        let avant = try KeywordFixtures.jpeg(xmp: XMPFields(dcSubject: ["Architecture"]))
        let url = try KeywordFixtures.write(avant, to: "retour.jpg", in: banc.photos)
        let ecrit = try banc.ecrire(url, 4, relecture: tokenExifTool)
        try assertVerifie(ecrit, avant: avant, url: url)
        let octetsEcrits = try Data(contentsOf: url)
        let rendu = RatingFileWrite.restaurer(
            au: url, sauvegarde: try XCTUnwrap(ecrit.sauvegarde), octetsAttendus: octetsEcrits
        )
        XCTAssertEqual(rendu.kind, .local)
        XCTAssertNil(rendu.failureReason)
        XCTAssertEqual(try Data(contentsOf: url), avant)

        let second = try banc.ecrire(url, 2, relecture: tokenExifTool)
        try assertVerifie(second, avant: avant, url: url)
        let attendus = try Data(contentsOf: url)
        try avant.write(to: url)
        let refuse = RatingFileWrite.restaurer(
            au: url, sauvegarde: try XCTUnwrap(second.sauvegarde), octetsAttendus: attendus
        )
        XCTAssertEqual(refuse.failureReason, .externalChange)
        XCTAssertEqual(try Data(contentsOf: url), avant)

        let premier = try banc.ecrire(url, 2, relecture: tokenExifTool)
        try assertVerifie(premier, avant: avant, url: url)
        let intermediaire = try Data(contentsOf: url)
        let suivant = try banc.ecrire(url, 5, relecture: tokenExifTool)
        try assertVerifie(suivant, avant: intermediaire, url: url)
        XCTAssertEqual(tokenExifTool(url), .stars(5))
        XCTAssertEqual(sansXMP(avant), sansXMP(try Data(contentsOf: url)))
        XCTAssertNotNil(try Data(contentsOf: url).range(of: Data("Architecture".utf8)))
    }
}

private struct Banc {
    let photos: TemporaryLibrary
    let sauvegardes: TemporaryLibrary

    init() throws {
        photos = try TemporaryLibrary(prefix: "culling-write-photo")
        sauvegardes = try TemporaryLibrary(prefix: "culling-write-backup")
    }

    func remove() {
        photos.remove()
        sauvegardes.remove()
    }

    func ecrire(
        _ url: URL, _ etoiles: Int?, relecture: (URL) -> ExternalRatingToken,
        injection: InjectionEcriture = .aucune
    ) throws -> BilanEcriture {
        RatingFileWrite.ecrire(
            au: url, valeur: try XCTUnwrap(ValeurEcrite(etoiles: etoiles)),
            sauvegardeDans: sauvegardes.root,
            empreinte: try XCTUnwrap(RatingFileWrite.observer(url)),
            relecture: relecture, injection: injection
        )
    }
}

private func jpegNote(_ extra: String) throws -> Data {
    if extra.hasPrefix("<rdf:Description") {
        let paquet = KeywordFixtures.xmpString(XMPFields())
        let remplace = paquet.replacingOccurrences(
            of: "<rdf:Description rdf:about=\"\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:lr=\"http://ns.adobe.com/lightroom/1.0/\" xmlns:digiKam=\"http://www.digikam.org/ns/1.0/\" xmlns:MicrosoftPhoto=\"http://ns.microsoft.com/photo/1.0\" xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\">",
            with: extra
        )
        XCTAssertNotEqual(remplace, paquet)
        return try jpegAvecPaquet(remplace)
    }
    return try KeywordFixtures.jpeg(xmp: XMPFields(extra: extra))
}

private func enveloppe(_ descriptions: String) -> String {
    paquetXMP("<rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">\(descriptions)</rdf:RDF>")
}

private func paquetXMP(_ corps: String) -> String {
    "<?xpacket begin=\"\" id=\"W5M0MpCehiHzreSzNTczkc9d\"?><x:xmpmeta xmlns:x=\"adobe:ns:meta/\">\(corps)</x:xmpmeta><?xpacket end=\"w\"?>"
}

private func jpegAvecPaquet(_ paquet: String) throws -> Data {
    let base = try KeywordFixtures.jpeg()
    let charge = Data("http://ns.adobe.com/xap/1.0/\0".utf8) + Data(paquet.utf8)
    var segment = Data([0xFF, 0xE1])
    let longueur = UInt16(charge.count + 2)
    segment.append(UInt8(longueur >> 8))
    segment.append(UInt8(longueur & 0xFF))
    segment.append(charge)
    return Data(base.prefix(2)) + segment + base.dropFirst(2)
}

private func exifAPP1(note: UInt16?, percent: UInt16? = nil) -> Data {
    func le16(_ valeur: UInt16, dans data: inout Data) {
        data.append(UInt8(valeur & 0xFF))
        data.append(UInt8(valeur >> 8))
    }
    func le32(_ valeur: UInt32, dans data: inout Data) {
        le16(UInt16(valeur & 0xFFFF), dans: &data)
        le16(UInt16(valeur >> 16), dans: &data)
    }
    func entree(balise: UInt16, valeur: UInt16) -> Data {
        var entree = Data()
        le16(balise, dans: &entree)
        le16(3, dans: &entree)
        le32(1, dans: &entree)
        le16(valeur, dans: &entree)
        le16(0, dans: &entree)
        return entree
    }
    var entrees = [entree(balise: 0x0112, valeur: 1)]
    if let note { entrees.append(entree(balise: 0x4746, valeur: note)) }
    if let percent { entrees.append(entree(balise: 0x4749, valeur: percent)) }
    var tiff = Data([0x49, 0x49, 0x2A, 0x00, 0x08, 0x00, 0x00, 0x00])
    le16(UInt16(entrees.count), dans: &tiff)
    for entree in entrees { tiff.append(entree) }
    le32(0, dans: &tiff)
    let charge = Data("Exif\0\0".utf8) + tiff
    var segment = Data([0xFF, 0xE1])
    let longueur = UInt16(charge.count + 2)
    segment.append(UInt8(longueur >> 8))
    segment.append(UInt8(longueur & 0xFF))
    segment.append(charge)
    return segment
}

private func segmentXMP(_ extra: String) -> Data {
    let paquet = KeywordFixtures.xmpString(XMPFields(extra: extra))
    let charge = Data("http://ns.adobe.com/xap/1.0/\0".utf8) + Data(paquet.utf8)
    var segment = Data([0xFF, 0xE1])
    let longueur = UInt16(charge.count + 2)
    segment.append(UInt8(longueur >> 8))
    segment.append(UInt8(longueur & 0xFF))
    segment.append(charge)
    return segment
}

private func segmentMPF() -> Data {
    var charge = Data("MPF\0".utf8)
    charge.append(Data(repeating: 0, count: 8))
    var segment = Data([0xFF, 0xE2])
    let longueur = UInt16(charge.count + 2)
    segment.append(UInt8(longueur >> 8))
    segment.append(UInt8(longueur & 0xFF))
    segment.append(charge)
    return segment
}

private func secondScan(_ data: Data) -> Data {
    guard let fin = data.range(of: Data([0xFF, 0xD9]), options: .backwards) else { return data }
    return data[..<fin.lowerBound] + Data([0xFF, 0xDA, 0x00, 0x02]) + data[fin.lowerBound...]
}

private func segmentEtendu() -> Data {
    var charge = Data("http://ns.adobe.com/xmp/extension/\0".utf8)
    charge.append(Data(repeating: 0x11, count: 32))
    var segment = Data([0xFF, 0xE1])
    let longueur = UInt16(charge.count + 2)
    segment.append(UInt8(longueur >> 8))
    segment.append(UInt8(longueur & 0xFF))
    segment.append(charge)
    return segment
}

/// Octets du fichier privé de chaque segment APP1 XMP standard.
private func sansXMP(_ data: Data) -> Data {
    let signature = Data("http://ns.adobe.com/xap/1.0/\0".utf8)
    var reste = data
    var resultat = Data()
    while let plage = reste.range(of: signature) {
        guard plage.lowerBound >= 4 else { return data }
        let indexLongueur = plage.lowerBound - 2
        let longueur = Int(reste[indexLongueur]) << 8 | Int(reste[indexLongueur + 1])
        let debut = indexLongueur - 2
        let fin = indexLongueur + longueur
        guard longueur >= signature.count + 2, fin <= reste.count else { return data }
        resultat.append(reste[reste.startIndex ..< debut])
        reste = reste[fin...]
    }
    resultat.append(reste)
    return resultat
}

private func tokenExifTool(_ url: URL) -> ExternalRatingToken {
    LectureExif.partagee.token(url)
}

private final class LectureExif {
    static let partagee = LectureExif()
    var dernier = ""
    private let exiftool = URL(fileURLWithPath: "/opt/homebrew/bin/exiftool")

    func releve(_ url: URL) -> String {
        _ = token(url)
        return "\(url.lastPathComponent) \(dernier)"
    }

    func token(_ url: URL) -> ExternalRatingToken {
        let process = Process()
        process.executableURL = exiftool
        process.arguments = ["-j", "-G1", "-n", "-charset", "utf8", url.path]
        let sortie = Pipe()
        let erreur = Pipe()
        process.standardOutput = sortie
        process.standardError = erreur
        do { try process.run() } catch {
            dernier = "\(error)"
            return .unreadable
        }
        process.waitUntilExit()
        let data = sortie.fileHandleForReading.readDataToEndOfFile()
        let err = erreur.fileHandleForReading.readDataToEndOfFile()
        dernier = (String(data: data, encoding: .utf8) ?? "") + (String(data: err, encoding: .utf8) ?? "")
        guard process.terminationStatus == 0,
              let json = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let objet = json.first
        else { return .unreadable }
        if avertitURIIncorrecte(objet) { return .unreadable }
        var xmp: String?
        var microsoft: String?
        var acdsee: String?
        var intrus = false
        for (cle, valeur) in objet {
            let bas = cle.lowercased()
            guard let nom = bas.split(separator: ":").last.map(String.init),
                  nom == "rating" || nom == "ratingpercent"
            else { continue }
            let groupe = bas.split(separator: ":").dropLast().joined(separator: ":")
            let texte: String
            if let nombre = valeur as? NSNumber { texte = nombre.stringValue }
            else if let chaine = valeur as? String { texte = chaine }
            else { intrus = true; continue }
            if nom == "ratingpercent" {
                // ExifTool nomme ainsi `MicrosoftPhoto:Rating`. Ailleurs, RatingPercent n'est pas cette note.
                if groupe.contains("microsoft") {
                    if microsoft == nil { microsoft = texte } else if microsoft != texte { intrus = true }
                } else { intrus = true }
                continue
            }
            if groupe.contains("xmp-xmp") || groupe.contains("xmp-xap") {
                if xmp == nil { xmp = texte } else if xmp != texte { intrus = true }
            } else if groupe.contains("microsoft") {
                if microsoft == nil { microsoft = texte } else if microsoft != texte { intrus = true }
            } else if groupe.contains("acdsee") {
                if acdsee == nil { acdsee = texte } else if acdsee != texte { intrus = true }
            } else {
                intrus = true
            }
        }
        if intrus { return .contradictory }
        return ExternalRatingRules.token(xmp: xmp, microsoft: microsoft, acdsee: acdsee)
    }
}

private func avertitURIIncorrecte(_ objet: [String: Any]) -> Bool {
    let valeurs: [String]
    if let texte = objet["ExifTool:Warning"] as? String { valeurs = [texte] }
    else if let liste = objet["ExifTool:Warning"] as? [String] { valeurs = liste }
    else { valeurs = [] }
    return valeurs.contains { $0.contains("incorrect URI") }
}

private func pourcentageMicrosoftExif(_ url: URL) -> Int? {
    _ = tokenExifTool(url)
    guard let data = LectureExif.partagee.dernier.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
          let objet = json.first
    else { return nil }
    for (cle, valeur) in objet {
        let bas = cle.lowercased()
        guard bas.contains("microsoft"), bas.hasSuffix("ratingpercent") else { continue }
        if let nombre = valeur as? NSNumber { return nombre.intValue }
        if let texte = valeur as? String { return Int(texte) }
    }
    return nil
}

private func assertVerifie(
    _ bilan: BilanEcriture, avant: Data, url: URL,
    file: StaticString = #filePath, line: UInt = #line
) throws {
    let apres = try Data(contentsOf: url)
    XCTAssertEqual(bilan.etat.kind, .verified, "\(bilan.etat) \(bilan.constats) \(LectureExif.partagee.releve(url))", file: file, line: line)
    XCTAssertNil(bilan.etat.failureReason, file: file, line: line)
    XCTAssertEqual(bilan.preuve?.format, .jpeg, file: file, line: line)
    XCTAssertEqual(bilan.preuve?.acceptee, true, file: file, line: line)
    XCTAssertEqual(bilan.constats.note, .identique, file: file, line: line)
    XCTAssertEqual(bilan.constats.pixels, .identique, file: file, line: line)
    XCTAssertEqual(bilan.constats.contenuCompresse, .identique, file: file, line: line)
    XCTAssertEqual(bilan.constats.imagesAuxiliaires, .identique, file: file, line: line)
    XCTAssertEqual(bilan.constats.metadonneesEtrangeres, .identique, file: file, line: line)
    XCTAssertEqual(sansXMP(avant), sansXMP(apres), file: file, line: line)
    let signature = Data("http://ns.adobe.com/xap/1.0/\0".utf8)
    if let place = avant.range(of: signature), let suivant = apres.range(of: signature),
       place.lowerBound >= 4, suivant.lowerBound >= 4 {
        XCTAssertEqual(
            Data(avant[..<(place.lowerBound - 4)]), Data(apres[..<(suivant.lowerBound - 4)]),
            file: file, line: line
        )
    }
    let sauvegarde = try XCTUnwrap(bilan.sauvegarde, file: file, line: line)
    XCTAssertTrue(sauvegarde.restaurable, file: file, line: line)
    XCTAssertFalse(sauvegarde.emplacement.standardizedFileURL.path.hasPrefix(url.deletingLastPathComponent().standardizedFileURL.path + "/"), file: file, line: line)
    XCTAssertEqual(try Data(contentsOf: sauvegarde.emplacement), avant, file: file, line: line)
    try assertDossierPropre(url.deletingLastPathComponent(), file: file, line: line)
}

private func assertInchange(
    _ bilan: BilanEcriture, raison: EcritureFailure, avant: Data, url: URL,
    file: StaticString = #filePath, line: UInt = #line
) throws {
    XCTAssertEqual(bilan.etat.kind, .failed, "\(bilan.etat) \(LectureExif.partagee.releve(url))", file: file, line: line)
    XCTAssertEqual(bilan.etat.failureReason, raison, file: file, line: line)
    XCTAssertNotEqual(bilan.preuve?.acceptee, true, file: file, line: line)
    XCTAssertEqual(try Data(contentsOf: url), avant, file: file, line: line)
    try assertDossierPropre(url.deletingLastPathComponent(), file: file, line: line)
}

private func assertDossierPropre(_ dossier: URL, file: StaticString = #filePath, line: UInt = #line) throws {
    let noms = try FileManager.default.contentsOfDirectory(atPath: dossier.path)
    XCTAssertFalse(noms.contains { $0.hasSuffix(".xmp") || $0.contains("culling-tmp") }, "\(noms)", file: file, line: line)
}
