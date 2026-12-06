import Foundation
import Synchronization

/// Dossiers de travail des spectacles ouverts (copie des sons à l'ouverture, copie neuve du spectacle d'entraînement).
///
/// Chaque spectacle efface le sien en se fermant, mais rien ne le fait quand on quitte l'app : relevé le 06/12/2026,
/// 197 dossiers pour 15 Go dans les caches. Au lancement, `purge` efface ceux qu'aucun spectacle ouvert dans ce lancement
/// n'utilise. Un dossier modifié récemment est laissé (un spectacle rouvert au lancement peut être en train de le remplir).
public final class WorkingFolders: Sendable {
    public static let shared = WorkingFolders()

    private let registered = Mutex<Set<String>>([])

    public init() {}

    /// Les deux dossiers parents gérés : sons des spectacles ouverts (caches), copies du spectacle d'entraînement (temporaire).
    public static var openShowsParent: URL { URL.cachesDirectory.appending(path: "Spectacles ouverts", directoryHint: .isDirectory) }
    public static var trainingParent: URL {
        FileManager.default.temporaryDirectory.appending(path: "Spectacle d'entraînement", directoryHint: .isDirectory)
    }

    /// Dossier utilisé par un spectacle ouvert dans ce lancement : jamais effacé par `purge`.
    public func register(_ folder: URL) {
        registered.withLock { _ = $0.insert(folder.standardizedFileURL.path) }
    }

    /// Ce que `purge` a effacé.
    public struct Report: Equatable, Sendable {
        public var folders = 0
        public var bytes: Int64 = 0
    }

    /// Efface les sous-dossiers de `parent` non enregistrés et inchangés depuis `minimumAge` secondes.
    @discardableResult
    public func purge(_ parent: URL, minimumAge: TimeInterval = 300, now: Date = .now, fileManager: FileManager = .default) -> Report {
        var report = Report()
        let keys: [URLResourceKey] = [.isDirectoryKey, .contentModificationDateKey]
        guard let children = try? fileManager.contentsOfDirectory(at: parent, includingPropertiesForKeys: keys) else { return report }
        let kept = registered.withLock { $0 }
        for child in children {
            guard let values = try? child.resourceValues(forKeys: Set(keys)), values.isDirectory == true,
                !kept.contains(child.standardizedFileURL.path)
            else { continue }
            let newest = Self.newestModification(in: child, fileManager: fileManager) ?? values.contentModificationDate ?? now
            guard now.timeIntervalSince(newest) >= minimumAge else { continue }
            let size = Self.size(of: child, fileManager: fileManager)
            if (try? fileManager.removeItem(at: child)) != nil {
                report.folders += 1
                report.bytes += size
            }
        }
        return report
    }

    /// La date la plus récente du dossier et de ses deux premiers niveaux (le dossier « Audio » d'un spectacle compris).
    private static func newestModification(in folder: URL, fileManager: FileManager) -> Date? {
        var dates: [Date] = []
        let key: Set<URLResourceKey> = [.contentModificationDateKey]
        if let date = try? folder.resourceValues(forKeys: key).contentModificationDate { dates.append(date) }
        for child in (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(key))) ?? [] {
            if let date = try? child.resourceValues(forKeys: key).contentModificationDate { dates.append(date) }
        }
        return dates.max()
    }

    private static func size(of folder: URL, fileManager: FileManager) -> Int64 {
        guard let enumerator = fileManager.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }
}

/// Caches des analyses (tempos, formes d'onde) dont la clé a changé : les anciennes entrées ne serviraient plus jamais.
/// Au lancement, un cache sans le bon numéro de version est vidé une fois, puis marqué.
public enum CacheVersions {
    /// Numéros en cours ; à augmenter quand la clé d'un cache change.
    public static let tempos = 2
    public static let waveforms = 3
    static let markerName = ".version"

    /// Vide les fichiers `.json` de `directory` si son numéro de version n'est pas `version`, puis l'écrit. Renvoie le nombre
    /// d'entrées effacées.
    @discardableResult
    public static func resetIfOutdated(_ directory: URL, version: Int, fileManager: FileManager = .default) -> Int {
        let marker = directory.appending(path: markerName)
        if let text = try? String(contentsOf: marker, encoding: .utf8), Int(text) == version { return 0 }
        var removed = 0
        for file in (try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        where file.pathExtension == "json" {
            if (try? fileManager.removeItem(at: file)) != nil { removed += 1 }
        }
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? String(version).write(to: marker, atomically: true, encoding: .utf8)
        return removed
    }
}
