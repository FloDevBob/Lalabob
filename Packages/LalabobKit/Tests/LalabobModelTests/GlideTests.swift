import Foundation
import Testing

@testable import LalabobModel

@Suite("Glissement d'une valeur vers sa cible")
struct GlideTests {
    @Test("Au repos, la valeur est la cible")
    func settledAtStart() {
        let glide = Glide(value: 0.8, duration: 0.06)
        #expect(glide.value(at: 10) == 0.8)
        #expect(glide.isSettled(at: 10))
    }

    @Test("Une nouvelle cible est rejointe en ligne droite, en `duration`")
    func linearRamp() {
        var glide = Glide(value: 0, duration: 0.1)
        glide.retarget(1, at: 5)
        #expect(glide.value(at: 5) == 0)
        #expect(abs(glide.value(at: 5.05) - 0.5) < 1e-9)
        #expect(glide.value(at: 5.1) == 1)
        #expect(glide.value(at: 9) == 1)
        #expect(!glide.isSettled(at: 5.05))
        #expect(glide.isSettled(at: 5.1))
    }

    @Test("Changer de cible en route repart de la valeur en cours : aucun saut")
    func retargetMidway() {
        var glide = Glide(value: 0, duration: 0.1)
        glide.retarget(1, at: 0)
        let before = glide.value(at: 0.05)
        glide.retarget(0.2, at: 0.05)
        #expect(glide.value(at: 0.05) == before)
        #expect(glide.value(at: 0.15) == 0.2)
    }

    @Test("Une suite de valeurs proches (fader qu'on monte) ne fait jamais de marche plus grande que l'écart entre deux valeurs")
    func continuousMoveHasNoStep() {
        var glide = Glide(value: 0, duration: LiveSmoothing.columnLevel)
        var time = 0.0
        var previous = 0.0
        var largest = 0.0
        for step in 1...60 {
            glide.retarget(Double(step) / 60, at: time)
            for _ in 0..<4 {  // le moteur applique la valeur toutes les 4 ms
                time += 0.004
                let value = glide.value(at: time)
                largest = max(largest, abs(value - previous))
                previous = value
            }
        }
        #expect(largest <= 1.0 / 60 + 1e-9)
    }

    @Test("Une cible identique ne relance pas le glissement")
    func sameTargetIsIgnored() {
        var glide = Glide(value: 0, duration: 0.1)
        glide.retarget(1, at: 0)
        glide.retarget(1, at: 0.09)
        #expect(glide.value(at: 0.1) == 1)
    }

    @Test("Durée nulle ou invalide : la valeur suit la cible sans délai ; valeurs non numériques ignorées")
    func degenerateInputs() {
        var instant = Glide(value: 0, duration: 0)
        instant.retarget(1, at: 0)
        #expect(instant.value(at: 0) == 1)
        var invalid = Glide(value: 0.5, duration: .nan)
        invalid.retarget(.nan, at: 0)
        invalid.retarget(0.7, at: 0)
        #expect(invalid.value(at: 0) == 0.7)
        var jumped = Glide(value: 0, duration: 1)
        jumped.retarget(1, at: 0)
        jumped.jump(to: 0.3)
        #expect(jumped.value(at: 0.5) == 0.3)
        #expect(jumped.isSettled(at: 0.5))
    }
}
