import Observation

/// Volume ou filtre d'une colonne pendant un geste (fader, potard, retour au neutre), avant qu'il soit écrit dans le
/// spectacle (`ShowController.liveLevels`, `liveFilters`). Un objet observable par colonne : seul le réglage qui bouge se
/// redessine.
@MainActor
@Observable
public final class LiveLevel {
    /// `nil` hors geste : la valeur est celle du spectacle.
    public internal(set) var value: Double?

    init() {}
}
