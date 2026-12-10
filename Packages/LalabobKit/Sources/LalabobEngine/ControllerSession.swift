import ControllerDrivers
import Foundation
import LalabobMIDI
import LalabobModel
import Observation
import os

/// Relie un contrôleur physique à l'app : le détecte, le met en mode Programmeur, traduit ses appuis et
/// ses faders en commandes, et tient ses LED à jour avec l'écran.
///
/// Débrancher le contrôleur n'interrompt jamais le son : la session oublie le contrôleur, rien d'autre.
/// À rebranchement, elle refait la connexion complète (mode Programmeur, toutes les LED).
///
/// Une seule session pour toute l'app : elle est rattachée au spectacle de la fenêtre active (`attach`).
/// Changer de fenêtre renvoie toutes les LED ; aucun son d'une autre fenêtre n'est arrêté.
@MainActor
@Observable
public final class ControllerSession {
    private struct Active {
        var model: ControllerModel
        var driver: any ControllerDriver
        var source: MIDIPortID
        var destination: MIDIPortID
    }

    private struct Outgoing: Sendable {
        var destination: MIDIPortID
        var events: [MIDIEvent]
    }

    /// Banc d'essai de l'appairage lumière (inactif tant que sa fenêtre est fermée).
    public let bench = LightingTestBench()
    /// Réglages de couleur des LED par famille de contrôleur (Launchpad, APC), mémorisés d'un lancement à l'autre.
    public private(set) var ledSettingsByFamily: [String: LEDSettings]
    @ObservationIgnored private let defaults: UserDefaults
    static let settingsDefaultsKey = "ledSettings"
    /// Le 9e fader de l'APC règle le volume d'Apple Music (préférence de ce Mac, comme l'étalonnage des LED ; activé par défaut).
    public private(set) var isMusicVolumeEnabled: Bool
    /// Dernier volume envoyé à Apple Music (0 à 100), `nil` tant que rien n'est parti.
    public private(set) var musicVolume: Int?
    public private(set) var musicStatus: MediaVolumeStatus = .notRunning
    static let musicVolumeKey = "musicVolumeEnabled"
    @ObservationIgnored private var volumeRelay: MediaVolumeRelay?
    @ObservationIgnored private var mediaVolume: (any MediaVolumeControlling)?
    /// Le contrôleur branché, même sans spectacle ouvert (fenêtre d'accueil) ; `nil` si aucun.
    public private(set) var connectedModel: ControllerModel?
    /// Le spectacle qui reçoit les appuis et dont les LED reflètent la grille.
    public private(set) var attachedController: ShowController?
    @ObservationIgnored private let transport: any MIDITransport
    @ObservationIgnored private let outbox: AsyncStream<Outgoing>.Continuation
    /// File d'envoi vers « Lalabob Lumière » pour les faders (l'ordre des valeurs compte : la dernière doit gagner).
    @ObservationIgnored private let lightingOutbox: AsyncStream<MIDIEvent>.Continuation
    @ObservationIgnored private var lastLightFaderEvents: [Int: MIDIEvent] = [:]
    /// Dernière position connue de chaque fader physique, gardée d'une fenêtre à l'autre (prise en main progressive).
    @ObservationIgnored private var lastHardwareFaders: [Int: Double] = [:]
    /// Faders physiques reçus et pas encore appliqués : seule la dernière valeur de chaque fader compte. Une course de fader
    /// envoie des dizaines de messages par seconde ; les appliquer un par un faisait attendre les appuis derrière eux.
    @ObservationIgnored private var pendingFaders: [Int: (last: Double, path: ClosedRange<Double>)] = [:]
    /// 9e fader (Apple Music) reçu et pas encore appliqué.
    @ObservationIgnored private var pendingAuxiliaryFader: Double?
    @ObservationIgnored private var faderFlush: Task<Void, Never>?
    @ObservationIgnored private var lastFaderFlush: ContinuousClock.Instant?
    @ObservationIgnored private let log = Logger(subsystem: "fr.lalabob.app", category: "midi")
    @ObservationIgnored private var active: Active?
    @ObservationIgnored private var lastLEDs: [GridPosition: LEDState] = [:]
    /// Boutons « stop » déjà envoyés au contrôleur (`nil` : rien d'envoyé depuis la connexion).
    @ObservationIgnored private var lastStopColumns: Set<Int>?
    @ObservationIgnored private var lastBlinkingColumns: Set<Int> = []
    /// Shift tenu (APC) : les boutons de scène visent les grilles 9 à 16.
    @ObservationIgnored private var shiftHeld = false
    /// Ouverture différée de la vue « En cours » : Shift tenu `nowPlayingDelay` sans autre appui (Shift + bouton de scène
    /// pour les grilles 9 à 16 ne doit pas faire clignoter l'écran).
    @ObservationIgnored private var nowPlayingTimer: Task<Void, Never>?
    nonisolated static let nowPlayingDelay: Duration = .milliseconds(300)
    @ObservationIgnored private var lastGridButtons: [MIDIEvent]?
    /// La tâche qui vide la file d'envoi vers le contrôleur (on l'attend à la fermeture, voir `shutdown`).
    @ObservationIgnored private var outboxTask: Task<Void, Never>?
    @ObservationIgnored private var isShutDown = false
    /// Dernier état connu de chaque cue lumière (retour de LightKey), par canal (1 à 16) puis par case ; partagé par tous
    /// les spectacles ouverts. Chaque grille a son canal : la grille affichée ne lit que le sien.
    @ObservationIgnored private var lightStates: [Int: [GridPosition: LightState]] = [:]
    /// Canal (0 à 15) sur lequel chaque appui physique relayé est parti : le Note Off du relâchement part sur le même, même
    /// si la grille a changé entre-temps.
    @ObservationIgnored private var relayedPresses: [GridPosition: UInt8] = [:]

