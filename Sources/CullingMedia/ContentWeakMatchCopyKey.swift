import Foundation

/// Clés catalogue pour le bandeau « correspondance faible » (046).
public enum ContentWeakMatchCopyKey: String, Equatable, Sendable, CaseIterable {
    case bannerTitle
    case bannerSubtitle
    case showDespiteButton
    case showDespiteAccessibility
    case gridAttenuatedAccessibility
    case showTwoHundredMore
    case showTwoHundredMoreAccessibility

    public var catalogKey: String { "ContentWeakMatch.\(rawValue)" }
}