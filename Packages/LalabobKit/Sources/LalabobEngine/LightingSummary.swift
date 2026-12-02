import AppKit
import Foundation
import LalabobDMX
import LalabobModel
import Observation

/// Carte « Éclairage » du panneau de repos : ce que Lalabob sait de la lumière, selon le mode du spectacle.
/// - **Projecteurs** : l'état du boîtier USB-DMX, ce qui éclaire (Lalabob est la console, il le sait), et LightKey à fermer s'il est ouvert.
/// - **LightKey** : LightKey ouvert ou non, et combien de lumières sont reliées. Jamais « prêt » ni « écoute » : Lalabob ne
///   peut pas savoir si LightKey écoute « Lalabob Lumière » (ADR 0006).
/// Modèle pur : la vue (`App/IdleBar.swift`) ne fait qu'afficher ces lignes.
public struct LightingSummary: Equatable, Sendable {
    public enum Tone: Equatable, Sendable { case ok, active, neutral, warning }

    public struct Line: Equatable, Sendable, Identifiable {
        public let text: String
        public let tone: Tone
        public var id: String { text }

        public init(text: String, tone: Tone) {
            self.text = text
            self.tone = tone
        }
    }

    /// Ce qui éclaire en mode Projecteurs.
    public enum Lit: Equatable, Sendable {
        case black
        /// Un état joué, pad retrouvé : son titre.
        case pad(String)
        /// Un état joué sans pad connu (essai en blanc, pad supprimé…).
        case unnamed

        /// D'après la console : le pad joué (cherché dans toutes les grilles) et s'il y a un état joué.
        public init(activePad: UUID?, hasLook: Bool, in show: Show) {
            guard hasLook else {
                self = .black
                return
            }
            if let id = activePad {
                for grid in show.grids {
                    for column in grid.columns {
                        if let pad = column.slots.lazy.compactMap({ $0 }).first(where: { $0.id == id }) {
                            self = .pad(pad.title)
                            return
                        }
                    }
                }
            }
            self = .unnamed
        }
    }

    public let headline: String
    public let lines: [Line]

    // MARK: Projecteurs

    public static func projectors(status: DMXStatus, benchOpen: Bool, lit: Lit, lights: Int, lightKey: LightKeyState)
        -> LightingSummary
    {
        let box: Line =
            if benchOpen {
                Line(text: "Banc d'essai DMX ouvert", tone: .warning)
            } else {
                switch status {
                case .connected: Line(text: "Boîtier USB-DMX branché", tone: .ok)
                case .noDevice: Line(text: "Boîtier USB-DMX absent", tone: .warning)
                case .failed: Line(text: "Boîtier en erreur", tone: .warning)
                case .stopped: Line(text: "Signal arrêté", tone: .neutral)
                }
            }
        let now: Line =
            switch lit {
            case .black: Line(text: "Noir", tone: .neutral)
            case .pad(let title): Line(text: "Allumé : \(title)", tone: .active)
            case .unnamed: Line(text: "Lumière allumée", tone: .active)
            }
        let last =
            lightKey == .running
            ? Line(text: "Fermez LightKey : les deux enverraient à la barre", tone: .warning)
            : Line(text: count(lights), tone: .neutral)
        return LightingSummary(headline: "Projecteurs Lalabob", lines: [box, now, last])
    }

    // MARK: LightKey

    public static func lightKey(state: LightKeyState, lights: Int, paired: Int) -> LightingSummary {
        let app: Line =
            switch state {
            case .running: Line(text: "LightKey ouvert", tone: .ok)
            case .closed: Line(text: "LightKey fermé", tone: .warning)
            case .notInstalled: Line(text: "LightKey non installé", tone: .warning)
            }
        let links: String =
            if lights == 0 {
                "Aucune lumière"
            } else if paired >= lights {
                lights == 1 ? "1 lumière, reliée" : "\(lights) lumières, toutes reliées"
            } else {
                paired == 1 || paired == 0
                    ? "\(paired) lumière reliée sur \(lights)" : "\(paired) lumières reliées sur \(lights)"
            }
        return LightingSummary(headline: "LightKey", lines: [app, Line(text: links, tone: .neutral)])
    }

    // MARK: Comptes

    /// Pads de la grille qui ont une lumière, et ceux dont la lumière est reliée à LightKey.
    public static func counts(in grid: PadGrid) -> (lights: Int, paired: Int) {
        var lights = 0
        var paired = 0
        for column in grid.columns {
            for case let pad? in column.slots {
                guard let light = pad.light else { continue }
                lights += 1
                if light.isPaired { paired += 1 }
            }
        }
        return (lights, paired)
    }

    private static func count(_ lights: Int) -> String {
        lights == 0 ? "Aucune lumière" : lights == 1 ? "1 lumière" : "\(lights) lumières"
    }
}

// MARK: - LightKey ouvert ou fermé

/// Suit l'ouverture et la fermeture de LightKey, prévenu par macOS (aucune interrogation régulière).
/// Une seule pour l'app, posée dans l'environnement ; elle vit aussi longtemps que l'app.
@MainActor
@Observable
public final class LightKeyWatcher {
    public private(set) var state: LightKeyState
    @ObservationIgnored private let read: @MainActor () -> LightKeyState
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    /// `read` relit l'état (`HardwareProbe.live().lightKey` en vrai, un faux dans les tests).
    public init(read: @escaping @MainActor () -> LightKeyState) {
        self.read = read
        self.state = read()
    }

    /// La version réelle : lit l'état tout de suite et se met à l'écoute des apps qui s'ouvrent ou se ferment.
    public static func live() -> LightKeyWatcher {
        let watcher = LightKeyWatcher(read: HardwareProbe.live().lightKey)
        watcher.start()
        return watcher
    }

    public func refresh() {
        let new = read()
        if new != state { state = new }
    }

    private func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                    guard app?.bundleIdentifier == HardwareProbe.lightKeyBundleID else { return }
                    MainActor.assumeIsolated { self?.refresh() }
                })
        }
    }
}
