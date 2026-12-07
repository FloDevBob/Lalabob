import LalabobMIDI
import LalabobModel
import Testing
@testable import ControllerDrivers

@Suite("Pilote Launchpad")
struct LaunchpadDriverTests {
    let driver = LaunchpadDriver(model: .launchpadX)

    @Test("Coins de la grille en mode Programmeur")
    func corners() {
        #expect(driver.note(for: GridPosition(column: 0, row: 7)) == 11)  // bas gauche
        #expect(driver.note(for: GridPosition(column: 7, row: 7)) == 18)  // bas droite
        #expect(driver.note(for: GridPosition(column: 0, row: 0)) == 81)  // haut gauche
        #expect(driver.note(for: GridPosition(column: 7, row: 0)) == 88)  // haut droite
    }

    @Test("Toutes les cases font l'aller-retour case → note → case")
    func roundTrip() {
        for position in GridPosition.all {
            #expect(driver.position(forNote: driver.note(for: position)) == position)
        }
    }

    @Test("Les boutons hors grille sont ignorés", arguments: [UInt8(0), 10, 19, 89, 91, 99])
    func outsideGrid(note: UInt8) {
        #expect(driver.position(forNote: note) == nil)
    }

    @Test("Passage en mode Programmeur à la connexion")
    func programmerMode() {
        #expect(driver.connectionMessages.first == .systemExclusive([0xF0, 0x00, 0x20, 0x29, 0x02, 0x0C, 0x0E, 0x01, 0xF7]))
    }

    @Test("LED en RVB 7 bits")
    func rgbLED() {
        let messages = driver.ledMessages([GridPosition(column: 0, row: 7): .lit(.rouge, .full)])
        // Rouge vif FF5C66 → 7F 2E 33
        #expect(messages == [.systemExclusive([0xF0, 0x00, 0x20, 0x29, 0x02, 0x0C, 0x03, 0x03, 11, 0x7F, 0x2E, 0x33, 0xF7])])
    }

    @Test("Les 64 LED tiennent en un seul message")
    func batching() {
        let all = Dictionary(uniqueKeysWithValues: GridPosition.all.map { ($0, LEDState.lit(.vert, .half)) })
        #expect(driver.ledMessages(all).count == 1)
    }

    @Test("Appui et relâchement")
    func input() {
        #expect(driver.interpret(.noteOn(channel: 0, note: 81, velocity: 90)) == .padPressed(GridPosition(column: 0, row: 0), velocity: 90))
        #expect(driver.interpret(.noteOff(channel: 0, note: 18, velocity: 0)) == .padReleased(GridPosition(column: 7, row: 7)))
    }
}

@Suite("Pilote APC mini mk2")
struct APCMiniMK2DriverTests {
    let driver = APCMiniMK2Driver()

    @Test("Coins de la grille")
    func corners() {
        #expect(driver.note(for: GridPosition(column: 0, row: 7)) == 0)
        #expect(driver.note(for: GridPosition(column: 7, row: 7)) == 7)
        #expect(driver.note(for: GridPosition(column: 0, row: 0)) == 56)
        #expect(driver.note(for: GridPosition(column: 7, row: 0)) == 63)
    }

    @Test("Toutes les cases font l'aller-retour case → note → case")
    func roundTrip() {
        for position in GridPosition.all {
            #expect(driver.position(forNote: driver.note(for: position)) == position)
        }
    }

    @Test("Les 8 faders de colonne sont lus ; le 9e ne bouge aucune colonne (il règle Apple Music)")
    func faders() {
        #expect(driver.interpret(.controlChange(channel: 0, controller: 48, value: 127)) == .columnFader(column: 0, value: 1))
        #expect(driver.interpret(.controlChange(channel: 0, controller: 55, value: 0)) == .columnFader(column: 7, value: 0))
        #expect(driver.interpret(.controlChange(channel: 0, controller: 56, value: 64)) == .auxiliaryFader(value: 64.0 / 127))
    }

    @Test("Luminosité portée par le canal, couleur par la vélocité")
    func led() {
        let messages = driver.ledMessages([GridPosition(column: 0, row: 7): .lit(.rouge, .full)])
        #expect(messages == [.noteOn(channel: 6, note: 0, velocity: Tint.rouge.spec.paletteVelocity)])
    }
}

