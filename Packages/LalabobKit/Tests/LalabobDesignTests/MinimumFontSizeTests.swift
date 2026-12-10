import Foundation
import Testing

/// Plancher de lisibilité : aucun texte de l'app sous 10 pt (minimum d'Apple sur macOS). Le test lit les sources de `App/`
/// et du module de design : une taille trop petite fait échouer `make test` au lieu de se voir un soir de spectacle.
@Suite("Taille minimale du texte")
struct MinimumFontSizeTests {
    static let minimum = 10.0

    private static var repositoryRoot: URL {
        // …/Packages/LalabobKit/Tests/LalabobDesignTests/ce fichier
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Les tailles passées à `.font(.system(size: …))` ou `Font.system(size: …)`.
    static func fontSizes(in source: String) -> [(size: Double, line: Int)] {
        let pattern = #/\.system\(size:\s*([0-9]+(?:\.[0-9]+)?)/#
        var found: [(Double, Int)] = []
        for (index, text) in source.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            for match in text.matches(of: pattern) {
                if let size = Double(match.output.1) { found.append((size, index + 1)) }
            }
        }
        return found
    }

    @Test("L'extraction lit les tailles décimales")
    func extractionWorks() {
        let sizes = Self.fontSizes(in: "Text(\"a\").font(.system(size: 9.5, weight: .bold))\nText(\"b\").font(.system(size: 13))")
        #expect(sizes.map(\.size) == [9.5, 13])
        #expect(sizes.map(\.line) == [1, 2])
    }

    @Test("Aucune vue de App/ ni du module de design n'affiche de texte sous 10 pt")
    func noTextBelowTheMinimum() throws {
        let folders = [
            Self.repositoryRoot.appending(path: "App"),
            Self.repositoryRoot.appending(path: "Packages/LalabobKit/Sources/LalabobDesign"),
        ]
        var tooSmall: [String] = []
        var scanned = 0
        for folder in folders {
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "swift" }
            for file in files {
                scanned += 1
                let source = try String(contentsOf: file, encoding: .utf8)
                for (size, line) in Self.fontSizes(in: source) where size < Self.minimum {
                    tooSmall.append("\(file.lastPathComponent):\(line) → \(size) pt")
                }
            }
        }
        #expect(scanned > 20, "les sources n'ont pas été trouvées : le test ne vérifie rien")
        #expect(tooSmall.isEmpty, "texte sous \(Self.minimum) pt : \(tooSmall.joined(separator: ", "))")
    }
}
