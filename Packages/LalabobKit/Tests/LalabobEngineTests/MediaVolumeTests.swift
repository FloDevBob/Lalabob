import Foundation
import LalabobMIDI
import Testing

@testable import LalabobEngine

/// Faux Apple Music : enregistre les volumes reçus.
actor FakeMediaVolume: MediaVolumeControlling {
    var state: MediaVolumeStatus = .running
    private(set) var sent: [Int] = []
    func setState(_ new: MediaVolumeStatus) { state = new }
    func status() async -> MediaVolumeStatus { state }
    /// Durée de réponse de Music pour certains volumes (AppleScript prend parfois plusieurs dizaines de ms).
    private var slow: [Int: Duration] = [:]
    func respondSlowly(to percent: Int, taking duration: Duration) { slow[percent] = duration }
    func setVolume(percent: Int) async throws {
        if let duration = slow[percent] { try? await Task.sleep(for: duration) }
        sent.append(percent)
    }
    var volume = 42
    func currentVolume() async throws -> Int? { state == .running ? volume : nil }
}

@Suite("Volume d'Apple Music", .serialized)
struct MediaVolumeTests {
    @Test("Conversion comme le script : 0, 64, 127 → 0, 50, 100")
    func conversion() {
        #expect(MediaVolumeRelay.percent(forFader: 0) == 0)
        #expect(MediaVolumeRelay.percent(forFader: 64.0 / 127) == 50)
        #expect(MediaVolumeRelay.percent(forFader: 1) == 100)
        #expect(MediaVolumeRelay.percent(forFader: 5) == 100)
        #expect(MediaVolumeRelay.percent(forFader: .nan) == 0)
    }

    @Test("Un écart de moins de 2 % est ignoré, les extrêmes partent toujours")
    func threshold() async {
        let fake = FakeMediaVolume()
        let relay = MediaVolumeRelay(target: fake, minimumInterval: .milliseconds(5))
        relay.faderMoved(to: 0.50)
        try? await Task.sleep(for: .milliseconds(40))
        relay.faderMoved(to: 0.51)  // 51 : écart 1
        try? await Task.sleep(for: .milliseconds(40))
        relay.faderMoved(to: 0.53)  // 53 : écart 3
        try? await Task.sleep(for: .milliseconds(40))
        relay.faderMoved(to: 0.995)  // 99 puis…
        try? await Task.sleep(for: .milliseconds(40))
        relay.faderMoved(to: 1)  // 100 : écart 1 mais extrême
        try? await Task.sleep(for: .milliseconds(40))
        #expect(await fake.sent == [50, 53, 99, 100])
    }

    @Test("Une rafale de 20 valeurs en 100 ms : peu d'envois, et la dernière part")
    func burst() async {
        let fake = FakeMediaVolume()
        let relay = MediaVolumeRelay(target: fake)
        for step in 1...20 {
            relay.faderMoved(to: Double(step) * 0.04)
            try? await Task.sleep(for: .milliseconds(5))
        }
        try? await Task.sleep(for: .milliseconds(250))
        let sent = await fake.sent
        #expect(sent.count <= 4)
        #expect(sent.last == 80)
    }

    @Test("Une position reçue pendant un envoi lent attend son tour : Music finit à la dernière position du fader")
    func slowSendKeepsOrder() async {
        let fake = FakeMediaVolume()
        await fake.respondSlowly(to: 90, taking: .milliseconds(80))
        let relay = MediaVolumeRelay(target: fake, minimumInterval: .milliseconds(5))
        relay.faderMoved(to: 0.9)
        try? await Task.sleep(for: .milliseconds(10))  // l'envoi de 90 est en cours
        relay.faderMoved(to: 0.1)
        relay.faderMoved(to: 0)
        #expect(await waitUntil { await fake.sent.count == 2 })
        try? await Task.sleep(for: .milliseconds(60))
        #expect(await fake.sent == [90, 0])
    }

    @Test("Couper puis réactiver aussitôt : le relais finit actif, et un mouvement reçu entre les deux est ignoré")
    func toggleKeepsOrder() async {
        let fake = FakeMediaVolume()
        let relay = MediaVolumeRelay(target: fake, minimumInterval: .milliseconds(5))
        relay.setEnabled(false)
        relay.faderMoved(to: 0.2)
        relay.setEnabled(true)
        relay.faderMoved(to: 0.6)
        #expect(await waitUntil { await fake.sent == [60] })
        try? await Task.sleep(for: .milliseconds(40))
        #expect(await fake.sent == [60])
    }

    @Test("Music fermé : aucun envoi (et on le dit) ; désactivé : aucun envoi")
    func closedOrDisabled() async {
        let fake = FakeMediaVolume()
        await fake.setState(.notRunning)
        let relay = MediaVolumeRelay(target: fake, minimumInterval: .milliseconds(5))
        relay.faderMoved(to: 0.8)
        try? await Task.sleep(for: .milliseconds(40))
        #expect(await fake.sent.isEmpty)
        await fake.setState(.running)
        relay.setEnabled(false)
        relay.faderMoved(to: 0.3)
        try? await Task.sleep(for: .milliseconds(40))
        #expect(await fake.sent.isEmpty)
        relay.setEnabled(true)
        relay.faderMoved(to: 0.3)
        try? await Task.sleep(for: .milliseconds(40))
        #expect(await fake.sent == [30])
    }
}

@MainActor
@Suite("9e fader dans la session", .serialized)
struct MediaVolumeSessionTests {
    @Test("Le 9e fader règle Apple Music, sans toucher aux volumes des colonnes ; désactivé, rien ne part")
    func ninthFader() async {
        let fake = FakeMediaVolume()
        let defaults = UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!
        let transport = FakeMIDITransport()
        let session = ControllerSession(transport: transport, defaults: defaults, mediaVolume: fake)
        let runner = Task { await session.run() }
        defer { runner.cancel() }
        await transport.setPorts(sources: [ControllerSessionTests.apcSource], destinations: [ControllerSessionTests.apcDestination])
        try? await Task.sleep(for: .milliseconds(150))
        await transport.receive([.controlChange(channel: 0, controller: 56, value: 127)], from: ControllerSessionTests.apcSource.id)
        #expect(await waitUntil { await fake.sent == [100] })
        #expect(await waitUntil { await session.musicVolume == 100 })
        session.setMusicVolumeEnabled(false)
        await transport.receive([.controlChange(channel: 0, controller: 56, value: 0)], from: ControllerSessionTests.apcSource.id)
        try? await Task.sleep(for: .milliseconds(200))
        #expect(await fake.sent == [100])
        #expect(defaults.bool(forKey: ControllerSession.musicVolumeKey) == false)
    }

    @Test("Vérifier la connexion lit le volume de Music sans rien envoyer ; Music fermé : état « fermé »")
    func checkConnection() async {
        let fake = FakeMediaVolume()
        let session = ControllerSession(transport: FakeMIDITransport(), defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!, mediaVolume: fake)
        await session.checkMusicConnection()
        #expect(session.musicVolume == 42)
        #expect(session.musicStatus == .running)
        #expect(await fake.sent.isEmpty)
        await fake.setState(.notRunning)
        await session.checkMusicConnection()
        #expect(session.musicStatus == .notRunning)
    }
}
