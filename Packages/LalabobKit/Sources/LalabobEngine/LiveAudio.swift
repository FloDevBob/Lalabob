import Foundation
import LalabobAudio
import LalabobModel

// L'app ne dépend que de LalabobEngine : elle y trouve les types audio dont l'interface a besoin.
public typealias PlaybackState = LalabobAudio.PlaybackState
public typealias PlaybackEvent = LalabobAudio.PlaybackEvent
public typealias AudioOutputDevice = LalabobAudio.AudioOutputDevice
public typealias Waveform = LalabobAudio.Waveform
public typealias Gain = LalabobAudio.Gain
public typealias TempoEstimate = LalabobAudio.TempoEstimate
public typealias ColumnMeters = LalabobAudio.ColumnMeters
public typealias MeterBallistics = LalabobAudio.MeterBallistics

extension ShowController {
    /// Spectacle relié à la vraie sortie audio du Mac (un moteur par fenêtre).
    /// `audioDirectory` : le dossier de travail des sons du document.
    public static func live(show: Show, audioDirectory: URL, isLocked: Bool = false) -> ShowController {
        try? FileManager.default.createDirectory(at: audioDirectory, withIntermediateDirectories: true)
        let controller = ShowController(show: show, audio: AVAudioEngineController(), audioDirectory: audioDirectory, isLocked: isLocked)
        // Pendant un geste de fader, le spectacle (et donc toute la grille) n'est réécrit qu'au repos du fader.
        controller.levelSettleDelay = .seconds(LiveSmoothing.levelSettle)
        return controller
    }
}

import LalabobMIDI

extension ControllerSession {
    /// Session reliée au vrai MIDI du Mac. `nil` si CoreMIDI n'est pas disponible.
    public static func live() -> ControllerSession? {
        guard let transport = try? CoreMIDISession() else { return nil }
        return ControllerSession(transport: transport, mediaVolume: AppleMusicVolume())
    }
}
