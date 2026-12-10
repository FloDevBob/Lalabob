import LalabobAudio
import LalabobModel

/// Ce que fait « Lecture / Pause » du menu Jouer pour le pad sélectionné.
public enum SelectionPlayback: Equatable, Sendable {
    /// Rien de sélectionné, ou une case vide : l'entrée du menu est grisée.
    case nothing
    /// Le pad est à l'arrêt : l'entrée dit « Lecture » (une lumière : elle s'envoie).
    case play
    /// Le son joue : « Pause ».
    case pause
    /// Le son est en pause : « Reprendre ».
    case resume
}

extension ShowController {
    /// L'action de « Lecture / Pause » (Espace) sur le pad sélectionné, pour le libellé du menu.
    public var selectionPlayback: SelectionPlayback {
        guard let position = selection, let pad = currentGrid[position] else { return .nothing }
        switch playback[pad.id]?.state {
        case .playing: return .pause
        case .paused: return .resume
        default: return .play
        }
    }

    /// Le pad sélectionné joue ou est en pause : « Arrêter le pad » a quelque chose à arrêter.
    public var canStopSelection: Bool {
        guard let position = selection, let pad = currentGrid[position] else { return false }
        return playback[pad.id]?.state.isActive == true
    }

    /// Arrête le seul pad sélectionné (avec le fondu d'arrêt habituel). Marche aussi verrouillé : c'est du jeu.
    /// N'est jamais « Tout arrêter » : les autres sons continuent.
    public func stopSelection() {
        guard canStopSelection, let position = selection else { return }
        stop(at: position)
    }
}
