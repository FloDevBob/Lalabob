import Foundation

// Ambiances lumineuses animées (J14, 04/12/2026). Un état « Ambiance » joue un programme **calculé par Lalabob** (et non un
// programme de la barre) : feu de cheminée, orage, sous l'eau… Chaque projecteur bouge sans cesse, de son côté.
//
// Tout est une **fonction du temps** : `heads(at:count:)` ne garde aucun état et ne tire rien au sort (le « hasard » est un
// bruit calculé à partir du temps). Mêmes réglages et même instant donnent donc la même lumière : la console DMX l'appelle à
// chaque trame sur son propre fil, les tests vérifient des instants précis. Valeurs mises au point sur la maquette animée
// (https://claude.ai/artifact/6FtexLymEk12xPrBij4kNt).

/// Les ambiances proposées (choisies par la troupe le 04/12/2026).
public enum AmbianceKind: String, Codable, Sendable, CaseIterable {
    case fire, neon, storm, underwater, forest, sunset, heartbeat, inferno, dream, torch

    public var title: String {
        switch self {
        case .fire: "Feu de cheminée"
        case .neon: "Néon qui grésille"
        case .storm: "Orage"
        case .underwater: "Sous l'eau"
        case .forest: "Sous-bois"
        case .sunset: "Coucher de soleil"
        case .heartbeat: "Battement de cœur"
        case .inferno: "Enfer / volcan"
        case .dream: "Rêve / flash-back"
        case .torch: "Lampe torche"
        }
    }

    /// Les scènes d'impro où elle sert (aide à choisir).
    public var scenes: String {
        switch self {
        case .fire: "Veillée, chalet, Noël"
        case .neon: "Bar louche, motel, parking"
        case .storm: "Nuit d'orage, château hanté, naufrage"
        case .underwater: "Plongée, aquarium, sirènes"
        case .forest: "Forêt, conte, jungle"
        case .sunset: "Plage, romance, fin d'histoire"
        case .heartbeat: "Suspense, déclaration, opération"
        case .inferno: "Enfers, forge, dragon"
        case .dream: "Souvenir, rêve, paradis"
        case .torch: "Cave, enquête, cambriolage"
        }
    }

    /// Ce que fait la lumière, en une phrase.
    public var summary: String {
        switch self {
        case .fire: "Oranges et rouges qui vacillent chacun de leur côté, avec des flambées."
        case .neon: "Trois projecteurs fixes couleur néon, le quatrième a des faux contacts."
        case .storm: "Bleu nuit à peine visible, traversé d'éclairs blancs souvent doubles."
        case .underwater: "Bleus et turquoises en vagues lentes d'un projecteur à l'autre."
        case .forest: "Verts tachetés qui bougent, avec des trouées de soleil."
        case .sunset: "Dégradé très lent orange, rose puis violet, qui va et revient."
        case .heartbeat: "Rouge en double pulsation ; la vitesse règle le pouls."
        case .inferno: "Rouges profonds qui ondulent, avec des remontées orangées."
        case .dream: "Pastels qui dérivent très lentement autour des couleurs."
        case .torch: "Le noir et une seule lumière blanche qui se promène."
        }
    }
}

/// État « Ambiance » : une ambiance et ses réglages.
public struct AmbianceLook: Codable, Sendable, Equatable {
    public static let speedRange = 0.25...3.0
    public static let hueShiftRange = -60.0...60.0

    public var kind: AmbianceKind
    /// Intensité générale, 0 à 1.
    public var intensity: Double
    /// Vitesse, × 0,25 à × 3 (1 = l'allure de la maquette).
    public var speed: Double
    /// Agitation, 0 à 1 : l'ampleur du vacillement, la fréquence des éclairs…
    public var agitation: Double
    /// Décalage de teinte, −60° à +60°, pour un feu plus rouge ou une eau plus verte.
    public var hueShift: Double
    /// Saturation, 0 à 1 : 1 = les couleurs de l'ambiance telles quelles ; en baissant elles pâlissent ; 0 = blanc
    /// (le mouvement reste). Absente d'un fichier = 1.
    public var saturation: Double

    public init(
        kind: AmbianceKind, intensity: Double = 1, speed: Double = 1, agitation: Double = 0.6, hueShift: Double = 0,
        saturation: Double = 1
    ) {
        self.kind = kind
        self.intensity = intensity
        self.speed = speed
        self.agitation = agitation
        self.hueShift = hueShift
        self.saturation = saturation
    }

