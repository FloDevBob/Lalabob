import Foundation
import Testing

@testable import LalabobEngine

/// Dossiers de travail laissés par les lancements précédents (15 Go relevés le 06/12/2026) : effacés au lancement, sauf
/// ceux d'un spectacle ouvert et ceux qui viennent d'être créés.
@Suite("Dossiers de travail")
struct WorkingFoldersTests {
    private func makeParent() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "lalabob-working-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Un dossier de spectacle ouvert (`<UUID>/Audio/son.mp3`), daté de `age` secondes.
    private func makeFolder(in parent: URL, age: TimeInterval) throws -> URL {
        let folder = parent.appending(path: UUID().uuidString)
        let audio = folder.appending(path: "Audio")
        try FileManager.default.createDirectory(at: audio, withIntermediateDirectories: true)
        let sound = audio.appending(path: "son.mp3")
        try Data(repeating: 7, count: 1000).write(to: sound)
        let date = Date().addingTimeInterval(-age)
        for url in [sound, audio, folder] { try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path) }
        return folder
    }

    @Test("Les vieux dossiers sont effacés ; ceux d'un spectacle ouvert et les tout récents sont gardés")
    func purgesOnlyStaleUnregisteredFolders() throws {
        let parent = try makeParent()
        let registry = WorkingFolders()
        let stale = try makeFolder(in: parent, age: 86_400)
        let open = try makeFolder(in: parent, age: 86_400)
        let fresh = try makeFolder(in: parent, age: 10)
        registry.register(open)

        let report = registry.purge(parent)
        #expect(report.folders == 1)
        #expect(report.bytes == 1000)
        #expect(!FileManager.default.fileExists(atPath: stale.path))
        #expect(FileManager.default.fileExists(atPath: open.path))
        #expect(FileManager.default.fileExists(atPath: fresh.path))
    }

    @Test("Un dossier parent absent : rien à faire, pas d'erreur")
    func missingParentIsFine() {
        let report = WorkingFolders().purge(FileManager.default.temporaryDirectory.appending(path: "absent-\(UUID().uuidString)"))
        #expect(report == WorkingFolders.Report())
    }
}

@Suite("Caches dont la clé a changé")
struct CacheVersionsTests {
    @Test("Un cache sans le bon numéro est vidé une seule fois, puis gardé")
    func resetsOnce() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "lalabob-cache-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for index in 0..<5 { try Data("{}".utf8).write(to: directory.appending(path: "ancien\(index).json")) }
        #expect(CacheVersions.resetIfOutdated(directory, version: 2) == 5)
        try Data("{}".utf8).write(to: directory.appending(path: "nouveau.json"))
        #expect(CacheVersions.resetIfOutdated(directory, version: 2) == 0)  // déjà à jour : rien n'est effacé
        #expect(FileManager.default.fileExists(atPath: directory.appending(path: "nouveau.json").path))
        #expect(CacheVersions.resetIfOutdated(directory, version: 3) == 1)  // la clé change encore
    }
}