    /// Session rattachée à un seul spectacle (tests, aperçus).
    public convenience init(
        controller: ShowController, transport: any MIDITransport, defaults: UserDefaults = .standard,
        mediaVolume: (any MediaVolumeControlling)? = nil
    ) {
        self.init(transport: transport, defaults: defaults, mediaVolume: mediaVolume)
        attach(controller)
    }

    public init(transport: any MIDITransport, defaults: UserDefaults = .standard, mediaVolume: (any MediaVolumeControlling)? = nil) {
        self.transport = transport
        self.defaults = defaults
        self.isMusicVolumeEnabled = defaults.object(forKey: Self.musicVolumeKey) as? Bool ?? true
        self.ledSettingsByFamily =
            (defaults.data(forKey: Self.settingsDefaultsKey)
            .flatMap { try? JSONDecoder().decode([String: LEDSettings].self, from: $0) } ?? [:])
            .mapValues(\.clamped)

        // Une seule file d'envoi : les messages partent dans l'ordre où on les a produits.
        let (stream, continuation) = AsyncStream.makeStream(of: Outgoing.self, bufferingPolicy: .unbounded)
        self.outbox = continuation
        let log = self.log
        self.outboxTask = Task.detached {
            for await message in stream {
                do { try await transport.send(message.events, to: message.destination) } catch {
                    log.error("Envoi MIDI échoué : \(error.localizedDescription)")
                }
            }
        }

        let (lightingStream, lightingContinuation) = AsyncStream.makeStream(of: MIDIEvent.self, bufferingPolicy: .unbounded)
        self.lightingOutbox = lightingContinuation
        Task.detached {
            for await event in lightingStream {
                do { try await transport.sendLighting([event]) } catch {
                    log.error("Envoi vers LightKey échoué : \(error.localizedDescription)")
                }
            }
        }
        bench.send = { [weak self] events in self?.sendToLightKey(events) }
        self.mediaVolume = mediaVolume
        if let mediaVolume {
            self.volumeRelay = MediaVolumeRelay(target: mediaVolume, isEnabled: self.isMusicVolumeEnabled) { [weak self] status, percent in
                Task { @MainActor in self?.musicUpdated(status: status, percent: percent) }
            }
        }
    }

    @ObservationIgnored private var runner: Task<Void, Never>?

