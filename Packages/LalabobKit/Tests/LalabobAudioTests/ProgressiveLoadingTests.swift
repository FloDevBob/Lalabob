import AVFoundation
import Foundation
import LalabobModel
import Testing

@testable import LalabobAudio

/// Chargement progressif (06/12/2026) : à l'ouverture d'un gros spectacle, un pad appuyé doit jouer tout de suite, sans
/// attendre le chargement de tous les autres sons.
@Suite("Moteur audio : chargement progressif", .serialized)
struct ProgressiveLoadingTests {
    private let rate = 44100.0

    /// Une grille de `count` pads (colonnes 0 à 5, rangées 0 à 7), chacun avec son fichier.
    private func makeShow(count: Int, directory: URL) throws -> (Show, [Pad.ID]) {
        var grid = PadGrid.empty(name: "Test")
        var ids: [Pad.ID] = []
        for index in 0..<count {
            let name = "son\(index).wav"
            try writeTestFile(named: name, in: directory, duration: 0.5) { _ in 0.5 }
            let pad = Pad(title: "P\(index)", tint: .rouge, audio: AudioClip(fileName: name))
            grid.columns[index / 8].slots[index % 8] = pad
            grid.columns[index / 8].level = 1
            ids.append(pad.id)
        }
        return (Show(name: "Test", grids: [grid]), ids)
    }

    private func makeEngine() -> AVAudioEngineController {
        AVAudioEngineController(output: .offline(sampleRate: rate, maxFrames: 4096), loadsProgressively: true)
    }

    @Test("configure rend la main avant d'avoir tout chargé ; un pad appuyé avant son tour joue tout de suite")
    func pressedPadPlaysBeforeItsTurn() async throws {
        let dir = try makeTemporaryDirectory()
        let (show, ids) = try makeShow(count: 24, directory: dir)
        let engine = makeEngine()
        try await engine.configure(show: show, audioDirectory: dir)
        #expect(await engine.pendingLoadCount > 0)  // le reste se charge en arrière-plan

        await engine.trigger(ids[23])  // le dernier de la liste
        #expect(await engine.state(of: ids[23]).isActive)
        let out = try await engine.renderOffline(frames: 4410)
        #expect(abs(out[1000] - 0.5) < 0.001)
    }

    @Test("Tous les sons finissent par être chargés")
    func everythingEventuallyLoads() async throws {
        let dir = try makeTemporaryDirectory()
        let (show, ids) = try makeShow(count: 12, directory: dir)
        let engine = makeEngine()
        try await engine.configure(show: show, audioDirectory: dir)
        let deadline = ContinuousClock.now + .seconds(5)
        while await engine.pendingLoadCount > 0, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(await engine.pendingLoadCount == 0)
        #expect(await engine.duration(of: ids[11]) > 0.4)
    }

    @Test("Un pad retiré avant son chargement n'est jamais chargé ni joué")
    func removedPadIsNotLoaded() async throws {
        let dir = try makeTemporaryDirectory()
        let (show, ids) = try makeShow(count: 8, directory: dir)
        let engine = makeEngine()
        try await engine.configure(show: show, audioDirectory: dir)
        var smaller = show
        smaller.grids[0].columns[0].slots[7] = nil
        try await engine.configure(show: smaller, audioDirectory: dir)
        await engine.trigger(ids[7])
        #expect(await !engine.state(of: ids[7]).isActive)
    }

    @Test("Un volume de pad réglé avant le chargement est gardé")
    func padGainBeforeLoadIsKept() async throws {
        let dir = try makeTemporaryDirectory()
        let (show, ids) = try makeShow(count: 16, directory: dir)
        let engine = makeEngine()
        try await engine.configure(show: show, audioDirectory: dir)
        await engine.setPadGain(ids[15], gainDB: -6.0206)  // moitié
        await engine.trigger(ids[15])
        let out = try await engine.renderOffline(frames: 4410)
        #expect(abs(out[1000] - 0.25) < 0.005)
    }
}
