import AVFoundation
import Foundation
import LalabobModel
import Testing

@testable import LalabobEngine

@MainActor
@Suite("Bibliothèque de sons", .serialized)
struct AudioLibraryTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "lalabob-library-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Fichier WAV de `seconds` secondes (silence).
    private func writeWAV(_ name: String, in dir: URL, seconds: Double) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1)!
        let frames = AVAudioFrameCount(seconds * 8000)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        let file = try AVAudioFile(forWriting: dir.appending(path: name), settings: format.settings)
        try file.write(from: buffer)
    }

    @Test func listsOnlyAudioFilesSortedWithDurations() async throws {
        let dir = try folder()
        try writeWAV("b.wav", in: dir, seconds: 2)
        try writeWAV("A10.wav", in: dir, seconds: 1)
        try writeWAV("A2.wav", in: dir, seconds: 1)
        try Data("x".utf8).write(to: dir.appending(path: "notes.txt"))
        try FileManager.default.createDirectory(at: dir.appending(path: "dossier.wav"), withIntermediateDirectories: true)

        let items = await AudioLibrary.items(in: dir)
        #expect(items.map(\.name) == ["A2.wav", "A10.wav", "b.wav"])  // tri « naturel »
        #expect(abs((items.last?.duration ?? 0) - 2) < 0.01)
    }

    @Test func unreadableAudioFileHasNoDuration() async throws {
        let dir = try folder()
        try Data("pas un son".utf8).write(to: dir.appending(path: "faux.wav"))
        let items = await AudioLibrary.items(in: dir)
        #expect(items.count == 1)
        #expect(items.first?.duration == nil)
    }

    @Test func searchIgnoresCaseAndAccents() {
        let items = ["Générique.wav", "Porte.wav", "genou.mp3"].map {
            AudioLibraryItem(url: URL(filePath: "/tmp/\($0)"), name: $0, duration: nil)
        }
        #expect(AudioLibrary.filter(items, query: "gene").map(\.name) == ["Générique.wav"])
        #expect(AudioLibrary.filter(items, query: "GEN").count == 2)
        #expect(AudioLibrary.filter(items, query: "  ").count == 3)
    }

    @Test(arguments: [(0.0, "0:00"), (4.4, "0:04"), (62.0, "1:02"), (3725.0, "1:02:05")])
    func durationFormatting(seconds: Double, expected: String) {
        #expect(AudioLibrary.formatDuration(seconds) == expected)
    }

    @Test(arguments: [(0.1, "0,1 s"), (1.0, "1,0 s"), (2.55, "2,6 s"), (12.0, "12,0 s"), (0.04, "0,0 s")])
    func fadeFormatting(seconds: Double, expected: String) {
        #expect(AudioLibrary.formatFade(seconds) == expected)
    }

    @Test func favoritesArePersistedAndRestored() async throws {
        let defaults = UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!
        let dir = try folder()
        try writeWAV("rire.wav", in: dir, seconds: 1)

        let library = LibraryController(defaults: defaults, securityScoped: false)
        await library.addFavorite(dir)
        #expect(library.favorites.map(\.name) == [dir.lastPathComponent])
        #expect(library.currentFavorite == library.favorites.first?.id)
        #expect(library.visibleItems.map(\.name) == ["rire.wav"])

        let restored = LibraryController(defaults: defaults, securityScoped: false)
        #expect(restored.favorites.map(\.url.standardizedFileURL) == [dir.standardizedFileURL])
    }

    @Test func addingTheSameFolderTwiceKeepsOneFavorite() async throws {
        let defaults = UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!
        let dir = try folder()
        let library = LibraryController(defaults: defaults, securityScoped: false)
        await library.addFavorite(dir)
        await library.addFavorite(dir)
        #expect(library.favorites.count == 1)
    }

    @Test func removingAFavorite() async throws {
        let defaults = UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!
        let library = LibraryController(defaults: defaults, securityScoped: false)
        await library.addFavorite(try folder())
        let id = try #require(library.favorites.first?.id)
        library.removeFavorite(id)
        #expect(library.favorites.isEmpty)
        #expect(library.currentFavorite == nil)
        #expect(library.visibleItems.isEmpty)
        #expect(LibraryController(defaults: defaults, securityScoped: false).favorites.isEmpty)
    }

    // MARK: - Arborescence (piste C, 05/12/2026)

    /// Banque/ : rire.wav, Nature/ (pluie.wav, Mer/ (vague.wav)), .cache/ (caché)
    private func bank() throws -> URL {
        let dir = try folder()
        let nature = dir.appending(path: "Nature"), mer = nature.appending(path: "Mer")
        try FileManager.default.createDirectory(at: mer, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dir.appending(path: ".cache"), withIntermediateDirectories: true)
        try writeWAV("rire.wav", in: dir, seconds: 1)
        try writeWAV("pluie.wav", in: nature, seconds: 1)
        try writeWAV("vague.wav", in: mer, seconds: 1)
        try Data().write(to: nature.appending(path: "notes.txt"))
        return dir
    }

    private func names(_ rows: [LibraryRow]) -> [String] {
        rows.map { row in
            let indent = String(repeating: "  ", count: row.depth)
            switch row.kind {
            case .folder(let count, let isOpen): return "\(indent)\(isOpen ? "▾" : "▸") \(row.name) (\(count))"
            case .sound: return indent + row.name
            }
        }
    }

    @Test("Les sous-dossiers passent avant les sons, fermés, avec leur nombre de sons ; on les déplie")
    func folderTree() async throws {
        let defaults = UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!
        let library = LibraryController(defaults: defaults, securityScoped: false)
        let dir = try bank()
        await library.addFavorite(dir)
        #expect(names(library.rows) == ["▸ Nature (1)", "rire.wav"])
        let nature = try #require(library.rows.first?.url)
        await library.toggleFolder(nature)
        #expect(names(library.rows) == ["▾ Nature (1)", "  ▸ Mer (1)", "  pluie.wav", "rire.wav"])
        await library.toggleFolder(nature.appending(path: "Mer"))
        #expect(names(library.rows) == ["▾ Nature (1)", "  ▾ Mer (1)", "    vague.wav", "  pluie.wav", "rire.wav"])
        #expect(library.visibleItems.map(\.name) == ["vague.wav", "pluie.wav", "rire.wav"])
        await library.toggleFolder(nature)
        #expect(names(library.rows) == ["▸ Nature (1)", "rire.wav"])
    }

    @Test("Entrer dans un dossier en fait la racine ; le fil d'Ariane permet de remonter")
    func enterFolder() async throws {
        let defaults = UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!
        let library = LibraryController(defaults: defaults, securityScoped: false)
        let dir = try bank()
        await library.addFavorite(dir)
        let nature = dir.appending(path: "Nature")
        await library.enterFolder(nature)
        #expect(library.breadcrumb.map(\.lastPathComponent) == [dir.lastPathComponent, "Nature"])
        #expect(names(library.rows) == ["▸ Mer (1)", "pluie.wav"])
        await library.enterFolder(nature.appending(path: "Mer"))
        #expect(library.breadcrumb.map(\.lastPathComponent) == [dir.lastPathComponent, "Nature", "Mer"])
        #expect(names(library.rows) == ["vague.wav"])
        await library.goToCrumb(dir)
        #expect(library.breadcrumb.count == 1)
        #expect(names(library.rows) == ["▸ Nature (1)", "rire.wav"])
    }

    @Test("La recherche fouille tous les sous-dossiers et dit où est chaque son")
    func deepSearch() async throws {
        let defaults = UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!
        let library = LibraryController(defaults: defaults, securityScoped: false)
        await library.addFavorite(try bank())
        library.query = "VAGUE"
        await library.search()
        #expect(library.rows.map(\.name) == ["vague.wav"])
        #expect(library.rows.first?.location == "Nature › Mer")
        #expect(library.visibleItems.map(\.name) == ["vague.wav"])
        #expect(library.item(withID: try #require(library.rows.first?.url))?.name == "vague.wav")
        library.query = ""
        await library.search()
        #expect(names(library.rows) == ["▸ Nature (1)", "rire.wav"])
    }

    @Test("Les dossiers ouverts sont retenus pour chaque favori")
    func expandedFoldersAreRemembered() async throws {
        let defaults = UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!
        let dir = try bank()
        let library = LibraryController(defaults: defaults, securityScoped: false)
        await library.addFavorite(dir)
        await library.toggleFolder(dir.appending(path: "Nature"))
        let restored = LibraryController(defaults: defaults, securityScoped: false)
        await restored.select(try #require(restored.favorites.first?.id))
        #expect(names(restored.rows) == ["▾ Nature (1)", "  ▸ Mer (1)", "  pluie.wav", "rire.wav"])
    }

    @Test func aFolderThatDisappearedIsDropped() async throws {
        let defaults = UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!
        let dir = try folder()
        let library = LibraryController(defaults: defaults, securityScoped: false)
        await library.addFavorite(dir)
        try FileManager.default.removeItem(at: dir)
        #expect(LibraryController(defaults: defaults, securityScoped: false).favorites.isEmpty)
    }
}