    /// Démarre la session pour toute la durée de l'app ; sans effet si elle tourne déjà.
    public func start() {
        guard runner == nil else { return }
        runner = Task { await run() }
    }

    /// Fait tourner la session ; s'arrête avec la tâche qui l'appelle (tests).
    public func run() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.watchTopology() }
            group.addTask { await self.watchInput() }
            group.addTask { await self.watchLEDs() }
            group.addTask { await self.watchStopButtons() }
            group.addTask { await self.watchGridButtons() }
            group.addTask { await self.watchLightingFeedback() }
        }
    }

    // MARK: - Étalonnage des LED

    /// Les réglages de couleur de ce contrôleur (ceux de sa famille ; le réglage conseillé tant qu'on n'y a pas touché).
    public func ledSettings(for model: ControllerModel) -> LEDSettings {
        ledSettingsByFamily[model.ledFamily] ?? .standard
    }

    /// Change les réglages de couleur d'un contrôleur : mémorisés, puis, s'il est branché, toutes ses LED sont renvoyées.
    public func setLEDSettings(_ settings: LEDSettings, for model: ControllerModel) {
        let settings = settings.clamped
        let previous = ledSettings(for: model)
        guard settings != previous else { return }
        ledSettingsByFamily[model.ledFamily] = settings
        if let data = try? JSONEncoder().encode(ledSettingsByFamily) { defaults.set(data, forKey: Self.settingsDefaultsKey) }
        if var current = active, current.model.ledFamily == model.ledFamily {
            current.driver = current.model.driver(settings: settings)
            active = current
            lastLEDs = [:]
            // En changeant de mode (palette ⇄ RVB), on repart d'une grille éteinte : un pad ne garde pas l'ancienne couleur.
            // Un simple réglage de curseur ne passe pas par là : pas de scintillement.
            if previous.usesRGB != settings.usesRGB { send(current.driver.connectionMessages) }
            pushLEDs()
        }
    }

    // MARK: - Fermeture

    /// À la fermeture de l'app : éteint toutes les LED du contrôleur (et ses boutons stop) et le remet dans son mode
    /// d'origine (le Launchpad quitte le mode Programmeur). Attend que tout soit parti ; ne coupe aucun son.
    /// Après cet appel, la session n'envoie plus rien au contrôleur.
    public func shutdown() async {
        guard !isShutDown else { return }
        faderFlush?.cancel()
        faderFlush = nil
        if let active {
            outbox.yield(Outgoing(destination: active.destination, events: active.driver.shutdownMessages))
        }
        isShutDown = true
        outbox.finish()
        await outboxTask?.value
        // CoreMIDI remet les messages au pilote USB de façon asynchrone : on lui laisse un instant avant de quitter.
        if active != nil { try? await Task.sleep(for: .milliseconds(80)) }
    }

    // MARK: - Volume d'Apple Music

    /// Active ou coupe le pilotage du volume d'Apple Music par le 9e fader.
    public func setMusicVolumeEnabled(_ enabled: Bool) {
        isMusicVolumeEnabled = enabled
        defaults.set(enabled, forKey: Self.musicVolumeKey)
        volumeRelay?.setEnabled(enabled)  // même file que les mouvements du fader : traité dans l'ordre
    }

    /// Vérifie la connexion à Apple Music en lisant son volume (sans rien changer) : met à jour l'état et le volume affichés.
    public func checkMusicConnection() async {
        guard let mediaVolume else { return }
        let status = await mediaVolume.status()
        guard status == .running else { return musicUpdated(status: status, percent: nil) }
        do {
            musicUpdated(status: .running, percent: try await mediaVolume.currentVolume())
        } catch MediaVolumeError.notAuthorized {
            musicUpdated(status: .notAuthorized, percent: nil)
        } catch {
            musicUpdated(status: .failed((error as? MediaVolumeError).map { if case .failed(let m) = $0 { m } else { "" } } ?? error.localizedDescription), percent: nil)
        }
    }

    private func musicUpdated(status: MediaVolumeStatus, percent: Int?) {
        musicStatus = status
        if let percent { musicVolume = percent }
    }

    // MARK: - Fenêtre active

    /// Rattache la session au spectacle d'une fenêtre (devenue active). Les LED sont toutes renvoyées.
    public func attach(_ controller: ShowController) {
        guard attachedController !== controller else { return }
        closeNowPlaying()
        attachedController?.lightPressHandler = nil
        attachedController?.lightNoteHandler = nil
        attachedController?.lightFaderHandler = nil
        attachedController = controller
        controller.lightPressHandler = { [weak self] position in self?.sendLightPress(at: position) }
        controller.lightNoteHandler = { [weak self] position, channel in self?.sendLightPress(at: position, channel: channel) }
        controller.lightFaderHandler = { [weak self] column, level in self?.sendLightFader(column: column, level: level) }
        controller.setConnectedController(active?.model)
        controller.seedHardwareFaders(lastHardwareFaders)
        controller.setLightStates(lightStates)
        lastLEDs = [:]
        lastStopColumns = nil
        lastGridButtons = nil
        pushLEDs()
        pushStopButtons()
        pushGridButtons()
    }

    /// Détache le spectacle d'une fenêtre qui se ferme (sans effet si ce n'est pas le spectacle rattaché).
    public func detach(_ controller: ShowController) {
        guard attachedController === controller else { return }
        closeNowPlaying()
        controller.lightPressHandler = nil
        controller.lightNoteHandler = nil
        controller.lightFaderHandler = nil
        controller.setConnectedController(nil)
        attachedController = nil
    }

    // MARK: - Branchements

    private func watchTopology() async {
        await refresh()
        for await _ in transport.changes { await refresh() }
    }

    private func refresh() async {
        let found = Self.findController(sources: await transport.sources(), destinations: await transport.destinations())
        if found?.source == active?.source, found?.destination == active?.destination { return }

        if let old = active {
            await transport.stopListening(to: old.source)
            closeNowPlaying()
            shiftHeld = false
            active = nil
            connectedModel = nil
            lastLEDs = [:]
            lastHardwareFaders = [:]  // au rebranchement, on ne sait plus où sont les faders
            attachedController?.seedHardwareFaders([:])
            attachedController?.setConnectedController(nil)
            bench.setController(nil)
            log.info("Contrôleur débranché : \(old.model.displayName)")
        }
        guard let found else { return }

        await transport.listen(to: found.source)
        let driver = found.model.driver(settings: ledSettings(for: found.model))
        active = Active(model: found.model, driver: driver, source: found.source, destination: found.destination)
        connectedModel = found.model
        lastLEDs = [:]
        lastStopColumns = nil
        lastGridButtons = nil
        send(driver.connectionMessages)
        pushLEDs()
        pushStopButtons()
        pushGridButtons()
        attachedController?.setConnectedController(found.model)
        bench.setController(found.model)
        log.info("Contrôleur connecté : \(found.model.displayName)")
    }

    /// Premier contrôleur reconnu parmi les ports : sa source (écoute) et sa destination (LED).
    /// Pour un Launchpad, le port « DAW » est écarté. Pur, donc testable.
    static func findController(
        sources: [MIDIPort], destinations: [MIDIPort]
    ) -> (model: ControllerModel, source: MIDIPortID, destination: MIDIPortID)? {
        for source in sources {
            guard let model = ControllerModel.detect(portName: source.name), model.isControlPort(named: source.name) else {
                continue
            }
            let candidates = destinations.filter {
                ControllerModel.detect(portName: $0.name) == model && model.isControlPort(named: $0.name)
            }
            // Même prise du périphérique (source et destination partagent leur groupe) ; sinon la première.
            let destination =
                candidates.first { source.groupID != 0 && $0.groupID == source.groupID } ?? candidates.first
            if let destination { return (model, source.id, destination.id) }
        }
        return nil
    }

    // MARK: - Entrées

    private func watchInput() async {
        for await message in transport.incoming {
            guard let active, message.source == active.source else { continue }
            LivePerformance.controllerMessageWaited(since: message.receivedAt)
            bench.record(.fromController, message.events)
            for event in message.events {
                let input = active.driver.interpret(event)
                if let input, input.cancelsNowPlayingDelay { nowPlayingTimer?.cancel() }
                switch input {
                case .padPressed(let position, let velocity) where velocity > 0 && attachedController?.nowPlaying != nil:
                    // Vue « En cours » : l'appui va au vrai pad (son ou morceau), rien vers LightKey.
                    bench.setControllerPad(position, pressed: true)
                    attachedController?.pressInNowPlaying(at: position)
                case .padPressed(let position, let velocity) where velocity > 0:
                    let signpost = LivePerformance.signposter.beginInterval("Appui pad")
                    defer { LivePerformance.signposter.endInterval("Appui pad", signpost) }
                    bench.setControllerPad(position, pressed: true)
                    // Une colonne lumière ne touche jamais au son ; une colonne mixte joue ce que son pad contient (son, cue,
                    // ou les deux) ; une colonne son ne touche jamais à la lumière. Sans spectacle rattaché : colonnes par défaut.
                    let press =
                        attachedController?.controllerPress(at: position)
                        ?? ShowController.ControllerPress(
                            playsSound: false, relaysLight: PadGrid.defaultLightColumns.contains(position.column))
                    if press.playsSound { attachedController?.pressFromController(at: position) }
                    if press.playsMusic { attachedController?.pressMusicFromController(at: position) }
                    if press.relaysLight { relayPad(position, pressed: true, driver: active.driver) }
                    if press.playsLight { attachedController?.pressLightFromController(at: position) }
                    attachedController?.pairingPress(at: position)
                case .padReleased(let position):
                    bench.setControllerPad(position, pressed: false)
                    // Le Note Off ne part que si le Note On a été relayé (`relayedPresses`) : on peut l'appeler pour toute case.
                    relayPad(position, pressed: false, driver: active.driver)
                case .columnStop(let column):
                    if attachedController?.nowPlaying != nil {
                        attachedController?.stopNowPlayingColumn(column)
                    } else {
                        attachedController?.stopColumn(column)
                    }
                case .auxiliaryFader(let value):
                    pendingAuxiliaryFader = value  // appliqué avec les autres faders (`flushFaders`)
                    scheduleFaderFlush()
                case .gridSelect(let index):
                    attachedController?.selectGrid(at: index + (shiftHeld ? 8 : 0))
                case .gridStep(let delta):
                    if let controller = attachedController { controller.selectGrid(at: controller.selectedGridIndex + delta) }
                case .shift(let pressed):
                    shiftHeld = pressed
                    pushGridButtons()
                    if pressed { scheduleNowPlaying() } else { closeNowPlaying() }
                case .columnFader(let column, let value):
                    lastHardwareFaders[column] = value
                    // Sur une colonne lumière, LightKey reçoit la valeur physique (et la retient comme dernier envoi) : un
                    // simple envoi, sans coût pour l'écran.
                    relayFader(column: column, value: value, driver: active.driver)
                    // Le spectacle, le son et l'écran ne suivent que la dernière valeur, au plus 60 fois par seconde.
                    // Les extrêmes du chemin parcouru servent à la prise en main (un fader passé par la valeur de l'écran).
                    let path = pendingFaders[column].map { min($0.path.lowerBound, value)...max($0.path.upperBound, value) } ?? value...value
                    pendingFaders[column] = (value, path)
                    scheduleFaderFlush()
                default:
                    break  // relâchement, messages inconnus
                }
            }
        }
    }

    // MARK: - Faders physiques

    /// Prévoit l'application des faders en attente : tout de suite après les messages déjà reçus (`Task.yield` laisse la
    /// file se vider, donc les valeurs intermédiaires se remplacent), et pas plus de 60 fois par seconde.
    private func scheduleFaderFlush() {
        guard faderFlush == nil else { return }
        let interval = Duration.seconds(LiveSmoothing.hardwareFaderInterval)
        let wait = lastFaderFlush.map { interval - (ContinuousClock.now - $0) } ?? .zero
        faderFlush = Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) } else { await Task.yield() }
            guard !Task.isCancelled else { return }
            self?.flushFaders()
        }
    }

    /// Applique la dernière valeur de chaque fader physique reçue depuis la fois précédente.
    func flushFaders() {
        faderFlush = nil
        lastFaderFlush = .now
        let faders = pendingFaders
        pendingFaders = [:]
        let auxiliary = pendingAuxiliaryFader
        pendingAuxiliaryFader = nil
        guard !isShutDown, !faders.isEmpty || auxiliary != nil else { return }
        let interval = LivePerformance.signposter.beginInterval("Faders appliqués")
        defer { LivePerformance.signposter.endInterval("Faders appliqués", interval) }
        for (column, fader) in faders.sorted(by: { $0.key < $1.key }) {
            // Un fader pas encore accroché (autre onglet) est ignoré : le volume ne saute pas.
            attachedController?.moveHardwareFader(column: column, value: fader.last, path: fader.path)
            if isLightColumn(column) { attachedController?.pairingFaderMoved(column: column) }
        }
        if let auxiliary { applyAuxiliaryFader(auxiliary) }
    }

    private func applyAuxiliaryFader(_ value: Double) {
        // Le lecteur Apple Music suit la cible ; pendant un de ses fondus, c'est lui qui écrit le volume.
        if let music = attachedController?.musicPlayer {
            music.faderMoved(percent: MediaVolumeRelay.percent(forFader: value))
            if music.isFading { return }
        }
        volumeRelay?.faderMoved(to: value)  // une seule file, dans l'ordre : la dernière position arrive en dernier
    }

    // MARK: - Lumière

    /// Tout ce qui part vers LightKey passe ici : une seule file (l'ordre est garanti) et le banc d'essai le note.
    private func sendToLightKey(_ events: [MIDIEvent]) {
        bench.record(.toLightKey, events)
        for event in events { lightingOutbox.yield(event) }
    }

    /// Canal MIDI (0 à 15) d'une colonne lumière de la grille affichée : celui de la grille (fiche 01), ou le canal commun pour
    /// une colonne lumière commune (fiche 01b). `nil` = « Sans canal » : rien ne part. Sans spectacle rattaché, canal 1.
    private func lightMIDIChannel(column: Int) -> UInt8? {
        guard let controller = attachedController else { return 0 }
        return controller.lightChannel(forColumn: column).map { UInt8($0 - 1) }
    }

    /// Le même message sur un autre canal (les pilotes produisent tout sur le canal 1).
    private static func onChannel(_ channel: UInt8, _ event: MIDIEvent) -> MIDIEvent {
        switch event {
        case let .noteOn(_, note, velocity): .noteOn(channel: channel, note: note, velocity: velocity)
        case let .noteOff(_, note, velocity): .noteOff(channel: channel, note: note, velocity: velocity)
        case let .controlChange(_, controller, value): .controlChange(channel: channel, controller: controller, value: value)
        case .systemExclusive: event
        }
    }

    /// Canal (1 à 16) d'un message reçu de LightKey (`nil` pour un SysEx).
    private static func channel(of event: MIDIEvent) -> Int? {
        switch event {
        case let .noteOn(channel, _, _), let .noteOff(channel, _, _), let .controlChange(channel, _, _): Int(channel) + 1
        case .systemExclusive: nil
        }
    }

    /// LightKey n'écoute que Lalabob (ADR 0006) : l'appui physique sur une colonne lumière lui est relayé,
    /// Note On à l'appui et Note Off au relâchement réel, sur le canal de la grille affichée.
    private func relayPad(_ position: GridPosition, pressed: Bool, driver: any ControllerDriver) {
        guard position.isValid else { return }
        let note = driver.note(for: position)
        if pressed {
            guard let channel = lightMIDIChannel(column: position.column) else {
                log.notice("Appui lumière non relayé : la grille affichée est « Sans canal »")
                return
            }
            relayedPresses[position] = channel
            sendToLightKey([.noteOn(channel: channel, note: note, velocity: 127)])
        } else if let channel = relayedPresses.removeValue(forKey: position) {
            sendToLightKey([.noteOff(channel: channel, note: note, velocity: 0)])
        }
    }

    /// Fader physique d'une colonne lumière : le même CC part vers LightKey, sur le canal de la grille (une valeur
    /// inchangée n'est pas répétée).
    private func relayFader(column: Int, value: Double, driver: any ControllerDriver) {
        // Mode DMX : le fader règle la console (`moveHardwareFader`), rien ne part vers LightKey.
        guard attachedController?.isDMXLighting != true else { return }
        guard isLightColumn(column), let channel = lightMIDIChannel(column: column),
            let event = driver.faderEvent(column: column, value: value).map({ Self.onChannel(channel, $0) }),
            lastLightFaderEvents[column] != event
        else { return }
        lastLightFaderEvents[column] = event
        sendToLightKey([event])
    }

    private func isLightColumn(_ column: Int) -> Bool {
        if let grid = attachedController?.currentGrid, grid.columns.indices.contains(column) {
            return grid.columns[column].kind == .light
        }
        return PadGrid.defaultLightColumns.contains(column)
    }

    private func watchLightingFeedback() async {
        for await events in transport.lightingFeedback {
            bench.recordFeedback(events)
            // Les notes du retour sont celles du contrôleur : même disposition que pour les appuis.
            let driver = active?.driver ?? (attachedController?.lastControllerModel ?? .apcMiniMK2).driver
            var changed = false
            for event in events {
                // Un CC de retour sur le numéro d'un fader lumière : LightKey a reconnu ce fader (mode d'appairage).
                // Seul le canal de cette colonne, dans la grille affichée, concerne l'appairage en cours.
                if case .controlChange = event,
                    case .columnFader(let column, _)? = driver.interpret(event) ?? ControllerModel.apcMiniMK2.driver.interpret(event),
                    Self.channel(of: event) == attachedController?.lightChannel(forColumn: column)
                {
                    attachedController?.faderFeedbackArrived(column: column)
                }
                guard let (channel, position, state) = driver.lightFeedback(for: event) else { continue }
                if channel == attachedController?.lightChannel(forColumn: position.column) {
                    attachedController?.lightFeedbackArrived(at: position)  // mode d'appairage : la case cible répond
                }
                guard lightStates[channel]?[position] != state else { continue }
                lightStates[channel, default: [:]][position] = state  // le dernier message gagne : une rafale identique ne change rien
                changed = true
            }
            if changed { attachedController?.setLightStates(lightStates) }
        }
    }

    /// Clic à l'écran sur un pad lumière : la note que le contrôleur aurait envoyée part sur
    /// « Lalabob Lumière », où LightKey a le même mapping que sur le contrôleur.
    /// `channel` (1 à 16) : imposé par la vue « Pads en cours » (canal de la grille de la lumière) ; sinon celui de la grille affichée.
    private func sendLightPress(at position: GridPosition, channel requested: Int? = nil) {
        guard let model = active?.model ?? attachedController?.lastControllerModel, position.isValid else {
            log.notice("Clic lumière ignoré : aucun contrôleur connu pour choisir la note")
            return
        }
        guard let channel = requested.map({ UInt8($0 - 1) }) ?? lightMIDIChannel(column: position.column) else {
            log.notice("Clic lumière ignoré : la grille affichée est « Sans canal »")
            return
        }
        let note = model.driver.note(for: position)
        sendToLightKey([.noteOn(channel: channel, note: note, velocity: 127)])
        Task {
            try? await Task.sleep(for: .milliseconds(100))  // durée d'un appui bref
            sendToLightKey([.noteOff(channel: channel, note: note, velocity: 0)])
        }
    }

    /// Fader d'une colonne lumière déplacé à l'écran : le CC que le contrôleur aurait envoyé part sur « Lalabob Lumière ».
    /// Un contrôleur sans fader (Launchpad) emprunte la correspondance de l'APC mini mk2, seul à en avoir ; sans aucun
    /// contrôleur connu, rien n'est envoyé (LightKey n'a rien à lier). Une valeur inchangée (sur 7 bits) n'est pas renvoyée.
    private func sendLightFader(column: Int, level: Double) {
        guard let model = active?.model ?? attachedController?.lastControllerModel else {
            log.notice("Fader lumière ignoré : aucun contrôleur connu pour choisir le CC")
            return
        }
        guard let channel = lightMIDIChannel(column: column) else {
            log.notice("Fader lumière ignoré : la grille affichée est « Sans canal »")
            return
        }
        guard let event = (model.driver.faderEvent(column: column, value: level)
            ?? ControllerModel.apcMiniMK2.driver.faderEvent(column: column, value: level)).map({ Self.onChannel(channel, $0) }),
            lastLightFaderEvents[column] != event
        else { return }
        lastLightFaderEvents[column] = event
        sendToLightKey([event])
    }

    // MARK: - Vue « En cours »

    private func scheduleNowPlaying() {
        nowPlayingTimer?.cancel()
        nowPlayingTimer = Task { [weak self] in
            try? await Task.sleep(for: Self.nowPlayingDelay)
            guard !Task.isCancelled, let self, self.shiftHeld, !self.isShutDown else { return }
            self.attachedController?.openNowPlaying()
        }
    }

    private func closeNowPlaying() {
        nowPlayingTimer?.cancel()
        nowPlayingTimer = nil
        attachedController?.closeNowPlaying()
    }

    // MARK: - LED

    private func watchStopButtons() async {
        for await _ in Observations({ [weak self] in
            (self?.attachedController?.stopButtonColumns, self?.attachedController?.blinkingStopColumns)
        }) { pushStopButtons() }
    }

    /// Allume en rouge les boutons « stop » des colonnes son (APC mini mk2) ; ceux des colonnes lumière restent éteints.
    /// Un bouton clignote tant qu'un son joue dans sa colonne (grille affichée). Ne renvoie que si quelque chose change.
    private func pushStopButtons() {
        guard let active, !isShutDown else { return }
        let columns = attachedController?.stopButtonColumns ?? []
        let blinking = attachedController?.blinkingStopColumns ?? []
        guard columns != lastStopColumns || blinking != lastBlinkingColumns else { return }
        lastStopColumns = columns
        lastBlinkingColumns = blinking
        send(active.driver.stopButtonMessages(litColumns: columns, blinkingColumns: blinking))
    }

    private func watchGridButtons() async {
        for await _ in Observations({ [weak self] in
            (self?.attachedController?.selectedGridIndex, self?.attachedController?.show.grids.count,
             self?.attachedController?.gridsWithPlayingSounds)
        }) {
            pushGridButtons()
        }
    }

    /// Allume le bouton de la grille affichée et fait clignoter ceux des grilles qui jouent (APC), ou les flèches possibles
    /// (Launchpad) ; ne renvoie que si ça change.
    private func pushGridButtons() {
        guard let active, !isShutDown, let controller = attachedController else { return }
        let messages = active.driver.gridButtonMessages(
            current: controller.selectedGridIndex, count: controller.show.grids.count, shiftHeld: shiftHeld,
            playingGrids: controller.gridsWithPlayingSounds)
        guard messages != lastGridButtons else { return }
        lastGridButtons = messages
        send(messages)
    }

    private func watchLEDs() async {
        for await _ in Observations({ [weak self] in self?.attachedController?.ledStates }) { pushLEDs() }
    }

    /// Envoie au contrôleur les LED qui ont changé depuis le dernier envoi.
    private func pushLEDs() {
        guard let active, !isShutDown, let desired = attachedController?.ledStates else { return }
        let changes = LEDPlanner.changes(from: lastLEDs, to: desired)
        guard !changes.isEmpty else { return }
        lastLEDs = desired
        send(active.driver.ledMessages(changes))
    }

    private func send(_ events: [MIDIEvent]) {
        guard let active, !events.isEmpty, !isShutDown else { return }
        outbox.yield(Outgoing(destination: active.destination, events: events))
    }
}

extension ControllerInput {
    /// Un appui qui empêche la vue « En cours » de s'ouvrir s'il arrive pendant le délai de Shift (bouton, pas un fader).
    var cancelsNowPlayingDelay: Bool {
        switch self {
        case .padPressed, .columnStop, .gridSelect, .gridStep: true
        default: false
        }
    }
}
