import Testing

@testable import LalabobDesign

/// Règle de la saisie sur place (double-clic pour renommer), la même partout : tout le texte est sélectionné à
/// l'ouverture, Entrée ou un clic ailleurs valide, Échap annule.
@Suite("Saisie sur place")
struct InlineTextEditTests {
    @Test func aChangedTextIsCommittedWithoutSurroundingSpaces() {
        #expect(InlineTextEdit.outcome(draft: "  Pluie fine \n", original: "Pluie", allowsEmpty: false) == .commit("Pluie fine"))
    }

    @Test func anUnchangedTextChangesNothing() {
        #expect(InlineTextEdit.outcome(draft: "Pluie", original: "Pluie", allowsEmpty: false) == .discard)
        #expect(InlineTextEdit.outcome(draft: " Pluie ", original: "Pluie", allowsEmpty: false) == .discard)
    }

    @Test func anEmptyTitleIsRefusedButAnEmptySubtitleIsAllowed() {
        #expect(InlineTextEdit.outcome(draft: "   ", original: "Pluie", allowsEmpty: false) == .discard)
        #expect(InlineTextEdit.outcome(draft: "", original: "Dans la forêt", allowsEmpty: true) == .commit(""))
    }

    @Test func clearingAnAlreadyEmptySubtitleChangesNothing() {
        #expect(InlineTextEdit.outcome(draft: " ", original: "", allowsEmpty: true) == .discard)
    }

    @Test func theWholeTextIsSelectedWhateverItsContent() {
        for text in ["", "Pluie", "Forêt d'été ☔️", "Éclair 🌩 et tonnerre"] {
            let range = InlineTextEdit.fullRange(of: text)
            #expect(range.lowerBound == text.startIndex)
            #expect(range.upperBound == text.endIndex)
        }
    }
}
