import LalabobMIDI
import LalabobModel

/// Pilote de l'Akai APC mini mk2.
///
/// Voir docs/hardware/apc-mini-mk2.md.
/// - Grille : notes 0 (en bas à gauche) à 63 (en haut à droite), note = rangée depuis le bas × 8 + colonne.
/// - LED : Note On, vélocité = couleur de la palette, canal = luminosité
///   (canal 0 = 10 % … canal 6 = 100 % ; au-delà : pulsation puis clignotement).
/// - Faders : CC 48 à 55 pour les 8 colonnes. Le 9e fader (CC 56) est volontairement ignoré :
///   il est mappé dans un autre logiciel (volume d'Apple Music), qui lit l'APC en parallèle.
public struct APCMiniMK2Driver: ControllerDriver {
    public let model = ControllerModel.apcMiniMK2
    /// Étalonnage des couleurs, utilisé seulement en mode RVB libre (la palette d'Akai n'est pas étalonnable).
    public let calibration: LEDCalibration
    /// Couleurs en **SysEx RVB** (une couleur libre par pad) au lieu de la palette par vélocité. À valider sur le matériel.
    public let usesRGB: Bool

    public init(calibration: LEDCalibration = .neutral, usesRGB: Bool = false) {
        self.calibration = calibration
        self.usesRGB = usesRGB
    }

    static let firstFaderCC: UInt8 = 48
    static let masterFaderCC: UInt8 = 56
    /// Le message que lisait `midi_applemusic_volume.py` : CC 7, canal 3 (0-indexé : 2).
    static let scriptFaderCC: UInt8 = 7
    static let scriptFaderChannel: UInt8 = 2

    public var connectionMessages: [MIDIEvent] {
        ledMessages(Dictionary(uniqueKeysWithValues: GridPosition.all.map { ($0, LEDState.off) }))
    }

    /// L'APC n'a pas de mode à quitter : en s'en allant, Lalabob éteint ses LED (`shutdownMessages`).
    public var disconnectionMessages: [MIDIEvent] { [] }

    /// Boutons ronds sous les colonnes (« track », notes 100 à 107) : LED rouge unique, vélocité 0 = éteinte, 1 = allumée,
    /// 2 = clignotante (clignotement fait par l'APC, vitesse fixe ; pas de niveau d'intensité sur ces LED). ⚠︎ 2 à confirmer.
    static let firstStopNote: UInt8 = 100

    public func stopButtonMessages(litColumns: Set<Int>, blinkingColumns: Set<Int>) -> [MIDIEvent] {
        (0..<PadGrid.size).map { column in
            let velocity: UInt8 = !litColumns.contains(column) ? 0 : blinkingColumns.contains(column) ? 2 : 1
            return .noteOn(channel: 0, note: Self.firstStopNote + UInt8(column), velocity: velocity)
        }
    }

    /// Boutons de scène (à droite de la grille) : notes 112 (en haut) à 119 = grilles 1 à 8 ; Shift = note 122 (sans LED).
    /// Relevé du 08/12/2026 : LED turquoise unique, canal 1 seulement ; vélocité 0 = éteinte, 1 = fixe, 2 = clignotante.
    static let firstSceneNote: UInt8 = 112
    static let shiftNote: UInt8 = 122

    /// Un bouton de scène par grille : fixe (vélocité 1) pour la grille affichée, clignotant (2) pour une autre grille où un
    /// son joue, éteint sinon. La grille affichée reste fixe même si elle joue (l'écran le montre déjà). Avec Shift, on
    /// montre les grilles 9 à 16.
    public func gridButtonMessages(current: Int?, count: Int, shiftHeld: Bool, playingGrids: Set<Int>) -> [MIDIEvent] {
        (0..<8).map { slot in
            let grid = slot + (shiftHeld ? 8 : 0)
            let velocity: UInt8 = grid == current ? 1 : playingGrids.contains(grid) ? 2 : 0
            return .noteOn(channel: 0, note: Self.firstSceneNote + UInt8(slot), velocity: velocity)
        }
    }

    public func note(for position: GridPosition) -> UInt8 {
        precondition(position.isValid)
        let rowFromBottom = PadGrid.size - 1 - position.row
        return UInt8(rowFromBottom * PadGrid.size + position.column)
    }

    public func position(forNote note: UInt8) -> GridPosition? {
        guard note < UInt8(PadGrid.size * PadGrid.size) else { return nil }
        let rowFromBottom = Int(note) / PadGrid.size
        return GridPosition(column: Int(note) % PadGrid.size, row: PadGrid.size - 1 - rowFromBottom)
    }