@Suite("Faders renvoyés vers LightKey")
struct FaderEventTests {
    let apc = APCMiniMK2Driver()

    @Test("L'APC envoie le CC du fader de la colonne (48 + colonne), valeur sur 7 bits")
    func apcFaderEvents() {
        #expect(apc.faderEvent(column: 6, value: 1) == .controlChange(channel: 0, controller: 54, value: 127))
        #expect(apc.faderEvent(column: 7, value: 0) == .controlChange(channel: 0, controller: 55, value: 0))
        #expect(apc.faderEvent(column: 0, value: 0.5) == .controlChange(channel: 0, controller: 48, value: 64))
    }

    @Test("Les valeurs hors 0…1 ou invalides sont bornées")
    func clampedValues() {
        #expect(apc.faderEvent(column: 6, value: 3) == .controlChange(channel: 0, controller: 54, value: 127))
        #expect(apc.faderEvent(column: 6, value: -1) == .controlChange(channel: 0, controller: 54, value: 0))
        #expect(apc.faderEvent(column: 6, value: .nan) == .controlChange(channel: 0, controller: 54, value: 0))
    }

    @Test("Seules les 8 colonnes ont un fader ; le 9e (maître) n'est jamais produit")
    func columnRange() {
        #expect(apc.faderEvent(column: -1, value: 1) == nil)
        #expect(apc.faderEvent(column: 8, value: 1) == nil)
    }

    @Test("Ce que l'APC envoie, le pilote le relit à l'identique")
    func roundTrip() {
        for column in 0..<8 {
            guard let event = apc.faderEvent(column: column, value: 1) else { Issue.record("pas d'événement"); continue }
            #expect(apc.interpret(event) == .columnFader(column: column, value: 1))
        }
    }

    @Test("Un Launchpad n'a pas de fader")
    func launchpadHasNone() {
        #expect(LaunchpadDriver(model: .launchpadX).faderEvent(column: 6, value: 1) == nil)
    }
}

@Suite("Catalogue des contrôleurs")
struct ControllerModelTests {
    @Test("Chaque modèle fournit un pilote du bon modèle", arguments: ControllerModel.allCases)
    func drivers(model: ControllerModel) {
        #expect(model.driver.model == model)
    }
}

/// Retour de LightKey : Note On = cue allumée, Note Off = éteinte (relevé du 01/11/2026, APC mini mk2).
@Suite("Retour de LightKey")
struct LightFeedbackTests {
    private let apc = APCMiniMK2Driver()

    @Test("Note On = allumée, Note Off = éteinte, sur la case de la note")
    func onAndOff() throws {
        // Note 63 = rangée du bas + 7 → colonne 7, en haut ; note 23 = colonne 7, 3e rangée en partant du bas.
        let on = try #require(apc.lightFeedback(for: .noteOn(channel: 0, note: 63, velocity: 127)))
        #expect(on.position == GridPosition(column: 7, row: 0))
        #expect(on.state == .on)
        let off = try #require(apc.lightFeedback(for: .noteOff(channel: 0, note: 23, velocity: 0)))
        #expect(off.position == GridPosition(column: 7, row: 5))
        #expect(off.state == .off)
    }

    @Test("Un Note On de vélocité 0 est éteint ; le canal (1 à 16) accompagne la case")
    func zeroVelocityAndChannel() throws {
        let zero = try #require(apc.lightFeedback(for: .noteOn(channel: 0, note: 14, velocity: 0)))
        #expect(zero.state == .off)
        #expect(zero.channel == 1)
        let channel = try #require(apc.lightFeedback(for: .noteOn(channel: 15, note: 14, velocity: 127)))
        #expect(channel.state == .on)
        #expect(channel.channel == 16)
        #expect(channel.position == zero.position)
        let off = try #require(apc.lightFeedback(for: .noteOff(channel: 2, note: 14, velocity: 0)))
        #expect(off.channel == 3)
    }

    @Test("Hors grille ou autre type de message : ignoré")
    func ignored() {
        #expect(apc.lightFeedback(for: .noteOn(channel: 0, note: 64, velocity: 127)) == nil)
        #expect(apc.lightFeedback(for: .controlChange(channel: 0, controller: 54, value: 100)) == nil)
        #expect(apc.lightFeedback(for: .systemExclusive([0xF0, 0x01, 0xF7])) == nil)
    }

