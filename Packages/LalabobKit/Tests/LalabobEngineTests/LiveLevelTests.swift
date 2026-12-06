import Foundation
import LalabobAudio
import LalabobModel
import Testing

@testable import LalabobEngine

/// Volume en cours de geste (retour du premier spectacle) : pendant qu'un fader bouge, le son et la carte du fader suivent,
/// mais le spectacle (et donc toute la grille à l'écran) n'est réécrit qu'au repos du fader.
@MainActor
@Suite("Volume pendant un geste de fader")
struct LiveLevelTests {
    private func makeController(settle: Duration? = .milliseconds(40)) -> (ShowController, RecordingAudioEngine) {
        let audio = RecordingAudioEngine()
        let controller = ShowController(
            show: Show(name: "S", grids: [PadGrid.empty(name: "G1"), PadGrid.empty(name: "G2")]), audio: audio,
            audioDirectory: URL(filePath: "/tmp/lalabob-audio"),
            defaults: UserDefaults(suiteName: "lalabob-tests-\(UUID().uuidString)")!)
        controller.levelSettleDelay = settle
        return (controller, audio)
    }

    @Test("Pendant le geste, le son suit tout de suite ; le spectacle est écrit quand le fader s'arrête")
    func writtenWhenTheFaderRests() async {
        let (controller, audio) = makeController()
        var changes = 0
        controller.onShowChange = { _ in changes += 1 }
        for step in 1...9 { controller.setColumnLevel(1, level: 0.8 - Double(step) * 0.05) }
        controller.setColumnLevel(1, level: 0.3)
        #expect(controller.columnLevel(1) == 0.3)
        #expect(controller.currentGrid.columns[1].level == 0.8)  // pas encore écrit
        #expect(changes == 0)  // la grille n'a pas été redessinée dix fois
        #expect(await waitUntil { await audio.commands.contains(.level(1, 0.3)) })

        #expect(await waitUntil { await controller.currentGrid.columns[1].level == 0.3 })
        #expect(controller.liveLevels[1].value == nil)
        #expect(changes == 1)  // une seule écriture pour tout le geste
        #expect(controller.show.grids[1].columns[1].level == 0.3)  // volume commun à toutes les grilles
    }

    @Test("Changer de grille écrit d'abord le geste en cours")
    func gridChangeCommitsFirst() {
        let (controller, _) = makeController(settle: .seconds(60))
        controller.setColumnLevel(2, level: 0.4)
        controller.selectGrid(at: 1)
        #expect(controller.liveLevels[2].value == nil)
        #expect(controller.show.grids[0].columns[2].level == 0.4)
        #expect(controller.columnLevel(2) == 0.4)
    }

    @Test("Une modification du spectacle part du volume à jour, et ⌘Z ne ramène pas le volume en arrière")
    func editCommitsFirst() {
        let (controller, _) = makeController(settle: .seconds(60))
        let undo = UndoManager()
        controller.undoManager = undo
        controller.setColumnLevel(0, level: 0.25)
        controller.renameColumn(at: 3, to: "Bruitages")
        #expect(controller.liveLevels[0].value == nil)
        #expect(controller.currentGrid.columns[0].level == 0.25)
        undo.undo()
        #expect(controller.currentGrid.columns[3].name != "Bruitages")
        #expect(controller.currentGrid.columns[0].level == 0.25)
    }

    @Test("Un fader physique s'accroche à la valeur du geste en cours, pas à l'ancienne")
    func pickupUsesTheLiveLevel() {
        let (controller, _) = makeController(settle: .seconds(60))
        controller.setColumnLevel(1, level: 0.3)  // à l'écran
        #expect(controller.moveHardwareFader(column: 1, value: 0.31))
        #expect(!controller.moveHardwareFader(column: 2, value: 0.31))  // colonne 2 toujours à 0,8 : décroché
    }

    @Test("Sans délai (tests, aperçus), le volume est écrit à chaque mouvement, comme avant")
    func immediateWithoutDelay() {
        let (controller, _) = makeController(settle: nil)
        controller.setColumnLevel(1, level: 0.5)
        #expect(controller.currentGrid.columns[1].level == 0.5)
        #expect(controller.liveLevels[1].value == nil)
    }

    @Test("Relire le document oublie le geste en cours")
    func replaceShowDropsTheGesture() {
        let (controller, _) = makeController(settle: .seconds(60))
        controller.setColumnLevel(1, level: 0.1)
        controller.replaceShow(Show(name: "Relu", grids: [PadGrid.empty(name: "G1")]))
        #expect(controller.liveLevels[1].value == nil)
        #expect(controller.columnLevel(1) == 0.8)
    }
}