    public func interpret(_ event: MIDIEvent) -> ControllerInput? {
        switch event {
        case let .noteOn(_, note, velocity):
            if (Self.firstSceneNote..<Self.firstSceneNote + 8).contains(note) {
                return velocity > 0 ? .gridSelect(index: Int(note - Self.firstSceneNote)) : nil
            }
            if note == Self.shiftNote { return .shift(pressed: velocity > 0) }
            if (Self.firstStopNote..<Self.firstStopNote + UInt8(PadGrid.size)).contains(note) {
                // Seul l'appui compte : le relâchement d'un bouton stop (vélocité 0) ne fait rien.
                return velocity > 0 ? .columnStop(column: Int(note - Self.firstStopNote)) : nil
            }
            return position(forNote: note).map { .padPressed($0, velocity: velocity) }
        case let .noteOff(_, note, _):
            if note == Self.shiftNote { return .shift(pressed: false) }
            return position(forNote: note).map { .padReleased($0) }
        case let .controlChange(channel, controller, value):
            // 9e fader : CC 56 canal 1 (réglage d'usine) ou CC 7 canal 3 (celui que lisait l'ancien script Python). ⚠︎ à départager sur le matériel.
            if (channel == 0 && controller == Self.masterFaderCC) || (channel == Self.scriptFaderChannel && controller == Self.scriptFaderCC) {
                return .auxiliaryFader(value: Double(value) / 127)
            }
            guard controller >= Self.firstFaderCC, controller < Self.masterFaderCC else { return nil }
            return .columnFader(column: Int(controller - Self.firstFaderCC), value: Double(value) / 127)
        case .systemExclusive:
            return nil
        }
    }

    /// CC du fader de la colonne (48 + colonne), valeur 0…127 ; jamais le 9e fader.
    public func faderEvent(column: Int, value: Double) -> MIDIEvent? {
        guard (0..<Int(Self.masterFaderCC - Self.firstFaderCC)).contains(column) else { return nil }
        let clamped = value.isFinite ? min(max(value, 0), 1) : 0
        return .controlChange(channel: 0, controller: Self.firstFaderCC + UInt8(column), value: UInt8((clamped * 127).rounded()))
    }

    /// Canal MIDI selon l'intensité voulue.
    static func brightnessChannel(_ intensity: LEDIntensity) -> UInt8 {
        switch intensity {
        case .full: 6       // 100 %
        case .pastel: 4     // 75 %
        case .half: 2       // 50 %
        case .quarter: 1    // 25 %
        }
    }

    /// Premier canal de pulsation (à confirmer sur le matériel).
    static let pulseChannel: UInt8 = 9

    /// SysEx « pad RVB » : `F0 47 7F 4F 24 <longueur sur 2 octets> <pad début> <pad fin> <R> <G> <B> F7`, chaque canal
    /// de 0 à 255 étant coupé en deux octets de 7 bits (poids fort : 0 ou 1, puis les 7 bits de poids faible) ⚠︎ à valider
    /// sur le matériel (protocole Akai, APC mini mk2 Communication Protocol).
    static func rgbSysEx(pad: UInt8, color: RGB) -> MIDIEvent {
        func split(_ value: UInt8) -> [UInt8] { [value >> 7, value & 0x7F] }
        return .systemExclusive(
            [0xF0, 0x47, 0x7F, 0x4F, 0x24, 0x00, 0x08, pad, pad] + split(color.red) + split(color.green) + split(color.blue)
                + [0xF7])
    }

    public func ledMessages(_ updates: [GridPosition: LEDState]) -> [MIDIEvent] {
        updates
            .filter { $0.key.isValid }
            .sorted { note(for: $0.key) < note(for: $1.key) }
            .map { entry -> MIDIEvent in
                let index = note(for: entry.key)
                switch entry.value {
                case .off:
                    return usesRGB ? Self.rgbSysEx(pad: index, color: RGB(red: 0, green: 0, blue: 0)) : .noteOn(channel: 0, note: index, velocity: 0)
                case let .lit(tint, intensity):
                    guard usesRGB else {
                        return .noteOn(channel: Self.brightnessChannel(intensity), note: index, velocity: tint.spec.paletteVelocity)
                    }
                    // Étalonnage d'abord (la couleur de la LED), intensité ensuite (la commande de la LED).
                    return Self.rgbSysEx(pad: index, color: intensity.apply(to: calibration.apply(to: tint.spec.vivid)))
                case let .pulsing(tint):
                    // La pulsation est un comportement de la palette (canal) : elle reste en palette dans les deux modes.
                    return .noteOn(channel: Self.pulseChannel, note: index, velocity: tint.spec.paletteVelocity)
                }
            }
    }
}
