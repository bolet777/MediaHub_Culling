import Foundation

/// Plafonds et exemptions du cliquet slice 050.
public struct LocalizationLiteralConfig: Decodable {
    public struct Exemption: Decodable {
        public var id: String
        public var justification: String
        public var files: [String]
    }

    public var ceilings: [String: Int]
    public var exemptions: [Exemption]

    public func exemptFiles() -> Set<String> {
        Set(exemptions.flatMap(\.files))
    }

    public static func load(from repoRoot: URL) throws -> LocalizationLiteralConfig {
        let url = repoRoot.appendingPathComponent("Tests/Support/localization-literal-ceiling.json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(LocalizationLiteralConfig.self, from: data)
    }
}