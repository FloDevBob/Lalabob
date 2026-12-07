import ControllerDrivers
import Foundation
import LalabobAudio
import LalabobModel
import Testing

@testable import LalabobEngine

/// Vue « En cours » (Shift tenu sur l'APC) : les sons en cours de toutes les grilles, remontés en haut de leur colonne.
@MainActor
@Suite("Vue « En cours »", .serialized)
struct NowPlayingTests {
    let a1 = Pad(title: "A1", tint: .vert, audio: AudioClip(fileName: "a1.wav"))
    let a2 = Pad(title: "A2", tint: .rouge, audio: AudioClip(fileName: "a2.wav"))
    let idle = Pad(title: "Repos", tint: .azur, audio: AudioClip(fileName: "r.wav"))
    let b1 = Pad(title: "B1", tint: .violet, audio: AudioClip(fileName: "b1.wav"))
    let b2 = Pad(title: "B2", tint: .ambre, audio: AudioClip(fileName: "b2.wav"))
    let cue = Pad(title: "Feu", tint: .ambre, light: LightCue(output: MIDIMessageSpec(kind: .note, channel: 0, number: 0)))

    /// Grille 1 : A1 (col 0, rang 5), A2 (col 0, rang 2), repos (col 1), cue (col 6). Grille 2 : B1 (col 0, rang 0), B2 (col 3, rang 7).
    private func makeController(locked: Bool = false) -> (ShowController, RecordingAudioEngine, Task<Void, Never>) {
        var first = PadGrid.empty(name: "G1")
        first.columns[0].slots[5] = a1
        first.columns[0].slots[2] = a2
        first.columns[1].slots[0] = idle
        first.columns[6].slots[0] = cue
        var second = PadGrid.empty(name: "G2")
        second.columns[0].slots[0] = b1
        second.columns[3].slots[7] = b2
        let audio = RecordingAudioEngine()
        let controller = ShowController(
            show: Show(name: "S", grids: [first, second]), audio: audio, audioDirectory: URL(filePath: "/tmp/lalabob-audio"),
            defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!, isLocked: locked)
        return (controller, audio, Task { await controller.observePlayback() })
    }

    private func send(_ audio: RecordingAudioEngine, _ controller: ShowController, _ pad: Pad, _ state: PlaybackState) async {
        await audio.send(PlaybackEvent(pad: pad.id, state: state, duration: 10))
        _ = await waitUntil { await controller.playback[pad.id]?.state == (state == .idle ? nil : state) }
    }

    private static let playing = PlaybackState.playing(startedAt: 0)

    @Test("Toutes les grilles, grille affichée d'abord, de haut en bas ; pause comprise ; ni repos ni lumière")
    func gathersEveryGrid() async {
        let (controller, audio, observer) = makeController()
        defer { observer.cancel() }
        for pad in [a1, b1, b2] { await send(audio, controller, pad, Self.playing) }
        await send(audio, controller, a2, .paused(elapsed: 1))
        controller.selectGrid(at: 1)  // la grille 2 est affichée : ses sons d'abord

        controller.openNowPlaying()
        let view = try! #require(controller.nowPlaying)
        #expect(view.grid.columns[0].slots.prefix(3).map { $0?.id } == [b1.id, a2.id, a1.id])
        #expect(view.grid.columns[0].slots[3] == nil)
        #expect(view.grid.columns[3].slots[0]?.id == b2.id)
        #expect(view.entries[GridPosition(column: 0, row: 1)] == .init(gridIndex: 0, position: GridPosition(column: 0, row: 2), pad: a2))
        #expect(!view.entries.values.contains { $0.pad.id == idle.id || $0.pad.id == cue.id })
        #expect(view.entries.count == 4)
        controller.closeNowPlaying()
        #expect(controller.nowPlaying == nil)
    }

