import CullingCore
import Foundation

// Slice 006, T005 : la matrice de fixtures P01 à P29 (`specs/006-people-from-metadata/research.md`, section 8)
// et ce que la lecture doit en tirer. **Tout est synthétique** : des noms inventés, des images fabriquées, un dossier
// temporaire. Aucune bibliothèque, photo ou sidecar réels, aucun fichier d'un vrai logiciel : ces fixtures prouvent
// que Culling lit **ce qu'elles contiennent**, pas ce qu'écrit digiKam ou un autre outil.

public struct PeopleFixture {
    public let id: String
    public let path: String
    public let state: PeopleReadingState
    /// « Camille [image · zone de visage] » : nom (orthographe de la photo) et provenance, triés.
    public let people: [String]
    public let unnamedFaces: Int
    public let invalidRegions: Int
    public let notices: [PeopleNotice]
}

public extension PhotoPeopleInfo {
    var summary: [String] { people.map { "\($0.displayName) [\($0.provenanceLabel)]" } }
}

public enum PeopleLibraryFixtures {
    public static let photoCount = 29

    /// Nombres attendus par la section « PERSONNES », ordre d'affichage (nombre décroissant, puis nom).
    public static let expectedPeople: [(name: String, count: Int)] = [
        ("Thomas", 8), ("Camille", 7), ("Sophie", 5), ("Éloïse", 2), ("Camille Durand", 1),
    ]

    private static func face(_ name: String?, x: Double = 0.5, y: Double = 0.5) -> PeopleRegion {
        PeopleRegion(name: name, x: x, y: y, w: 0.2, h: 0.3)
    }

    @discardableResult
    public static func populate(_ library: TemporaryLibrary) throws -> [PeopleFixture] {
        var cases: [PeopleFixture] = []
        func add(
            _ id: String, _ path: String, _ state: PeopleReadingState, _ people: [String] = [],
            unnamed: Int = 0, invalid: Int = 0, notices: [PeopleNotice] = []
        ) {
            cases.append(PeopleFixture(
                id: id, path: path, state: state, people: people, unnamedFaces: unnamed, invalidRegions: invalid, notices: notices
            ))
        }
        func jpeg(_ fragments: [PeopleXMP.Fragment], orientation: Int? = nil) throws -> Data {
            guard case let .written(data) = try PeopleImages.image(.jpeg, packet: PeopleXMP.packet(fragments), orientation: orientation)
            else { throw TemporaryLibraryError.contextUnavailable }
            return data
        }
        func image(_ format: PeopleImages.Format, _ fragments: [PeopleXMP.Fragment]) throws -> Data {
            guard case let .written(data) = try PeopleImages.image(format, packet: PeopleXMP.packet(fragments))
            else { throw TemporaryLibraryError.contextUnavailable }
            return data
        }
        func sidecar(_ fragments: [PeopleXMP.Fragment]) -> Data { PeopleXMP.packet(fragments) }
        let zone = "image · zone de visage"
        let sidecarZone = "sidecar · zone de visage"

        // P01 : un visage nommé, zone valide.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face("Camille")])]), to: "portrait-camille.jpg", in: library)
        add("P01", "portrait-camille.jpg", .withPeople, ["Camille [\(zone)]"])

        // P02 : trois visages.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face("Camille", x: 0.2), face("Thomas", x: 0.5), face("Sophie", x: 0.8)])]),
                                  to: "groupe-trois.jpg", in: library)
        add("P02", "groupe-trois.jpg", .withPeople, ["Camille [\(zone)]", "Sophie [\(zone)]", "Thomas [\(zone)]"])

        // P03 : Microsoft, avec rectangle (coin supérieur gauche).
        try KeywordFixtures.write(jpeg([PeopleXMP.microsoft([PeopleRegion(name: "Thomas", type: nil, x: 0.1, y: 0.1, w: 0.2, h: 0.3)])]),
                                  to: "thomas-microsoft.jpg", in: library)
        add("P03", "thomas-microsoft.jpg", .withPeople, ["Thomas [\(zone)]"])

