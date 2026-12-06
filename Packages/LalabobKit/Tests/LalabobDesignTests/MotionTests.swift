import Testing

@testable import LalabobDesign

@Suite("Mouvements")
struct MotionTests {
    @Test("Les affichages qui suivent le son ne se redessinent pas plus de 30 fois par seconde, ni moins de 20")
    func liveDisplayRate() {
        #expect(Motion.liveDisplayInterval >= 1.0 / 30)
        #expect(Motion.liveDisplayInterval <= 1.0 / 20)
    }
}