    @Test("Le Launchpad utilise ses propres notes")
    func launchpad() throws {
        let launchpad = LaunchpadDriver(model: .launchpadX)
        let result = try #require(launchpad.lightFeedback(for: .noteOn(channel: 1, note: 81, velocity: 127)))
        #expect(result.position == GridPosition(column: 0, row: 0))
        #expect(result.state == .on)
        #expect(result.channel == 2)
    }
}

/// Boutons « stop » sous les colonnes de l'APC mini mk2, et extinction des LED en quittant l'app.
@Suite("Boutons stop et extinction")
struct StopButtonTests {
    private let apc = APCMiniMK2Driver()
    private let launchpad = LaunchpadDriver(model: .launchpadMiniMK3)

    @Test("Les 8 boutons sous les colonnes (notes 100 à 107) arrêtent la colonne correspondante")
    func buttonsMapToColumns() {
        for column in 0..<8 {
            #expect(apc.interpret(.noteOn(channel: 0, note: UInt8(100 + column), velocity: 127)) == .columnStop(column: column))
        }
    }

    @Test("Le relâchement, les boutons de scène et les notes voisines ne font rien")
    func ignoredMessages() {
        #expect(apc.interpret(.noteOn(channel: 0, note: 100, velocity: 0)) == nil)
        #expect(apc.interpret(.noteOff(channel: 0, note: 100, velocity: 0)) == nil)
        #expect(apc.interpret(.noteOn(channel: 0, note: 108, velocity: 127)) == nil)  // hors des 8 boutons
        #expect(apc.interpret(.noteOn(channel: 0, note: 99, velocity: 127)) == nil)
        // Un appui sur un pad reste un appui sur un pad.
        #expect(apc.interpret(.noteOn(channel: 0, note: 63, velocity: 127)) == .padPressed(GridPosition(column: 7, row: 0), velocity: 127))
    }

    @Test("Les boutons des colonnes demandées sont allumés (rouge), les autres éteints")
    func stopButtonLEDs() {
        let messages = apc.stopButtonMessages(litColumns: [0, 1, 5])
        #expect(messages.count == 8)
        let lit = messages.enumerated().filter { _, event in
            if case .noteOn(_, _, let velocity) = event { velocity == 1 } else { false }
        }.map(\.offset)
        #expect(lit == [0, 1, 5])
        #expect(messages[0] == .noteOn(channel: 0, note: 100, velocity: 1))
        #expect(messages[7] == .noteOn(channel: 0, note: 107, velocity: 0))
    }

    @Test("Les boutons des colonnes où un son joue clignotent (vélocité 2), les autres restent fixes ou éteints")
    func stopButtonsBlink() {
        let messages = apc.stopButtonMessages(litColumns: [0, 1, 5], blinkingColumns: [1, 5, 7])
        #expect(messages.count == 8)
        #expect(messages[0] == .noteOn(channel: 0, note: 100, velocity: 1))
        #expect(messages[1] == .noteOn(channel: 0, note: 101, velocity: 2))
        #expect(messages[5] == .noteOn(channel: 0, note: 105, velocity: 2))
        #expect(messages[2] == .noteOn(channel: 0, note: 102, velocity: 0))
        // Une colonne sans bouton actif ne clignote jamais.
        #expect(messages[7] == .noteOn(channel: 0, note: 107, velocity: 0))
        // Sans colonne qui clignote : comme avant.
        #expect(apc.stopButtonMessages(litColumns: [0, 1, 5], blinkingColumns: []) == apc.stopButtonMessages(litColumns: [0, 1, 5]))
        #expect(launchpad.stopButtonMessages(litColumns: [0], blinkingColumns: [0]).isEmpty)
    }

    @Test("Le Launchpad n'a pas de bouton stop")
    func launchpadHasNone() {
        #expect(launchpad.stopButtonMessages(litColumns: [0, 1]).isEmpty)
        #expect(launchpad.interpret(.noteOn(channel: 0, note: 100, velocity: 127)) == nil)
    }

    @Test("APC : en quittant, les pads, les boutons stop et les boutons de scène sont éteints")
    func apcShutdown() {
        let messages = apc.shutdownMessages
        #expect(messages.count == 64 + 8 + 8)  // pads, boutons stop, boutons de scène
        #expect(messages.allSatisfy { if case .noteOn(_, _, let velocity) = $0 { velocity == 0 } else { false } })
        #expect(Set(messages.compactMap { if case .noteOn(_, let note, _) = $0 { note } else { nil } }).count == 80)
    }