        // P04 : Microsoft, nom sans rectangle.
        try KeywordFixtures.write(jpeg([PeopleXMP.microsoft([PeopleRegion(name: "Sophie", type: nil)], withRectangle: false)]),
                                  to: "sophie-nom-seul.jpg", in: library)
        add("P04", "sophie-nom-seul.jpg", .withPeople, ["Sophie [image · nom seul]"])

        // P05 : IPTC `PersonInImage`.
        try KeywordFixtures.write(jpeg([PeopleXMP.personInImage(["Thomas", "\u{00C9}lo\u{00EF}se"])]), to: "personnes-iptc.jpg", in: library)
        add("P05", "personnes-iptc.jpg", .withPeople, ["\u{00C9}lo\u{00EF}se [image · nom seul]", "Thomas [image · nom seul]"])

        // P06 : le même visage dans deux structures : une personne, deux schémas.
        try KeywordFixtures.write(jpeg([
            PeopleXMP.mwg([face("Camille")]), PeopleXMP.microsoft([PeopleRegion(name: "Camille", type: nil, x: 0.4, y: 0.35, w: 0.2, h: 0.3)]),
        ]), to: "meme-visage-deux-structures.jpg", in: library)
        add("P06", "meme-visage-deux-structures.jpg", .withPeople, ["Camille [\(zone)]"])

        // P07 : sidecar seul, sur une image sans métadonnées.
        try KeywordFixtures.write(KeywordFixtures.plainImage(type: "public.tiff", shade: 0.3), to: "sidecar-seul.tiff", in: library)
        try KeywordFixtures.write(sidecar([PeopleXMP.mwg([face("Sophie")])]), to: "sidecar-seul.tiff.xmp", in: library)
        add("P07", "sidecar-seul.tiff", .withPeople, ["Sophie [\(sidecarZone)]"])

        // P08 : image et sidecar, sources réunies.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face("Camille")])]), to: "image-et-sidecar.jpg", in: library)
        try KeywordFixtures.write(sidecar([PeopleXMP.mwg([face("Camille", x: 0.3), face("Thomas", x: 0.7)])]), to: "image-et-sidecar.jpg.xmp", in: library)
        add("P08", "image-et-sidecar.jpg", .withPeople, ["Camille [image et sidecar · zone de visage]", "Thomas [\(sidecarZone)]"])

        // P09 : des mots-clés « Camille » et « People/Thomas » ne sont pas des personnes.
        try KeywordFixtures.write(jpeg([PeopleXMP.keywords(["Camille", "People/Thomas"])]), to: "mot-cle-prenom.jpg", in: library)
        add("P09", "mot-cle-prenom.jpg", .noPerson)

        // P10 : un visage sans nom.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face(nil)])]), to: "zone-sans-nom.jpg", in: library)
        add("P10", "zone-sans-nom.jpg", .noPerson, unnamed: 1)

        // P11 : un animal n'est pas une personne.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([PeopleRegion(name: "Rex", type: "Pet")])]), to: "animal.jpg", in: library)
        add("P11", "animal.jpg", .noPerson)

        // P12 : casse et espaces : réuni à Camille.
        try KeywordFixtures.write(jpeg([PeopleXMP.microsoft([PeopleRegion(name: "  camille  ", type: nil, x: 0.4, y: 0.35, w: 0.2, h: 0.3)])]),
                                  to: "casse-et-espaces.jpg", in: library)
        add("P12", "casse-et-espaces.jpg", .withPeople, ["camille [\(zone)]"])

        // P13 : « Camille Durand » est une autre ligne.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face("Camille Durand")])]), to: "nom-complet.jpg", in: library)
        add("P13", "nom-complet.jpg", .withPeople, ["Camille Durand [\(zone)]"])

