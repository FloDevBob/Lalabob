import AppKit
import Foundation
import Observation

/// Ligne « Apple Music » de la carte « Contrôleur et audio » du panneau de repos.
/// N'affirme que ce que Lalabob sait : Music ouvert ou non, autorisation refusée, lecture en cours. Fermé, Music n'est un souci
/// que si la grille affichée en a besoin (grille Apple Music).
public enum AppleMusicSummary {
    /// - `access` : dernier état connu de l'accès à Music (une vérification explicite le met à jour ; un refus ne compte que Music ouvert).
    /// - `faderPercent` : volume réglé par le 9e fader de l'APC, `nil` s'il n'est pas utilisé.
    public static func line(
        running: Bool, access: MediaVolumeStatus, playing: Bool, needsMusic: Bool, faderPercent: Int?
    ) -> LightingSummary.Line {
        guard running else {
            return .init(text: "Apple Music fermé", tone: needsMusic ? .warning : .neutral)
        }
        switch access {
        case .notAuthorized: return .init(text: "Apple Music : à autoriser", tone: .warning)
        case .failed: return .init(text: "Apple Music : erreur", tone: .warning)
        case .running, .notRunning:
            let suffix = faderPercent.map { " · \($0) %" } ?? ""
            return playing
                ? .init(text: "Apple Music en lecture" + suffix, tone: .active)
                : .init(text: "Apple Music ouvert" + suffix, tone: .ok)
        }
    }
}

/// Suit l'ouverture et la fermeture d'une app (prévenu par macOS, aucune interrogation) ; sert ici pour Apple Music.
@MainActor
@Observable
public final class RunningAppWatcher {
    public private(set) var isRunning: Bool
    @ObservationIgnored private let bundleIdentifier: String
    @ObservationIgnored private let read: @MainActor () -> Bool
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    public init(bundleIdentifier: String, read: @escaping @MainActor () -> Bool) {
        self.bundleIdentifier = bundleIdentifier
        self.read = read
        self.isRunning = read()
    }

    /// La version réelle : lit l'état tout de suite et se met à l'écoute des apps qui s'ouvrent ou se ferment.
    public static func live(bundleIdentifier: String) -> RunningAppWatcher {
        let watcher = RunningAppWatcher(bundleIdentifier: bundleIdentifier) {
            !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
        }
        watcher.start()
        return watcher
    }

    /// Apple Music.
    public static func music() -> RunningAppWatcher { live(bundleIdentifier: MusicScripting.bundleIdentifier) }

    public func refresh() {
        let new = read()
        if new != isRunning { isRunning = new }
    }

    private func start() {
        let center = NSWorkspace.shared.notificationCenter
        let id = bundleIdentifier
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    guard app?.bundleIdentifier == id else { return }
                    MainActor.assumeIsolated { self?.refresh() }
                })
        }
    }
}
