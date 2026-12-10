import Foundation
import LalabobDMX

/// Capsule d'état de l'en-tête (piste B, 29/11/2026) : un point de couleur par élément du matériel, dans l'ordre
/// sortie audio, contrôleur, lumière, Apple Music. Un clic ouvre le Centre de contrôle, qui détaille et règle chacun.
///
/// Vert = prêt, ambre = à regarder, rouge = problème, gris = inactif (rien d'attendu). N'affirme que ce que Lalabob sait :
/// rien sur LightKey au-delà d'« ouvert / fermé » (ADR 0006), rien sur la barre au-delà du boîtier (le DMX ne répond pas).
/// Modèle pur : la vue (`App/HeaderView.swift`) ne fait qu'afficher.
public struct HeaderStatus: Equatable, Sendable {
    public enum Tone: Int, Comparable, Sendable {
        case inactive, ready, attention, problem

        public static func < (lhs: Tone, rhs: Tone) -> Bool { lhs.rawValue < rhs.rawValue }

        /// Forme du repère : la couleur seule ne suffit pas (vert et ambre se confondent pour un daltonien).
        public enum Marker: Sendable, CaseIterable { case dot, triangle, cross, ring }

        public var marker: Marker {
            switch self {
            case .ready: .dot
            case .attention: .triangle
            case .problem: .cross
            case .inactive: .ring
            }
        }

        /// L'état en toutes lettres (infobulle, VoiceOver).
        public var word: String {
            switch self {
            case .ready: "prêt"
            case .attention: "à regarder"
            case .problem: "problème"
            case .inactive: "inactif"
            }
        }
    }

    public enum Kind: Sendable, CaseIterable {
        case output, controller, lighting, music
    }

    public struct Indicator: Equatable, Sendable, Identifiable {
        public let kind: Kind
        public let tone: Tone
        /// Nom de l'élément (« Sortie audio »).
        public let title: String
        /// Son état, en quelques mots (« MOTU M2 », « Aucun contrôleur »).
        public let detail: String
        public var id: Kind { kind }

        /// Infobulle : « Sortie audio : MOTU M2 ».
        public var help: String { "\(title) : \(detail)" }

        /// Infobulle avec l'état en toutes lettres : « Contrôleur : Aucun contrôleur (à regarder) ».
        public var statedHelp: String { "\(help) (\(tone.word))" }
    }

    /// Sortie audio du spectacle.
    public enum Output: Equatable, Sendable {
        case systemDefault
        case device(String)
        /// La sortie choisie n'est plus branchée : le son passe par la sortie par défaut.
        case disconnected
    }

    /// Lumière, selon le mode du spectacle.
    public enum Lighting: Equatable, Sendable {
        case projectors(DMXStatus, benchOpen: Bool, lightKeyRunning: Bool)
        /// `lights` : pads qui ont une lumière dans le spectacle (LightKey fermé n'est un souci que s'il y en a).
        case lightKey(LightKeyState, lights: Int)
    }

    public struct Music: Equatable, Sendable {
        public var running: Bool
        public var access: MediaVolumeStatus
        public var playing: Bool
        /// La grille affichée est une grille Apple Music : Music fermé devient un souci.
        public var needsMusic: Bool

        public init(running: Bool, access: MediaVolumeStatus, playing: Bool, needsMusic: Bool) {
            self.running = running
            self.access = access
            self.playing = playing
            self.needsMusic = needsMusic
        }
    }

    public let indicators: [Indicator]

    public init(output: Output, controllerName: String?, lighting: Lighting, music: Music) {
        indicators = [
            Self.output(output), Self.controller(controllerName), Self.lighting(lighting), Self.music(music),
        ]
    }

    public func indicator(_ kind: Kind) -> Indicator? { indicators.first { $0.kind == kind } }

    /// Le pire état, pour la capsule entière (un élément inactif compte comme prêt).
    public var worstTone: Tone { max(indicators.map(\.tone).max() ?? .ready, .ready) }

    /// Ce que lit VoiceOver sur la capsule.
    public var accessibilityLabel: String {
        let issues = indicators.filter { $0.tone >= .attention }.map(\.detail)
        return "État du matériel : " + (issues.isEmpty ? "tout est prêt" : issues.joined(separator: ", "))
    }

    // MARK: Règles

    private static func output(_ output: Output) -> Indicator {
        switch output {
        case .systemDefault: Indicator(kind: .output, tone: .ready, title: "Sortie audio", detail: "Sortie par défaut du Mac")
        case .device(let name): Indicator(kind: .output, tone: .ready, title: "Sortie audio", detail: name)
        case .disconnected:
            Indicator(
                kind: .output, tone: .problem, title: "Sortie audio", detail: "Sortie débranchée · son sur la sortie par défaut")
        }
    }

    private static func controller(_ name: String?) -> Indicator {
        if let name {
            Indicator(kind: .controller, tone: .ready, title: "Contrôleur", detail: "\(name) · connecté")
        } else {
            Indicator(kind: .controller, tone: .attention, title: "Contrôleur", detail: "Aucun contrôleur")
        }
    }

    private static func lighting(_ lighting: Lighting) -> Indicator {
        switch lighting {
        case .projectors(let status, let benchOpen, let lightKeyRunning):
            let (tone, detail): (Tone, String) =
                if benchOpen {
                    (.attention, "Banc d'essai DMX ouvert")
                } else {
                    switch status {
                    case .connected:
                        lightKeyRunning
                            ? (.attention, "Fermez LightKey : les deux enverraient à la barre")
                            : (.ready, "Boîtier USB-DMX branché")
                    case .noDevice: (.attention, "Boîtier USB-DMX absent")
                    case .failed: (.problem, "Boîtier USB-DMX en erreur")
                    case .stopped: (.inactive, "Signal arrêté")
                    }
                }
            return Indicator(kind: .lighting, tone: tone, title: "Projecteurs", detail: detail)
        case .lightKey(let state, let lights):
            let (tone, detail): (Tone, String) =
                switch state {
                case .running: (.ready, "LightKey ouvert")
                case .closed: (lights > 0 ? .attention : .inactive, "LightKey fermé")
                case .notInstalled: (lights > 0 ? .attention : .inactive, "LightKey non installé")
                }
            return Indicator(kind: .lighting, tone: tone, title: "Lumière", detail: detail)
        }
    }

    private static func music(_ music: Music) -> Indicator {
        let line = AppleMusicSummary.line(
            running: music.running, access: music.access, playing: music.playing, needsMusic: music.needsMusic,
            faderPercent: nil)
        let tone: Tone =
            switch line.tone {
            case .ok, .active: .ready
            case .neutral: .inactive
            case .warning: .attention
            }
        return Indicator(kind: .music, tone: tone, title: "Apple Music", detail: line.text)
    }
}
