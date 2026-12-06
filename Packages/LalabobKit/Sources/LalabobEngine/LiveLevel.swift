import Observation

/// Volume d'une colonne pendant un geste (fader physique ou à l'écran), avant qu'il soit écrit dans le spectacle
/// (`ShowController.liveLevels`). Un objet observable par colonne : bouger un fader ne redessine que sa carte.
@MainActor
@Observable
public final class LiveLevel {
    /// `nil` hors geste : le volume est celui du spectacle.
    public internal(set) var value: Double?

    init() {}
}
