import AVFoundation
import Foundation
import LalabobModel
import Testing

@testable import LalabobAudio

/// Lot 2 du plan d'optimisation : une voix arrêtée depuis un moment est débranchée du moteur, pour que la charge du fil
/// audio ne grandisse pas au fil de la soirée. Un son en lecture ou en pause n'est jamais touché.
@Suite("Moteur audio : voix arrêtées débranchées", .serialized)
struct IdleVoiceTests {
    private let rate = 44100.0
    private let lifetime = 0.05

    private func makeEngine(clips: Int = 1) async throws -> (AVAudioEngineController, [Pad.ID]) {
        let dir = try makeTemporaryDirectory()
        var grid = PadGrid.empty(name: "Test")
        var ids: [Pad.ID] = []
        for index in 0..<clips {
            try writeTestFile(named: "s\(index).wav", in: dir, duration: 1) { _ in 0.5 }
            let pad = Pad(title: "P\(index)", tint: .rouge, audio: AudioClip(fileName: "s\(index).wav"))
            grid.columns[index].slots[0] = pad
            grid.columns[index].level = 1
            ids.append(pad.id)
        }
        let engine = AVAudioEngineController(
            output: .offline(sampleRate: rate, maxFrames: 4096), idleVoiceLifetime: lifetime)
        try await engine.configure(show: Show(name: "Test", grids: [grid]), audioDirectory: dir)
        return (engine, ids)
    }

    private func waitPastLifetime() async { try? await Task.sleep(for: .seconds(lifetime * 4)) }

    @Test("Un son arrêté : sa voix est débranchée après le délai, et le pad rejoue normalement ensuite")
    func stoppedVoiceIsReleasedAndPadStillPlays() async throws {
        let (engine, ids) = try await makeEngine()
        await engine.trigger(ids[0])
        _ = try await engine.renderOffline(frames: 2048)
        #expect(await engine.voiceCount == 1)
        await engine.stop(ids[0])
        _ = try await engine.renderOffline(frames: 4410)  // fondu d'arrêt de 40 ms terminé
        await waitPastLifetime()
        #expect(await engine.voiceCount == 0)

        await engine.trigger(ids[0])
        let out = try await engine.renderOffline(frames: 4410)
        #expect(abs(out[1000] - 0.5) < 0.001)
        #expect(await engine.voiceCount == 1)
    }

    @Test("Un son en lecture ou en pause garde sa voix")
    func activeVoicesAreKept() async throws {
        let (engine, ids) = try await makeEngine(clips: 2)
        await engine.trigger(ids[0])
        await engine.trigger(ids[1])
        _ = try await engine.renderOffline(frames: 2048)
        await engine.togglePause(ids[1])
        await waitPastLifetime()
        #expect(await engine.voiceCount == 2)
        #expect(await engine.state(of: ids[0]).isActive)
        #expect(await engine.state(of: ids[1]).isActive)
    }

    @Test("Relancé avant le délai : la voix n'est pas débranchée en plein son")
    func relaunchedBeforeTheDelayIsKept() async throws {
        let (engine, ids) = try await makeEngine()
        await engine.trigger(ids[0])
        _ = try await engine.renderOffline(frames: 2048)
        await engine.stop(ids[0])
        _ = try await engine.renderOffline(frames: 4410)
        await engine.trigger(ids[0])  // relancé tout de suite
        await waitPastLifetime()
        #expect(await engine.voiceCount == 1)
        #expect(await engine.state(of: ids[0]).isActive)
        let out = try await engine.renderOffline(frames: 4410)
        #expect(abs(out[1000] - 0.5) < 0.001)
    }
}
