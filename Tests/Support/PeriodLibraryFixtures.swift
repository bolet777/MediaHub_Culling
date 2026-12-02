import Foundation

// Slice 007, T001 : la bibliothèque rangée en `AAAA/MM` de `specs/007-year-month-navigation/research.md`
// (section 11) et les nombres qu'on doit en tirer. **Tout est synthétique** : des images minuscules fabriquées
// dans un dossier temporaire ; aucune vraie image, aucune bibliothèque réelle.
//
// Ces fixtures prouvent **uniquement les cas qu'elles contiennent**. Elles ne disent rien de la forme réelle des
// dossiers de l'utilisateur. La période est celle des **noms de dossiers**, jamais la date de prise de vue.

public struct PeriodExpectedMonth: Equatable {
    public let month: Int
    public let count: Int
    public init(month: Int, count: Int) {
        self.month = month
        self.count = count
    }
}

public struct PeriodExpectedYear: Equatable {
    public let year: Int
    public let months: [PeriodExpectedMonth]
    public let withoutMonth: Int
    public var count: Int { months.map(\.count).reduce(0, +) + withoutMonth }
    public init(year: Int, months: [PeriodExpectedMonth], withoutMonth: Int) {
        self.year = year
        self.months = months
        self.withoutMonth = withoutMonth
    }
}

public enum PeriodLibraryFixtures {
    public static let photoCount = 29

    /// Les 29 photos prises en charge (ordre d'écriture, sans signification).
    public static let photoPaths: [String] = [
        "1080/video-1080.jpg",
        "2160/ecran.jpg",
        "2022/12/noel-1.jpg", "2022/12/noel-2.jpg",
        "2023/01/a.jpg", "2023/01/b.png", "2023/01/c.tiff",
        "2023/07/Mariage/m1.jpg", "2023/07/Mariage/m2.jpg",
        "2023/07/p1.jpg", "2023/07/p2.jpg", "2023/07/p3.jpg", "2023/07/p4.jpg",
        "2023/13/mois-invalide.jpg", "2023/3/un-chiffre.jpg",
        "2024/03/Export/Retouchees/r1.jpg", "2024/03/Export/Retouchees/r2.jpg", "2024/03/Export/Retouchees/r3.jpg",
        "2024/03/f1.jpg", "2024/03/f2.jpg", "2024/03/f3.jpg", "2024/03/f4.jpg", "2024/03/f5.jpg",
        "2024/11/n1.jpg",
        "2024/Divers/d1.jpg", "2024/racine.jpg",
        "2024-05/autre-forme.jpg",
        "Archive/2021/05/ancien.jpg",
        "vrac.jpg",
    ]

    /// L'ordre de la bibliothèque : `rel_path COLLATE NOCASE, rel_path` (casse ASCII ignorée, puis octets).
    public static func libraryOrder(_ paths: [String]) -> [String] {
        paths.sorted { left, right in
            let (l, r) = (Array(left.lowercased().utf8), Array(right.lowercased().utf8))
            if l != r { return l.lexicographicallyPrecedes(r) }
            return Array(left.utf8).lexicographicallyPrecedes(Array(right.utf8))
        }
    }

    /// Dossier **vide** et fichiers **non pris en charge** : aucune ligne dans l'arbre.
    public static let emptyFolders = ["2023/09"]
    public static let unsupportedFiles = ["2024/06/notes.txt", "2024/06/brut.cr2"]

    /// L'arbre attendu, **années décroissantes** (la plus récente d'abord), mois croissants.
    /// `1080` et `2160` sont des années : le classement se fait par le nom du dossier, pas par la vraisemblance.
    public static let expectedYears: [PeriodExpectedYear] = [
        PeriodExpectedYear(year: 2160, months: [], withoutMonth: 1),
        PeriodExpectedYear(year: 2024, months: [PeriodExpectedMonth(month: 3, count: 8), PeriodExpectedMonth(month: 11, count: 1)], withoutMonth: 2),
        PeriodExpectedYear(year: 2023, months: [PeriodExpectedMonth(month: 1, count: 3), PeriodExpectedMonth(month: 7, count: 6)], withoutMonth: 2),
        PeriodExpectedYear(year: 2022, months: [PeriodExpectedMonth(month: 12, count: 2)], withoutMonth: 0),
        PeriodExpectedYear(year: 1080, months: [], withoutMonth: 1),
    ]
    public static let expectedOutside = 3

