import Foundation

// Slice 007, T002 : une petite bibliothèque synthétique où **chacune des cinq vues** (mot-clé, collection
// intelligente, collection manuelle, personne, période) montre un ensemble de photos différent, avec des
// recoupements. Sert aux tests de caractérisation et de transition des vues (`ScopeTransitionTests`).
// Images minuscules fabriquées dans un dossier temporaire ; noms et mot-clé inventés.

public struct ScopePhoto {
    public let path: String
    public let architecture: Bool
    public let people: [String]
}

public enum ScopeLibraryFixtures {
    public static let keyword = "Architecture"
    public static let camille = "Camille"
    public static let thomas = "Thomas"

    public static let photos: [ScopePhoto] = [
        ScopePhoto(path: "2023/07/a1.jpg", architecture: true, people: [camille]),
        ScopePhoto(path: "2023/07/a2.jpg", architecture: true, people: []),
        ScopePhoto(path: "2023/07/b1.jpg", architecture: false, people: [camille]),
        ScopePhoto(path: "2024/03/a3.jpg", architecture: true, people: [thomas]),
        ScopePhoto(path: "2024/03/b2.jpg", architecture: false, people: [camille, thomas]),
        ScopePhoto(path: "2024/03/c1.jpg", architecture: false, people: []),
        ScopePhoto(path: "2024/03/Export/c2.jpg", architecture: false, people: []),
        ScopePhoto(path: "2024/divers.jpg", architecture: true, people: [camille]),
        ScopePhoto(path: "2024/Divers/d1.jpg", architecture: false, people: [thomas]),
        ScopePhoto(path: "vrac.jpg", architecture: false, people: []),
        ScopePhoto(path: "2022/12/n1.jpg", architecture: false, people: []),
    ]

    public static var photoCount: Int { photos.count }
    /// Les photos de la collection **manuelle** : un mélange qui ne coïncide avec aucune autre vue.
    public static let manualPaths = ["2023/07/a2.jpg", "2024/03/c1.jpg", "vrac.jpg"]
    /// La photo que les tests réécrivent pour simuler un autre outil (elle n'a ni mot-clé ni personne).
    public static let rewrittenPath = "2024/03/c1.jpg"

    public static func ordered(_ paths: some Sequence<String>) -> [String] {
        PeriodLibraryFixtures.libraryOrder(Array(paths))
    }

    public static var allPaths: [String] { ordered(photos.map(\.path)) }
    public static var architecturePaths: [String] { ordered(photos.filter(\.architecture).map(\.path)) }
    public static func paths(of person: String) -> [String] { ordered(photos.filter { $0.people.contains(person) }.map(\.path)) }
    public static var manualOrdered: [String] { ordered(manualPaths) }

    private static func face(_ name: String, _ index: Int) -> PeopleRegion {
        PeopleRegion(name: name, x: 0.2 + 0.3 * Double(index), y: 0.5, w: 0.2, h: 0.3)
    }

    /// Image JPEG qui porte (ou non) le mot-clé et les personnes.
    public static func image(architecture: Bool, people: [String]) throws -> Data {
        var fragments: [PeopleXMP.Fragment] = []
        if architecture { fragments.append(PeopleXMP.keywords([keyword])) }
        if !people.isEmpty { fragments.append(PeopleXMP.mwg(people.enumerated().map { face($1, $0) })) }
        if fragments.isEmpty { return try KeywordFixtures.jpeg(shade: 0.45) }
        guard case let .written(data) = try PeopleImages.image(.jpeg, packet: PeopleXMP.packet(fragments))
        else { throw TemporaryLibraryError.contextUnavailable }
        return data
    }

    public static func populate(_ library: TemporaryLibrary) throws {
        for photo in photos {
            try KeywordFixtures.write(image(architecture: photo.architecture, people: photo.people), to: photo.path, in: library)
        }
    }

    /// Réécrit `rewrittenPath` avec le mot-clé, une personne, ou les deux, avec une date de modification
    /// ultérieure (pour que la lecture le relise) : un « autre outil » qui change les métadonnées.
    public static func rewrite(_ library: TemporaryLibrary, architecture: Bool, people: [String]) throws {
        try KeywordFixtures.write(
            image(architecture: architecture, people: people), to: rewrittenPath, in: library,
            modified: Date(timeIntervalSinceNow: 5)
        )
    }
}