    @Test("Plus de 8 sons en cours dans une colonne : les 8 premiers, le reste compté")
    func overflowIsCounted() {
        var grid = PadGrid.empty(name: "G")
        var other = PadGrid.empty(name: "H")
        var playback: [Pad.ID: PlaybackEvent] = [:]
        for row in 0..<8 {
            let mine = Pad(title: "M\(row)", tint: .vert, audio: AudioClip(fileName: "m\(row).wav"))
            let theirs = Pad(title: "T\(row)", tint: .rouge, audio: AudioClip(fileName: "t\(row).wav"))
            grid.columns[2].slots[row] = mine
            other.columns[2].slots[row] = theirs
            for pad in [mine, theirs] { playback[pad.id] = PlaybackEvent(pad: pad.id, state: .playing(startedAt: 0), duration: 1) }
        }
        let view = NowPlayingView.make(grids: [grid, other], current: 1, playback: playback)
        #expect(view.grid.columns[2].slots.map { $0?.title } == (0..<8).map { "T\($0)" })
        #expect(view.overflow == [2: 8])
    }

    @Test("Un appui sur une case agit sur le vrai pad, même d'une autre grille ; une case vide ne fait rien")
    func pressGoesToTheRealPad() async {
        let (controller, audio, observer) = makeController()
        defer { observer.cancel() }
        await send(audio, controller, b2, Self.playing)
        controller.openNowPlaying()
        controller.pressInNowPlaying(at: GridPosition(column: 3, row: 0))
        controller.pressInNowPlaying(at: GridPosition(column: 4, row: 0))
        #expect(await waitUntil { await audio.commands.contains(.trigger(self.b2.id)) })
        #expect(await audio.commands.filter { if case .trigger = $0 { true } else { false } }.count == 1)
    }

    @Test("Rien ne bouge sous le doigt : un son arrêté garde sa place jusqu'à la fermeture")
    func frozenUntilClosed() async {
        let (controller, audio, observer) = makeController()
        defer { observer.cancel() }
        await send(audio, controller, a2, Self.playing)
        await send(audio, controller, a1, Self.playing)
        controller.openNowPlaying()
        await send(audio, controller, a2, .idle)
        #expect(controller.nowPlaying?.grid.columns[0].slots.prefix(2).map { $0?.id } == [a2.id, a1.id])
        // Il se relance depuis sa place.
        controller.pressInNowPlaying(at: GridPosition(column: 0, row: 0))
        #expect(await waitUntil { await audio.commands.contains(.trigger(self.a2.id)) })
        controller.closeNowPlaying()
        controller.openNowPlaying()  // recalculée au prochain Shift
        #expect(controller.nowPlaying?.grid.columns[0].slots.first??.id == a1.id)
    }

