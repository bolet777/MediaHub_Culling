import Foundation
import ImageIO

/// Planche HTML locale slice 046 (vignettes dans `.build` seulement).
enum Slice046EtiquetageBoard {
    struct Options {
        var libraryRoot: URL
        var outputDirectory: URL
        var queries: [String]
        var rankings: [String: [ContentWeakMatchMeasureSupport.RankedHit]]
    }

    static func generate(options: Options) throws -> URL {
        let fm = FileManager.default
        let thumbsDir = options.outputDirectory.appendingPathComponent("vignettes", isDirectory: true)
        try fm.createDirectory(at: thumbsDir, withIntermediateDirectories: true)

        var sectionsHTML: [String] = []
        for query in options.queries {
            let hits = options.rankings[query] ?? []
            var cards: [String] = []
            for hit in hits {
                let thumbName = try writeThumbnail(
                    source: options.libraryRoot.appendingPathComponent(hit.relativePath),
                    relativePath: hit.relativePath,
                    in: thumbsDir
                )
                let id = escapeHTML(hit.relativePath)
                let checkboxID = "cb-\(sha1(hit.relativePath + query))"
                cards.append(
                    """
                    <label class="card">
                      <input type="checkbox" id="\(checkboxID)" data-query="\(escapeHTML(query))" data-path="\(id)">
                      <img src="vignettes/\(escapeHTML(thumbName))" alt="">
                      <span class="path">\(id)</span>
                      <span class="score">#\(hit.rank) · \(String(format: "%.4f", hit.score))</span>
                    </label>
                    """
                )
            }
            sectionsHTML.append(
                """
                <section>
                  <h2>\(escapeHTML(query))</h2>
                  <p class="hint">Cochez les photos qui correspondent à la requête.</p>
                  <div class="grid">\(cards.joined())</div>
                </section>
                """
            )
        }

        let html = pageTemplate(queries: options.queries, body: sectionsHTML.joined(separator: "\n"))
        let pageURL = options.outputDirectory.appendingPathComponent("index.html")
        try html.write(to: pageURL, atomically: true, encoding: .utf8)
        return pageURL
    }

    private static func writeThumbnail(source: URL, relativePath: String, in directory: URL) throws -> String {
        let name = sha1(relativePath) + ".jpg"
        let dest = directory.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: dest.path) { return name }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageIfAbsent: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 320,
            kCGImageSourceShouldCache: false,
        ]
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary)
        else {
            throw NSError(domain: "Slice046Etiquetage", code: 1, userInfo: [NSLocalizedDescriptionKey: "vignette impossible : \(relativePath)"])
        }
        guard let destination = CGImageDestinationCreateWithURL(dest as CFURL, "public.jpeg" as CFString, 1, nil) else {
            throw NSError(domain: "Slice046Etiquetage", code: 2, userInfo: nil)
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "Slice046Etiquetage", code: 3, userInfo: nil)
        }
        return name
    }

    private static func pageTemplate(queries: [String], body: String) -> String {
        let queriesJSON: String = {
            guard let data = try? JSONSerialization.data(withJSONObject: queries) else { return "[]" }
            return String(data: data, encoding: .utf8) ?? "[]"
        }()
        return """
        <!DOCTYPE html>
        <html lang="fr">
        <head>
          <meta charset="utf-8">
          <title>Slice 046 — étiquetage</title>
          <style>
            body { font-family: system-ui, sans-serif; margin: 1.5rem; background: #111; color: #eee; }
            h1 { font-size: 1.25rem; }
            h2 { margin-top: 2rem; border-bottom: 1px solid #444; padding-bottom: 0.25rem; }
            .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(160px, 1fr)); gap: 0.75rem; }
            .card { display: flex; flex-direction: column; gap: 0.35rem; background: #1c1c1c; padding: 0.5rem; border-radius: 6px; cursor: pointer; }
            .card img { width: 100%; aspect-ratio: 1; object-fit: cover; border-radius: 4px; background: #333; }
            .path { font-size: 0.65rem; word-break: break-all; color: #bbb; }
            .score { font-size: 0.7rem; color: #8ab; }
            .hint { color: #888; font-size: 0.85rem; }
            button { margin-top: 1.5rem; padding: 0.6rem 1rem; font-size: 1rem; }
          </style>
        </head>
        <body>
          <h1>Étiquetage slice 046 (hors ligne)</h1>
          <p>Modèle v2 — top 30 du classement réel. Les vignettes sont dans ce dossier, pas à côté des originaux.</p>
          \(body)
          <button type="button" id="export">Exporter les étiquettes</button>
          <script>
          (function () {
            const queries = \(queriesJSON);
            document.getElementById('export').addEventListener('click', function () {
              const out = {};
              for (const q of queries) { out[q] = []; }
              document.querySelectorAll('input[type=checkbox][data-query]').forEach(function (cb) {
                if (!cb.checked) return;
                const q = cb.getAttribute('data-query');
                const p = cb.getAttribute('data-path');
                if (!out[q]) out[q] = [];
                out[q].push(p);
              });
              const blob = new Blob([JSON.stringify(out, null, 2)], { type: 'application/json' });
              const a = document.createElement('a');
              a.href = URL.createObjectURL(blob);
              a.download = 'labels-046.json';
              a.click();
              URL.revokeObjectURL(a.href);
            });
          })();
          </script>
        </body>
        </html>
        """
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func sha1(_ text: String) -> String {
        // Stable short name without CryptoKit dependency in tests support.
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }
}