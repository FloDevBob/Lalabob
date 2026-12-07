import LalabobAudio
import LalabobModel

/// Vue « En cours » (Shift tenu sur l'APC mini mk2, `docs/plan-vue-en-cours.md`) : pour chaque colonne, les sons et morceaux
/// **en cours** (en lecture ou en pause) **de toutes les grilles**, remontés en haut de la colonne. Un son garde son numéro de
/// colonne ; dans une colonne, la grille affichée d'abord, puis les autres dans l'ordre des onglets, chacune de haut en bas.
///
/// La vue est **figée** à son ouverture : un son qui s'arrête garde sa place (rien ne bouge sous le doigt). Elle ne modifie
/// jamais le spectacle : c'est un affichage, et chaque case renvoie au vrai pad.
public struct NowPlayingView: Equatable, Sendable {
    /// Un pad de la vue : où il est vraiment, et une copie du pad au moment de l'ouverture (titre, teinte).
    public struct Entry: Equatable, Sendable {
        public let gridIndex: Int
        public let position: GridPosition
        public let pad: Pad
    }

    /// Case de la vue → vrai pad.
    public let entries: [GridPosition: Entry]
    /// Colonne → nombre de sons en cours qui n'ont pas trouvé de place (plus de 8 dans la colonne).
    public let overflow: [Int: Int]
    /// La grille à afficher et à refléter sur les LED (colonnes son, cases = copies des pads).
    public let grid: PadGrid

    public var isEmpty: Bool { entries.isEmpty }

    static func make(grids: [PadGrid], current: Int, playback: [Pad.ID: PlaybackEvent]) -> NowPlayingView {
        let order = grids.indices.contains(current)
            ? [current] + grids.indices.filter { $0 != current } : Array(grids.indices)
        var entries: [GridPosition: Entry] = [:]
        var overflow: [Int: Int] = [:]
        var grid = PadGrid.empty(name: "En cours")
        var seen: Set<Pad.ID> = []
        for column in 0..<PadGrid.size {
            grid.columns[column] = Column.empty(name: grids.indices.contains(current) ? grids[current].columns[column].name : "", kind: .audio)
            var row = 0
            for gridIndex in order {
                for (sourceRow, slot) in grids[gridIndex].columns[column].slots.enumerated() {
                    guard let pad = slot, pad.audio != nil || pad.music != nil,
                        playback[pad.id]?.state.isActive == true, seen.insert(pad.id).inserted
                    else { continue }
                    guard row < PadGrid.size else {
                        overflow[column, default: 0] += 1
                        continue
                    }
                    let position = GridPosition(column: column, row: row)
                    entries[position] = Entry(gridIndex: gridIndex, position: GridPosition(column: column, row: sourceRow), pad: pad)
                    grid.columns[column].slots[row] = pad
                    row += 1
                }
            }
        }
        return NowPlayingView(entries: entries, overflow: overflow, grid: grid)
    }
}

extension ShowController {
    /// Ouvre la vue « En cours » (session MIDI : Shift tenu 0,3 s). Marche verrouillé comme déverrouillé.
    public func openNowPlaying() {
        nowPlaying = .make(grids: show.grids, current: selectedGridIndex, playback: playback)
    }

    /// Referme la vue (Shift relâché, contrôleur débranché) : la vraie grille revient.
    public func closeNowPlaying() {
        nowPlaying = nil
    }

    /// Le pad réel d'une case de la vue, tel qu'il est maintenant (`nil` s'il a disparu du spectacle).
    func livePad(_ entry: NowPlayingView.Entry) -> Pad? {
        if show.grids.indices.contains(entry.gridIndex), let pad = show.grids[entry.gridIndex][entry.position], pad.id == entry.pad.id {
            return pad
        }
        for grid in show.grids {
            for column in grid.columns { if let pad = column.slots.lazy.compactMap({ $0 }).first(where: { $0.id == entry.pad.id }) { return pad } }
        }
        return nil
    }

    /// Appui sur une case de la vue : agit sur le vrai pad comme un appui du contrôleur (relance ou arrêt selon son
    /// « Nouvel appui » ; un morceau : lecture, pause, reprise). Le son seul : la lumière d'un pad son et lumière n'est
    /// pas rejouée depuis la vue. Une case vide ne fait rien.
    func pressInNowPlaying(at position: GridPosition) {
        guard let entry = nowPlaying?.entries[position], let pad = livePad(entry) else { return }
        if pad.music != nil {
            musicPlayer?.press(pad, owner: self)
        } else if pad.audio != nil {
            commands.yield(.trigger(pad.id))
        }
    }

    /// Bouton rouge sous une colonne pendant la vue : arrête tous les sons montrés dans cette colonne, quelle que soit leur
    /// grille (fondu d'arrêt habituel).
    func stopNowPlayingColumn(_ column: Int) {
        guard let view = nowPlaying else { return }
        for (position, entry) in view.entries where position.column == column {
            guard let pad = livePad(entry), playback[pad.id] != nil else { continue }
            if pad.music != nil { musicPlayer?.stop(padID: pad.id) } else { commands.yield(.stop(pad.id)) }
        }
    }
}
