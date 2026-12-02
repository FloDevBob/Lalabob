import Foundation
import LalabobDMX
import LalabobModel
import Testing

@testable import LalabobEngine

/// Carte « Éclairage » du panneau de repos : elle suit le mode lumière du spectacle et n'affirme que ce que Lalabob sait
/// (ADR 0006 : jamais « LightKey écoute », seulement « LightKey ouvert »).
@Suite("Panneau de repos : carte Éclairage")
struct LightingSummaryTests {
    private static let box = DMXPortInfo(path: "/dev/cu.usbserial-AU0483EN")

    private static func dmx(
        status: DMXStatus = .connected(box), bench: Bool = false, lit: LightingSummary.Lit = .black,
        lights: Int = 6, lightKey: LightKeyState = .closed
    ) -> LightingSummary {
        .projectors(status: status, benchOpen: bench, lit: lit, lights: lights, lightKey: lightKey)
    }

    // MARK: Mode Projecteurs

    @Test("Projecteurs : boîtier branché, Noir, nombre de lumières")
    func projectorsReady() {
        let summary = Self.dmx()
        #expect(summary.headline == "Projecteurs Lalabob")
        #expect(summary.lines.map(\.text) == ["Boîtier USB-DMX branché", "Noir", "6 lumières"])
        #expect(summary.lines.map(\.tone) == [.ok, .neutral, .neutral])
    }

    @Test("Projecteurs : l'état du boîtier suit la sortie DMX")
    func boxStates() {
        #expect(Self.dmx(status: .noDevice).lines[0] == .init(text: "Boîtier USB-DMX absent", tone: .warning))
        #expect(Self.dmx(status: .failed(Self.box, "Port occupé")).lines[0] == .init(text: "Boîtier en erreur", tone: .warning))
        #expect(Self.dmx(status: .stopped).lines[0] == .init(text: "Signal arrêté", tone: .neutral))
        // Le banc d'essai a pris le boîtier : c'est ça qu'il faut savoir, quel que soit l'état de la sortie.
        #expect(Self.dmx(status: .stopped, bench: true).lines[0] == .init(text: "Banc d'essai DMX ouvert", tone: .warning))
    }

    @Test("Projecteurs : ce qui éclaire (titre du pad, lumière sans pad, Noir)")
    func whatIsLit() {
        #expect(Self.dmx(lit: .pad("Plein feu")).lines[1] == .init(text: "Allumé : Plein feu", tone: .active))
        #expect(Self.dmx(lit: .unnamed).lines[1] == .init(text: "Lumière allumée", tone: .active))
        #expect(Self.dmx(lit: .black).lines[1] == .init(text: "Noir", tone: .neutral))
    }

    @Test("Projecteurs : LightKey ouvert passe avant le nombre de lumières")
    func lightKeyOpenWarns() {
        let summary = Self.dmx(lightKey: .running)
        #expect(summary.lines.count == 3)
        #expect(summary.lines[2] == .init(text: "Fermez LightKey : les deux enverraient à la barre", tone: .warning))
    }

    @Test("Nombre de lumières : aucune, une, plusieurs")
    func lightCounts() {
        #expect(Self.dmx(lights: 0).lines[2].text == "Aucune lumière")
        #expect(Self.dmx(lights: 1).lines[2].text == "1 lumière")
    }

    // MARK: Mode LightKey

    @Test("LightKey : ouvert, fermé, non installé ; jamais « prêt » ni « écoute »")
    func lightKeyStates() {
        let open = LightingSummary.lightKey(state: .running, lights: 6, paired: 4)
        #expect(open.headline == "LightKey")
        #expect(open.lines[0] == .init(text: "LightKey ouvert", tone: .ok))
        #expect(LightingSummary.lightKey(state: .closed, lights: 6, paired: 4).lines[0] == .init(text: "LightKey fermé", tone: .warning))
        #expect(
            LightingSummary.lightKey(state: .notInstalled, lights: 6, paired: 4).lines[0]
                == .init(text: "LightKey non installé", tone: .warning))
        #expect(!open.lines.contains { $0.text.contains("prête") || $0.text.contains("écoute") })
    }

    @Test("LightKey : lumières reliées sur le total")
    func pairedCounts() {
        #expect(LightingSummary.lightKey(state: .running, lights: 6, paired: 4).lines[1].text == "4 lumières reliées sur 6")
        #expect(LightingSummary.lightKey(state: .running, lights: 6, paired: 1).lines[1].text == "1 lumière reliée sur 6")
        #expect(LightingSummary.lightKey(state: .running, lights: 3, paired: 3).lines[1].text == "3 lumières, toutes reliées")
        #expect(LightingSummary.lightKey(state: .running, lights: 1, paired: 1).lines[1].text == "1 lumière, reliée")
        #expect(LightingSummary.lightKey(state: .running, lights: 0, paired: 0).lines[1].text == "Aucune lumière")
    }

    // MARK: D'après le spectacle

    @Test("Compte de la grille : lumières et lumières reliées")
    func countsFromGrid() {
        var grid = PadGrid.empty(name: "G1")
        grid.columns[6].slots[0] = Pad.lightCue(title: "Plein feu", paired: true)
        grid.columns[6].slots[1] = Pad.lightCue(title: "Salle", paired: false)
        let counts = LightingSummary.counts(in: grid)
        #expect(counts.lights == 2)
        #expect(counts.paired == 1)
    }

    @Test("Le pad qui éclaire est retrouvé dans n'importe quelle grille")
    func litPadTitle() {
        var show = Show(name: "S", grids: [.empty(name: "G1"), .empty(name: "G2")])
        let pad = Pad.lightCue(title: "Douche bleue", paired: false)
        show.grids[1].columns[7].slots[3] = pad
        #expect(LightingSummary.Lit(activePad: pad.id, hasLook: true, in: show) == .pad("Douche bleue"))
        #expect(LightingSummary.Lit(activePad: UUID(), hasLook: true, in: show) == .unnamed)
        #expect(LightingSummary.Lit(activePad: nil, hasLook: true, in: show) == .unnamed)
        #expect(LightingSummary.Lit(activePad: nil, hasLook: false, in: show) == .black)
    }
}

extension Pad {
    fileprivate static func lightCue(title: String, paired: Bool) -> Pad {
        Pad(title: title, tint: .ambre, light: LightCue(isPaired: paired))
    }
}

@MainActor
@Suite("Suivi de LightKey")
struct LightKeyWatcherTests {
    @Test("L'état est lu à la création, puis relu à chaque signal de macOS")
    func refreshFollowsTheProbe() {
        var current = LightKeyState.closed
        let watcher = LightKeyWatcher(read: { current })
        #expect(watcher.state == .closed)
        current = .running
        watcher.refresh()
        #expect(watcher.state == .running)
    }
}
