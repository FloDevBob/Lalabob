import AppKit
import Foundation
import LalabobAudio
import LalabobModel
import Observation

/// La lecture des pads Apple Music (spec « Grilles Apple Music », étape 3). Music n'a qu'un lecteur : **un morceau à la fois**,
/// partagé par toutes les fenêtres.
///
/// - Appui sur un pad : lance son morceau (`play … with once` : silence à la fin, Music n'enchaîne pas la suite).
/// - Ré-appui sur le pad qui joue : pause ; encore : reprise.
/// - Un autre pad pendant qu'un morceau joue : **fondu enchaîné** (le volume de Music descend, changement de morceau, il remonte).
/// - Stop de colonne : fondu de sortie ; « Tout arrêter » (Échap) : fondu court.
///
/// Le volume général de Music appartient au 9e fader de l'APC ; pendant un fondu, le fader change la cible au lieu d'écrire
/// lui-même (`faderMoved`). L'état publié chez le spectacle (`ShowController.applyMusicPlayback`) a la forme d'un son de Lalabob :
/// lueur, progression, LED et panneau du bas le suivent sans rien de plus.
@MainActor
@Observable
public final class MusicPlaybackCoordinator {
    @ObservationIgnored private let player: any MusicPlayerControlling
    /// Retrouve le morceau d'un pad dans la bibliothèque de ce Mac quand son identifiant n'y est pas (spectacle venu d'un autre Mac).
    public var resolver: MusicTrackResolver?

    /// Durée totale du fondu enchaîné (moitié pour descendre, moitié pour remonter).
    public var crossfadeDuration: TimeInterval = 1
    /// Fondu de sortie d'un stop de colonne.
    public var stopFadeDuration: TimeInterval = 1
    /// Fondu de sortie de « Tout arrêter » (Échap).
    public var stopAllFadeDuration: TimeInterval = 0.3
    /// Fréquence de lecture de l'état de Music (position, fin du morceau).
    public var pollInterval: Duration = .milliseconds(250)
    /// Intervalle entre deux pas de volume pendant un fondu (10 par seconde : Music n'en suit pas davantage).
    public var rampStep: TimeInterval = 0.1
    /// Un pas de volume plus lent que ceci : Music traîne, le fondu est abandonné (le stop part tout de suite).
    public var slowStepLimit: TimeInterval = 0.5
    /// Stop vérifié : essais d'arrêt (chacun suivi d'une lecture de l'état) avant de passer au plan B.
    public var stopAttempts = 3
    public var stopRetryDelay: TimeInterval = 0.3
    /// Plan B : Music n'a pas voulu s'arrêter. Le son est coupé, puis l'arrêt est réessayé toutes les `rescueInterval`
    /// secondes, `rescueAttempts` fois.
    public var rescueInterval: TimeInterval = 1
    public var rescueAttempts = 10
    /// Plan B en cours : Music ne s'est pas encore arrêté (son coupé). Le panneau peut l'afficher.
    public private(set) var isRescuing = false

