import CullingTestSupport
import Foundation

enum FileWriteDemoFixtures {
    static let jpegName = "note-a-ecrire.jpg"
    static let pngName = "format-refuse.png"

    @discardableResult
    static func populate(_ library: TemporaryLibrary) throws -> [URL] {
        let jpegURL = library.url(jpegName)
        try KeywordFixtures.jpeg(shade: 0.46).write(to: jpegURL)
        let pngURL = try library.addImage(pngName, format: .png, shade: 0.2)
        try KeywordFixtures.writeDemoMarker(in: library)
        return [jpegURL, pngURL]
    }
}
