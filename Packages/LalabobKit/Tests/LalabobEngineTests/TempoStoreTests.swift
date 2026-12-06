import Foundation
import LalabobAudio
import Synchronization
import Testing

@testable import LalabobEngine

/// Cache des tempos (bug du 06/12/2026) : chaque ouverture copie les sons dans un dossier de travail neuf ; le même son ne
/// doit pas être réanalysé pour autant.
@Suite("Cache des tempos")
struct TempoStoreTests {
    final class Counter: Sendable {
        private let value = Mutex(0)
        private let running = Mutex(0)
        private let maxRunning = Mutex(0)
        func analyze(_ url: URL) -> TempoEstimate? {
            value.withLock { $0 += 1 }
            let now = running.withLock { $0 += 1; return $0 }
            maxRunning.withLock { $0 = max($0, now) }
            Thread.sleep(forTimeInterval: 0.02)
            running.withLock { $0 -= 1 }
            return TempoEstimate(bpm: 120, firstBeat: 0, confidence: 0.9)
        }
        var count: Int { value.withLock { $0 } }
        var mostAtOnce: Int { maxRunning.withLock { $0 } }
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "lalabob-tempo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Un « son » de quelques octets, copié comme le fait l'ouverture d'un spectacle (la date est gardée).
    private func sound(named name: String, in directory: URL, copiedFrom original: URL? = nil) throws -> URL {
        let url = directory.appending(path: name)
        if let original { try FileManager.default.copyItem(at: original, to: url) } else { try Data(repeating: 1, count: 64).write(to: url) }
        return url
    }

    @Test("Le même son rouvert depuis un autre dossier de travail n'est pas réanalysé, même avec un nouveau cache mémoire")
    func sameSoundElsewhereHitsTheCache() async throws {
        let cache = try temporaryDirectory()
        let counter = Counter()
        let first = try sound(named: "Rire.mp3", in: try temporaryDirectory())
        let store = TempoStore(cacheDirectory: cache, analyze: counter.analyze)
        #expect(await store.tempo(for: first)?.bpm == 120)

        let reopened = try sound(named: "Rire.mp3", in: try temporaryDirectory(), copiedFrom: first)  // ouverture suivante
        let newLaunch = TempoStore(cacheDirectory: cache, analyze: counter.analyze)  // l'app a été relancée
        #expect(await newLaunch.tempo(for: reopened)?.bpm == 120)
        #expect(counter.count == 1)
    }

    @Test("Un son remplacé (autre taille) est réanalysé")
    func replacedSoundIsAnalyzedAgain() async throws {
        let counter = Counter()
        let store = TempoStore(cacheDirectory: try temporaryDirectory(), analyze: counter.analyze)
        let directory = try temporaryDirectory()
        let url = try sound(named: "Rire.mp3", in: directory)
        _ = await store.tempo(for: url)
        try Data(repeating: 2, count: 128).write(to: url)
        _ = await store.tempo(for: url)
        #expect(counter.count == 2)
    }

    @Test("Beaucoup de sons demandés en même temps : analysés un par un, jamais en parallèle")
    func oneAnalysisAtATime() async throws {
        let counter = Counter()
        let store = TempoStore(cacheDirectory: try temporaryDirectory(), analyze: counter.analyze)
        let directory = try temporaryDirectory()
        let urls = try (0..<8).map { try sound(named: "Son \($0).mp3", in: directory) }
        await withTaskGroup(of: Void.self) { group in
            for url in urls { group.addTask { _ = await store.tempo(for: url) } }
        }
        #expect(counter.count == 8)
        #expect(counter.mostAtOnce == 1)
    }
}