    /// **Pont audio** (ADR 0011) : le son de Music est capté (Music devient muet) et joué par Lalabob dans la colonne du morceau
    /// (fader, filtre, vumètre, sortie de Lalabob ; fondus lissés). Désactivé par défaut ; mémorisé sur ce Mac.
    public private(set) var isBridgeEnabled: Bool
    /// La capture tourne : le son du morceau passe par Lalabob.
    public private(set) var isBridging = false
    /// Pourquoi le pont n'a pas pu servir (affiché dans le panneau) ; `nil` si tout va bien.
    public private(set) var bridgeProblem: String?
    /// Une autre app de capture est ouverte (Audio Hijack…) : avertissement affiché dans le panneau, le pont démarre quand même.
    public private(set) var bridgeWarning: String?
    /// Le tampon entre la capture et le moteur.
    @ObservationIgnored public let ring = AudioRingBuffer(capacity: 32_768, latencyFrames: 2_048)  // ≈ 43 ms d’avance à 48 kHz
    @ObservationIgnored private let capture: any MusicAudioCapturing
    @ObservationIgnored private let musicPID: @MainActor () -> pid_t?
    @ObservationIgnored private let runningBundleIDs: @MainActor () -> [String]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var bridgeRate: Double = 48_000
    @ObservationIgnored private var bridgeStartedAt: TimeInterval = 0
    /// Ce que la capture a trouvé (fréquences, entrées sautées) : affiché pour le diagnostic.
    public private(set) var bridgeInfo: ProcessAudioBridge.Info?
    /// La sortie du spectacle qui va jouer (avant que `owner` soit posé, au premier appui).
    @ObservationIgnored private var pendingOwnerOutput: String?
    /// Dernière opération sur la capture (démarrer, arrêter, relancer). Chacune attend la précédente : sans cela, couper l'option
    /// pendant qu'une capture s'installe passait avant elle, et la capture démarrait quand même (Music muet, option coupée).
    @ObservationIgnored private var bridgeChain: Task<Bool, Never>?
    /// Coupures et sauts du tampon depuis le démarrage du pont : chacun s'entend (diagnostic).
    public var bridgeGlitches: (underruns: Int, skips: Int) { (ring.underruns, ring.skips) }
    static let bridgeDefaultsKey = "musicBridgeEnabled"
    /// Délais de sécurité du pont : grâce au démarrage, capture muette (plus rien d'écrit), son resté silencieux.
    public var bridgeGrace: TimeInterval = 2
    public var bridgeStaleLimit: TimeInterval = 1.5
    public var bridgeSilenceLimit: TimeInterval = 4

    public private(set) var currentPad: Pad.ID?
    public private(set) var state: MusicPlayerState = .stopped
    public private(set) var isFading = false

    @ObservationIgnored private var currentTrackID: String?
    /// Instant (uptime) du dernier départ, et lectures de suite qui disent le morceau fini (voir `poll`).
    @ObservationIgnored private var startedAt: TimeInterval = 0
    @ObservationIgnored private var endReadings = 0
    /// Délai après un départ pendant lequel une fin annoncée par Music n'est pas crue.
    public var startGrace: TimeInterval = 1.5
    @ObservationIgnored private var duration: TimeInterval = 0
    @ObservationIgnored private var position: TimeInterval = 0
    /// Volume demandé par le 9e fader (0 à 100), `nil` tant qu'il n'a pas bougé.
    @ObservationIgnored private var faderTarget: Int?
    /// Dernier volume « plein » connu (pour ne jamais rester à 0 après un fondu interrompu).
    @ObservationIgnored private var lastFullVolume = 100
    @ObservationIgnored private weak var owner: ShowController?
    @ObservationIgnored private var transition: Task<Void, Never>?
    @ObservationIgnored private var polling: Task<Void, Never>?
    /// Chaque geste invalide les gestes précédents encore en cours (un appui rapide après un autre gagne).
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var rescueToken = 0

    public init(
        player: any MusicPlayerControlling, capture: any MusicAudioCapturing = ProcessAudioBridge(), defaults: UserDefaults = .standard,
        musicPID: @escaping @MainActor () -> pid_t? = {
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").first?.processIdentifier
        },
        runningBundleIDs: @escaping @MainActor () -> [String] = {
            NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
        }
    ) {
        self.player = player
        self.capture = capture
        self.defaults = defaults
        self.musicPID = musicPID
        self.runningBundleIDs = runningBundleIDs
        self.isBridgeEnabled = defaults.bool(forKey: Self.bridgeDefaultsKey)
        refreshCaptureConflicts()
    }

    /// Relit les apps ouvertes : une app de capture (Audio Hijack…) avec l'option active donne un avertissement.
    public func refreshCaptureConflicts() {
        bridgeWarning = isBridgeEnabled ? CaptureAppConflicts.warning(for: CaptureAppConflicts.names(in: runningBundleIDs())) : nil
    }

