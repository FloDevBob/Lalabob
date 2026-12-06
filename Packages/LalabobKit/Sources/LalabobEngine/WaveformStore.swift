import Foundation
import LalabobAudio
import LalabobModel

/// Formes d'onde calculées une fois puis gardées en mémoire et sur disque (caches de l'app).
/// La clé tient compte du **nom**, de la taille et de la date du fichier : un son remplacé est recalculé, mais le même son
/// rouvert depuis un autre dossier de travail ne l'est pas (avant le 06/12/2026, la clé contenait le chemin : chaque ouverture
/// recalculait tout dans un dossier neuf, et le cache grossissait sans fin).
public actor WaveformStore {
    public static let shared = WaveformStore(
        cacheDirectory: URL.cachesDirectory.appending(path: "Formes d'onde", directoryHint: .isDirectory))

    private let cacheDirectory: URL
    private var memory: [String: Waveform] = [:]

    public init(cacheDirectory: URL) {
        self.cacheDirectory = cacheDirectory
    }

    public func waveform(for url: URL, buckets: Int) throws -> Waveform {
        let key = try cacheKey(for: url, buckets: buckets)
        if let cached = memory[key] { return cached }
        let file = cacheDirectory.appending(path: key + ".json")
        if let data = try? Data(contentsOf: file), let cached = try? JSONDecoder().decode(Waveform.self, from: data) {
            memory[key] = cached
            return cached
        }
        let waveform = try Waveform.analyze(url, buckets: buckets)
        memory[key] = waveform
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(waveform).write(to: file, options: .atomic)
        return waveform
    }

    /// « v2 » : l'analyse des MP3 a été corrigée (longueur annoncée peu fiable) ; les formes d'onde déjà en cache, tronquées, sont ignorées.
    /// « v3 » : le nom du fichier remplace son chemin.
    private func cacheKey(for url: URL, buckets: Int) throws -> String {
        var url = url
        url.removeAllCachedResourceValues()  // taille et date relues sur le disque : un son remplacé change de clé
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let stamp = "v3|\(url.lastPathComponent)|\(values.fileSize ?? 0)|\(values.contentModificationDate?.timeIntervalSince1970 ?? 0)|\(buckets)"
        // FNV-1a 64 bits : stable d'un lancement à l'autre (contrairement à `hashValue`).
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in stamp.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}

extension ShowController {
    // MARK: - Réglages audio (inspecteur)

    /// Élagage borné au fichier (`fileDuration` : durée lue sur la forme d'onde).
    public func setTrim(at position: GridPosition, start: TimeInterval, end: TimeInterval, fileDuration: TimeInterval) {
        updateClip(at: position, actionName: "Élaguer") { $0 = $0.trimmed(start: start, end: end, fileDuration: fileDuration) }
    }

    public func setFades(at position: GridPosition, in fadeIn: TimeInterval, out fadeOut: TimeInterval) {
        updateClip(at: position, actionName: "Fondus", allowedWhenLocked: true) { $0 = $0.withFades(in: fadeIn, out: fadeOut) }
    }

    public func setLoops(at position: GridPosition, _ loops: Bool) {
        updateClip(at: position, actionName: "Boucle") { $0.loops = loops }
    }

    public func setRetrigger(at position: GridPosition, _ behavior: RetriggerBehavior) {
        updateClip(at: position, actionName: "Nouvel appui") { $0.retrigger = behavior }
    }

    /// Volume propre au pad (dB), validé (annulable). Le moteur le suit en direct, son en cours compris.
    /// Volume et fondus restent réglables verrouillé : ce sont des réglages de jeu (⌘Z, lui, reste refusé).
    public func setGain(at position: GridPosition, _ decibels: Double) {
        updateClip(at: position, actionName: "Volume", allowedWhenLocked: true) { $0 = $0.withGain(decibels) }
    }

    private func updateClip(
        at position: GridPosition, actionName: String, allowedWhenLocked: Bool = false, _ change: (inout AudioClip) -> Void
    ) {
        commit(actionName, allowedWhenLocked: allowedWhenLocked) { show, grid in
            guard position.isValid, var pad = show.grids[grid][position], var clip = pad.audio else {
                return false
            }
            change(&clip)
            pad.audio = clip
            show.grids[grid][position] = pad
            return true
        }
    }

    /// Forme d'onde du son d'un pad (`nil` si le fichier est absent ou illisible).
    public func waveform(for clip: AudioClip, buckets: Int = 600) async -> Waveform? {
        guard let audioDirectory else { return nil }
        return try? await WaveformStore.shared.waveform(for: audioDirectory.appending(path: clip.fileName), buckets: buckets)
    }
}

extension ShowController {
    /// « WAV · 44,1 kHz · stéréo » pour le son d'un pad, `nil` si le fichier est absent ou illisible.
    public func fileDescription(for clip: AudioClip) -> String? {
        guard let audioDirectory else { return nil }
        return AudioFileInfo.describe(audioDirectory.appending(path: clip.fileName))
    }
}
