import ControllerDrivers
import Foundation
import LalabobAudio
import LalabobMIDI
import LalabobModel
import Testing

@testable import LalabobEngine

/// Réactivité du contrôleur (retour du premier spectacle, 05/12/2026) : une course de fader envoie des dizaines de messages ;
/// ils ne doivent jamais faire attendre un appui, et seule la dernière valeur de chaque fader est appliquée.
@MainActor
@Suite("Réactivité du contrôleur", .serialized)
struct ControllerResponsivenessTests {
    struct Rig {
        let audio: RecordingAudioEngine
        let controller: ShowController
        let transport: FakeMIDITransport
        let session: ControllerSession
        let runner: Task<Void, Never>
        let pad: Pad
    }

    private func makeRig() async -> Rig {
        var grid = PadGrid.empty(name: "G1")
        let pad = Pad(title: "Rire", tint: .vert, audio: AudioClip(fileName: "a.wav"))
        grid.columns[0].slots[0] = pad  // en haut à gauche : note 56 sur l'APC
        let audio = RecordingAudioEngine()
        let controller = ShowController(
            show: Show(name: "S", grids: [grid]), audio: audio, audioDirectory: URL(filePath: "/tmp/lalabob-audio"),
            defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!)
        let transport = FakeMIDITransport()
        let session = ControllerSession(controller: controller, transport: transport)
        let runner = Task { await session.run() }
        await transport.setPorts(
            sources: [ControllerSessionTests.apcSource], destinations: [ControllerSessionTests.apcDestination])
        _ = await waitUntil { await controller.connectedController == .apcMiniMK2 }
        return Rig(audio: audio, controller: controller, transport: transport, session: session, runner: runner, pad: pad)
    }

    @Test("Des centaines de valeurs de fader puis un appui : l'appui part avant, et seule la dernière valeur est appliquée")
    func pressIsNotStuckBehindFaders() async {
        let rig = await makeRig()
        defer { rig.runner.cancel() }
        let sweep: [MIDIEvent] = [102, 60, 0].map { .controlChange(channel: 0, controller: 49, value: $0) }
            + (0...127).map { .controlChange(channel: 0, controller: 49, value: UInt8($0)) }
        #expect(sweep.count > 100)
        await rig.transport.receive(sweep + [.noteOn(channel: 0, note: 56, velocity: 127)], from: ControllerSessionTests.apcSource.id)

        #expect(await waitUntil { await rig.audio.commands.contains(.level(1, 1)) })
        let commands = await rig.audio.commands
        let trigger = commands.firstIndex(of: .trigger(rig.pad.id))
        let finalLevel = commands.firstIndex(of: .level(1, 1))
        #expect(trigger != nil)
        if let trigger, let finalLevel { #expect(trigger < finalLevel) }  // l'appui n'a pas attendu les faders
        let levels = commands.filter { if case .level(1, _) = $0 { true } else { false } }
        #expect(levels.count <= 2)  // pas une commande par message
        #expect(rig.controller.columnLevel(1) == 1)
    }

    @Test("Des messages de fader séparés, envoyés en rafale, sont regroupés (au plus une application par 1/60 s)")
    func separateMessagesAreCoalesced() async {
        let rig = await makeRig()
        defer { rig.runner.cancel() }
        await rig.transport.receive([.controlChange(channel: 0, controller: 49, value: 102)], from: ControllerSessionTests.apcSource.id)
        #expect(await waitUntil { await rig.controller.columnLevel(1) == 102.0 / 127 })
        let started = ContinuousClock.now
        for value in stride(from: 102, through: 0, by: -1) {
            await rig.transport.receive([.controlChange(channel: 0, controller: 49, value: UInt8(value))], from: ControllerSessionTests.apcSource.id)
        }
        #expect(await waitUntil { await rig.controller.columnLevel(1) == 0 })
        let elapsed = (ContinuousClock.now - started) / .seconds(1)
        let levels = await rig.audio.commands.filter { if case .level(1, _) = $0 { true } else { false } }
        // Au plus une application par 1/60 s pendant la rafale, plus l'accroche et la dernière.
        #expect(Double(levels.count) <= elapsed * 60 + 3)
        #expect(levels.count < 103)
    }

    @Test("Le 9e fader et un appui dans le même message : l'appui joue, le 9e fader ne bloque rien")
    func auxiliaryFaderDoesNotBlock() async {
        let rig = await makeRig()
        defer { rig.runner.cancel() }
        let aux: [MIDIEvent] = (0...127).map { .controlChange(channel: 0, controller: 56, value: UInt8($0)) }
        await rig.transport.receive(aux + [.noteOn(channel: 0, note: 56, velocity: 127)], from: ControllerSessionTests.apcSource.id)
        #expect(await waitUntil { await rig.audio.commands.contains(.trigger(rig.pad.id)) })
    }

    @Test("Un message reçu porte son heure de réception (mesure de l'attente)")
    func incomingMessagesAreTimestamped() {
        let before = ContinuousClock.now
        let message = IncomingMIDI(source: ControllerSessionTests.apcSource.id, events: [])
        #expect(message.receivedAt >= before)
    }
}