    // MARK: Pont audio

    /// Active ou coupe le pont audio. Activé pendant un morceau : le son bascule tout de suite dans sa colonne.
    public func setBridgeEnabled(_ enabled: Bool) {
        isBridgeEnabled = enabled
        defaults.set(enabled, forKey: Self.bridgeDefaultsKey)
        bridgeProblem = nil
        refreshCaptureConflicts()
        Task {
            await onBridgeLane { [self] in
                guard enabled else {
                    await stopBridgeNow()
                    return false
                }
                guard await startBridgeNow() else { return false }
                if let pad = currentPad {
                    ring.setGain(1, overFrames: 0)
                    owner?.attachMusicBridge(ring, sampleRate: bridgeRate, pad: pad)
                }
                return true
            }
        }
    }

    /// Exécute `operation` quand les opérations précédentes sur la capture sont finies (une file, dans l'ordre des demandes).
    /// Chacune relit l'état au moment où elle s'exécute (option active ? capture en marche ?), pas au moment de la demande.
    @discardableResult
    private func onBridgeLane(_ operation: @escaping @MainActor () async -> Bool) async -> Bool {
        let previous = bridgeChain
        let task = Task { @MainActor in
            _ = await previous?.value
            return await operation()
        }
        bridgeChain = task
        return await task.value
    }

    /// Démarre la capture si l'option est active, à son tour dans la file ; `true` si le son passe par Lalabob.
    private func startBridge() async -> Bool {
        await onBridgeLane { [self] in await startBridgeNow() }
    }

    /// Défait la capture, à son tour dans la file.
    private func stopBridge(reason: String? = nil) async {
        await onBridgeLane { [self] in
            await stopBridgeNow(reason: reason)
            return false
        }
    }

    /// Démarre la capture si l'option est active ; `true` si le son passe par Lalabob. Refusée : Music joue directement.
    /// À n'appeler que dans la file (`onBridgeLane`).
    private func startBridgeNow() async -> Bool {
        guard isBridgeEnabled else { return false }
        if isBridging { return true }
        refreshCaptureConflicts()
        guard let pid = musicPID() else { return false }
        do {
            let info = try await capture.start(pid: pid, outputUID: pendingOwnerOutput ?? owner?.selectedOutputUID, into: ring)
            bridgeRate = info.sampleRate
            bridgeInfo = info
            isBridging = true
            bridgeStartedAt = ProcessInfo.processInfo.systemUptime
            bridgeProblem = nil
            return true
        } catch {
            bridgeProblem = "Le son de Music ne peut pas passer par Lalabob : autorisez l'enregistrement audio (Réglages Système › Confidentialité et sécurité). Music joue directement."
            return false
        }
    }

    /// Défait la capture : Music redevient audible tout seul (sa sortie n'est plus coupée). À n'appeler que dans la file.
    private func stopBridgeNow(reason: String? = nil) async {
        guard isBridging else { return }
        isBridging = false
        await capture.stop()
        owner?.detachMusicBridge()
        if let reason { bridgeProblem = reason }
    }

    /// La sortie du spectacle qui joue a changé : la capture redémarre sur l'horloge de la nouvelle sortie.
    public func outputChanged(to uid: String?, owner changed: ShowController) {
        guard isBridging, owner === changed else { return }
        pendingOwnerOutput = uid
        Task {
            await onBridgeLane { [self] in
                guard isBridging else { return false }  // l'option a été coupée entre-temps
                isBridging = false
                await capture.stop()
                ring.setGain(1, overFrames: 0)
                guard await startBridgeNow() else {
                    owner?.detachMusicBridge()  // relance impossible (ou option coupée) : Music joue directement
                    return false
                }
                if let pad = currentPad { owner?.attachMusicBridge(ring, sampleRate: bridgeRate, pad: pad) }
                return true
            }
        }
    }

