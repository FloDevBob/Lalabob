import CoreGraphics
import Testing

@testable import LalabobDesign

/// Onglets de grilles : ceux qui ne tiennent pas dans l'en-tête passent dans le menu « +N » ; l'onglet affiché reste visible.
@Suite("Onglets qui débordent")
struct TabOverflowTests {
    private let widths: [CGFloat] = [100, 80, 120, 90, 110, 100, 95, 85]  // 780 + 7 × 4 d'écart = 808

    private func visible(_ available: CGFloat, selected: Int? = 0) -> [Int] {
        TabOverflow.visibleIndices(widths: widths, spacing: 4, available: available, overflowWidth: 50, selected: selected)
    }

    @Test("Assez de place : tous les onglets, pas de menu")
    func allFit() {
        #expect(visible(808) == Array(0..<8))
        #expect(visible(2000) == Array(0..<8))
    }

    @Test("Pas assez de place : les premiers onglets, en gardant la place du bouton « +N »")
    func prefix() {
        // 500 - 50 (bouton) - 4 (écart) = 446 : 100 + 80 + 120 + 90 + 3 × 4 = 402 tiennent, avec le 5e (110 + 4) non.
        #expect(visible(500) == [0, 1, 2, 3])
        // 807 - 54 = 753 : les 7 premiers font 719, le 8e (85 + 4) déborde.
        #expect(visible(807) == Array(0..<7))
    }

    @Test("L'onglet affiché, s'il serait caché, prend la place du dernier onglet visible")
    func selectedStaysVisible() {
        #expect(visible(500, selected: 6) == [0, 1, 2, 6])
        #expect(visible(500, selected: 7) == [0, 1, 2, 7])
        // Déjà visible : rien ne change.
        #expect(visible(500, selected: 2) == [0, 1, 2, 3])
    }

    @Test("Un onglet affiché plus large que la place : il reste seul visible")
    func tooNarrow() {
        #expect(visible(60, selected: 4) == [4])
        #expect(visible(60, selected: nil) == [])
    }

    @Test("Aucun onglet, ou un onglet affiché hors limites : pas de plantage")
    func edgeCases() {
        #expect(TabOverflow.visibleIndices(widths: [], spacing: 4, available: 300, overflowWidth: 50, selected: 0) == [])
        #expect(visible(500, selected: 42) == [0, 1, 2, 3])
    }
}