        // P14, P15 : orientation EXIF 6 et 8 : les noms ne changent pas ; aucune géométrie n'est convertie ni conservée.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face("Thomas")])], orientation: 6), to: "orientation-6.jpg", in: library)
        add("P14", "orientation-6.jpg", .withPeople, ["Thomas [\(zone)]"])
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face("Thomas")])], orientation: 8), to: "orientation-8.jpg", in: library)
        add("P15", "orientation-8.jpg", .withPeople, ["Thomas [\(zone)]"])

        // P16 : géométrie invalide : le nom est conservé, la zone est invalide.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([PeopleRegion(name: "Sophie", x: 1.7, y: 0.5, w: -0.2, h: 0.3)])]),
                                  to: "geometrie-invalide.jpg", in: library)
        add("P16", "geometrie-invalide.jpg", .withPeople, ["Sophie [\(zone)]"], invalid: 1)

        // P17 : un élément `Regions` dont la liste n'est pas lisible : jamais « aucune personne ». Écrit dans un sidecar,
        // pour que l'extracteur voie le paquet tel quel (ImageIO peut le re-sérialiser autrement).
        try KeywordFixtures.write(KeywordFixtures.plainImage(type: "public.jpeg", shade: 0.4), to: "regions-non-interpretables.jpg", in: library)
        try KeywordFixtures.write(sidecar([PeopleXMP.opaqueRegions()]), to: "regions-non-interpretables.jpg.xmp", in: library)
        add("P17", "regions-non-interpretables.jpg", .noPerson, notices: [.namesPotentiallyIncomplete(.regionsNotInterpreted)])

        // P18 : sidecar tronqué : les noms de l'image restent, l'avertissement dit le sidecar illisible.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face("Thomas")])]), to: "sidecar-tronque.jpg", in: library)
        let whole = sidecar([PeopleXMP.mwg([face("Sophie")])])
        try KeywordFixtures.write(Data(whole.prefix(whole.count / 2)), to: "sidecar-tronque.jpg.xmp", in: library)
        add("P18", "sidecar-tronque.jpg", .withPeople, ["Thomas [\(zone)]"], notices: [.sidecarUnreadable("sidecar-tronque.jpg.xmp")])

        // P19 : JPEG tronqué : illisible.
        try KeywordFixtures.write(KeywordFixtures.truncatedJPEG(), to: "jpeg-tronque.jpg", in: library)
        add("P19", "jpeg-tronque.jpg", .unread, notices: [.imageUnreadable])

        // P20 : GIF sans sidecar : non lu.
        try library.addImage("animation.gif", format: .gif, shade: 0.58)
        add("P20", "animation.gif", .unread, notices: [.imageFormatUnsupported])

        // P21 : aucune métadonnée.
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.45), to: "sans-metadonnees.jpg", in: library)
        add("P21", "sans-metadonnees.jpg", .noPerson)

        // P22 : noms vides et d'espaces : deux visages sans nom.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face(""), face("   ", x: 0.8)])]), to: "noms-vides.jpg", in: library)
        add("P22", "noms-vides.jpg", .noPerson, unnamed: 2)

        // P23 : sidecar, autre préfixe pour les mêmes URI, propriétés en attributs.
        try KeywordFixtures.write(KeywordFixtures.plainImage(type: "public.tiff", shade: 0.5), to: "autre-prefixe.tiff", in: library)
        try KeywordFixtures.write(sidecar([PeopleXMP.mwg([face("Sophie")], form: .attributes, prefix: "regions", areaPrefix: "zone", dimPrefix: "dims")]),
                                  to: "autre-prefixe.tiff.xmp", in: library)
        add("P23", "autre-prefixe.tiff", .withPeople, ["Sophie [\(sidecarZone)]"])

        // P24 : deux visages de même nom : une photo.
        try KeywordFixtures.write(jpeg([PeopleXMP.mwg([face("Camille", x: 0.25), face("Camille", x: 0.75)])]), to: "deux-camille.jpg", in: library)
        add("P24", "deux-camille.jpg", .withPeople, ["Camille [\(zone)]"])

        // P25 : sidecar vide : illisible, jamais « aucune personne ».
        try KeywordFixtures.write(KeywordFixtures.plainImage(type: "public.png", shade: 0.55), to: "sidecar-illisible.png", in: library)
        try KeywordFixtures.write(Data(), to: "sidecar-illisible.png.xmp", in: library)
        add("P25", "sidecar-illisible.png", .unread, notices: [.sidecarUnreadable("sidecar-illisible.png.xmp")])

        // P26 : HEIC, régions MWG seules : le nom MWG n'est pas rendu par ImageIO. Limite signalée, aucune conclusion.
        try KeywordFixtures.write(image(.heic, [PeopleXMP.mwg([face("Camille", x: 0.3), face("Thomas", x: 0.7)])]), to: "heic-mwg.heic", in: library)
        add("P26", "heic-mwg.heic", .noPerson, notices: [.namesPotentiallyIncomplete(.mwgNamesUnsupported)])

        // P27 : HEIC, MWG et Microsoft : le nom Microsoft est lu ; la limite MWG reste signalée.
        try KeywordFixtures.write(image(.heic, [
            PeopleXMP.mwg([face("Sophie")]), PeopleXMP.microsoft([PeopleRegion(name: "Thomas", type: nil, x: 0.1, y: 0.1, w: 0.2, h: 0.3)]),
        ]), to: "heic-mwg-et-microsoft.heic", in: library)
        add("P27", "heic-mwg-et-microsoft.heic", .withPeople, ["Thomas [\(zone)]"], notices: [.namesPotentiallyIncomplete(.mwgNamesUnsupported)])

        // P28 : « HEIF » par fixture adaptée (HEIC dont la marque `ftyp` est `mif1`, extension `.heif`) : même conduite.
        guard case let .written(heic) = try PeopleImages.foreignImage(.heic, packet: PeopleXMP.packet([
            PeopleXMP.mwg([face("Camille")]), PeopleXMP.microsoft([PeopleRegion(name: "Camille", type: nil, x: 0.4, y: 0.35, w: 0.2, h: 0.3)]),
        ])) else { throw TemporaryLibraryError.contextUnavailable }
        var heif = heic
        guard let ftyp = heif.range(of: Data("ftyp".utf8)) else { throw TemporaryLibraryError.contextUnavailable }
        heif.replaceSubrange(ftyp.upperBound..<(ftyp.upperBound + 4), with: Data("mif1".utf8))
        try KeywordFixtures.write(heif, to: "heif-adapte.heif", in: library)
        add("P28", "heif-adapte.heif", .withPeople, ["Camille [\(zone)]"], notices: [.namesPotentiallyIncomplete(.mwgNamesUnsupported)])

        // P29 : GIF avec un sidecar : seules les personnes du sidecar sont lues.
        try library.addImage("animation-sidecar.gif", format: .gif, shade: 0.6)
        try KeywordFixtures.write(sidecar([PeopleXMP.mwg([face("\u{00C9}lo\u{00EF}se")])]), to: "animation-sidecar.gif.xmp", in: library)
        add("P29", "animation-sidecar.gif", .withPeople, ["\u{00C9}lo\u{00EF}se [\(sidecarZone)]"], notices: [.imageFormatUnsupported])

        return cases
    }
}