    private enum CodingKeys: String, CodingKey { case kind, intensity, speed, agitation, hueShift, saturation }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(AmbianceKind.self, forKey: .kind)
        intensity = try c.decode(Double.self, forKey: .intensity)
        speed = try c.decode(Double.self, forKey: .speed)
        agitation = try c.decode(Double.self, forKey: .agitation)
        hueShift = try c.decode(Double.self, forKey: .hueShift)
        saturation = try c.decodeIfPresent(Double.self, forKey: .saturation) ?? 1
    }

    /// Un projecteur à un instant : sa couleur et son intensité (0 à 1).
    public struct Head: Equatable, Sendable {
        public var color: LightColor
        public var intensity: Double
    }

    var isValid: Bool {
        intensity.isFinite && (0...1).contains(intensity) && speed.isFinite && Self.speedRange.contains(speed)
            && agitation.isFinite && (0...1).contains(agitation) && hueShift.isFinite && Self.hueShiftRange.contains(hueShift)
            && saturation.isFinite && (0...1).contains(saturation)
    }

    /// Les projecteurs `elapsed` secondes après le départ de l'ambiance, pour une barre de `count` projecteurs.
    public func heads(at elapsed: Double, count: Int) -> [Head] {
        let n = max(count, 0)
        let t = elapsed.isFinite ? max(elapsed, 0) : 0
        let a = Ambiance.unit(agitation)
        let level = Ambiance.unit(intensity)
        let paleness = Ambiance.unit(saturation)
        let ts = t * (speed.isFinite ? min(max(speed, Self.speedRange.lowerBound), Self.speedRange.upperBound) : 1)
        return (0..<n).map { index in
            // Position sur la barre, de 0 à 3 quelle que soit la barre (les formules ont été réglées sur 4 projecteurs).
            let pos = n > 1 ? Double(index) * 3 / Double(n - 1) : 1.5
            let (hue, saturation, value) = Ambiance.render(kind, head: Double(index), pos: pos, ts: ts, t: t, speed: speed, a: a)
            return Head(
                color: LightColor(hue: hue + (hueShift.isFinite ? hueShift : 0), saturation: saturation * paleness),
                intensity: Ambiance.unit(value) * level)
        }
    }
}

/// Les formules des ambiances. `ts` : temps à la vitesse réglée ; `a` : agitation ; renvoie teinte (°), saturation, intensité.
enum Ambiance {
    static func unit(_ x: Double) -> Double { x.isNaN ? 0 : min(max(x, 0), 1) }

    static func clamp(_ x: Double, _ low: Double, _ high: Double) -> Double { min(max(x, low), high) }

    /// Bruit pseudo-aléatoire 0…1 d'un nombre (toujours le même pour le même nombre).
    static func hash(_ n: Double) -> Double {
        let x = sin(n * 127.1 + 311.7) * 43758.5453
        return x - x.rounded(.down)
    }

    /// Bruit lissé 0…1 : varie doucement avec `x` ; `seed` donne une courbe différente par projecteur.
    static func noise(_ x: Double, _ seed: Double) -> Double {
        let i = x.rounded(.down), f = x - i, u = f * f * (3 - 2 * f), o = seed * 101.3
        return hash(i + o) * (1 - u) + hash(i + 1 + o) * u
    }

    /// Bruit à plusieurs échelles (lent + rapide), pour un vacillement naturel.
    static func fbm(_ x: Double, _ seed: Double) -> Double {
        noise(x, seed) * 0.6 + noise(x * 2.3, seed + 7) * 0.3 + noise(x * 5.1, seed + 13) * 0.1
    }

    static func gauss(_ x: Double, _ center: Double, _ width: Double) -> Double {
        exp(-((x - center) * (x - center)) / (2 * width * width))
    }

    /// Un éclair : départ net, décroissance rapide (assez lente pour être vue à 30 trames par seconde), fini en 0,8 s.
    static func flash(_ x: Double) -> Double { x < 0 || x > 0.8 ? 0 : exp(-x * 9) }

