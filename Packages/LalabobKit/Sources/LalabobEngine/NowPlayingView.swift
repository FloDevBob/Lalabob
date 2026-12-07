import LalabobAudio
import LalabobModel

/// Vue « En cours » (Shift tenu sur l'APC mini mk2, `docs/plan-vue-en-cours.md`) : pour chaque colonne, les sons et morceaux
/// **en cours** (en lecture ou en pause) et les **lumières allumées** (état connu : celle que joue la console DMX, ou celles que
/// LightKey dit allumées) **de toutes les grilles**, remontés en haut de la colonne. Un son garde son numéro de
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

    /// `lightState(grille, case, pad)` : l'état connu de la lumière d'un pad (seul `.on` la fait entrer dans la vue).
    static func make(
        grids: [PadGrid], current: Int, playback: [Pad.ID: PlaybackEvent],
        lightState: (Int, GridPosition, Pad) -> LightState = { _, _, _ in .unknown }
    ) -> NowPlayingView {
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
                    guard let pad = slot else { continue }
                    let sounds = (pad.audio != nil || pad.music != nil) && playback[pad.id]?.state.isActive == true
                    let lit = pad.light != nil
                        && lightState(gridIndex, GridPosition(column: column, row: sourceRow), pad) == .on
                    // Les colonnes lumière communes sont recopiées dans chaque grille (mêmes pads) : une seule fois.
                    guard sounds || lit, seen.insert(pad.id).inserted else { continue }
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
        nowPlaying = .make(grids: show.grids, current: selectedGridIndex, playback: playback) { [self] grid, position, pad in
            lightState(grid: grid, at: position, pad: pad)
        }
    }

    /// État connu de la lumière d'un pad de n'importe quelle grille : en mode DMX, celui que joue la console est allumé ;
    /// avec LightKey, ce que son retour dit pour la note de cette case, sur le canal de la grille (ou le canal commun).
    func lightState(grid: Int, at position: GridPosition, pad: Pad) -> LightState {
        guard pad.light != nil else { return .unknown }
        if isDMXLighting { return pad.id == dmxActivePad ? .on : .off }
        guard let channel = show.lightChannel(grid: grid, column: position.column) else { return .unknown }
        return lightStatesByChannel[channel]?[position] ?? .unknown
    }

    /// Une case de la vue est-elle une lumière seule (ni son, ni morceau) ?
    public static func isLightOnly(_ pad: Pad) -> Bool { pad.light != nil && pad.audio == nil && pad.music == nil }

    /// États des lumières de la vue, case de la vue → état connu maintenant (pour les LED et l'écran).
    public var nowPlayingLightStates: [GridPosition: LightState] {
        guard let view = nowPlaying else { return [:] }
        var states: [GridPosition: LightState] = [:]
        for (position, entry) in view.entries where entry.pad.light != nil {
            states[position] = lightState(grid: entry.gridIndex, at: entry.position, pad: livePad(entry) ?? entry.pad)
        }
        return states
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
        if Self.isLightOnly(pad) {
            // Une lumière : comme un appui du contrôleur sur sa vraie case (« nouvel appui » compris).
            if isDMXLighting {
                dmxHandler?(.press(pad, force: false))
            } else if let channel = show.lightChannel(grid: entry.gridIndex, column: entry.position.column) {
                lightNoteHandler?(entry.position, channel)
            }
            return
        }
        if pad.music != nil {
            musicPlayer?.press(pad, owner: self)
        } else if pad.audio != nil {
            commands.yield(.trigger(pad.id))
        }
    }

    /// Bouton rouge sous une colonne pendant la vue : arrête tous les sons montrés dans cette colonne, quelle que soit leur
    /// grille (fondu d'arrêt habituel). En mode DMX, une colonne qui montre une lumière allumée fait le Noir (comme le bouton
    /// rond d'une colonne lumière) ; avec LightKey, la lumière n'est pas touchée.
    func stopNowPlayingColumn(_ column: Int) {
        guard let view = nowPlaying else { return }
        let entries = view.entries.filter { $0.key.column == column }
        if isDMXLighting, entries.contains(where: { $0.value.pad.id == dmxActivePad }) { blackout() }
        for (_, entry) in entries {
            guard let pad = livePad(entry), pad.audio != nil || pad.music != nil, playback[pad.id] != nil else { continue }
            if pad.music != nil { musicPlayer?.stop(padID: pad.id) } else { commands.yield(.stop(pad.id)) }
        }
    }
}
