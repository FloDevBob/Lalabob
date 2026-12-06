import Accelerate
import AVFoundation
import CoreAudio
import Foundation
import LalabobModel
import os

public enum AudioEngineError: Error, Equatable, Sendable {
    case notOffline
    case renderFailed
    case outputDeviceUnavailable
}

/// Moteur audio de Lalabob, fondé sur AVAudioEngine.
///
/// Graphe : un `AVAudioPlayerNode` par pad joué → son nœud de traitement (volume du pad **et filtre de la colonne de sa
/// grille**, `FilterCurve`) → le mélangeur de la colonne (le fader, commun à toutes les grilles, et le vumètre) → le mélangeur
/// principal → la sortie choisie. Le filtre est porté par chaque voix (décision du 28/11/2026) : changer de grille ne
/// refiltre pas un son qui joue, et aucun nœud intermédiaire n'est branché dans un graphe en marche (AVAudioEngine tiendrait
/// alors le lecteur pour débranché).
///
/// Tout l'état vit dans l'acteur ; le thread de rendu audio n'exécute que le code d'Apple.
/// Élagage et fondus des sons courts sont « cuits » dans les échantillons au chargement.
/// Le volume du pad, lui, passe par un nœud de gain propre à chaque voix : il se règle en direct, même en lecture,
/// et peut dépasser 0 dB (jusqu'à +12 dB) ce que le volume d'un lecteur (0…1) ne permet pas.
/// Les sons longs sont lus en flux, avec leurs fondus appliqués par le volume du lecteur.
public actor AVAudioEngineController: AudioEngineControlling {
    public enum Output: Sendable {
        /// La sortie audio du Mac.
        case system
        /// Rendu en mémoire, sans carte son (tests).
        case offline(sampleRate: Double, maxFrames: AVAudioFrameCount)
    }

    public nonisolated let events: AsyncStream<PlaybackEvent>
    public nonisolated let meters = ColumnMeters()
    private let continuation: AsyncStream<PlaybackEvent>.Continuation

    private let log = Logger(subsystem: "fr.lalabob.app", category: "audio")
    private let engine = AVAudioEngine()
    private let columnMixers: [AVAudioMixerNode]
    /// Une colonne d'une grille : là où joue un son, et la clé de son filtre DJ.
    private struct FilterSlot: Hashable {
        var grid: PadGrid.ID
        var column: Int
    }
    /// Position du filtre de chaque colonne de grille (−1 … +1), appliquée à chaque voix qui y joue.
    private var filterPositions: [FilterSlot: Double] = [:]
    /// Volume de chaque colonne, qui glisse vers la position du fader (`LiveSmoothing.columnLevel`) : un fader qui saute
    /// (valeurs regroupées, double-clic) ne fait ni saut ni clac. Le volume du mélangeur suit par pas de 4 ms.
    private var levelGlides = (0..<PadGrid.size).map { _ in Glide(value: 1, duration: LiveSmoothing.columnLevel) }
    private var levelTask: Task<Void, Never>?
    private let preloadLimit: TimeInterval

    private struct OfflineRendering {
        let format: AVAudioFormat
        let maxFrames: AVAudioFrameCount
        let buffer: AVAudioPCMBuffer
    }
    private var offline: OfflineRendering?

    private var entries: [Pad.ID: Entry] = [:]
    /// Chargement progressif (06/12/2026 : à l'ouverture d'un gros spectacle, le moteur chargeait tous les sons d'un bloc et
    /// les appuis attendaient derrière, puis partaient tous d'un coup). Les sons à charger, dans l'ordre des grilles ; un pad
    /// appuyé avant son tour est chargé à l'instant (`entryLoadingIfNeeded`).
    private var pendingLoads: [(id: Pad.ID, slot: FilterSlot, clip: AudioClip)] = []
    private var loadDirectory: URL?
    private var loader: Task<Void, Never>?
    private let loadsProgressively: Bool
    /// Sons pas encore chargés (le chargement continue en arrière-plan).
    public var pendingLoadCount: Int { pendingLoads.count }
    private var voices: [Pad.ID: Voice] = [:]
    /// Une voix (lecteur + nœud de volume et de filtre) arrêtée depuis ce délai est débranchée du moteur (lot 2 du plan
    /// d'optimisation) : avant, chaque pad joué une fois gardait la sienne branchée toute la soirée, et le fil audio les
    /// calculait toutes à chaque cycle, même silencieuses. `nil` = jamais. Un pad relancé entre-temps garde la sienne.
    private let idleVoiceLifetime: TimeInterval?
    /// Voix branchées en ce moment (diagnostic, tests).
    public var voiceCount: Int { voices.count }
    private var nextGeneration = 0
    private var selectedOutputUID: String?
    private var configurationObserver: NSObjectProtocol?
    /// Pont audio : le nœud qui lit le tampon du son capté, son filtre, et la colonne de grille où il joue.
    private var external: (node: AVAudioSourceNode, filter: AVAudioUnitEQ, ring: AudioRingBuffer, format: AVAudioFormat, slot: FilterSlot)?

    // MARK: - Types internes

    private enum Source {
        /// Court : tout est en mémoire, fondus et gain compris. `intro` n'existe que pour une boucle avec fondu d'entrée.
        case buffered(intro: AVAudioPCMBuffer?, body: AVAudioPCMBuffer)
        /// Long : lu depuis le disque.
        case streamed(AVAudioFile)
    }

    private struct Entry {
        var slot: FilterSlot
        var clip: AudioClip
        var timing: ClipTiming
        var format: AVAudioFormat
        var source: Source

        var column: Int { slot.column }

        var isStreamed: Bool {
            if case .streamed = source { return true }
            return false
        }
    }

    private final class Voice {
        let player = AVAudioPlayerNode()
        /// Gain du pad (dB, réglage global) et filtre DJ de la colonne de sa grille (bandes 0 et 1, en bypass au neutre).
        let gainNode = AVAudioEngineController.makeFilter()
        let format: AVAudioFormat
        var state: PlaybackState = .idle
        var generation = 0
        var envelopeTask: Task<Void, Never>?
        /// Rendu hors ligne : fondu d'arrêt en cours, compté en secondes de son rendu (pas en temps réel).
        var offlineFade: (startVolume: Float, elapsed: TimeInterval)?

        init(format: AVAudioFormat) { self.format = format }
    }

    // MARK: - Création

    /// `loadsProgressively` : charge les sons petit à petit après `configure` (par défaut en temps réel) ; sinon tout est
    /// chargé dans `configure` (par défaut hors ligne : les tests restent déterministes).
    public init(
        output: Output = .system, preloadLimit: TimeInterval = 30, loadsProgressively: Bool? = nil, idleVoiceLifetime: TimeInterval? = 20
    ) {
        (events, continuation) = AsyncStream.makeStream(of: PlaybackEvent.self, bufferingPolicy: .unbounded)
        self.preloadLimit = preloadLimit
        self.idleVoiceLifetime = idleVoiceLifetime
        if let loadsProgressively {
            self.loadsProgressively = loadsProgressively
        } else if case .offline = output {
            self.loadsProgressively = false
        } else {
            self.loadsProgressively = true
        }
        self.columnMixers = (0..<PadGrid.size).map { _ in AVAudioMixerNode() }

        let graphFormat: AVAudioFormat
        if case .offline(let rate, let maxFrames) = output {
            let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)!
            do {
                try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: maxFrames)
            } catch {
                log.error("Rendu hors ligne impossible : \(error.localizedDescription)")
            }
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: maxFrames)!
            offline = OfflineRendering(format: format, maxFrames: maxFrames, buffer: buffer)
            graphFormat = format
        } else {
            graphFormat = engine.outputNode.inputFormat(forBus: 0)
        }
        for mixer in columnMixers {
            engine.attach(mixer)
            engine.connect(mixer, to: engine.mainMixerNode, format: graphFormat)
        }
        Self.installMeters(on: columnMixers, meters: meters)
    }

    /// Le filtre de la colonne de grille `slot` sur un nœud de voix (ou du pont audio).
    private func applyFilter(of slot: FilterSlot, to node: AVAudioUnitEQ) {
        Self.apply(FilterCurve.mode(for: filterPositions[slot] ?? 0), to: node)
    }

    /// Nœud de traitement neutre : gain global 0 dB, deux bandes de filtre en bypass, réglées sur leur coupure « ouverte ».
    fileprivate static func makeFilter() -> AVAudioUnitEQ {
        let node = AVAudioUnitEQ(numberOfBands: 2)
        let lowPass = node.bands[0]
        lowPass.filterType = .lowPass
        lowPass.frequency = Float(FilterCurve.lowPassMaximum)
        lowPass.bypass = true
        let highPass = node.bands[1]
        highPass.filterType = .highPass
        highPass.frequency = Float(FilterCurve.highPassMinimum)
        highPass.bypass = true
        return node
    }

    /// Règle un filtre de colonne. Ne fait que changer des paramètres de l'unité audio : pas de rebranchement, le son
    /// ne s'arrête pas. La coupure est réglée avant que la bande ne sorte du bypass. Les extrémités de la courbe sont
    /// quasi transparentes (passe-bas à 20 kHz, passe-haut à 20 Hz) : passer du neutre au filtre ne fait pas de saut.
    private static func apply(_ mode: FilterCurve.Mode, to node: AVAudioUnitEQ) {
        let lowPass = node.bands[0], highPass = node.bands[1]
        switch mode {
        case .neutral:
            lowPass.bypass = true
            highPass.bypass = true
        case .lowPass(let cutoff):
            highPass.bypass = true
            lowPass.frequency = Float(cutoff)
            lowPass.bypass = false
        case .highPass(let cutoff):
            lowPass.bypass = true
            highPass.frequency = Float(cutoff)
            highPass.bypass = false
        }
    }

    /// Une prise de mesure sur la sortie de chaque colonne, après son fader **et les filtres** de ses sons (ce qu'on entend) : la crête
    /// de chaque bloc va dans `meters`. La prise n'est pas le thread de rendu, mais elle reste légère : un `vDSP_maxmgv`
    /// par canal, une écriture atomique, ni allocation ni verrou.
    private static func installMeters(on columnOutputs: [AVAudioNode], meters: ColumnMeters) {
        for (column, node) in columnOutputs.enumerated() {
            node.removeTap(onBus: 0)
            node.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
                guard let data = buffer.floatChannelData else { return }
                let frames = vDSP_Length(buffer.frameLength)
                let channels = Int(buffer.format.channelCount)
                for channel in 0..<ColumnMeters.channelCount {
                    var peak: Float = 0
                    // Un son mono est entendu des deux côtés : même crête à gauche et à droite.
                    vDSP_maxmgv(data[min(channel, channels - 1)], 1, &peak, frames)
                    meters.record(column: column, channel: channel, peak: peak)
                }
            }
        }
    }

    // MARK: - AudioEngineControlling

    public func configure(show: Show, audioDirectory: URL) throws {
        observeConfigurationChanges()

        var wanted: [Pad.ID: (slot: FilterSlot, clip: AudioClip)] = [:]
        var order: [Pad.ID] = []  // ordre de chargement : grille par grille, colonne par colonne
        for grid in show.grids {
            for (c, column) in grid.columns.enumerated() where column.kind.hasAudio && c < columnMixers.count {
                for case let pad? in column.slots {
                    guard let clip = pad.audio else { continue }
                    if wanted[pad.id] == nil { order.append(pad.id) }
                    wanted[pad.id] = (FilterSlot(grid: grid.id, column: c), clip)
                }
            }
        }

        // Un pad disparu s'arrête. Un pad déplacé continue sur le mélangeur de sa nouvelle colonne.
        // Un pad dont les réglages changent garde le son en cours ; les nouveaux réglages valent au prochain appui.
        for (id, entry) in entries {
            guard let new = wanted[id] else {
                dropVoice(id)
                entries[id] = nil
                continue
            }
            if new.slot != entry.slot {
                entries[id]?.slot = new.slot
                if let voice = voices[id] { applyFilter(of: new.slot, to: voice.gainNode) }
            }
            if new.slot.column != entry.slot.column {
                if let voice = voices[id], let moved = entries[id] {
                    // Rebrancher un lecteur l'arrête : on le relance là où il en était (micro-coupure possible).
                    let state = voice.state
                    engine.disconnectNodeOutput(voice.gainNode)
                    engine.connect(voice.gainNode, to: columnMixers[new.slot.column], format: voice.format)
                    resume(id, entry: moved, from: state, now: ProcessInfo.processInfo.systemUptime)
                }
            }
            if new.clip != entry.clip {
                var sameButGain = new.clip
                sameButGain.gainDB = entry.clip.gainDB
                if sameButGain == entry.clip {
                    // Seul le volume du pad a changé : rien à recharger, la voix en cours suit tout de suite.
                    entries[id]?.clip.gainDB = new.clip.gainDB
                    voices[id]?.gainNode.globalGain = Gain.engineDecibels(forPadGainDB: new.clip.gainDB)
                } else {
                    entries[id] = nil  // rechargé ci-dessous
                }
            }
        }
        // Charge ce qui est nouveau. Un fichier illisible n'empêche pas les autres.
        let toLoad = order.compactMap { id in wanted[id].map { (id: id, slot: $0.slot, clip: $0.clip) } }.filter { entries[$0.id] == nil }
        loadDirectory = audioDirectory
        if loadsProgressively {
            pendingLoads = toLoad  // remplace la liste précédente : un pad retiré entre-temps n'est plus chargé
            if loader == nil, !pendingLoads.isEmpty { loader = Task { await self.loadPending() } }
        } else {
            pendingLoads = []
            for item in toLoad { loadEntry(item.id, slot: item.slot, clip: item.clip, directory: audioDirectory) }
        }
        try startEngineIfNeeded()
    }

    public func trigger(_ pad: Pad.ID) {
        guard let entry = entryLoadingIfNeeded(pad) else { return }
        let state = voices[pad]?.state ?? .idle
        switch RetriggerAction.resolve(state: state, behavior: entry.clip.retrigger) {
        case .start, .restart: startVoice(pad, entry: entry, offset: 0)
        case .stop: stopVoice(pad)
        case .resume: resumeVoice(pad)
        }
    }

    public func togglePause(_ pad: Pad.ID) {
        guard let voice = voices[pad] else { return }
        switch voice.state {
        case .playing(let startedAt):
            voice.player.pause()
            voice.state = .paused(elapsed: ProcessInfo.processInfo.systemUptime - startedAt)
            emit(pad)
        case .paused: resumeVoice(pad)
        case .idle: break
        }
    }

    public func stop(_ pad: Pad.ID) { stopVoice(pad) }

    public func stopAll() {
        for id in Array(voices.keys) { stopVoice(id) }
    }

    public func setColumnLevel(_ column: Int, level: Double) {
        guard columnMixers.indices.contains(column) else { return }
        let level = Gain.faderLevel(level)
        guard offline == nil else {
            // Rendu hors ligne (tests) : pas d'horloge, le volume est appliqué tout de suite.
            levelGlides[column].jump(to: level)
            columnMixers[column].outputVolume = Float(level)
            return
        }
        levelGlides[column].retarget(level, at: ProcessInfo.processInfo.systemUptime)
        guard levelTask == nil else { return }
        levelTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, await self.stepColumnLevels() else { return }
                try? await Task.sleep(for: .milliseconds(4))
            }
        }
    }

    /// Un pas du glissement des volumes de colonne ; `false` quand tous ont rejoint leur cible (la tâche s'arrête).
    private func stepColumnLevels() -> Bool {
        let now = ProcessInfo.processInfo.systemUptime
        var moving = false
        for (column, glide) in levelGlides.enumerated() {
            let volume = Float(glide.value(at: now))
            if columnMixers[column].outputVolume != volume { columnMixers[column].outputVolume = volume }
            if !glide.isSettled(at: now) { moving = true }
        }
        if !moving { levelTask = nil }
        return moving
    }

    /// Règle le filtre DJ d'une colonne d'une grille (−1 passe-bas … 0 neutre … +1 passe-haut), en direct, sons en cours
    /// compris : seulement ceux de cette grille. Valeur hors bornes : bornée ; non numérique : neutre.
    public func setColumnFilter(grid: PadGrid.ID, column: Int, value: Double) {
        guard columnMixers.indices.contains(column) else { return }
        let slot = FilterSlot(grid: grid, column: column)
        filterPositions[slot] = FilterCurve.clamped(value)
        for (id, entry) in entries where entry.slot == slot {
            if let voice = voices[id] { applyFilter(of: slot, to: voice.gainNode) }
        }
        if let current = external, current.slot == slot { applyFilter(of: slot, to: current.filter) }
    }

    /// Règle en direct le volume d'un pad (dB), son en cours de lecture compris ; sans effet sur un pad inconnu.
    /// Retenu pour les déclenchements suivants. La valeur du spectacle (annulable) est envoyée au relâchement.
    public func setPadGain(_ pad: Pad.ID, gainDB: Double) {
        if let index = pendingLoads.firstIndex(where: { $0.id == pad }) { pendingLoads[index].clip.gainDB = gainDB }
        guard entries[pad] != nil else { return }
        entries[pad]?.clip.gainDB = gainDB
        voices[pad]?.gainNode.globalGain = Gain.engineDecibels(forPadGainDB: gainDB)
    }

    /// Déplace la tête de lecture : le son reprend à `elapsed` secondes de la partie jouée (borné à sa durée).
    /// En pause, le pad reste en pause à cette position ; arrêté, il démarre de là.
    public func seek(_ pad: Pad.ID, to elapsed: TimeInterval) {
        guard let entry = entryLoadingIfNeeded(pad) else { return }
        let latest = max(entry.timing.duration - AudioClip.minimumLength, 0)
        let target = min(max(elapsed.isFinite ? elapsed : 0, 0), latest)
        let wasPaused = voices[pad]?.state.isPausedForSeek ?? false
        startVoice(pad, entry: entry, offset: target)
        if wasPaused { togglePause(pad) }
    }

    public func setOutputDevice(uid: String?) throws {
        selectedOutputUID = uid
        if let uid, AudioOutputDevices.deviceID(forUID: uid) == nil { throw AudioEngineError.outputDeviceUnavailable }
        rebuild()
    }

    // MARK: - Observation

    public func attachExternal(_ ring: AudioRingBuffer, sampleRate: Double, grid: PadGrid.ID, column: Int) {
        guard columnMixers.indices.contains(column), sampleRate > 0 else { return }
        let slot = FilterSlot(grid: grid, column: column)
        if let current = external, current.ring === ring, current.format.sampleRate == sampleRate {
            guard current.slot != slot else { return }
            applyFilter(of: slot, to: current.filter)
            if current.slot.column != column {
                engine.disconnectNodeOutput(current.filter)
                engine.connect(current.filter, to: columnMixers[column], format: current.format)
            }
            external?.slot = slot
            return
        }
        detachExternal()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
        // Fil de rendu : lecture du tampon circulaire, ni verrou ni allocation. Le mélangeur de la colonne convertit la fréquence.
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, output in
            let buffers = UnsafeMutableAudioBufferListPointer(output)
            guard buffers.count >= 2, let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                let right = buffers[1].mData?.assumingMemoryBound(to: Float.self)
            else { return noErr }
            ring.read(left: left, right: right, frames: Int(frameCount))
            return noErr
        }
        let filter = Self.makeFilter()
        applyFilter(of: slot, to: filter)
        engine.attach(node)
        engine.attach(filter)
        // De la source vers la sortie : un nœud n'est tenu pour branché que si sa chaîne l'est quand elle rejoint le graphe.
        engine.connect(node, to: filter, format: format)
        engine.connect(filter, to: columnMixers[column], format: format)
        external = (node, filter, ring, format, slot)
        do { try startEngineIfNeeded() } catch { log.error("Pont audio : moteur à l'arrêt : \(error.localizedDescription)") }
        observeConfigurationChanges()
    }

    public func detachExternal() {
        guard let current = external else { return }
        engine.disconnectNodeOutput(current.filter)
        engine.disconnectNodeOutput(current.node)
        engine.detach(current.node)
        engine.detach(current.filter)
        external = nil
    }

    public func state(of pad: Pad.ID) -> PlaybackState { voices[pad]?.state ?? .idle }

    public func duration(of pad: Pad.ID) -> TimeInterval { entries[pad]?.timing.duration ?? 0 }

    /// Rend `frames` trames en mode hors ligne ; renvoie des échantillons stéréo entrelacés.
    public func renderOffline(frames: Int) async throws -> [Float] {
        guard let offline else { throw AudioEngineError.notOffline }
        // Laisse AVAudioPlayerNode prendre en compte les play() / pause() en attente :
        // sans cela, un départ peut arriver un bloc de rendu trop tard.
        try await Task.sleep(for: .milliseconds(20))
        try startEngineIfNeeded()
        var result: [Float] = []
        result.reserveCapacity(frames * 2)
        var remaining = frames
        while remaining > 0 {
            // Un fondu d'arrêt est en cours : petits blocs (64 trames) pour que le volume suive la courbe de près.
            let fading = voices.values.contains { $0.offlineFade != nil }
            let count = AVAudioFrameCount(min(remaining, fading ? 64 : Int(offline.maxFrames)))
            for voice in voices.values {
                if let fade = voice.offlineFade { voice.player.volume = fade.startVolume * StopFade.gain(elapsed: fade.elapsed) }
            }
            guard try engine.renderOffline(count, to: offline.buffer) == .success,
                let channels = offline.buffer.floatChannelData
            else { throw AudioEngineError.renderFailed }
            for i in 0..<Int(offline.buffer.frameLength) {
                result.append(channels[0][i])
                result.append(channels[1][i])
            }
            remaining -= Int(count)
            for voice in voices.values {
                guard var fade = voice.offlineFade else { continue }
                fade.elapsed += Double(count) / offline.format.sampleRate
                if fade.elapsed >= StopFade.duration {
                    voice.player.stop()
                    voice.player.volume = 1
                    voice.offlineFade = nil
                } else {
                    voice.offlineFade = fade
                }
            }
        }
        return result
    }

    // MARK: - Chargement

    /// Charge un son et le range ; une erreur est notée au journal sans bloquer les autres.
    private func loadEntry(_ id: Pad.ID, slot: FilterSlot, clip: AudioClip, directory: URL) {
        guard AudioClip.isSafeFileName(clip.fileName) else {
            log.error("Nom de fichier refusé : \(clip.fileName)")
            return
        }
        do {
            entries[id] = try load(clip: clip, slot: slot, directory: directory)
        } catch {
            log.error("Son illisible \(clip.fileName) : \(error.localizedDescription)")
        }
    }

    /// Charge les sons en attente un par un. Entre deux sons, l'acteur laisse passer les autres demandes (appuis, volumes) :
    /// un appui n'attend jamais plus que le chargement d'un seul son.
    private func loadPending() async {
        while !pendingLoads.isEmpty {
            let item = pendingLoads.removeFirst()
            if entries[item.id] == nil, let loadDirectory {
                loadEntry(item.id, slot: item.slot, clip: item.clip, directory: loadDirectory)
            }
            await Task.yield()
        }
        loader = nil
    }

    /// Le son d'un pad, chargé à l'instant s'il attendait encore son tour.
    private func entryLoadingIfNeeded(_ pad: Pad.ID) -> Entry? {
        if let entry = entries[pad] { return entry }
        guard let index = pendingLoads.firstIndex(where: { $0.id == pad }), let loadDirectory else { return nil }
        let item = pendingLoads.remove(at: index)
        loadEntry(item.id, slot: item.slot, clip: item.clip, directory: loadDirectory)
        return entries[pad]
    }

    private func load(clip: AudioClip, slot: FilterSlot, directory: URL) throws -> Entry? {
        let file = try AVAudioFile(forReading: directory.appendingPathComponent(clip.fileName))
        let format = file.processingFormat
        let fileDuration = Double(file.length) / format.sampleRate
        var timing = ClipTiming(clip: clip, fileDuration: fileDuration)
        guard !timing.isEmpty else { return nil }

        guard fileDuration <= preloadLimit else {
            if clip.loops { timing = timing.withoutFadeOut }
            return Entry(slot: slot, clip: clip, timing: timing, format: format, source: .streamed(file))
        }

        guard let raw = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)) else {
            return nil
        }
        try file.read(into: raw)
        let source: Source?
        if clip.loops {
            // Le corps de la boucle n'a pas de fondu ; seule la première passe monte en fondu.
            let body = ClipRenderer.bake(raw, timing: timing.withoutFades, gainDB: 0)
            let intro = timing.fadeIn > 0 ? ClipRenderer.bake(raw, timing: timing.withoutFadeOut, gainDB: 0) : nil
            source = body.map { .buffered(intro: intro, body: $0) }
        } else {
            source = ClipRenderer.bake(raw, timing: timing, gainDB: 0).map { .buffered(intro: nil, body: $0) }
        }
        guard let source else { return nil }
        return Entry(slot: slot, clip: clip, timing: timing, format: format, source: source)
    }

    // MARK: - Voix

    private func voice(for pad: Pad.ID, entry: Entry) -> Voice {
        if let voice = voices[pad], voice.format == entry.format { return voice }
        dropVoice(pad)
        let voice = Voice(format: entry.format)
        engine.attach(voice.player)
        engine.attach(voice.gainNode)
        engine.connect(voice.player, to: voice.gainNode, format: entry.format)
        engine.connect(voice.gainNode, to: columnMixers[entry.column], format: entry.format)
        voice.gainNode.globalGain = Gain.engineDecibels(forPadGainDB: entry.clip.gainDB)
        applyFilter(of: entry.slot, to: voice.gainNode)
        voices[pad] = voice
        return voice
    }

    private func dropVoice(_ pad: Pad.ID) {
        guard let voice = voices.removeValue(forKey: pad) else { return }
        let wasActive = voice.state.isActive
        voice.generation = -1
        voice.envelopeTask?.cancel()
        voice.offlineFade = nil
        voice.player.stop()
        engine.detach(voice.player)
        engine.detach(voice.gainNode)
        if wasActive { continuation.yield(PlaybackEvent(pad: pad, state: .idle, duration: 0)) }
    }

    private func startVoice(_ pad: Pad.ID, entry: Entry, offset: TimeInterval) {
        do { try startEngineIfNeeded() } catch {
            log.error("Moteur audio indisponible : \(error.localizedDescription)")
            return
        }
        let voice = voice(for: pad, entry: entry)
        nextGeneration += 1
        voice.generation = nextGeneration
        voice.envelopeTask?.cancel()
        voice.offlineFade = nil  // un départ pendant un fondu d'arrêt : le fondu est abandonné, le volume est remis ci-dessous
        voice.player.stop()

        let now = ProcessInfo.processInfo.systemUptime
        voice.state = .playing(startedAt: now - offset)
        voice.player.volume = entry.isStreamed ? Float(entry.timing.envelope(at: offset)) : 1
        voice.gainNode.globalGain = Gain.engineDecibels(forPadGainDB: entry.clip.gainDB)
        schedule(entry, pad: pad, voice: voice, offset: offset)
        voice.player.play()
        if entry.isStreamed, entry.timing.fadeIn > 0 || entry.timing.fadeOut > 0 { runEnvelope(pad, timing: entry.timing, loops: entry.clip.loops, voice: voice) }
        emit(pad)
    }

    private func resumeVoice(_ pad: Pad.ID) {
        guard let voice = voices[pad], case .paused(let elapsed) = voice.state else { return }
        voice.player.play()
        voice.state = .playing(startedAt: ProcessInfo.processInfo.systemUptime - elapsed)
        emit(pad)
    }

    /// Arrête un son : l'état passe tout de suite à « arrêté » (interface, LED), mais le son descend à zéro en
    /// `StopFade.duration` avant que le lecteur ne soit coupé. Un son en pause ne sonne pas : arrêt net.
    private func stopVoice(_ pad: Pad.ID) {
        guard let voice = voices[pad], voice.state.isActive else { return }
        let wasSounding: Bool = if case .playing = voice.state { true } else { false }
        nextGeneration += 1
        voice.generation = nextGeneration  // invalide les callbacks de fin en attente
        voice.envelopeTask?.cancel()
        voice.state = .idle
        if wasSounding { beginFadeOut(pad, voice: voice) } else { voice.player.stop() }
        emit(pad)
    }

    private func beginFadeOut(_ pad: Pad.ID, voice: Voice) {
        let startVolume = voice.player.volume
        if offline != nil {
            // Pas d'horloge en rendu hors ligne : `renderOffline` fait avancer le fondu trame par trame.
            voice.offlineFade = (startVolume, 0)
            return
        }
        let generation = voice.generation
        let began = ProcessInfo.processInfo.systemUptime
        voice.envelopeTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, await self.stepFadeOut(pad, generation: generation, began: began, startVolume: startVolume)
                else { return }
                try? await Task.sleep(for: .milliseconds(4))
            }
        }
    }

    /// Une étape du fondu d'arrêt ; `false` quand il est fini (le lecteur est alors coupé) ou périmé (nouveau départ).
    private func stepFadeOut(_ pad: Pad.ID, generation: Int, began: TimeInterval, startVolume: Float) -> Bool {
        guard let voice = voices[pad], voice.generation == generation else { return false }
        let elapsed = ProcessInfo.processInfo.systemUptime - began
        guard elapsed < StopFade.duration else {
            voice.player.stop()
            voice.player.volume = 1  // remis pendant le silence : le mélangeur lisse les changements de volume, l'attaque du prochain départ resterait molle
            return false
        }
        voice.player.volume = startVolume * StopFade.gain(elapsed: elapsed)
        return true
    }

    private func finished(_ pad: Pad.ID, generation: Int) {
        guard let voice = voices[pad], voice.generation == generation, voice.state.isActive else { return }
        voice.envelopeTask?.cancel()
        voice.state = .idle
        emit(pad)
    }

    private func emit(_ pad: Pad.ID) {
        guard let voice = voices[pad] else { return }
        continuation.yield(PlaybackEvent(pad: pad, state: voice.state, duration: entries[pad]?.timing.duration ?? 0))
        if case .idle = voice.state { scheduleRelease(pad, generation: voice.generation) }
    }

    /// Le son de ce pad vient de s'arrêter : sa voix sera débranchée dans `idleVoiceLifetime`, s'il n'est pas relancé d'ici là.
    private func scheduleRelease(_ pad: Pad.ID, generation: Int) {
        guard let idleVoiceLifetime else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(idleVoiceLifetime))
            await self?.releaseIdleVoice(pad, generation: generation)
        }
    }

    private func releaseIdleVoice(_ pad: Pad.ID, generation: Int) {
        // Relancée (autre génération), en lecture, en pause ou encore dans son fondu d'arrêt : on n'y touche pas.
        guard let voice = voices[pad], voice.generation == generation, !voice.state.isActive, voice.offlineFade == nil else { return }
        dropVoice(pad)  // arrêtée : aucun événement de plus
    }

    // MARK: - Planification

    private func schedule(_ entry: Entry, pad: Pad.ID, voice: Voice, offset: TimeInterval) {
        let generation = voice.generation
        let player = voice.player
        let onEnd: @Sendable (AVAudioPlayerNodeCompletionCallbackType) -> Void = { [weak self] _ in
            Task { await self?.finished(pad, generation: generation) }
        }

        switch entry.source {
        case .buffered(let intro, let body):
            let rate = body.format.sampleRate
            let offsetFrames = Int(offset * rate)
            if !entry.clip.loops {
                if let rest = ClipRenderer.slice(body, fromFrame: offsetFrames) {
                    player.scheduleBuffer(rest, at: nil, options: [], completionCallbackType: .dataPlayedBack, completionHandler: onEnd)
                } else {
                    Task { self.finished(pad, generation: generation) }
                }
                return
            }
            let length = Int(body.frameLength)
            if let intro, offsetFrames < length, let rest = ClipRenderer.slice(intro, fromFrame: offsetFrames) {
                player.scheduleBuffer(rest, at: nil, options: [], completionHandler: nil)
            } else if length > 0, offsetFrames % length > 0,
                let rest = ClipRenderer.slice(body, fromFrame: offsetFrames % length)
            {
                player.scheduleBuffer(rest, at: nil, options: [], completionHandler: nil)
            }
            player.scheduleBuffer(body, at: nil, options: .loops, completionHandler: nil)

        case .streamed(let file):
            scheduleSegment(of: file, entry: entry, player: player, offset: offset, pad: pad, generation: generation)
        }
    }

    private func scheduleSegment(
        of file: AVAudioFile, entry: Entry, player: AVAudioPlayerNode, offset: TimeInterval, pad: Pad.ID, generation: Int
    ) {
        let rate = file.processingFormat.sampleRate
        let first = AVAudioFramePosition((entry.timing.start + offset) * rate)
        let last = AVAudioFramePosition(entry.timing.end * rate)
        guard last > first else {
            Task { self.finished(pad, generation: generation) }
            return
        }
        player.scheduleSegment(
            file, startingFrame: first, frameCount: AVAudioFrameCount(last - first), at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            Task { await self?.segmentEnded(pad, generation: generation) }
        }
    }

    private func segmentEnded(_ pad: Pad.ID, generation: Int) {
        guard let voice = voices[pad], voice.generation == generation, voice.state.isActive else { return }
        if let entry = entries[pad], entry.clip.loops, case .streamed(let file) = entry.source {
            scheduleSegment(of: file, entry: entry, player: voice.player, offset: 0, pad: pad, generation: generation)
        } else {
            finished(pad, generation: generation)
        }
    }

    /// Fondus d'un son lu en flux : le volume du lecteur suit l'enveloppe, 50 fois par seconde.
    private func runEnvelope(_ pad: Pad.ID, timing: ClipTiming, loops: Bool, voice: Voice) {
        let generation = voice.generation
        voice.envelopeTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(20))
                guard let self,
                    await self.updateEnvelope(pad, timing: timing, loops: loops, generation: generation)
                else { return }
            }
        }
    }

    private func updateEnvelope(_ pad: Pad.ID, timing: ClipTiming, loops: Bool, generation: Int) -> Bool {
        guard let voice = voices[pad], voice.generation == generation else { return false }
        guard case .playing(let startedAt) = voice.state else { return true }  // en pause : on attend
        let elapsed = ProcessInfo.processInfo.systemUptime - startedAt
        voice.player.volume = Float(timing.envelope(at: elapsed))
        return elapsed < timing.duration || loops
    }

    // MARK: - Moteur, sortie et reprise

    private func startEngineIfNeeded() throws {
        guard !engine.isRunning else { return }
        applyOutputDevice()
        engine.prepare()
        try engine.start()
    }

    private func applyOutputDevice() {
        guard offline == nil else { return }
        let device = selectedOutputUID.flatMap(AudioOutputDevices.deviceID(forUID:)) ?? AudioOutputDevices.defaultOutputDeviceID()
        guard let device else { return }
        do { try engine.outputNode.auAudioUnit.setDeviceID(device) } catch {
            log.error("Changement de sortie refusé : \(error.localizedDescription)")
        }
    }

    private func observeConfigurationChanges() {
        guard configurationObserver == nil, offline == nil else { return }
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            Task { await self?.rebuild() }
        }
    }

    /// Redémarre le moteur (changement ou perte de sortie) et reprend les sons là où ils en étaient.
    func rebuild() {
        let now = ProcessInfo.processInfo.systemUptime
        let snapshot: [(pad: Pad.ID, elapsed: TimeInterval, paused: Bool)] = voices.compactMap { id, voice in
            switch voice.state {
            case .idle: nil
            case .playing(let startedAt): (id, now - startedAt, false)
            case .paused(let elapsed): (id, elapsed, true)
            }
        }
        for id in Array(voices.keys) {
            guard let voice = voices.removeValue(forKey: id) else { continue }
            voice.generation = -1
            voice.envelopeTask?.cancel()
            voice.offlineFade = nil
            voice.player.stop()
            engine.detach(voice.player)
            engine.detach(voice.gainNode)
        }
        engine.stop()
        meters.reset()
        let format = offline?.format ?? engine.outputNode.inputFormat(forBus: 0)
        for mixer in columnMixers {
            engine.disconnectNodeOutput(mixer)
            engine.connect(mixer, to: engine.mainMixerNode, format: format)
        }
        Self.installMeters(on: columnMixers, meters: meters)  // le format a pu changer avec la sortie : la prise de mesure est reposée
        if let current = external {  // le pont audio suit le moteur sur la nouvelle sortie, avec son filtre
            engine.disconnectNodeOutput(current.filter)
            engine.connect(current.filter, to: columnMixers[current.slot.column], format: current.format)
            applyFilter(of: current.slot, to: current.filter)
        }
        do { try startEngineIfNeeded() } catch {
            log.error("Redémarrage du moteur impossible : \(error.localizedDescription)")
            for item in snapshot { continuation.yield(PlaybackEvent(pad: item.pad, state: .idle, duration: 0)) }
            return
        }
        for item in snapshot {
            guard let entry = entries[item.pad] else { continue }
            resume(item.pad, entry: entry, from: item.paused ? .paused(elapsed: item.elapsed) : .playing(startedAt: now - item.elapsed), now: now)
        }
    }

    /// Relance une voix là où elle en était (lecture ou pause). Une boucle reprend dans son tour courant.
    private func resume(_ pad: Pad.ID, entry: Entry, from state: PlaybackState, now: TimeInterval) {
        let elapsed: TimeInterval
        switch state {
        case .idle: return
        case .playing(let startedAt): elapsed = now - startedAt
        case .paused(let pausedAt): elapsed = pausedAt
        }
        let offset = entry.clip.loops ? elapsed.truncatingRemainder(dividingBy: max(entry.timing.duration, 0.001)) : elapsed
        startVoice(pad, entry: entry, offset: max(offset, 0))
        if case .paused = state { togglePause(pad) }
    }
}

extension PlaybackState {
    fileprivate var isPausedForSeek: Bool {
        if case .paused = self { true } else { false }
    }
}
