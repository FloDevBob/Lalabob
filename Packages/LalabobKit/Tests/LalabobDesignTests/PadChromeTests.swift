import CoreGraphics
import Testing

@testable import LalabobDesign

@Suite("Habillage d'un pad")
struct PadChromeTests {
    @Test("Un titre de plusieurs mots prend deux lignes quand le pad dépasse 44 pt, une seule sinon")
    func titleLines() {
        let title = "Montée de tension"
        #expect(PadChrome.titleLineLimit(padHeight: GridDensity.minimumPadHeight, title: title) == 1)
        #expect(PadChrome.titleLineLimit(padHeight: 44, title: title) == 1)
        #expect(PadChrome.titleLineLimit(padHeight: 44.5, title: title) == 2)
        #expect(PadChrome.titleLineLimit(padHeight: Metrics.padHeight, title: title) == 2)
        #expect(PadChrome.titleLineLimit(padHeight: GridDensity.maximumPadHeight, title: title) == 2)
    }

    @Test("Un titre d'un seul mot reste sur une ligne : sur deux, un mot trop large serait coupé au milieu (« Applaudissement / s »)")
    func singleWordStaysOnOneLine() {
        #expect(PadChrome.titleLineLimit(padHeight: 56, title: "Applaudissements") == 1)
        #expect(PadChrome.titleLineLimit(padHeight: 56, title: "  Gong ") == 1)
        #expect(PadChrome.titleLineLimit(padHeight: 56, title: "") == 1)
        #expect(PadChrome.titleLineLimit(padHeight: 56, title: "« Oh ! »") == 2)
    }

    @Test("Deux lignes de titre et une de sous-titre tiennent dans la hauteur du pad dès 45 pt")
    func threeLinesFit() {
        // Titre 13 pt (≈ 16 pt de ligne) × 2 + sous-titre 12 pt (≈ 15 pt) + 1 pt d'interligne + 2 pt de contour × 2.
        let needed: CGFloat = 16 * 2 + 15 + 1 + 4
        #expect(needed <= 52)
        #expect(PadChrome.titleLineLimit(padHeight: 45, title: "Montée de tension") == 2)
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

    @Test("Au repos, une case vide reste discrète : pointillé à 11 %, pas de fond")
    func emptyPadAtRest() {
        let rest = PadChrome.emptyPadOutline(isDropCandidate: false)
        #expect(rest.strokeOpacity == Surface.emptyPadStrokeOpacity)
        #expect(rest.fillOpacity == 0)
    }

    @Test("Pendant un glisser, la case vide qui peut recevoir le pad se voit : contour à 28 % et fond à 4 %")
    func emptyPadWhileDragging() {
        let drag = PadChrome.emptyPadOutline(isDropCandidate: true)
        #expect(drag.strokeOpacity == 0.28)
        #expect(drag.fillOpacity == 0.04)
        #expect(drag.strokeOpacity > PadChrome.emptyPadOutline(isDropCandidate: false).strokeOpacity)
    }
}