    @Test("APC en RVB libre : les pads sont éteints en noir, les boutons en note")
    func apcRGBShutdown() {
        let messages = APCMiniMK2Driver(calibration: .standard, usesRGB: true).shutdownMessages
        #expect(messages.count == 80)
        #expect(messages.prefix(64).allSatisfy { if case .systemExclusive = $0 { true } else { false } })
    }

    @Test("Launchpad : LED éteintes d'abord, puis sortie du mode Programmeur en dernier")
    func launchpadShutdown() {
        let messages = launchpad.shutdownMessages
        #expect(messages.last == launchpad.disconnectionMessages.last)
        guard case .systemExclusive(let leds)? = messages.first else {
            Issue.record("les LED doivent être éteintes en premier")
            return
        }
        #expect(leds.count > 100)  // les 64 LED en un message
        #expect(messages.count == 4)  // + les deux flèches de grille, puis la sortie
    }
}

/// Changer de grille depuis le contrôleur (fiche 02) : boutons de scène + Shift (APC), flèches (Launchpad).
@Suite("Boutons de grille")
struct GridButtonTests {
    private let apc = APCMiniMK2Driver()
    private let launchpad = LaunchpadDriver(model: .launchpadMiniMK3)

    @Test("APC : les boutons de scène 1 et 8 choisissent les grilles 0 et 7 ; le relâchement ne fait rien")
    func sceneButtons() {
        #expect(apc.interpret(.noteOn(channel: 0, note: 112, velocity: 127)) == .gridSelect(index: 0))
        #expect(apc.interpret(.noteOn(channel: 0, note: 119, velocity: 127)) == .gridSelect(index: 7))
        #expect(apc.interpret(.noteOn(channel: 0, note: 112, velocity: 0)) == nil)
        #expect(apc.interpret(.noteOff(channel: 0, note: 112, velocity: 0)) == nil)
    }

    @Test("APC : Shift s'enfonce et se relâche")
    func shift() {
        #expect(apc.interpret(.noteOn(channel: 0, note: 122, velocity: 127)) == .shift(pressed: true))
        #expect(apc.interpret(.noteOff(channel: 0, note: 122, velocity: 0)) == .shift(pressed: false))
        #expect(apc.interpret(.noteOn(channel: 0, note: 122, velocity: 0)) == .shift(pressed: false))
    }

    @Test("APC : une autre grille où un son joue clignote (vélocité 2) ; la grille affichée reste fixe même si elle joue")
    func apcBlinksGridsWithPlayingSounds() {
        let messages = apc.gridButtonMessages(current: 1, count: 4, shiftHeld: false, playingGrids: [1, 3])
        #expect(messages[0] == .noteOn(channel: 0, note: 112, velocity: 0))
        #expect(messages[1] == .noteOn(channel: 0, note: 113, velocity: 1))  // affichée et qui joue : fixe
        #expect(messages[2] == .noteOn(channel: 0, note: 114, velocity: 0))
        #expect(messages[3] == .noteOn(channel: 0, note: 115, velocity: 2))
        // Avec Shift, les boutons montrent les grilles 9 à 16.
        let shifted = apc.gridButtonMessages(current: 0, count: 12, shiftHeld: true, playingGrids: [3, 9])
        #expect(shifted[1] == .noteOn(channel: 0, note: 113, velocity: 2))
        #expect(shifted.filter { if case .noteOn(_, _, let v) = $0 { v == 2 } else { false } }.count == 1)
        // Relevé du 08/12/2026 : les boutons de scène n'écoutent que le canal 1.
        #expect(messages.allSatisfy { if case .noteOn(let channel, _, _) = $0 { channel == 0 } else { false } })
    }