public extension PeopleLibraryFixtures {
    /// `count` personnes de noms propres (longs ou courts) : une photo par nom (`solo-NN.jpg`) et une photo
    /// (`tous.jpg`) qui les porte toutes. Chaque personne compte donc 2 photos. Sert aux essais de liste longue
    /// et de disposition ; synthétique, dossier temporaire.
    @discardableResult
    static func populateMany(_ library: TemporaryLibrary, people count: Int, longNames: Bool) throws -> [String] {
        let names = (0..<count).map { index in
            longNames
                ? String(format: "Personne-%02d au nom particulièrement long pour éprouver la mise en page", index)
                : String(format: "Personne %02d", index)
        }
        func jpeg(_ names: [String]) throws -> Data {
            let faces = names.enumerated().map { index, name in
                PeopleRegion(name: name, x: 0.1 + 0.8 * Double(index) / Double(max(names.count, 1)), y: 0.5, w: 0.01, h: 0.1)
            }
            guard case let .written(data) = try PeopleImages.image(.jpeg, packet: PeopleXMP.packet([PeopleXMP.mwg(faces)]))
            else { throw TemporaryLibraryError.contextUnavailable }
            return data
        }
        for (index, name) in names.enumerated() {
            try KeywordFixtures.write(jpeg([name]), to: String(format: "solo-%02d.jpg", index), in: library)
        }
        try KeywordFixtures.write(jpeg(names), to: "tous.jpg", in: library)
        return names
    }
}

