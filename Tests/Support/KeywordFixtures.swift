import CoreGraphics
import CullingCore
import Foundation
import ImageIO

/// Une photo de la matrice de fixtures de `specs/003-photo-keywords/plan.md`
/// (F01 à F22) et ce que la lecture doit en tirer. Les fixtures sont
/// synthétiques, écrites dans un dossier temporaire : aucune photo, aucun
/// sidecar, aucun catalogue réel.
public struct KeywordFixture {
    public let id: String
    /// Chemin relatif de la photo dans la bibliothèque de fixtures.
    public let path: String
    public let state: KeywordReadingState
    /// « Lieux › Architecture [image] » : mot-clé et provenance, sans ordre imposé.
    public let keywords: [String]
    public let notices: [KeywordNotice]
}

public extension PhotoKeywordInfo {
    /// Forme comparable aux attentes des fixtures.
    var summary: [String] {
        keywords.map { "\($0.displayText) [\($0.sources.text)]" }.sorted()
    }
}

/// Champs XMP d'un paquet fabriqué pour les fixtures.
public struct XMPFields {
    public var dcSubject: [String] = []
    public var hierarchicalSubject: [String] = []
    public var digiKamTagsList: [String] = []
    public var microsoftLastKeyword: [String] = []
    /// Contenu ajouté tel quel (par exemple `<xmp:Rating>3</xmp:Rating>`).
    public var extra = ""

    public init(
        dcSubject: [String] = [], hierarchicalSubject: [String] = [],
        digiKamTagsList: [String] = [], microsoftLastKeyword: [String] = [], extra: String = ""
    ) {
        self.dcSubject = dcSubject
        self.hierarchicalSubject = hierarchicalSubject
        self.digiKamTagsList = digiKamTagsList
        self.microsoftLastKeyword = microsoftLastKeyword
        self.extra = extra
    }
}

public enum KeywordFixtures {
    // MARK: - XMP

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func list(_ element: String, kind: String, _ values: [String]) -> String {
        guard !values.isEmpty else { return "" }
        let items = values.map { "<rdf:li>\(escape($0))</rdf:li>" }.joined()
        return "<\(element)><rdf:\(kind)>\(items)</rdf:\(kind)></\(element)>"
    }

    /// Paquet XMP au format des champs de digiKam (`docs/01-etude-existant.md`, section 4).
    public static func xmpString(_ fields: XMPFields) -> String {
        """
        <?xpacket begin="\u{FEFF}" id="W5M0MpCehiHzreSzNTczkc9d"?>
        <x:xmpmeta xmlns:x="adobe:ns:meta/" x:xmptk="XMP Core 4.4.0-Exiv2"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"><rdf:Description rdf:about="" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:lr="http://ns.adobe.com/lightroom/1.0/" xmlns:digiKam="http://www.digikam.org/ns/1.0/" xmlns:MicrosoftPhoto="http://ns.microsoft.com/photo/1.0" xmlns:xmp="http://ns.adobe.com/xap/1.0/">\
        \(list("dc:subject", kind: "Bag", fields.dcSubject))\
        \(list("lr:hierarchicalSubject", kind: "Bag", fields.hierarchicalSubject))\
        \(list("digiKam:TagsList", kind: "Seq", fields.digiKamTagsList))\
        \(list("MicrosoftPhoto:LastKeywordXMP", kind: "Bag", fields.microsoftLastKeyword))\
        \(fields.extra)</rdf:Description></rdf:RDF></x:xmpmeta>
        <?xpacket end="w"?>
        """
    }

    public static func xmpData(_ fields: XMPFields) -> Data { Data(xmpString(fields).utf8) }

    // MARK: - Images

    private static func segment(_ marker: UInt8, _ payload: Data) -> Data {
        var out = Data([0xFF, marker])
        let length = UInt16(payload.count + 2)
        out.append(UInt8(length >> 8))
        out.append(UInt8(length & 0xFF))
        out.append(payload)
        return out
    }

