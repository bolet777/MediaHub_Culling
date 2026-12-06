import Foundation

/// Photos à vérifier au retour dans l'application : celles qui sont affichées,
/// pas la bibliothèque. Les photos au premier plan sont ajoutées même au-delà du plafond.
public enum DisplayedFilePlan {
    public static let visibleCap = 400

    public static func identifiers(visible: [Int64], focused: [Int64], cap: Int = visibleCap) -> [Int64] {
        var seen = Set<Int64>()
        var result: [Int64] = []
        for id in visible.prefix(max(0, cap)) where seen.insert(id).inserted {
            result.append(id)
        }
        for id in focused where seen.insert(id).inserted {
            result.append(id)
        }
        return result
    }
}
