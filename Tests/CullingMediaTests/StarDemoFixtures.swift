import CullingTestSupport
import Foundation

enum StarDemoFixtures {
    static let names = ["note-01.jpg", "note-02.jpg", "note-03.jpg", "note-04.jpg", "note-05.jpg", "note-06.jpg"]

    @discardableResult
    static func populate(_ library: TemporaryLibrary) throws -> [URL] {
        var urls: [URL] = []
        for (index, name) in names.enumerated() {
            let extra = index == names.count - 1 ? "<xmp:Rating>3</xmp:Rating>" : ""
            let data = try KeywordFixtures.jpeg(xmp: XMPFields(extra: extra), shade: 0.2 + Double(index) * 0.08)
            let url = library.url(name)
            try data.write(to: url)
            urls.append(url)
        }
        try KeywordFixtures.writeDemoMarker(in: library)
        return urls
    }
}
