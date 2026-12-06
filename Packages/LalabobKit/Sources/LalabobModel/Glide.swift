import Foundation

/// Glissement court et linéaire d'une valeur vers sa cible (volume d'une colonne, intensité et couleurs des projecteurs).
/// Un fader physique envoie beaucoup de valeurs, dont on ne garde que la dernière : sans glissement, le son ou la lumière
/// sauterait d'une valeur retenue à la suivante. Une nouvelle cible repart **de la valeur en cours** (jamais de saut),
/// et la vitesse reste celle d'un fader qu'on bouge en continu (linéaire : pas d'arrêt à chaque nouvelle cible).
/// Pure : la valeur est une fonction du temps, que le fil qui l'applique (moteur audio, sortie DMX) évalue lui-même.
public struct Glide: Equatable, Sendable {
    /// Valeur au début du glissement en cours.
    public private(set) var start: Double
    /// Valeur visée (la dernière reçue).
    public private(set) var target: Double
    /// Instant (secondes, horloge de l'appelant) où le glissement en cours a commencé.
    public private(set) var began: TimeInterval
    /// Durée d'un glissement complet (secondes). 0 = la valeur suit la cible sans délai.
    public let duration: TimeInterval

    public init(value: Double, duration: TimeInterval) {
        start = value
        target = value
        began = 0
        self.duration = duration.isFinite ? max(duration, 0) : 0
    }

    /// Valeur à l'instant `time`.
    public func value(at time: TimeInterval) -> Double {
        guard duration > 0, start != target, time.isFinite else { return target }
        let progress = (time - began) / duration
        guard progress < 1 - Self.tolerance else { return target }  // arrondi des horloges : la fin est la cible exacte
        return start + (target - start) * max(progress, 0)
    }

    /// Vrai quand la valeur a rejoint sa cible : il n'y a plus rien à appliquer.
    public func isSettled(at time: TimeInterval) -> Bool {
        start == target || duration == 0 || !time.isFinite || (time - began) / duration >= 1 - Self.tolerance
    }

    private static let tolerance = 1e-9

    /// Nouvelle cible, rejointe en `duration` depuis la valeur en cours. Une cible identique ne relance rien.
    public mutating func retarget(_ newTarget: Double, at time: TimeInterval) {
        guard newTarget.isFinite, newTarget != target else { return }
        start = value(at: time)
        target = newTarget
        began = time
    }

    /// Place la valeur sans glissement (ouverture d'un spectacle, changement de sortie audio, réglage d'un test).
    public mutating func jump(to value: Double) {
        guard value.isFinite else { return }
        start = value
        target = value
    }
}

/// Durées de lissage des gestes en direct, réunies ici pour être ajustées après un essai sur le vrai matériel.
public enum LiveSmoothing {
    /// Volume d'une colonne (moteur audio) : assez court pour ne pas paraître en retard, assez long pour qu'aucun saut ne claque.
    public static let columnLevel: TimeInterval = 0.06
    /// Fader **Général** des projecteurs (intensité).
    public static let lightIntensity: TimeInterval = 0.15
    /// Fader **Couleurs** des projecteurs (rotation des teintes).
    public static let lightColors: TimeInterval = 0.2
    /// Poignée du fader à l'écran quand la valeur vient d'ailleurs (fader physique, double-clic) ; un glisser à la souris suit sans délai.
    public static let screen: TimeInterval = 0.06
    /// Plus petit écart entre deux applications des faders physiques : on ne garde que la dernière valeur de chaque fader.
    public static let hardwareFaderInterval: TimeInterval = 1.0 / 60
    /// Immobilité du fader au-delà de laquelle le volume est écrit dans le spectacle (pendant le geste, seuls le son,
    /// la lumière et la carte du fader suivent : la grille n'est pas redessinée à chaque valeur).
    public static let levelSettle: TimeInterval = 0.15
}