    @Test("Launchpad : les sons qui jouent ailleurs ne changent pas ses flèches")
    func launchpadIgnoresPlayingGrids() {
        #expect(launchpad.gridButtonMessages(current: 1, count: 3, shiftHeld: false, playingGrids: [0, 2])
            == launchpad.gridButtonMessages(current: 1, count: 3, shiftHeld: false))
    }

    @Test("APC : un seul bouton allumé, celui de la grille affichée (grilles 9 à 16 avec Shift)")
    func apcLEDs() {
        let plain = apc.gridButtonMessages(current: 1, count: 3, shiftHeld: false)
        #expect(plain.count == 8)
        #expect(plain[1] == .noteOn(channel: 0, note: 113, velocity: 1))
        #expect(plain.filter { $0 == .noteOn(channel: 0, note: 113, velocity: 1) }.count == 1)
        #expect(plain[0] == .noteOn(channel: 0, note: 112, velocity: 0))
        let shifted = apc.gridButtonMessages(current: 1, count: 3, shiftHeld: true)
        #expect(shifted.allSatisfy { if case .noteOn(_, _, let v) = $0 { v == 0 } else { false } })
        let ninth = apc.gridButtonMessages(current: 8, count: 10, shiftHeld: true)
        #expect(ninth[0] == .noteOn(channel: 0, note: 112, velocity: 1))
        #expect(apc.gridButtonMessages(current: nil, count: 0, shiftHeld: false).allSatisfy {
            if case .noteOn(_, _, let v) = $0 { v == 0 } else { false }
        })
    }

    @Test("Launchpad : CC 91 = précédente, CC 92 = suivante, le relâchement et les autres CC sont ignorés")
    func arrows() {
        #expect(launchpad.interpret(.controlChange(channel: 0, controller: 91, value: 127)) == .gridStep(delta: -1))
        #expect(launchpad.interpret(.controlChange(channel: 0, controller: 92, value: 127)) == .gridStep(delta: 1))
        #expect(launchpad.interpret(.controlChange(channel: 0, controller: 91, value: 0)) == nil)
        #expect(launchpad.interpret(.controlChange(channel: 0, controller: 93, value: 127)) == nil)
    }

    @Test("Launchpad : une flèche n'est allumée que s'il y a une grille de ce côté")
    func launchpadLEDs() {
        func lit(_ m: [MIDIEvent]) -> [Bool] { m.map { if case .controlChange(_, _, let v) = $0 { v > 0 } else { false } } }
        #expect(lit(launchpad.gridButtonMessages(current: 0, count: 3, shiftHeld: false)) == [false, true])
        #expect(lit(launchpad.gridButtonMessages(current: 1, count: 3, shiftHeld: false)) == [true, true])
        #expect(lit(launchpad.gridButtonMessages(current: 2, count: 3, shiftHeld: false)) == [true, false])
        #expect(lit(launchpad.gridButtonMessages(current: nil, count: 0, shiftHeld: false)) == [false, false])
    }

    @Test("Extinction : les boutons de grille sont éteints à la fermeture")
    func shutdown() {
        #expect(apc.shutdownMessages.contains(.noteOn(channel: 0, note: 112, velocity: 0)))
        #expect(launchpad.shutdownMessages.contains(.controlChange(channel: 0, controller: 91, value: 0)))
    }
}

/// 9e fader de l'APC mini mk2 → volume d'Apple Music (fiche 03).
@Suite("9e fader de l'APC")
struct AuxiliaryFaderTests {
    private let apc = APCMiniMK2Driver()

    @Test("CC 56 canal 1 et CC 7 canal 3 (ancien script) sont le 9e fader")
    func bothMessages() {
        #expect(apc.interpret(.controlChange(channel: 0, controller: 56, value: 127)) == .auxiliaryFader(value: 1))
        #expect(apc.interpret(.controlChange(channel: 2, controller: 7, value: 0)) == .auxiliaryFader(value: 0))
    }

    @Test("Les 8 faders de colonne et les autres CC sont inchangés")
    func unchanged() {
        #expect(apc.interpret(.controlChange(channel: 0, controller: 48, value: 127)) == .columnFader(column: 0, value: 1))
        #expect(apc.interpret(.controlChange(channel: 0, controller: 55, value: 0)) == .columnFader(column: 7, value: 0))
        #expect(apc.interpret(.controlChange(channel: 0, controller: 7, value: 64)) == nil)  // CC 7 sur le canal 1 : pas le 9e fader
        #expect(apc.interpret(.controlChange(channel: 2, controller: 56, value: 64)) == nil)
    }

    @Test("Le Launchpad n'a pas de 9e fader")
    func launchpad() {
        #expect(LaunchpadDriver(model: .launchpadMiniMK3).interpret(.controlChange(channel: 2, controller: 7, value: 64)) == nil)
    }
}