// MARK: - Démonstration (slice 006, T033)

public extension PeopleLibraryFixtures {
    /// Les deux fichiers **nommés** que `refreshForDemo` touche.
    static let demoRewritten = "nom-complet.jpg"
    static let demoNewSidecar = "sans-metadonnees.jpg.xmp"

    /// Ce que `refreshForDemo` fait, en une phrase par changement (repris par `quickstart.md`).
    static let demoChanges: [String] = [
        "\(demoRewritten) : l'image est réécrite sans aucune personne (« Camille Durand » passe de 1 à 0 photo)",
        "\(demoNewSidecar) : un sidecar est ajouté, avec le nom « Sophie » (« Sophie » passe de 5 à 6 photos)",
    ]

    /// Simule un autre outil qui retire un nom d'une image et en ajoute un dans un sidecar : deux changements, deux
    /// noms de fichier fixes, **une seule fois**, **seulement** dans un dossier de démonstration reconnu
    /// (`KeywordFixtures.requireDemoFolder`). Toute garde est vérifiée avant la première écriture. Ne supprime
    /// jamais rien.
    static func refreshForDemo(_ library: TemporaryLibrary) throws {
        let manager = FileManager.default
        func refuse(_ reason: String) -> TemporaryLibraryError {
            TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : \(reason)")
        }
        try KeywordFixtures.requireDemoFolder(library)
        guard !manager.fileExists(atPath: library.url(demoNewSidecar).path) else { throw refuse("déjà modifié") }
        for name in [demoRewritten, "sans-metadonnees.jpg"] {
            let url = library.url(name)
            guard !KeywordFixtures.isSymbolicLink(url) else { throw refuse("\(name) est un lien symbolique") }
            guard KeywordFixtures.isRegularFile(url) else { throw refuse("\(name) manque ou n'est pas un fichier") }
        }
        let later = Date(timeIntervalSinceNow: 5)
        try KeywordFixtures.write(KeywordFixtures.jpeg(shade: 0.91), to: demoRewritten, in: library, modified: later)
        try KeywordFixtures.write(
            PeopleXMP.packet([PeopleXMP.mwg([PeopleRegion(name: "Sophie", x: 0.5, y: 0.5, w: 0.2, h: 0.3)])]),
            to: demoNewSidecar, in: library, modified: later
        )
    }
}

public extension PeopleXMP {
    /// Un élément `Regions` dont la liste contient du contenu que l'extracteur ne reconnaît pas (aucun `rdf:li`).
    static func opaqueRegions() -> Fragment {
        Fragment(
            namespaces: [("mwg-rs", mwgRegions)],
            body: "<mwg-rs:Regions rdf:parseType=\"Resource\"><mwg-rs:RegionList><mwg-rs:Unknown><mwg-rs:Shape>circle</mwg-rs:Shape></mwg-rs:Unknown></mwg-rs:RegionList></mwg-rs:Regions>"
        )
    }
}
