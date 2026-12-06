import Foundation
import LalabobAudio
import LalabobModel
import Testing

@testable import LalabobEngine

/// Filtre en cours de geste (audit de performance du 06/12/2026) : tourner le potard, ou son retour au neutre, réécrivait le
/// spectacle à chaque pas, donc redessinait toute la fenêtre (64 pads, en-tête, barre du bas). Comme pour le volume
/// (`LiveLevelTests`), le son et le potard suivent tout de suite ; le spectacle n'est écrit qu'au repos.
@MainActor
@Suite("Filtre pendant un geste de potard")
struct LiveFilterTests {
    private func makeController(settle: Duration? = .milliseconds(40), show: Show? = nil) -> (ShowController, RecordingAudioEngine) {
        let audio = RecordingAudioEngine()
        let controller = ShowController(
            show: show ?? Show(name: "S", grids: [PadGrid.empty(name: "G1"), PadGrid.empty(name: "G2")]), audio: audio,
            audioDirectory: URL(filePath: "/tmp/lalabob-audio"),
            defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!)
        controller.levelSettleDelay = settle
        return (controller, audio)
    }

    @Test("Pendant le geste, le son et le potard suivent ; le spectacle est écrit une seule fois, au repos")
    func writtenWhenTheKnobRests() async {
        let (controller, audio) = makeController()
        var changes = 0
        controller.onShowChange = { _ in changes += 1 }
        for step in 1...10 { controller.setColumnFilter(2, value: -Double(step) * 0.06) }
        #expect(controller.columnFilter(2) == -0.6)
        #expect(controller.liveFilters[2].value == -0.6)
        #expect(controller.currentGrid.columns[2].filter == 0)  // pas encore écrit
        #expect(changes == 0)  // la grille n'a pas été redessinée dix fois
        #expect(await waitUntil { await audio.commands.contains(.filter(2, -0.6)) })

        #expect(await waitUntil { await controller.currentGrid.columns[2].filter == -0.6 })
        #expect(controller.liveFilters[2].value == nil)
        #expect(changes == 1)
    }

    @Test("Retour au neutre : le son glisse, le spectacle n'est écrit qu'à l'arrivée")
    func glideWritesOnlyAtTheEnd() async {
        let (controller, audio) = makeController()
        controller.filterResetDuration = 0.3
        controller.setColumnFilter(0, value: 0.8)
        #expect(await waitUntil { await controller.currentGrid.columns[0].filter == 0.8 })
        var seen: [Double] = []
        controller.onShowChange = { seen.append($0.grids[0].columns[0].filter) }
        controller.resetColumnFilter(0)
        #expect(await waitUntil { await controller.currentGrid.columns[0].filter == 0 })
        #expect(seen == [0], "une seule écriture, au neutre")
        #expect(controller.liveFilters[0].value == nil)
        let steps = await audio.commands.filter { if case .filter(0, let value) = $0 { value > 0 && value < 0.8 } else { false } }
        #expect(steps.count > 4, "le son suit le glissé")
    }

    @Test("Le potard affiche la valeur du glissé pendant le retour")
    func knobFollowsTheGlide() async {
        let (controller, _) = makeController()
        controller.filterResetDuration = 0.4
        controller.setColumnFilter(1, value: -0.9)
        controller.resetColumnFilter(1)
        #expect(
            await waitUntil {
                await MainActor.run { controller.columnFilter(1) > -0.85 && controller.columnFilter(1) < 0 }
            })
    }

    @Test("Un réglage à la valeur du glissé en cours (clic sans mouvement) ne l'interrompt pas")
    func sameLiveValueDoesNotStopTheGlide() async {
        let (controller, _) = makeController()
        controller.filterResetDuration = 0.3
        controller.setColumnFilter(2, value: 0.8)
        controller.resetColumnFilter(2)
        _ = await waitUntil { await controller.columnFilter(2) < 0.7 }
        controller.setColumnFilter(2, value: controller.columnFilter(2))
        #expect(await waitUntil { await controller.currentGrid.columns[2].filter == 0 })
    }

    @Test("Changer de grille écrit le geste en cours ; le glissé de la grille quittée finit au neutre sans toucher l'autre")
    func gridChangeCommitsAndGlideStaysOnItsGrid() async {
        var show = Show(name: "S", grids: [PadGrid.empty(name: "G1"), PadGrid.empty(name: "G2")])
        show.grids[1].columns[1].filter = 0.6
        let (controller, _) = makeController(settle: .seconds(60), show: show)
        controller.setColumnFilter(3, value: 0.5)
        controller.filterResetDuration = 0.3
        controller.setColumnFilter(1, value: -0.7)
        controller.resetColumnFilter(1)
        controller.selectGrid(at: 1)
        #expect(controller.show.grids[0].columns[3].filter == 0.5)
        #expect(controller.liveFilters[3].value == nil)
        #expect(controller.columnFilter(1) == 0.6)  // le potard montre la grille affichée
        #expect(await waitUntil { await controller.show.grids[0].columns[1].filter == 0 })
        #expect(controller.columnFilter(1) == 0.6)
        #expect(controller.liveFilters[1].value == nil)
    }

    @Test("Une modification du spectacle part du filtre à jour")
    func editCommitsFirst() {
        let (controller, _) = makeController(settle: .seconds(60))
        controller.setColumnFilter(0, value: -0.4)
        controller.renameColumn(at: 3, to: "Bruitages")
        #expect(controller.liveFilters[0].value == nil)
        #expect(controller.currentGrid.columns[0].filter == -0.4)
    }

    @Test("Relire le document oublie le geste en cours et arrête le retour au neutre")
    func replaceShowDropsTheGesture() async {
        let (controller, _) = makeController(settle: .seconds(60))
        controller.filterResetDuration = 0.2
        controller.setColumnFilter(1, value: 0.9)
        controller.resetColumnFilter(1)
        controller.replaceShow(Show(name: "Relu", grids: [PadGrid.empty(name: "G1")]))
        #expect(controller.liveFilters[1].value == nil)
        try? await Task.sleep(for: .milliseconds(350))
        #expect(controller.columnFilter(1) == 0)
        #expect(controller.liveFilters[1].value == nil)
    }

    @Test("Sans délai (tests, aperçus), le filtre est écrit à chaque mouvement, comme avant")
    func immediateWithoutDelay() {
        let (controller, _) = makeController(settle: nil)
        controller.setColumnFilter(1, value: 0.5)
        #expect(controller.currentGrid.columns[1].filter == 0.5)
        #expect(controller.liveFilters[1].value == nil)
    }
}