    private static func app1XMP(_ packet: Data) -> Data {
        segment(0xE1, Data("http://ns.adobe.com/xap/1.0/\0".utf8) + packet)
    }

    /// Segment IPTC (APP13, Photoshop 8BIM `0x0404`, jeu `2:25`) assemblé octet par octet.
    private static func app13IPTC(keywords: [String]) -> Data {
        var iim = Data()
        for keyword in keywords {
            let bytes = Data(keyword.utf8)
            iim.append(contentsOf: [0x1C, 0x02, 25, UInt8(bytes.count >> 8), UInt8(bytes.count & 0xFF)])
            iim.append(bytes)
        }
        if iim.count % 2 == 1 { iim.append(0) }
        var resource = Data("8BIM".utf8)
        resource.append(contentsOf: [0x04, 0x04, 0, 0])
        let length = UInt32(iim.count)
        resource.append(contentsOf: [
            UInt8(length >> 24), UInt8((length >> 16) & 0xFF), UInt8((length >> 8) & 0xFF), UInt8(length & 0xFF),
        ])
        resource.append(iim)
        return segment(0xED, Data("Photoshop 3.0\0".utf8) + resource)
    }

    private static func encode(_ type: String, shade: Double, metadata: CGImageMetadata? = nil) throws -> Data {
        let image = try TemporaryLibrary.makeImage(width: 64, height: 48, shade: shade)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else {
            throw TemporaryLibraryError.encoderUnavailable(type)
        }
        if let metadata {
            CGImageDestinationAddImageAndMetadata(destination, image, metadata, nil)
        } else {
            CGImageDestinationAddImage(destination, image, nil)
        }
        guard CGImageDestinationFinalize(destination) else { throw TemporaryLibraryError.encoderUnavailable(type) }
        return data as Data
    }

    /// JPEG avec un segment XMP et/ou un segment IPTC insérés juste après SOI.
    public static func jpeg(xmp: XMPFields? = nil, iptc: [String]? = nil, shade: Double = 0.5) throws -> Data {
        let base = try encode("public.jpeg", shade: shade)
        var out = Data(base.prefix(2))
        if let xmp { out.append(app1XMP(xmpData(xmp))) }
        if let iptc { out.append(app13IPTC(keywords: iptc)) }
        out.append(base.dropFirst(2))
        return out
    }

    /// Image HEIC, TIFF ou PNG dont l'XMP est écrit par ImageIO.
    public static func image(type: String, xmp: XMPFields, shade: Double = 0.5) throws -> Data {
        guard let metadata = CGImageMetadataCreateFromXMPData(xmpData(xmp) as CFData) else {
            throw TemporaryLibraryError.contextUnavailable
        }
        return try encode(type, shade: shade, metadata: metadata)
    }

    public static func plainImage(type: String, shade: Double = 0.5) throws -> Data {
        try encode(type, shade: shade)
    }

    // MARK: - Fichiers