    /// Fondu fait dans Lalabob (pont actif) : le gain du tampon glisse échantillon par échantillon, sans à-coup.
    private func bridgeFade(to gain: Float, over duration: TimeInterval) async {
        ring.setGain(gain, overFrames: Int(max(0, duration) * bridgeRate))
        if duration > 0 { try? await Task.sleep(for: .seconds(duration)) }
    }

    // MARK: Gestes

    /// Appui sur un pad Apple Music (contrôleur, double-clic, bouton du pad) — décision du 27/11/2026 : un morceau qui joue
    /// **s'arrête** (fondu de 1 s) ; en pause, il **reprend** ; arrêté, il **repart du début**.
    public func press(_ pad: Pad, owner: ShowController) {
        guard let track = pad.music else { return }
        if pad.id == currentPad, self.owner === owner {
            switch state {
            case .playing: return stopCurrent(fade: stopFadeDuration)
            case .paused: return resume()
            case .stopped: break
            }
        }
        start(padID: pad.id, track: track, owner: owner)
    }

    /// Pause / reprise (barre du bas, Espace) ; un morceau arrêté démarre.
    public func togglePause(_ pad: Pad, owner: ShowController) {
        guard let track = pad.music else { return }
        if pad.id == currentPad, self.owner === owner {
            switch state {
            case .playing: return pause()
            case .paused: return resume()
            case .stopped: break
            }
        }
        start(padID: pad.id, track: track, owner: owner)
    }

    /// Arrête le morceau de ce pad s'il est le morceau en cours (fondu de sortie).
    public func stop(padID: Pad.ID, fade: TimeInterval? = nil) {
        guard padID == currentPad else { return }
        stopCurrent(fade: fade ?? stopFadeDuration)
    }

    /// Arrête le morceau en cours, quel qu'il soit (« Tout arrêter »).
    public func stopAll() {
        guard currentPad != nil else { return }
        stopCurrent(fade: stopAllFadeDuration)
    }

    /// Le 9e fader a bougé (0 à 100) : c'est la cible des fondus. Pendant un fondu, l'appelant ne doit pas écrire le volume
    /// lui-même (`isFading`) : le fondu rejoint la nouvelle cible.
    public func faderMoved(percent: Int) {
        faderTarget = max(0, min(percent, 100))
        if percent > 0 { lastFullVolume = percent }
    }

    /// Déplace la lecture dans le morceau en cours (barre de position du panneau du bas).
    public func seek(padID: Pad.ID, to seconds: TimeInterval) {
        guard padID == currentPad, seconds.isFinite else { return }
        let target = max(0, min(seconds, duration > 0 ? duration : seconds))
        Task {
            try? await player.seek(to: target)
            position = target
            publish()
        }
    }

    // MARK: Transitions

