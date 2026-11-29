import Foundation
import Testing

@testable import LalabobEngine

/// Ligne « Apple Music » de la carte « Contrôleur et audio » du panneau de repos : n'affirme que ce que Lalabob sait
/// (Music ouvert ou non, autorisation refusée, lecture en cours) et ne dérange que si la grille affichée en a besoin.
@Suite("Panneau de repos : ligne Apple Music")
struct AppleMusicSummaryTests {
    private typealias Line = LightingSummary.Line

    @Test("Music fermé : neutre, sauf sur une grille Apple Music où c'est un souci")
    func closed() {
        #expect(AppleMusicSummary.line(running: false, access: .running, playing: false, needsMusic: false, faderPercent: nil)
            == Line(text: "Apple Music fermé", tone: .neutral))
        #expect(AppleMusicSummary.line(running: false, access: .running, playing: false, needsMusic: true, faderPercent: nil)
            == Line(text: "Apple Music fermé", tone: .warning))
    }

    @Test("Music ouvert : vert ; en lecture : actif")
    func open() {
        #expect(AppleMusicSummary.line(running: true, access: .running, playing: false, needsMusic: false, faderPercent: nil)
            == Line(text: "Apple Music ouvert", tone: .ok))
        #expect(AppleMusicSummary.line(running: true, access: .running, playing: true, needsMusic: true, faderPercent: nil)
            == Line(text: "Apple Music en lecture", tone: .active))
    }

    @Test("Autorisation refusée ou erreur : à signaler quand Music est ouvert")
    func problems() {
        #expect(AppleMusicSummary.line(running: true, access: .notAuthorized, playing: false, needsMusic: false, faderPercent: nil)
            == Line(text: "Apple Music : à autoriser", tone: .warning))
        #expect(AppleMusicSummary.line(running: true, access: .failed("x"), playing: false, needsMusic: false, faderPercent: nil)
            == Line(text: "Apple Music : erreur", tone: .warning))
        // Fermé, un ancien refus ne compte plus.
        #expect(AppleMusicSummary.line(running: false, access: .notAuthorized, playing: false, needsMusic: false, faderPercent: nil).text
            == "Apple Music fermé")
    }

    @Test("Le volume du 9e fader s'ajoute quand il est connu")
    func faderVolume() {
        #expect(AppleMusicSummary.line(running: true, access: .running, playing: false, needsMusic: false, faderPercent: 62).text
            == "Apple Music ouvert · 62 %")
        #expect(AppleMusicSummary.line(running: true, access: .running, playing: true, needsMusic: false, faderPercent: 0).text
            == "Apple Music en lecture · 0 %")
        #expect(AppleMusicSummary.line(running: false, access: .running, playing: false, needsMusic: false, faderPercent: 62).text
            == "Apple Music fermé")
    }
}

@MainActor
@Suite("Suivi d'une app ouverte")
struct RunningAppWatcherTests {
    @Test("Lu à la création, relu à chaque signal")
    func refresh() {
        var running = false
        let watcher = RunningAppWatcher(bundleIdentifier: "com.apple.Music", read: { running })
        #expect(!watcher.isRunning)
        running = true
        watcher.refresh()
        #expect(watcher.isRunning)
    }
}