    @discardableResult
    public static func write(_ data: Data, to path: String, in library: TemporaryLibrary, modified: Date? = nil) throws -> URL {
        let url = library.url(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        if let modified {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
        }
        return url
    }

    @discardableResult
    public static func writeSidecar(_ fields: XMPFields, to path: String, in library: TemporaryLibrary, modified: Date? = nil) throws -> URL {
        try write(xmpData(fields), to: path, in: library, modified: modified)
    }

    /// Les 29 photos de la matrice F01 à F22 de `plan.md`, avec des `.xmp` voisins et
    /// ce que la lecture doit en tirer. Slice 074 : les `.xmp` restent sur le disque et ne sont pas lus. Les images abîmées, l'IPTC seul et les
    /// sidecars tronqués sont assemblés octet par octet.
    @discardableResult
    public static func populate(_ library: TemporaryLibrary) throws -> [KeywordFixture] {
        var cases: [KeywordFixture] = []
        func add(_ id: String, _ path: String, _ state: KeywordReadingState, _ keywords: [String] = [], notices: [KeywordNotice] = []) {
            cases.append(KeywordFixture(id: id, path: path, state: state, keywords: keywords, notices: notices))
        }

        // F01 : « Architecture » écrit dans quatre champs : un seul mot-clé.
        try write(jpeg(xmp: XMPFields(
            dcSubject: ["Architecture"], hierarchicalSubject: ["Lieux|Architecture"],
            digiKamTagsList: ["Lieux/Architecture"], microsoftLastKeyword: ["Lieux/Architecture"]
        ), shade: 0.1), to: "archi-champs-multiples.jpg", in: library)
        add("F01", "archi-champs-multiples.jpg", .withKeywords, ["Lieux › Architecture [image]"])

        // F02 : mot-clé racine.
        try write(jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.12), to: "archi-racine.jpg", in: library)
        add("F02", "archi-racine.jpg", .withKeywords, ["Architecture [image]"])

        // F03 : aucun mot-clé, aucun XMP.
        try write(jpeg(shade: 0.14), to: "sans-mot-cle.jpg", in: library)
        add("F03", "sans-mot-cle.jpg", .noKeyword)

        // F04 : la casse ne distingue pas. À orthographes également fréquentes,
        // la comparaison binaire met la majuscule d'abord.
        try write(jpeg(xmp: XMPFields(dcSubject: ["architecture", "ARCHITECTURE"]), shade: 0.16), to: "casse.jpg", in: library)
        add("F04", "casse.jpg", .withKeywords, ["ARCHITECTURE [image]"])

        // F05 : « Église » composée et décomposée : un seul mot-clé. F05b : sans accent : un autre.
        let composed = "\u{00C9}glise", decomposed = "E\u{0301}glise"
        try write(image(type: "public.heic", xmp: XMPFields(dcSubject: [composed, decomposed]), shade: 0.18),
                  to: "eglise-formes.heic", in: library)
        add("F05", "eglise-formes.heic", .withKeywords, ["\(composed) [image]"])
        try write(jpeg(xmp: XMPFields(dcSubject: ["Eglise"]), shade: 0.2), to: "eglise-sans-accent.jpg", in: library)
        add("F05b", "eglise-sans-accent.jpg", .withKeywords, ["Eglise [image]"])

        // F06 : chemin à trois composantes ; ses ancêtres le font trouver par « Lieux › Architecture ».
        try write(image(type: "public.tiff", xmp: XMPFields(digiKamTagsList: ["Lieux/Architecture/Gothique"]), shade: 0.22),
                  to: "gothique.tiff", in: library)
        add("F06", "gothique.tiff", .withKeywords, ["Lieux › Architecture › Gothique [image]"])

        // F07 : mot-clé plat dont le nom contient « / » : aucune hiérarchie.
        try write(image(type: "public.png", xmp: XMPFields(dcSubject: ["Lieux/Architecture"]), shade: 0.24),
                  to: "plat-avec-slash.png", in: library)
        add("F07", "plat-avec-slash.png", .withKeywords, ["Lieux/Architecture [image]"])

        // F08 : IPTC seul.
        try write(jpeg(iptc: ["Architecture", "Paris"], shade: 0.26), to: "iptc-seul.jpg", in: library)
        add("F08", "iptc-seul.jpg", .withKeywords, ["Architecture [image]", "Paris [image]"])

        // F09 : XMP et IPTC différents. ImageIO ne rend que le XMP : « Paris »,
        // propre à l'IPTC, n'est pas lu. Caractérisation d'une limite connue
        // (`research.md`, 1 bis), pas une garantie. La limite est **signalée** :
        // « Lecture potentiellement incomplète » (`research.md`, 1 ter).
        try write(jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), iptc: ["Paris"], shade: 0.28),
                  to: "xmp-et-iptc.jpg", in: library)
        add("F09", "xmp-et-iptc.jpg", .withKeywords, ["Architecture [image]"], notices: [.iptcNotRead])

        // F10 : l'image porte « Lieux › Architecture » ; son `.xmp` (« Rome ») n'est pas lu (074).
        try write(jpeg(xmp: XMPFields(digiKamTagsList: ["Lieux/Architecture"]), shade: 0.3), to: "sidecar-seul.jpg", in: library)
        try writeSidecar(XMPFields(dcSubject: ["Rome"]), to: "sidecar-seul.jpg.xmp", in: library)
        add("F10", "sidecar-seul.jpg", .withKeywords, ["Lieux › Architecture [image]"])

        // F11 : image et `.xmp` portent des mots-clés différents : seuls ceux de l'image sont lus.
        try write(jpeg(xmp: XMPFields(dcSubject: ["Architecture"]), shade: 0.32), to: "image-et-sidecar.jpg", in: library)
        try writeSidecar(XMPFields(dcSubject: ["Paris"]), to: "image-et-sidecar.jpg.xmp", in: library)
        add("F11", "image-et-sidecar.jpg", .withKeywords, ["Architecture [image]"])

        // F11b : un mot-clé plat de l'image absorbé par le seul chemin de l'image qui finit par ce nom ;
        // le `.xmp` (« Rome ») n'est pas lu.
        try write(jpeg(xmp: XMPFields(dcSubject: ["Architecture", "Paris"], digiKamTagsList: ["Lieux/Architecture"]), shade: 0.34),
                  to: "reunion-commune.jpg", in: library)
        try writeSidecar(XMPFields(dcSubject: ["Paris", "Rome"], digiKamTagsList: ["Lieux/Architecture"]),
                         to: "reunion-commune.jpg.xmp", in: library)
        add("F11b", "reunion-commune.jpg", .withKeywords, ["Lieux › Architecture [image]", "Paris [image]"])

        // F11c : deux chemins finissent par « Architecture » : le mot-clé plat n'est pas absorbé.
        try write(jpeg(xmp: XMPFields(dcSubject: ["Architecture"], digiKamTagsList: ["Lieux/Architecture", "Styles/Architecture"]),
                       shade: 0.36), to: "architecture-ambigue.jpg", in: library)
        add("F11c", "architecture-ambigue.jpg", .withKeywords,
            ["Architecture [image]", "Lieux › Architecture [image]", "Styles › Architecture [image]"])

        // F12 : un `.xmp` sans mot-clé (autre logiciel) n'enlève rien à l'image.
        try write(jpeg(xmp: XMPFields(hierarchicalSubject: ["Lieux|Architecture"]), shade: 0.38),
                  to: "sidecar-sans-mot-cle.jpg", in: library)
        try writeSidecar(XMPFields(extra: "<xmp:Rating>3</xmp:Rating>"), to: "sidecar-sans-mot-cle.jpg.xmp", in: library)
        add("F12", "sidecar-sans-mot-cle.jpg", .withKeywords, ["Lieux › Architecture [image]"])

        // F13 : `nom.xmp` et `ambigu.xmp` ne sont pas lus ; aucun avis ne les nomme.
        try write(jpeg(shade: 0.4), to: "nom.jpg", in: library)
        try writeSidecar(XMPFields(dcSubject: ["Paris"]), to: "nom.xmp", in: library)
        add("F13", "nom.jpg", .noKeyword)
        try write(jpeg(shade: 0.42), to: "ambigu.jpg", in: library)
        try write(plainImage(type: "public.heic", shade: 0.44), to: "ambigu.heic", in: library)
        try writeSidecar(XMPFields(dcSubject: ["Architecture"]), to: "ambigu.xmp", in: library)
        add("F13", "ambigu.jpg", .noKeyword)
        add("F13", "ambigu.heic", .noKeyword)
        // Un `.xmp` sans photo, dans un autre dossier.
        try writeSidecar(XMPFields(dcSubject: ["Architecture"]), to: "autre/nom.xmp", in: library)

        // F14 : deux `.xmp` pour une photo : aucun n'est lu ; l'image porte « Lieux › Architecture ».
        try write(jpeg(xmp: XMPFields(digiKamTagsList: ["Lieux/Architecture"]), shade: 0.46), to: "deux-sidecars.jpg", in: library)
        try writeSidecar(XMPFields(dcSubject: ["Paris"]), to: "deux-sidecars.jpg.xmp", in: library,
                         modified: Date(timeIntervalSinceNow: -3600))
        try writeSidecar(XMPFields(dcSubject: ["Nice"]), to: "deux-sidecars.xmp", in: library,
                         modified: Date(timeIntervalSinceNow: -60))
        add("F14", "deux-sidecars.jpg", .withKeywords, ["Lieux › Architecture [image]"])

        // F15 : `.xmp` tronqué : ignoré, sans avis ; l'image est lue.
        try write(jpeg(xmp: XMPFields(dcSubject: ["Paris"]), shade: 0.48), to: "sidecar-illisible.jpg", in: library)
        try write(truncatedSidecar(XMPFields(dcSubject: ["Architecture", "Paris", "\(composed)"])),
                  to: "sidecar-illisible.jpg.xmp", in: library)
        add("F15", "sidecar-illisible.jpg", .withKeywords, ["Paris [image]"])

        // F16 : JPEG tronqué dans son en-tête : « non lus », jamais « Aucun mot-clé ».
        try write(truncatedJPEG(), to: "illisible.jpg", in: library)
        add("F16", "illisible.jpg", .unread, notices: [.imageUnreadable])

        // F17 : image tronquée, `.xmp` valide : la photo reste non lue.
        try write(truncatedJPEG(), to: "illisible-sidecar-ok.jpg", in: library)
        try writeSidecar(XMPFields(dcSubject: ["Paris"]), to: "illisible-sidecar-ok.jpg.xmp", in: library)
        add("F17", "illisible-sidecar-ok.jpg", .unread, notices: [.imageUnreadable])

        // F18 : chemins invalides ignorés et comptés ; « Paris » reste.
        try write(jpeg(xmp: XMPFields(dcSubject: ["   ", "Paris"], hierarchicalSubject: ["Lieux||Architecture", "|"]), shade: 0.5),
                  to: "hierarchie-vide.jpg", in: library)
        add("F18", "hierarchie-vide.jpg", .withKeywords, ["Paris [image]"])

        // F19 : doublons entre valeurs et entre champs.
        try write(jpeg(xmp: XMPFields(dcSubject: ["Paris", "Paris", " Paris "], digiKamTagsList: ["Paris"]), shade: 0.52),
                  to: "doublons.jpg", in: library)
        add("F19", "doublons.jpg", .withKeywords, ["Paris [image]"])

        // F20 : même nom dans deux branches : deux mots-clés.
        try write(jpeg(xmp: XMPFields(digiKamTagsList: ["Lieux/Architecture"]), shade: 0.54), to: "branche-a.jpg", in: library)
        try write(jpeg(xmp: XMPFields(digiKamTagsList: ["Styles/Architecture"]), shade: 0.56), to: "branche-b.jpg", in: library)
        add("F20", "branche-a.jpg", .withKeywords, ["Lieux › Architecture [image]"])
        add("F20", "branche-b.jpg", .withKeywords, ["Styles › Architecture [image]"])

        // F21 : GIF et WebP : mots-clés intégrés non lus ; le `.xmp` du GIF non plus.
        try library.addImage("animation.gif", format: .gif, shade: 0.58)
        try writeSidecar(XMPFields(dcSubject: ["Paris"]), to: "animation.gif.xmp", in: library)
        try library.addImage("image.webp", format: .webp)
        add("F21", "animation.gif", .unread, notices: [.imageFormatUnsupported])
        add("F21", "image.webp", .unread, notices: [.imageFormatUnsupported])

        // F22 : un élément du XMP abîmé. Caractérisation : on enregistre ce que le
        // système rend, sans en faire une garantie (`research.md`, section 1).
        try write(brokenXMPJPEG(), to: "xmp-abime.jpg", in: library)

        return cases
    }

    // MARK: - Modifications d'un autre outil (story 3)

    /// Fichiers que `mutateForRefresh` lit ou remplace : s'ils manquent, le dossier n'est pas un export de `populate`.
    private static let mutationAnchors = [
        "archi-champs-multiples.jpg", "sidecar-seul.jpg", "sidecar-seul.jpg.xmp", "sans-mot-cle.jpg",
        "image-et-sidecar.jpg", "image-et-sidecar.jpg.xmp", "branche-b.jpg", "architecture-ambigue.jpg",
    ]

    /// Ce que `mutateForRefresh` fait, en une phrase par changement (repris par `quickstart.md`, section 5).
    public static let refreshMutations: [String] = [
        "archi-champs-multiples.jpg : l'image est réécrite sans « Lieux › Architecture » (il lui reste « Paris »)",
        "sidecar-seul.jpg : l'image est réécrite sans mot-clé et son `.xmp` est supprimé (la photo n'a plus aucun mot-clé)",
        "sans-mot-cle.jpg : l'image est réécrite avec « Lieux › Architecture » ; un `.xmp` (« Rome ») est ajouté, sans effet",
        "image-et-sidecar.jpg : le `.xmp` est remplacé par un fichier tronqué (sans effet) ; l'image garde « Architecture »",
        "branche-b.jpg : l'image est réécrite sans « Styles › Architecture » (il lui reste « Rome »)",
        "architecture-ambigue.jpg : l'image est réécrite sans « Styles › Architecture » (il ne lui reste qu'un chemin qui finit par « Architecture » : « Lieux › Architecture » ; son « Architecture » plat est absorbé par lui)",
    ]

    /// Simule un autre outil qui modifie des mots-clés dans un dossier de fixtures
    /// (ajout, retrait, sidecar ajouté, supprimé, tronqué). **Seulement** sur un dossier
    /// de fixtures de `populate` qui n'a pas encore été modifié : refuse tout autre dossier
    /// (fichiers attendus absents, `.mediahub` présent, modification déjà appliquée).
    public static func mutateForRefresh(_ library: TemporaryLibrary) throws {
        let manager = FileManager.default
        for anchor in mutationAnchors where !manager.fileExists(atPath: library.url(anchor).path) {
            throw TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : \(anchor) manque")
        }
        guard !manager.fileExists(atPath: library.url(".mediahub").path),
              !manager.fileExists(atPath: library.url("sans-mot-cle.jpg.xmp").path) else {
            throw TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : déjà modifié ou bibliothèque")
        }
        let later = Date(timeIntervalSinceNow: 5)
        try write(jpeg(xmp: XMPFields(dcSubject: ["Paris"]), shade: 0.11), to: "archi-champs-multiples.jpg", in: library, modified: later)
        try write(jpeg(shade: 0.3), to: "sidecar-seul.jpg", in: library, modified: later)
        try manager.removeItem(at: library.url("sidecar-seul.jpg.xmp"))
        try write(jpeg(xmp: XMPFields(digiKamTagsList: ["Lieux/Architecture"]), shade: 0.14), to: "sans-mot-cle.jpg", in: library, modified: later)
        try writeSidecar(XMPFields(dcSubject: ["Rome"]), to: "sans-mot-cle.jpg.xmp", in: library, modified: later)
        try write(truncatedSidecar(XMPFields(dcSubject: ["Paris", "Rome", "Nice"])), to: "image-et-sidecar.jpg.xmp", in: library, modified: later)
        try write(jpeg(xmp: XMPFields(dcSubject: ["Rome"]), shade: 0.57), to: "branche-b.jpg", in: library, modified: later)
        try write(jpeg(xmp: XMPFields(dcSubject: ["Architecture"], digiKamTagsList: ["Lieux/Architecture"]), shade: 0.37),
                  to: "architecture-ambigue.jpg", in: library, modified: later)
    }

    // MARK: - Disparitions pour les collections manuelles (slice 005)

    /// Fichier posé **à la création** du dossier de démonstration par `Scripts/demo-library.sh`
    /// (`testExportFixturesWhenAskedTo`). `vanishForMembership` ne travaille que sur un dossier qui le
    /// porte : une vraie bibliothèque, un dossier de photos quelconque ou un export ancien n'en ont pas.
    /// Fichier caché, sans extension d'image : l'application ne le lit pas comme une photo.
    public static let demoMarkerName = ".culling-demo-fixtures"
    public static let demoMarkerContent = "culling-demo-fixtures v1 : dossier de démonstration jetable créé par Scripts/demo-library.sh ; photos synthétiques seulement.\n"

    public static func writeDemoMarker(in library: TemporaryLibrary) throws {
        try Data(demoMarkerContent.utf8).write(to: library.url(demoMarkerName))
    }

    /// Les trois fichiers **nommés** que `vanishForMembership` touche, tous dans « Lieux › Architecture ».
    public static let vanishDeleted = "gothique.tiff"
    public static let vanishRenamedFrom = "branche-a.jpg"
    public static let vanishRenamedTo = "branche-a-renommee.jpg"
    public static let vanishRewritten = "reunion-commune.jpg"

    /// Ce que `vanishForMembership` fait, en une phrase par changement (repris par `quickstart.md`).
    public static let vanishChanges: [String] = [
        "\(vanishDeleted) : le fichier est supprimé",
        "\(vanishRenamedFrom) : le fichier est renommé en \(vanishRenamedTo)",
        "\(vanishRewritten) : l'image est réécrite au même chemin (mêmes mots-clés, autre contenu)",
    ]

    /// Chemin canonique (`realpath`) : Foundation retire `/private` de `/private/tmp`, ce qui fausserait la comparaison.
    static func canonicalPath(_ path: String) -> String? {
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Dossiers où `vanishForMembership` accepte de travailler : les répertoires temporaires du système.
    static func isInsideTemporaryDirectory(_ url: URL) -> Bool {
        guard let path = canonicalPath(url.path) else { return false }
        let bases = ["/tmp", "/var/folders", NSTemporaryDirectory()].compactMap(canonicalPath)
        return bases.contains { path.hasPrefix($0 + "/") }
    }

    static func isSymbolicLink(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType == .typeSymbolicLink
    }

    static func isRegularFile(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType == .typeRegular
    }

    /// Les gardes communes de tout changement appliqué à un dossier de démonstration : refuse, **avant
    /// d'écrire quoi que ce soit**, un lien symbolique, un dossier hors des répertoires temporaires, un dossier sans
    /// le marqueur posé par le script (ou au contenu différent, ou qui n'est pas un fichier ordinaire) et une
    /// bibliothèque déjà ouverte (`.mediahub`).
    static func requireDemoFolder(_ library: TemporaryLibrary) throws {
        func refuse(_ reason: String) -> TemporaryLibraryError {
            TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : \(reason)")
        }
        guard !isSymbolicLink(library.root) else { throw refuse("lien symbolique") }
        guard isInsideTemporaryDirectory(library.root) else { throw refuse("hors des répertoires temporaires") }
        let marker = library.url(demoMarkerName)
        guard !isSymbolicLink(marker), isRegularFile(marker),
              let content = try? String(contentsOf: marker, encoding: .utf8), content == demoMarkerContent
        else { throw refuse("ce n'est pas un dossier de démonstration créé par le script") }
        guard !FileManager.default.fileExists(atPath: library.url(".mediahub").path) else { throw refuse("bibliothèque, pas une démonstration") }
    }

    /// Simule un autre outil qui **supprime**, **renomme** et **réécrit en place** trois photos nommées
    /// d'un dossier de démonstration (collections manuelles : photo disparue, renommée, remplacée).
    ///
    /// Elle n'agit que sur un dossier de démonstration **reconnu**, créé par le script : elle refuse tout
    /// autre dossier **avant d'écrire quoi que ce soit** — dossier hors des répertoires temporaires, lien
    /// symbolique (le dossier ou l'un des trois fichiers), marqueur absent ou différent, `.mediahub`
    /// présent (signe d'une bibliothèque réelle, même garde que `mutateForRefresh`), fichier attendu manquant ou irrégulier,
    /// modification déjà appliquée. Elle n'enlève jamais un dossier et ne supprime qu'**un** fichier nommé.
    public static func vanishForMembership(_ library: TemporaryLibrary) throws {
        let manager = FileManager.default
        func refuse(_ reason: String) -> TemporaryLibraryError {
            TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : \(reason)")
        }
        try requireDemoFolder(library)
        guard !manager.fileExists(atPath: library.url(vanishRenamedTo).path) else { throw refuse("déjà modifié") }
        for name in [vanishDeleted, vanishRenamedFrom, vanishRewritten] {
            let url = library.url(name)
            guard !isSymbolicLink(url) else { throw refuse("\(name) est un lien symbolique") }
            guard isRegularFile(url) else { throw refuse("\(name) manque ou n'est pas un fichier") }
        }
        // Tout est vérifié : seulement alors, trois changements, sur trois noms fixes.
        try manager.removeItem(at: library.url(vanishDeleted))
        try manager.moveItem(at: library.url(vanishRenamedFrom), to: library.url(vanishRenamedTo))
        try write(jpeg(xmp: XMPFields(dcSubject: ["Architecture", "Paris"]), shade: 0.86), to: vanishRewritten, in: library,
                  modified: Date(timeIntervalSinceNow: 5))
    }

    /// Les photos que le filtre attend pour un mot-clé (`plan.md`, comptes de référence).
    public static let filterExpectations: [(keyword: [String], photos: Set<String>)] = [
        (["Lieux", "Architecture"], [
            "archi-champs-multiples.jpg", "gothique.tiff", "sidecar-seul.jpg", "reunion-commune.jpg",
            "architecture-ambigue.jpg", "sidecar-sans-mot-cle.jpg", "deux-sidecars.jpg", "branche-a.jpg",
        ]),
        (["Architecture"], [
            "archi-racine.jpg", "casse.jpg", "iptc-seul.jpg", "xmp-et-iptc.jpg",
            "image-et-sidecar.jpg", "architecture-ambigue.jpg",
        ]),
        (["Styles", "Architecture"], ["branche-b.jpg", "architecture-ambigue.jpg"]),
    ]

    /// Nombre de photos de `populate`.
    public static let photoCount = 29

    // MARK: - Fichiers abîmés

    /// Sidecar valide coupé aux deux tiers : le XML n'est plus bien formé.
    public static func truncatedSidecar(_ fields: XMPFields) -> Data {
        let data = xmpData(fields)
        return data.prefix(data.count * 2 / 3)
    }

    /// JPEG avec XMP, coupé dans ses premiers octets : ImageIO n'y trouve pas d'image.
    public static func truncatedJPEG() throws -> Data {
        Data(try jpeg(xmp: XMPFields(dcSubject: ["Architecture"])).prefix(30))
    }

    /// JPEG coupé APRÈS son en-tête, dans les données de pixels : ImageIO le dit
    /// lisible (`research.md`, 1 bis (b)). Plus grand que les autres pour que la
    /// coupure tombe bien dans les pixels.
    public static func tailTruncatedJPEG(xmp: XMPFields) throws -> Data {
        let image = try TemporaryLibrary.makeImage(width: 1200, height: 900, shade: 0.3)
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
        var out = Data((data as Data).prefix(2))
        out.append(app1XMP(xmpData(xmp)))
        out.append((data as Data).dropFirst(2))
        return Data(out.prefix(out.count / 3))
    }

    /// JPEG dont le paquet XMP a une balise fermante supprimée.
    public static func brokenXMPJPEG() throws -> Data {
        var xml = xmpString(XMPFields(dcSubject: ["Zeta"]))
        xml = xml.replacingOccurrences(of: "</rdf:Bag>", with: "")
        let base = try encode("public.jpeg", shade: 0.6)
        var out = Data(base.prefix(2))
        out.append(app1XMP(Data(xml.utf8)))
        out.append(base.dropFirst(2))
        return out
    }
}