    private func start(padID: Pad.ID, track: MusicTrackRef, owner: ShowController) {
        generation += 1
        let gen = generation
        transition?.cancel()
        let previousPad = currentPad
        let previousOwner = self.owner
        let wasPlaying = state == .playing
        pendingOwnerOutput = owner.selectedOutputUID
        transition = Task {
            guard await player.isRunning() else {
                owner.showMusicNotice("Apple Music est fermé : ouvrez Music sur ce Mac pour jouer ce morceau.")
                return
            }
            let full = await fullVolume()
            let bridged = await startBridge()
            if wasPlaying {
                if bridged { await bridgeFade(to: 0, over: crossfadeDuration / 2) } else { await ramp(to: { 0 }, over: crossfadeDuration / 2, gen) }
            }
            guard gen == generation else { return }
            if bridged, !wasPlaying { ring.setGain(1, overFrames: 0) }
            // L'ancien pad s'éteint à l'écran et sur le contrôleur.
            if let previousPad { previousOwner?.applyMusicPlayback(PlaybackEvent(pad: previousPad, state: .idle, duration: 0)) }
            clear(publishing: false)
            var localID = resolver?.localID(for: track) ?? track.persistentID
            do {
                if !wasPlaying { try? await player.setVolume(full) }  // remet aussi le son coupé par un plan B
                var played = try await player.play(trackID: localID)
                if !played, let resolver, let found = await resolver.resolve(track), found != localID {
                    localID = found  // pas dans cette bibliothèque sous cet identifiant : retrouvé par ses informations
                    played = try await player.play(trackID: localID)
                }
                guard played else {
                    try? await player.setVolume(full)
                    owner.showMusicNotice("« \(track.title) » n'est plus dans la bibliothèque de Music : remplacez le morceau.")
                    return
                }
            } catch {
                try? await player.setVolume(full)
                owner.showMusicNotice(Self.message(for: error))
                return
            }
            guard gen == generation else { return }
            currentPad = padID
            currentTrackID = localID
            startedAt = ProcessInfo.processInfo.systemUptime
            endReadings = 0
            duration = track.duration
            position = 0
            state = .playing
            self.owner = owner
            // Le son va dans la colonne de ce pad, si la capture tourne encore (l'option a pu être coupée pendant le fondu).
            if bridged, isBridging { owner.attachMusicBridge(ring, sampleRate: bridgeRate, pad: padID) }
            publish()
            startPolling()
            if wasPlaying {
                if bridged {
                    await bridgeFade(to: 1, over: crossfadeDuration / 2)
                } else {
                    await ramp(to: { [weak self] in self?.faderTarget ?? full }, over: crossfadeDuration / 2, gen)
                }
            }
        }
    }

    private func pause() {
        generation += 1
        transition?.cancel()
        transition = Task {
            do { try await player.pause() } catch { return }
            state = .paused
            publish()
        }
    }

    private func resume() {
        generation += 1
        transition?.cancel()
        transition = Task {
            do { try await player.resume() } catch { return }
            state = .playing
            publish()
        }
    }

    /// Stop (pad, colonne, Échap) : fondu de sortie, arrêt **vérifié** (Music relu après l'ordre), et plan B si Music ne
    /// s'arrête pas : le son est coupé tout de suite, l'arrêt est réessayé en arrière-plan, un bandeau le dit.
    private func stopCurrent(fade: TimeInterval) {
        generation += 1
        let gen = generation
        transition?.cancel()
        let wasPlaying = state == .playing
        let owner = self.owner
        // Le volume à rendre après l'arrêt vient de ce que Lalabob sait déjà : on ne redemande rien à Music avant le stop.
        let full = faderTarget ?? lastFullVolume
        transition = Task {
            if wasPlaying, fade > 0 {
                if isBridging { await bridgeFade(to: 0, over: fade) } else { await ramp(to: { 0 }, over: fade, gen) }
            }
            guard gen == generation else { return }
            let stopped = await stopVerified()
            guard gen == generation else { return }
            clear(publishing: true)  // on a demandé l'arrêt : le pad s'éteint, quoi que fasse Music
            if stopped {
                try? await player.setVolume(faderTarget ?? full)  // Music garde son volume pour la suite
            } else {
                await rescue(full: full, gen: gen, owner: owner)
            }
        }
    }

    /// Envoie le stop et relit l'état de Music ; recommence `stopAttempts` fois. `true` si Music ne joue plus.
    private func stopVerified() async -> Bool {
        for attempt in 0..<max(1, stopAttempts) {
            if attempt > 0 { try? await Task.sleep(for: .seconds(stopRetryDelay)) }
            do {
                try await player.stop()
            } catch {
                // Music ne répond pas (délai dépassé) ou refuse : plan B tout de suite, sans relire son état.
                return !(await player.isRunning())
            }
            if let snapshot = try? await player.snapshot(), snapshot.state != .playing { return true }
            if !(await player.isRunning()) { return true }  // Music fermé (ou quitté de force) : plus rien ne joue
        }
        return false
    }

