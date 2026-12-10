import CoreGraphics
import Testing

@testable import LalabobDesign

/// Densité de la grille : quand la fenêtre est trop basse, les pads et la piste du fader rétrécissent (jusqu'à un
/// minimum lisible) pour que la grille, les cartes de volume et la barre du bas restent visibles sans défiler.
@Suite("Densité de la grille")
struct GridDensityTests {
    /// Hauteur totale occupée par la grille pour une densité donnée.
    private func total(_ density: GridDensity) -> CGFloat {
        8 * density.padHeight + density.faderTrackHeight + GridDensity.fixedHeight
    }

    @Test func aTallWindowMakesThePadsTallerButKeepsTheFaderSize() {
        let density = GridDensity.fitting(availableHeight: 1000)
        #expect(density.padHeight > Metrics.padHeight)
        #expect(density.faderTrackHeight == GridDensity.regular.faderTrackHeight)
        #expect(total(density) <= 1000 + 0.5)
    }

    @Test func theFaderTrackNeverChangesWhilePadsHaveRoomToShrink() {
        // Tant que les pads n'ont pas atteint leur minimum, seuls eux s'adaptent : la piste du fader reste à 98 pt.
        let atMinimum = GridDensity.fixedHeight + 8 * GridDensity.minimumPadHeight + GridDensity.regular.faderTrackHeight
        for available in stride(from: atMinimum, through: 1600, by: 25) {
            #expect(GridDensity.fitting(availableHeight: available).faderTrackHeight == 98)
        }
    }

    @Test func padsGrowWithTheWindowUpToACap() {
        let medium = GridDensity.fitting(availableHeight: 700).padHeight
        let tall = GridDensity.fitting(availableHeight: 900).padHeight
        #expect(tall > medium)
        let huge = GridDensity.fitting(availableHeight: 5000)
        #expect(huge.padHeight == GridDensity.maximumPadHeight)
    }

    @Test func theRegularSizesStillExistAsTheDefault() {
        #expect(GridDensity.regular.padHeight == Metrics.padHeight)
        #expect(GridDensity.regular.faderTrackHeight == 98)
    }

    @Test(arguments: [620, 600, 560, 540] as [CGFloat])
    func aLowWindowShrinksThePadsThenTheFaderToFitExactly(_ available: CGFloat) {
        let density = GridDensity.fitting(availableHeight: available)
        #expect(density.padHeight < Metrics.padHeight)
        #expect(density.padHeight >= GridDensity.minimumPadHeight)
        #expect(density.faderTrackHeight >= GridDensity.minimumFaderTrackHeight)
        #expect(total(density) <= available + 0.5)
    }

    @Test func theGridNeverShrinksBelowTheReadableMinimum() {
        let density = GridDensity.fitting(availableHeight: 200)
        #expect(density.padHeight == GridDensity.minimumPadHeight)
        #expect(density.faderTrackHeight == GridDensity.minimumFaderTrackHeight)
    }

    @Test func shrinkingIsMonotonic() {
        var previous = GridDensity.fitting(availableHeight: 1600)
        for available in stride(from: 1600, through: 300, by: -20) {
            let density = GridDensity.fitting(availableHeight: CGFloat(available))
            #expect(density.padHeight <= previous.padHeight)
            #expect(density.faderTrackHeight <= previous.faderTrackHeight)
            previous = density
        }
    }

    @Test func invalidHeightsGiveTheRegularSizes() {
        #expect(GridDensity.fitting(availableHeight: .nan) == .regular)
        #expect(GridDensity.fitting(availableHeight: .infinity) == .regular)
    }

    @Test func aFullScreenLaptopShowsEverything() {
        // Écran de 900 pt de haut en plein écran : en-tête (57) et barre du bas (197) réservés.
        let available: CGFloat = 900 - 57 - 197
        let density = GridDensity.fitting(availableHeight: available)
        #expect(total(density) <= available + 0.5)
        #expect(density.padHeight >= 44)  // reste confortable
    }

    // MARK: - Hauteur minimale de la fenêtre

    @Test("À la hauteur minimale de la fenêtre, toute la grille tient : rien ne défile, aucune carte de fader coupée")
    func theMinimumWindowHeightFitsTheWholeGrid() {
        let available = Metrics.minimumWindowHeight - Metrics.headerAreaHeight - Metrics.bottomBarAreaHeight
        let density = GridDensity.fitting(availableHeight: available)
        #expect(total(density) <= available, "la grille déborde de \(total(density) - available) pt : elle défilerait")
        #expect(density.padHeight == GridDensity.minimumPadHeight)
        #expect(density.faderTrackHeight == GridDensity.minimumFaderTrackHeight)
    }

    @Test("La hauteur minimale de la fenêtre n'est pas plus grande que nécessaire : un point de moins et la grille déborde")
    func theMinimumWindowHeightIsTight() {
        let available = Metrics.minimumWindowHeight - Metrics.headerAreaHeight - Metrics.bottomBarAreaHeight
        #expect(total(GridDensity.fitting(availableHeight: available - 1)) > available - 1)
    }

    @Test("Un portable en plein écran (hauteur utile ≈ 900 pt) n'est pas concerné par le minimum")
    func aLaptopIsAboveTheMinimum() {
        #expect(Metrics.minimumWindowHeight < 800)
    }
}