    // MARK: - Actualisation d'un « autre outil » (quatre ajouts, une seule fois, rien de supprimé ni déplacé)

    public static let refreshAdditions: [String] = [
        "2024/04/av1.jpg", "2024/04/av2.jpg",   // un mois nouveau, entre mars et novembre
        "2025/01/nouvel-an.jpg",                // une année nouvelle
        "2024/03/nouvelle.jpg",                 // un fichier de plus en mars
    ]
    public static let refreshedPhotoCount = 33
    public static let expectedYearsAfterRefresh: [PeriodExpectedYear] = [
        PeriodExpectedYear(year: 2160, months: [], withoutMonth: 1),
        PeriodExpectedYear(year: 2025, months: [PeriodExpectedMonth(month: 1, count: 1)], withoutMonth: 0),
        PeriodExpectedYear(year: 2024, months: [
            PeriodExpectedMonth(month: 3, count: 9), PeriodExpectedMonth(month: 4, count: 2), PeriodExpectedMonth(month: 11, count: 1),
        ], withoutMonth: 2),
        PeriodExpectedYear(year: 2023, months: [PeriodExpectedMonth(month: 1, count: 3), PeriodExpectedMonth(month: 7, count: 6)], withoutMonth: 2),
        PeriodExpectedYear(year: 2022, months: [PeriodExpectedMonth(month: 12, count: 2)], withoutMonth: 0),
        PeriodExpectedYear(year: 1080, months: [], withoutMonth: 1),
    ]

    // MARK: - Fabrication

    private static func format(of path: String) -> TestImageFormat {
        switch (path as NSString).pathExtension.lowercased() {
        case "png": return .png
        case "tiff", "tif": return .tiff
        default: return .jpeg
        }
    }

    /// Écrit les 29 photos, le dossier vide et les fichiers non pris en charge. Images de 16 × 12 pixels.
    public static func populate(_ library: TemporaryLibrary) throws {
        for (index, path) in photoPaths.enumerated() {
            try library.addImage(path, format: format(of: path), width: 16, height: 12, shade: Double(index % 20) / 22 + 0.05)
        }
        for folder in emptyFolders {
            try FileManager.default.createDirectory(at: library.url(folder), withIntermediateDirectories: true)
        }
        for file in unsupportedFiles { try library.addFile(file, contents: "pas une photo prise en charge") }
    }

    /// Les quatre ajouts d'actualisation : **ajoutent** des fichiers, ne modifient et ne suppriment rien.
    public static func addRefreshFiles(_ library: TemporaryLibrary) throws {
        for (index, path) in refreshAdditions.enumerated() {
            try library.addImage(path, format: .jpeg, width: 16, height: 12, shade: 0.6 + Double(index) / 20)
        }
    }

    // MARK: - Démonstration (T024, T025)

    /// Ce que `refreshForDemo` fait, en une phrase par ajout (repris par `quickstart.md`).
    public static let demoChanges: [String] = [
        "2024/04/av1.jpg, av2.jpg : un mois nouveau (avril 2024), entre mars et novembre",
        "2025/01/nouvel-an.jpg : une année nouvelle (2025)",
        "2024/03/nouvelle.jpg : un fichier de plus en mars 2024",
    ]

    /// Simule un autre outil qui **ajoute** quatre fichiers : une seule fois, **seulement** dans un dossier de
    /// démonstration reconnu (`KeywordFixtures.requireDemoFolder` : marqueur, dossier temporaire, aucun lien
    /// symbolique). Toute garde est vérifiée avant la première écriture. Ne supprime et ne déplace jamais rien.
    public static func refreshForDemo(_ library: TemporaryLibrary) throws {
        func refuse(_ reason: String) -> TemporaryLibraryError {
            TemporaryLibraryError.notAFixtureFolder("\(library.root.path) : \(reason)")
        }
        try KeywordFixtures.requireDemoFolder(library)
        for path in refreshAdditions where FileManager.default.fileExists(atPath: library.url(path).path) {
            throw refuse("déjà modifié (\(path) existe)")
        }
        for path in ["2024/03/f1.jpg", "2023/07/p1.jpg", "vrac.jpg"] {
            let url = library.url(path)
            guard !KeywordFixtures.isSymbolicLink(url) else { throw refuse("\(path) est un lien symbolique") }
            guard KeywordFixtures.isRegularFile(url) else { throw refuse("\(path) manque ou n'est pas un fichier : ce n'est pas la démonstration") }
        }
        try addRefreshFiles(library)
    }
}