    /// Plan B : Music joue encore malgré le stop. Le son est coupé (pont audio : dans Lalabob, sans attendre Music ;
    /// sinon volume de Music à 0), puis l'arrêt est réessayé ; un nouveau morceau lancé entre-temps l'emporte.
    private func rescue(full: Int, gen: Int, owner: ShowController?) async {
        rescueToken += 1
        let token = rescueToken
        isRescuing = true
        defer { if rescueToken == token { isRescuing = false } }
        if isBridging { ring.setGain(0, overFrames: 0) }  // le son passe par Lalabob : coupé sans attendre Music
        try? await player.mute()
        owner?.showMusicNotice("Apple Music ne répond pas : son coupé, l'arrêt est réessayé…")
        for _ in 0..<max(1, rescueAttempts) {
            try? await Task.sleep(for: .seconds(rescueInterval))
            guard gen == generation else { return }  // un autre geste a pris la main (il remet le volume)
            if await stopVerified() {
                guard gen == generation else { return }
                try? await player.setVolume(faderTarget ?? full)
                owner?.showMusicNotice("Apple Music est arrêté.")
                return
            }
        }
        guard gen == generation else { return }
        owner?.showMusicNotice(
            "Apple Music ne s'arrête pas : son coupé (volume de Music à 0). Arrêtez la lecture dans Music, ou quittez Music.")
    }

    /// Le volume « plein » d'où partent et où reviennent les fondus : celui du 9e fader, sinon celui de Music (jamais 0).
    private func fullVolume() async -> Int {
        if let faderTarget { return faderTarget }
        if let current = try? await player.volume(), current > 0, !isFading { lastFullVolume = current }
        return lastFullVolume
    }

    /// Fait glisser le volume de Music vers `target` (relu à chaque pas : le 9e fader peut la changer) en `duration` secondes.
    /// Calé sur l'horloge : si Music répond lentement, le fondu fait moins de pas mais dure toujours `duration` ; un pas
    /// plus lent que `slowStepLimit` l'abandonne (la suite, un stop par exemple, part sans attendre).
    private func ramp(to target: @escaping () -> Int, over duration: TimeInterval, _ gen: Int) async {
        let readStart = ProcessInfo.processInfo.systemUptime
        let start = (try? await player.volume()) ?? target()
        guard ProcessInfo.processInfo.systemUptime - readStart <= slowStepLimit else { return }  // Music traîne : pas de fondu
        isFading = true
        defer { if gen == generation { isFading = false } }
        let began = ProcessInfo.processInfo.systemUptime
        while gen == generation, !Task.isCancelled {
            let elapsed = ProcessInfo.processInfo.systemUptime - began
            let fraction = duration > 0 ? min(elapsed / duration, 1) : 1
            let value = Int((Double(start) + Double(target() - start) * fraction).rounded())
            let stepStart = ProcessInfo.processInfo.systemUptime
            try? await player.setVolume(value)
            if fraction >= 1 { break }
            if ProcessInfo.processInfo.systemUptime - stepStart > slowStepLimit { break }  // Music traîne : on n'attend plus
            try? await Task.sleep(for: .seconds(rampStep))
        }
    }

    // MARK: Suivi de Music

    private func startPolling() {
        polling?.cancel()
        polling = Task { [weak self] in
            while !Task.isCancelled {
                guard let interval = self?.pollInterval else { return }
                try? await Task.sleep(for: interval)
                guard let self, !Task.isCancelled else { return }
                await self.poll()
                if self.currentPad == nil { return }
            }
        }
    }