    @Test("Bouton rouge pendant la vue : arrête les sons de la colonne de la vue, toutes grilles confondues")
    func stopColumnAcrossGrids() async {
        let (controller, audio, observer) = makeController()
        defer { observer.cancel() }
        for pad in [a1, b1, b2] { await send(audio, controller, pad, Self.playing) }
        await send(audio, controller, a2, .paused(elapsed: 1))
        controller.openNowPlaying()
        controller.stopNowPlayingColumn(0)
        #expect(await waitUntil {
            Set(await audio.commands.compactMap { if case .stop(let id) = $0 { id } else { nil } }) == [self.a1.id, self.a2.id, self.b1.id]
        })
        #expect(!(await audio.commands.contains(.stop(self.b2.id))))
    }

    @Test("LED et boutons stop suivent la vue, puis la vraie grille revient")
    func ledsFollowTheView() async {
        let (controller, audio, observer) = makeController()
        defer { observer.cancel() }
        await send(audio, controller, b2, Self.playing)
        await send(audio, controller, a1, .paused(elapsed: 1))
        controller.openNowPlaying()
        let leds = controller.ledStates
        #expect(leds[GridPosition(column: 3, row: 0)] == .pulsing(b2.tint))
        #expect(leds[GridPosition(column: 0, row: 0)] == .lit(a1.tint, .quarter))
        #expect(leds[GridPosition(column: 1, row: 0)] == .off)  // le pad au repos n'est pas dans la vue
        #expect(leds[GridPosition(column: 6, row: 0)] == .off)  // ni la cue
        #expect(controller.stopButtonColumns == [0, 3])
        #expect(controller.blinkingStopColumns == [3])
        controller.closeNowPlaying()
        #expect(controller.ledStates[GridPosition(column: 1, row: 0)] == .lit(idle.tint, idle.ledIntensity))
        #expect(controller.stopButtonColumns.contains(1))
    }

    @Test("Marche verrouillé : c'est du jeu ; le spectacle n'est pas modifié")
    func worksLockedWithoutEditing() async {
        let (controller, audio, observer) = makeController(locked: true)
        defer { observer.cancel() }
        let before = controller.show
        await send(audio, controller, a1, Self.playing)
        controller.openNowPlaying()
        controller.pressInNowPlaying(at: GridPosition(column: 0, row: 0))
        #expect(await waitUntil { await audio.commands.contains(.trigger(self.a1.id)) })
        controller.closeNowPlaying()
        #expect(controller.show == before)
    }

    // MARK: Session MIDI (APC)

    private func plugAPC(_ controller: ShowController) async -> (FakeMIDITransport, ControllerSession, Task<Void, Never>) {
        let transport = FakeMIDITransport()
        let session = ControllerSession(
            controller: controller, transport: transport, defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!)
        let runner = Task { await session.run() }
        await transport.setPorts(sources: [ControllerSessionTests.apcSource], destinations: [ControllerSessionTests.apcDestination])
        _ = await waitUntil { await controller.connectedController == .apcMiniMK2 }
        return (transport, session, runner)
    }

    private func press(_ transport: FakeMIDITransport, note: UInt8, velocity: UInt8 = 127) async {
        await transport.receive([.noteOn(channel: 0, note: note, velocity: velocity)], from: ControllerSessionTests.apcSource.id)
    }

    @Test("APC : Shift tenu 0,3 s ouvre la vue ; un pad agit sur le vrai son ; relâcher Shift la referme")
    func shiftHoldOpensTheView() async {
        let (controller, audio, observer) = makeController()
        defer { observer.cancel() }
        let (transport, _, runner) = await plugAPC(controller)
        defer { runner.cancel() }
        await send(audio, controller, b2, Self.playing)

        await press(transport, note: 122)
        try? await Task.sleep(for: .milliseconds(100))
        #expect(controller.nowPlaying == nil)  // pas encore
        #expect(await waitUntil { await controller.nowPlaying != nil })

        // Case du haut de la colonne 4 (note 59 : rangée du haut, colonne 3) = B2, de la grille 2.
        await press(transport, note: 59)
        #expect(await waitUntil { await audio.commands.contains(.trigger(self.b2.id)) })

        await press(transport, note: 122, velocity: 0)
        #expect(await waitUntil { await controller.nowPlaying == nil })
    }

    @Test("APC : Shift + bouton de scène change de grille sans ouvrir la vue")
    func shiftWithSceneButtonDoesNotOpen() async {
        let (controller, _, observer) = makeController()
        defer { observer.cancel() }
        let (transport, _, runner) = await plugAPC(controller)
        defer { runner.cancel() }
        await press(transport, note: 122)
        await press(transport, note: 112)
        try? await Task.sleep(for: .milliseconds(450))
        #expect(controller.nowPlaying == nil)
        await press(transport, note: 122, velocity: 0)
    }

    @Test("APC : pendant la vue, le bouton rouge arrête les sons de la colonne de la vue")
    func stopButtonInTheView() async {
        let (controller, audio, observer) = makeController()
        defer { observer.cancel() }
        let (transport, _, runner) = await plugAPC(controller)
        defer { runner.cancel() }
        await send(audio, controller, b1, Self.playing)
        await press(transport, note: 122)
        _ = await waitUntil { await controller.nowPlaying != nil }
        await press(transport, note: 100)
        #expect(await waitUntil { await audio.commands.contains(.stop(self.b1.id)) })
    }

    // MARK: Lumières

    /// Grille 1 : une cue (col 6, rang 0) et une autre (col 6, rang 1) ; grille 2 : une cue (col 7, rang 2) et un son (col 0).
    private func lightRig(dmx: Bool) -> (ShowController, RecordingAudioEngine, Task<Void, Never>, Pad, Pad, Pad) {
        let warm = Pad(title: "Plein feu", tint: .ambre, light: LightCue(output: MIDIMessageSpec(kind: .note, channel: 0, number: 0)))
        let night = Pad(title: "Nuit", tint: .azur, light: LightCue(output: MIDIMessageSpec(kind: .note, channel: 0, number: 1)))
        let fire = Pad(title: "Coin du feu", tint: .orange, light: LightCue(output: MIDIMessageSpec(kind: .note, channel: 0, number: 2)))
        var first = PadGrid.empty(name: "G1")
        first.columns[6].slots[0] = warm
        first.columns[6].slots[1] = night
        var second = PadGrid.empty(name: "G2")
        second.columns[0].slots[0] = b1
        second.columns[7].slots[2] = fire
        var show = Show(name: "S", grids: [first, second])
        if dmx { show.lighting = LightingSettings(mode: .dmx, rig: DMXRig(address: 1)) }
        let audio = RecordingAudioEngine()
        let controller = ShowController(
            show: show, audio: audio, audioDirectory: URL(filePath: "/tmp/lalabob-audio"),
            defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!)
        return (controller, audio, Task { await controller.observePlayback() }, warm, night, fire)
    }

    @Test("Mode DMX : la lumière que joue la console entre dans la vue, d'une autre grille aussi ; les autres non")
    func dmxLightIsShown() async {
        let (controller, audio, observer, warm, night, fire) = lightRig(dmx: true)
        defer { observer.cancel() }
        var requests: [ShowController.DMXRequest] = []
        controller.dmxHandler = { requests.append($0) }
        controller.setDMXActivePad(fire.id)
        await send(audio, controller, b1, Self.playing)

        controller.openNowPlaying()
        let view = try! #require(controller.nowPlaying)
        #expect(view.grid.columns[7].slots[0]?.id == fire.id)
        #expect(!view.entries.values.contains { $0.pad.id == warm.id || $0.pad.id == night.id })
        #expect(controller.nowPlayingLightStates[GridPosition(column: 7, row: 0)] == .on)
        #expect(controller.ledStates[GridPosition(column: 7, row: 0)] == .pulsing(fire.tint))
        #expect(controller.stopButtonColumns == [0, 7])  // en DMX, le bouton de la colonne de la lumière fait le Noir

        // Appui sur la lumière : comme un appui sur sa vraie case.
        controller.pressInNowPlaying(at: GridPosition(column: 7, row: 0))
        #expect(requests == [.press(fire, force: false)])
        // Bouton rouge de sa colonne : le Noir ; aucun son touché.
        controller.stopNowPlayingColumn(7)
        #expect(requests.last == .blackout)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(!(await audio.commands.contains { if case .stop = $0 { true } else { false } }))

        // Éteinte pendant la vue : elle garde sa place, éteinte.
        controller.setDMXActivePad(nil)
        #expect(controller.nowPlayingLightStates[GridPosition(column: 7, row: 0)] == .off)
        #expect(controller.nowPlaying?.grid.columns[7].slots[0]?.id == fire.id)
    }

    @Test("LightKey : les cues que LightKey dit allumées entrent dans la vue ; l'appui part sur le canal de leur grille")
    func lightKeyLightsAreShown() {
        let (controller, _, observer, warm, night, fire) = lightRig(dmx: false)
        defer { observer.cancel() }
        var notes: [(GridPosition, Int)] = []
        controller.lightNoteHandler = { notes.append(($0, $1)) }
        let ch1 = controller.show.lightChannel(grid: 0, column: 6)!
        let ch2 = controller.show.lightChannel(grid: 1, column: 7)!
        controller.setLightStates([
            ch1: [GridPosition(column: 6, row: 0): .on, GridPosition(column: 6, row: 1): .off],
            ch2: [GridPosition(column: 7, row: 2): .on],
        ])

        controller.openNowPlaying()
        let view = try! #require(controller.nowPlaying)
        #expect(view.grid.columns[6].slots[0]?.id == warm.id)
        #expect(view.grid.columns[7].slots[0]?.id == fire.id)
        #expect(!view.entries.values.contains { $0.pad.id == night.id })
        #expect(controller.stopButtonColumns.isEmpty)  // avec LightKey, rien à arrêter pour une lumière

        controller.pressInNowPlaying(at: GridPosition(column: 7, row: 0))
        #expect(notes.count == 1)
        #expect(notes.first?.0 == GridPosition(column: 7, row: 2))  // la note de sa vraie case
        #expect(notes.first?.1 == ch2)
    }
}
