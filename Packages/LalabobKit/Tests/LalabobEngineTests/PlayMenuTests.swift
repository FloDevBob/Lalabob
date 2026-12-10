import Foundation
import LalabobAudio
import LalabobModel
import Testing

@testable import LalabobEngine

/// Menu « Jouer » : Lecture / Pause / Reprendre et Arrêter le pad, d'après le pad sélectionné. Marche aussi verrouillé
/// (jouer n'est pas modifier).
@MainActor
@Suite("Menu Jouer", .serialized)
struct PlayMenuTests {
    static let a = GridPosition(column: 0, row: 0)
    static let b = GridPosition(column: 1, row: 0)
    static let light = GridPosition(column: 6, row: 0)

    private func makeController(locked: Bool = false, audio: RecordingAudioEngine = RecordingAudioEngine()) -> (ShowController, Pad) {
        var grid = PadGrid.empty(name: "G1")
        let pad = Pad(title: "Rire", tint: .vert, audio: AudioClip(fileName: "rire.wav"))
        grid[Self.a] = pad
        let controller = ShowController(
            show: Show(name: "S", grids: [grid]), audio: audio, audioDirectory: URL(filePath: "/tmp/lalabob-audio"),
            defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!, isLocked: locked)
        return (controller, pad)
    }

    @Test func nothingSelectedMeansNothingToPlay() {
        let (controller, _) = makeController()
        controller.selection = nil
        #expect(controller.selectionPlayback == .nothing)
        #expect(!controller.canStopSelection)
    }

    @Test func anEmptyCaseSelectedMeansNothingToPlay() {
        let (controller, _) = makeController()
        controller.selection = Self.b
        #expect(controller.selectionPlayback == .nothing)
    }

    @Test func aStoppedSoundOffersPlay() {
        let (controller, _) = makeController()
        controller.selection = Self.a
        #expect(controller.selectionPlayback == .play)
        #expect(!controller.canStopSelection, "rien ne joue : rien à arrêter")
    }

    @Test func aPlayingSoundOffersPauseAndStop() async {
        let audio = RecordingAudioEngine()
        let (controller, pad) = makeController(audio: audio)
        let observer = Task { await controller.observePlayback() }
        defer { observer.cancel() }
        controller.selection = Self.a
        await audio.send(PlaybackEvent(pad: pad.id, state: .playing(startedAt: 0), duration: 1))
        #expect(await waitUntil { await MainActor.run { controller.playback[pad.id] != nil } })
        #expect(controller.selectionPlayback == .pause)
        #expect(controller.canStopSelection)
    }

    @Test func aPausedSoundOffersResumeAndCanStillBeStopped() async {
        let audio = RecordingAudioEngine()
        let (controller, pad) = makeController(audio: audio)
        let observer = Task { await controller.observePlayback() }
        defer { observer.cancel() }
        controller.selection = Self.a
        await audio.send(PlaybackEvent(pad: pad.id, state: .paused(elapsed: 0.5), duration: 1))
        #expect(await waitUntil { await MainActor.run { controller.playback[pad.id] != nil } })
        #expect(controller.selectionPlayback == .resume)
        #expect(controller.canStopSelection)
    }

    @Test func stopSelectionStopsOnlyTheSelectedPadEvenWhenLocked() async {
        let audio = RecordingAudioEngine()
        let (controller, pad) = makeController(locked: true, audio: audio)
        let observer = Task { await controller.observePlayback() }
        defer { observer.cancel() }
        controller.selection = Self.a
        await audio.send(PlaybackEvent(pad: pad.id, state: .playing(startedAt: 0), duration: 1))
        #expect(await waitUntil { await MainActor.run { controller.playback[pad.id] != nil } })
        controller.stopSelection()
        #expect(await waitUntil { await audio.commands.contains(.stop(pad.id)) })
        #expect(!(await audio.commands.contains(.stopAll)), "un seul pad : jamais « Tout arrêter »")
    }

    @Test func stopSelectionDoesNothingWhenNothingPlays() async {
        let audio = RecordingAudioEngine()
        let (controller, pad) = makeController(audio: audio)
        controller.selection = Self.a
        controller.stopSelection()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(!(await audio.commands.contains(.stop(pad.id))))
    }

    @Test func stopSelectionWithNothingSelectedDoesNothing() async {
        let audio = RecordingAudioEngine()
        let (controller, pad) = makeController(audio: audio)
        controller.selection = nil
        controller.stopSelection()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(!(await audio.commands.contains(.stop(pad.id))))
        #expect(!(await audio.commands.contains(.stopAll)))
    }
}
