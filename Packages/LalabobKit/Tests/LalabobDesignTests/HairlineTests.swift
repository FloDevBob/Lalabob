import Testing

@testable import LalabobDesign

@Suite("Filets et contraste renforcé")
struct HairlineTests {
    @Test("Sans « Augmenter le contraste », l'opacité d'un filet ne change pas")
    func unchangedByDefault() {
        for base in [0.05, 0.06, 0.11, 0.14, 0.25] {
            #expect(Hairline.opacity(base, increasedContrast: false) == base)
        }
    }

    @Test("Avec « Augmenter le contraste », même le filet le plus discret devient visible (plancher 0,35)")
    func increasedContrastRaisesTheFloor() {
        for base in [0.03, 0.05, 0.06, 0.11] {
            #expect(Hairline.opacity(base, increasedContrast: true) >= 0.35)
        }
    }

    @Test("Le renforcement ne baisse jamais un filet et reste sous 0,6 : il ne devient pas une bordure criarde")
    func increasedContrastNeverLowersAndIsCapped() {
        for base in stride(from: 0.0, through: 1.0, by: 0.05) {
            let raised = Hairline.opacity(base, increasedContrast: true)
            #expect(raised >= min(base, 0.6))
            #expect(raised <= max(base, 0.6))
        }
    }

    @Test("Un filet déjà marqué (≥ 0,6) est laissé tel quel")
    func strongHairlineIsLeftAlone() {
        #expect(Hairline.opacity(0.75, increasedContrast: true) == 0.75)
    }
}