    static func render(_ kind: AmbianceKind, head h: Double, pos: Double, ts: Double, t: Double, speed: Double, a: Double)
        -> (Double, Double, Double)
    {
        switch kind {
        case .fire:
            let n = fbm(ts * 2.2, h * 3.1), m = noise(ts * 7, h * 5 + 1)
            var v = 0.62 + a * (0.38 * (n - 0.5) * 2 + 0.14 * (m - 0.5) * 2)
            v += a * 0.8 * max(0, noise(ts * 0.9, h + 40) - 0.72)  // flambée de temps en temps
            v = clamp(v, 0.07, 1)
            return (6 + 30 * clamp((v - 0.3) / 0.7, 0, 1), 1, v)  // plus c'est sombre, plus ça rougeoie

        case .neon:
            var v = 0.85
            if h == 2 {  // le projecteur en panne : des crises de faux contacts
                let bad = noise(ts * 0.6, 9) > 1 - 0.6 * a
                let w = (ts * 12).rounded(.down)
                let on = bad ? hash(w) > 0.45 : hash(w) <= 0.985
                v = on ? 0.85 : 0.04
            }
            return (315, 0.85, v)

        case .storm:
            let period = 4.0
            let slot = (ts / period).rounded(.down)
            var bolt = 0.0
            if hash(slot * 1.7) < 0.3 + 0.6 * a {
                let local = ts - slot * period - hash(slot * 2.9) * (period - 1)
                let side = hash(slot * 4.1) * 3  // l'éclair frappe plutôt d'un côté
                bolt = (flash(local) + 0.7 * flash(local - 0.17)) * exp(-((pos - side) * (pos - side)) / 2.5)
            }
            bolt = unit(bolt)
            return (222, 0.75 * (1 - bolt) + 0.05 * bolt, max(0.13 + 0.06 * noise(ts * 0.3, h), bolt))

        case .underwater:
            let hue = 192 + 18 * sin(ts * 0.4 + pos * 0.7) + 10 * (noise(ts * 0.5, h + 20) - 0.5)
            let v = 0.5 + 0.25 * sin(ts * 1.1 - pos * 0.9) + a * 0.25 * (fbm(ts * 0.8, h * 4) - 0.5) * 2
            return (hue, 0.85, clamp(v, 0.08, 1))

        case .forest:
            let v = clamp(0.32 + 0.45 * fbm(ts * 0.9, h * 6) + a * 0.25 * (noise(ts * 3.5, h * 11) - 0.5), 0.08, 1)
            let sun = v > 0.68 ? 60 * (v - 0.68) : 0  // les trouées de soleil tirent vers le jaune
            return (105 + 25 * (noise(ts * 0.2, h + 3) - 0.5) - sun, 0.8 - 0.35 * max(0, v - 0.65), v)

        case .sunset:
            let phase = clamp(0.5 - 0.5 * cos(2 * .pi * ts / 50) + (1.5 - pos) * 0.08, 0, 1)
            // orange (32°) → rose (−15°) → violet (−85°)
            let hue = phase < 0.5 ? 32 + (-15 - 32) * phase * 2 : -15 + (-85 + 15) * (phase - 0.5) * 2
            let saturation = phase < 0.5 ? 0.85 - 0.05 * phase * 2 : 0.8 - 0.1 * (phase - 0.5) * 2
            return (hue, saturation, 0.78 - 0.25 * phase + a * 0.1 * (noise(ts * 0.7, h) - 0.5))

        case .heartbeat:
            let s = speed.isFinite ? clamp(speed, AmbianceLook.speedRange.lowerBound, AmbianceLook.speedRange.upperBound) : 1
            let beat = (t * 62 * s / 60).truncatingRemainder(dividingBy: 1)  // 62 battements par minute à la vitesse 1
            let pulse = gauss(beat, 0.03, 0.035) + 0.75 * gauss(beat, 0.25, 0.04)
            let outer = pos < 0.5 || pos > 2.5
            return (352, 0.95, clamp(0.08 + 0.92 * pulse * (outer ? 1 - 0.5 * a : 1), 0, 1))

        case .inferno:
            let n = fbm(ts * 0.45, h * 2.2)
            return (2 + 22 * max(0, n - 0.55) / 0.45, 1, clamp(0.45 + 0.4 * n + a * 0.18 * (noise(ts * 2.5, h + 5) - 0.5), 0.1, 1))

        case .dream:
            let hue = ts * 8 + pos * 70 + 60 * noise(ts * 0.3, h)
            return (hue, 0.3 + 0.12 * a, clamp(0.55 + 0.2 * sin(ts * 0.5 + pos) + a * 0.1 * (noise(ts, h + 2) - 0.5), 0.1, 1))

        case .torch:
            let center = clamp(1.5 + 1.9 * (noise(ts * 0.35, 1) - 0.5) * 2 + a * 0.35 * (noise(ts * 6, 2) - 0.5), -0.3, 3.3)
            return (42, 0.18, exp(-((pos - center) * (pos - center)) / 0.45))
        }
    }
}