    private func poll() async {
        guard currentPad != nil, !isFading else { return }
        let gen = generation
        let expected = currentTrackID
        guard let snapshot = try? await player.snapshot() else { return }
        // Bug du 27/11/2026 : une réponse partie avant un autre geste (changement de morceau, pause…) et revenue après est
        // périmée ; la prendre au mot éteignait le nouveau pad alors que Music le jouait. On l'ignore.
        guard gen == generation, expected == currentTrackID, currentPad != nil else { return }
        // Fin du morceau, ou Music joue autre chose (quelqu'un a changé de morceau dans Music) : le pad s'éteint. Mais juste après
        // un départ, Music annonce encore un instant l'ancien morceau ou « arrêté » : on attend `startGrace`, et deux lectures
        // de suite qui le disent.
        if snapshot.state == .stopped || snapshot.trackID != currentTrackID {
            guard ProcessInfo.processInfo.systemUptime - startedAt > startGrace else { return }
            endReadings += 1
            if endReadings >= 2, snapshot.state == .stopped || !snapshot.trackID.isEmpty { clear(publishing: true) }
            return
        }
        endReadings = 0
        await checkBridgeHealth(position: snapshot.position, playing: snapshot.state == .playing)
        let drift = abs(snapshot.position - expectedPosition)
        let changed = snapshot.state != state
        position = snapshot.position
        state = snapshot.state
        if changed || drift > 0.5 { publish() }
    }

    /// Sécurité en scène (ADR 0011) : si la capture ne fournit plus rien, ou seulement du silence (morceau protégé ?), le pont est
    /// défait et Music redevient audible.
    private func checkBridgeHealth(position: TimeInterval, playing: Bool) async {
        guard isBridging, playing, ProcessInfo.processInfo.systemUptime - bridgeStartedAt > bridgeGrace else { return }
        if ring.secondsSinceLastWrite > bridgeStaleLimit {
            await stopBridge(reason: "La capture du son de Music s'est arrêtée : Music joue directement.")
        } else if position > bridgeSilenceLimit, ring.secondsSinceLastSound > bridgeSilenceLimit {
            let culprits = CaptureAppConflicts.names(in: runningBundleIDs())
            let cause = culprits.isEmpty
                ? "une autre app capte-t-elle Music, comme Audio Hijack ? morceau protégé ?"
                : "\(ListFormatter.localizedString(byJoining: culprits)) capte sans doute Music"
            await stopBridge(reason: "Le son de Music arrive muet dans Lalabob (\(cause)) : Music joue directement. Option désactivée.")
            isBridgeEnabled = false
            defaults.set(false, forKey: Self.bridgeDefaultsKey)
            refreshCaptureConflicts()  // le message nomme déjà l'app : pas d'avertissement en double
        }
    }

    /// La position que l'écran affiche en ce moment (d'après le dernier état publié).
    private var expectedPosition: TimeInterval {
        guard let pad = currentPad, case .playing(let startedAt)? = owner?.playback[pad]?.state else { return position }
        return ProcessInfo.processInfo.systemUptime - startedAt
    }

    private func publish() {
        guard let pad = currentPad else { return }
        let playbackState: PlaybackState =
            switch state {
            case .playing: .playing(startedAt: ProcessInfo.processInfo.systemUptime - position)
            case .paused: .paused(elapsed: position)
            case .stopped: .idle
            }
        owner?.applyMusicPlayback(PlaybackEvent(pad: pad, state: playbackState, duration: duration))
    }

    private func clear(publishing: Bool) {
        if publishing, let pad = currentPad { owner?.applyMusicPlayback(PlaybackEvent(pad: pad, state: .idle, duration: 0)) }
        polling?.cancel()
        polling = nil
        currentPad = nil
        currentTrackID = nil
        state = .stopped
        position = 0
    }

    private static func message(for error: any Error) -> String {
        switch error as? MediaVolumeError {
        case .notAuthorized: "macOS refuse à Lalabob l'accès à Music : Réglages Système › Confidentialité et sécurité › Automatisation."
        case .failed(let message): "Music a répondu par une erreur : \(message)"
        case nil: "Music a répondu par une erreur : \(error.localizedDescription)"
        }
    }
}
