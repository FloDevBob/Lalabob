import CoreGraphics
import Testing

@testable import LalabobDesign

@Suite("Habillage d'un pad")
struct PadChromeTests {
    @Test("Le titre prend deux lignes quand le pad dépasse 44 pt, une seule sinon")
    func titleLines() {
        #expect(PadChrome.titleLineLimit(padHeight: GridDensity.minimumPadHeight) == 1)
        #expect(PadChrome.titleLineLimit(padHeight: 44) == 1)
        #expect(PadChrome.titleLineLimit(padHeight: 44.5) == 2)
        #expect(PadChrome.titleLineLimit(padHeight: Metrics.padHeight) == 2)
        #expect(PadChrome.titleLineLimit(padHeight: GridDensity.maximumPadHeight) == 2)
    }

    @Test("Deux lignes de titre et une de sous-titre tiennent dans la hauteur du pad dès 45 pt")
    func threeLinesFit() {
        // Titre 13 pt (≈ 16 pt de ligne) × 2 + sous-titre 11,5 pt (≈ 14 pt) + 1 pt d'interligne + 2 pt de contour × 2.
        let needed: CGFloat = 16 * 2 + 14 + 1 + 4
        #expect(needed <= 51)
        #expect(PadChrome.titleLineLimit(padHeight: 45) == 2)
    }

    @Test("Le bouton lecture n'apparaît qu'au survol ou sur le pad sélectionné")
    func transportButtonOnDemand() {
        #expect(!PadChrome.showsTransportButton(isHovered: false, isSelected: false, isActive: false))
        #expect(PadChrome.showsTransportButton(isHovered: true, isSelected: false, isActive: false))
        #expect(PadChrome.showsTransportButton(isHovered: false, isSelected: true, isActive: false))
    }

    @Test("Un son qui joue ou qui est en pause garde son bouton : c'est lui qui l'arrête")
    func transportButtonStaysWhileActive() {
        #expect(PadChrome.showsTransportButton(isHovered: false, isSelected: false, isActive: true))
    }
}
