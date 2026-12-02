import Darwin
import Foundation

/// Dossier de démonstration de la slice 008 (livraison 1) : 20 photos synthétiques rangées en `2024/03` et `2024/04`,
/// et deux étapes qui simulent un autre outil (le Finder) : **ranger** (renommer, déplacer, échanger deux noms) et
/// **remplacer** (une AUTRE image au même chemin). Rien n'est supprimé, hormis, à l'étape « remplacer », le seul
/// fichier nommé qui est remplacé. Aucune photo réelle n'est lue ni copiée.
///
/// Les fixtures prouvent les cas qu'elles contiennent ; elles ne disent rien de la forme de vos dossiers ni de vos
/// volumes.
public enum RelocationLibraryFixtures {
    public static let photoCount = 20

    public static let renamedFrom = "2024/03/IMG_1001.jpg"
    public static let renamedTo = "2024/03/Mariage-eglise.jpg"
    public static let swapA = "2024/03/IMG_1002.jpg"
    public static let swapB = "2024/03/IMG_1003.jpg"
    public static let movedFrom = "2024/04/IMG_1011.jpg"
    public static let movedTo = "2024/05/Fete/IMG_1011.jpg"
    public static let replaced = "2024/03/IMG_1005.jpg"
    /// Livraison 2 : une copie (même taille, même date, AUTRE fichier) puis suppression de l'original.
    public static let copiedFrom = "2024/04/IMG_1015.jpg"
    public static let copiedTo = "2024/06/Sauvegarde/IMG_1015.jpg"
    /// Livraison 2 : une photo supprimée et une AUTRE image sans rapport (rien en commun : rattachement à la main).
    public static let retouchedFrom = "2024/04/IMG_1018.jpg"
    public static let retouchedTo = "2024/06/IMG_1018-retouche.jpg"

    /// Ce que fait chaque étape, en une phrase par changement (repris par `quickstart.md`).
    public static let tidyChanges: [String] = [
        "\(renamedFrom) est renommé en \(renamedTo)",
        "\(movedFrom) est déplacé vers \(movedTo)",
        "\(swapA) et \(swapB) échangent leurs noms",
    ]
    public static let replaceChanges: [String] = [
        "\(replaced) est supprimé puis remplacé par une AUTRE image au même chemin",
    ]
    public static let copyChanges: [String] = [
        "\(copiedFrom) est copié vers \(copiedTo) (même taille, même date de modification), puis l'original est supprimé",
    ]
    public static let retouchChanges: [String] = [
        "\(retouchedFrom) est supprimé ; \(retouchedTo) est une AUTRE image, sans rien en commun avec lui",
    ]

    public static var allPaths: [String] {
        (1001 ... 1010).map { "2024/03/IMG_\($0).jpg" } + (1011 ... 1020).map { "2024/04/IMG_\($0).jpg" }
    }

    public static func populate(_ library: TemporaryLibrary) throws {
        for (index, path) in allPaths.enumerated() {
            try library.addImage(path, shade: Double(index) / Double(photoCount + 4))
        }
    }

    /// Les gardes communes, **avant** d'écrire quoi que ce soit : dossier de démonstration reconnu, fichiers nommés
    /// présents et ordinaires, étape pas déjà appliquée.
    private static func require(_ library: TemporaryLibrary, sources: [String], absent: [String]) throws {
        func refuse(_ reason: String) -> TemporaryLibraryError {
            TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : \(reason)")
        }
        try KeywordFixtures.requireDemoFolder(library)
        for name in sources {
            let url = library.url(name)
            guard !KeywordFixtures.isSymbolicLink(url) else { throw refuse("\(name) est un lien symbolique") }
            guard KeywordFixtures.isRegularFile(url) else { throw refuse("\(name) manque ou n'est pas un fichier (déjà modifié ?)") }
        }
        for name in absent where FileManager.default.fileExists(atPath: library.url(name).path) {
            throw refuse("\(name) existe déjà (déjà modifié ?)")
        }
    }

    /// Étape « ranger » : un renommage, un déplacement dans un nouveau sous-dossier, un échange de deux noms.
    public static func tidy(_ library: TemporaryLibrary) throws {
        try require(library, sources: [renamedFrom, movedFrom, swapA, swapB], absent: [renamedTo, movedTo, "2024/03/.swap-temporary"])
        let manager = FileManager.default
        try manager.moveItem(at: library.url(renamedFrom), to: library.url(renamedTo))
        try manager.createDirectory(at: library.url(movedTo).deletingLastPathComponent(), withIntermediateDirectories: true)
        try manager.moveItem(at: library.url(movedFrom), to: library.url(movedTo))
        let temporary = library.url("2024/03/.swap-temporary")
        try manager.moveItem(at: library.url(swapA), to: temporary)
        try manager.moveItem(at: library.url(swapB), to: library.url(swapA))
        try manager.moveItem(at: temporary, to: library.url(swapB))
    }

    /// Étape « remplacer » : une autre image au même chemin que la photo nommée.
    public static func replace(_ library: TemporaryLibrary) throws {
        try require(library, sources: [replaced], absent: [])
        try FileManager.default.removeItem(at: library.url(replaced))
        try library.addImage(replaced, width: 120, height: 90, shade: 0.97)
    }

    /// Étape « copier » (livraison 2) : une copie qui conserve la date de modification, puis la suppression de
    /// l'original. C'est un AUTRE fichier : aucun rapprochement automatique, une proposition à confirmer.
    public static func copy(_ library: TemporaryLibrary) throws {
        try require(library, sources: [copiedFrom], absent: [copiedTo])
        try FileManager.default.createDirectory(
            at: library.url(copiedTo).deletingLastPathComponent(), withIntermediateDirectories: true
        )
        guard copyfile(library.url(copiedFrom).path, library.url(copiedTo).path, nil, copyfile_flags_t(COPYFILE_ALL)) == 0 else {
            throw TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : la copie a échoué (errno \(errno))")
        }
        try FileManager.default.removeItem(at: library.url(copiedFrom))
    }

    /// Étape « retoucher » (livraison 2) : supprime une photo et ajoute une autre image sans rapport avec elle.
    public static func retouch(_ library: TemporaryLibrary) throws {
        try require(library, sources: [retouchedFrom], absent: [retouchedTo])
        try FileManager.default.removeItem(at: library.url(retouchedFrom))
        try library.addImage(retouchedTo, width: 140, height: 100, shade: 0.88)
    }
}
