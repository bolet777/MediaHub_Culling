import Foundation
@testable import MediaHubCulling

/// Exemples pour les tests V-21 : unités d'en-tête non utilisées en production.
enum ContentSearchTextTestSamples {
    static var extraUserFacingStrings: [String] {
        [
            ContentSearchText.Header.truncated(showing: 200, eligible: 300, total: 400, unit: "photos"),
            ContentSearchText.Header.allRanked(eligible: 3, total: 3, unit: "photos"),
            ContentSearchText.Header.allRanked(eligible: 2, total: 5, unit: "prises de vue"),
        ]
    }
}