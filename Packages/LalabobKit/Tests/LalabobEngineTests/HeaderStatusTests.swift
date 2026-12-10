import Foundation
import LalabobDMX
import Testing

@testable import LalabobEngine

/// Capsule d'état de l'en-tête : un point de couleur par élément du matériel (sortie, contrôleur, lumière, Apple Music).
/// Vert = prêt, ambre = à regarder, rouge = problème, gris = inactif. N'affirme que ce que Lalabob sait.
@Suite("En-tête : capsule d'état")
struct HeaderStatusTests {
    private typealias Tone = HeaderStatus.Tone

    private let port = DMXPortInfo(path: "/dev/cu.usbserial-AU0483EN")

    private func status(
        output: HeaderStatus.Output = .systemDefault,
        controller: String? = "APC mini mk2",
        lighting: HeaderStatus.Lighting = .lightKey(.running, lights: 0),
        music: HeaderStatus.Music = .init(running: true, access: .running, playing: false, needsMusic: false)
    ) -> HeaderStatus {
        HeaderStatus(output: output, controllerName: controller, lighting: lighting, music: music)
    }

    private func tone(_ kind: HeaderStatus.Kind, _ status: HeaderStatus) -> Tone? { status.indicator(kind)?.tone }

    @Test("Quatre indicateurs, toujours dans le même ordre")
    func order() {
        #expect(status().indicators.map(\.kind) == [.output, .controller, .lighting, .music])
    }

    @Test("Sortie : par défaut ou choisie = prêt ; débranchée = problème (le son passe par la sortie par défaut)")
    func output() {
        #expect(tone(.output, status(output: .systemDefault)) == .ready)
        #expect(status(output: .device("MOTU M2")).indicator(.output)?.detail == "MOTU M2")
        #expect(tone(.output, status(output: .device("MOTU M2"))) == .ready)
        let unplugged = status(output: .disconnected)
        #expect(unplugged.indicator(.output)?.tone == .problem)
        #expect(unplugged.indicator(.output)?.detail == "Sortie débranchée · son sur la sortie par défaut")
    }

    @Test("Contrôleur : branché = prêt ; absent = à regarder")
    func controller() {
        #expect(status(controller: "Launchpad Mini MK3").indicator(.controller)?.detail == "Launchpad Mini MK3 · connecté")
        #expect(tone(.controller, status(controller: "APC mini mk2")) == .ready)
        let none = status(controller: nil)
        #expect(none.indicator(.controller)?.tone == .attention)
        #expect(none.indicator(.controller)?.detail == "Aucun contrôleur")
    }

    @Test("Projecteurs : branché = prêt, absent = à regarder, erreur = problème, banc d'essai ouvert = à regarder")
    func projectors() {
        #expect(tone(.lighting, status(lighting: .projectors(.connected(port), benchOpen: false, lightKeyRunning: false))) == .ready)
        #expect(tone(.lighting, status(lighting: .projectors(.noDevice, benchOpen: false, lightKeyRunning: false))) == .attention)
        #expect(tone(.lighting, status(lighting: .projectors(.failed(port, "occupé"), benchOpen: false, lightKeyRunning: false))) == .problem)
        #expect(tone(.lighting, status(lighting: .projectors(.stopped, benchOpen: false, lightKeyRunning: false))) == .inactive)
        let bench = status(lighting: .projectors(.connected(port), benchOpen: true, lightKeyRunning: false))
        #expect(bench.indicator(.lighting)?.tone == .attention)
        #expect(bench.indicator(.lighting)?.detail == "Banc d'essai DMX ouvert")
    }

    @Test("Projecteurs avec LightKey ouvert : à regarder (les deux enverraient à la barre)")
    func projectorsWithLightKey() {
        let both = status(lighting: .projectors(.connected(port), benchOpen: false, lightKeyRunning: true))
        #expect(both.indicator(.lighting)?.tone == .attention)
        #expect(both.indicator(.lighting)?.detail == "Fermez LightKey : les deux enverraient à la barre")
    }

    @Test("LightKey : ouvert = prêt ; fermé = à regarder seulement s'il y a des lumières dans le spectacle")
    func lightKey() {
        #expect(tone(.lighting, status(lighting: .lightKey(.running, lights: 3))) == .ready)
        #expect(tone(.lighting, status(lighting: .lightKey(.closed, lights: 3))) == .attention)
        #expect(tone(.lighting, status(lighting: .lightKey(.closed, lights: 0))) == .inactive)
        #expect(tone(.lighting, status(lighting: .lightKey(.notInstalled, lights: 0))) == .inactive)
        #expect(status(lighting: .lightKey(.closed, lights: 2)).indicator(.lighting)?.detail == "LightKey fermé")
    }

    @Test("Apple Music : ouvert ou en lecture = prêt ; fermé = inactif, sauf sur une grille Apple Music ; refus = à regarder")
    func music() {
        #expect(tone(.music, status(music: .init(running: true, access: .running, playing: true, needsMusic: false))) == .ready)
        #expect(tone(.music, status(music: .init(running: false, access: .running, playing: false, needsMusic: false))) == .inactive)
        #expect(tone(.music, status(music: .init(running: false, access: .running, playing: false, needsMusic: true))) == .attention)
        #expect(tone(.music, status(music: .init(running: true, access: .notAuthorized, playing: false, needsMusic: false))) == .attention)
    }

    @Test("Le pire état gagne ; VoiceOver dit « tout est prêt » ou liste ce qu'il faut regarder")
    func summary() {
        let fine = status()
        #expect(fine.worstTone == .ready)
        #expect(fine.accessibilityLabel == "État du matériel : tout est prêt")

        let bad = status(output: .disconnected, controller: nil)
        #expect(bad.worstTone == .problem)
        #expect(bad.accessibilityLabel == "État du matériel : Sortie débranchée · son sur la sortie par défaut, Aucun contrôleur")
    }

    @Test("Un élément inactif ne gâche pas « tout est prêt »")
    func inactiveIsFine() {
        let quiet = status(lighting: .lightKey(.closed, lights: 0), music: .init(running: false, access: .running, playing: false, needsMusic: false))
        #expect(quiet.worstTone == .ready)
        #expect(quiet.accessibilityLabel == "État du matériel : tout est prêt")
    }

    @Test("Chaque état a sa forme, pas seulement sa couleur : vert et ambre se confondent pour un daltonien")
    func everyToneHasItsOwnShape() {
        let tones: [Tone] = [.ready, .attention, .problem, .inactive]
        let markers = tones.map(\.marker)
        #expect(Set(markers).count == tones.count, "deux états partagent la même forme")
        #expect(Tone.ready.marker == .dot)
        #expect(Tone.attention.marker == .triangle)
        #expect(Tone.problem.marker == .cross)
        #expect(Tone.inactive.marker == .ring)
    }

    @Test("Tout état de la capsule a un nom en toutes lettres pour VoiceOver et l'infobulle")
    func everyToneHasAWord() {
        #expect(Tone.ready.word == "prêt")
        #expect(Tone.attention.word == "à regarder")
        #expect(Tone.problem.word == "problème")
        #expect(Tone.inactive.word == "inactif")
        let s = status(controller: nil)
        #expect(s.indicator(.controller)?.statedHelp == "Contrôleur : Aucun contrôleur (à regarder)")
    }
}