@MainActor
@Suite("Libellés de la grille")
struct GridLabelTests {
    @Test func soundCountPerGrid() {
        var grid = PadGrid.empty(name: "G")
        grid.columns[0].slots[0] = Pad(title: "a", tint: .vert, audio: AudioClip(fileName: "a.wav"))
        grid.columns[1].slots[2] = Pad(title: "b", tint: .vert, audio: AudioClip(fileName: "b.wav"))
        let controller = ShowController(show: Show(name: "S", grids: [grid, .empty(name: "H")]))
        #expect(controller.padCount(inGrid: 0) == 2)
        #expect(controller.padCount(inGrid: 1) == 0)
        #expect(controller.padCount(inGrid: 9) == 0)
    }

    @Test func positionLabelUsesTheColumnNameAndTheControllerNote() {
        let controller = ShowController(
            defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!)
        let position = GridPosition(column: 2, row: 5)
        #expect(controller.positionLabel(for: position) == "Colonne 3 · ligne 6")
        controller.setConnectedController(.launchpadX)
        // Launchpad : rangée 3 depuis le bas → (2 + 1) × 10 + 3 = 33.
        #expect(controller.positionLabel(for: position) == "Colonne 3 · ligne 6 · note 33")
    }

    @Test func usesAudioFile() {
        var grid = PadGrid.empty(name: "G")
        grid.columns[0].slots[0] = Pad(title: "a", tint: .vert, audio: AudioClip(fileName: "rire.wav"))
        let controller = ShowController(show: Show(name: "S", grids: [.empty(name: "x"), grid]))
        #expect(controller.usesAudioFile(named: "rire.wav"))  // dans n'importe quelle grille
        #expect(!controller.usesAudioFile(named: "porte.wav"))
    }
}
