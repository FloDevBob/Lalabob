import Foundation
import Testing

@testable import LalabobDesign
@testable import LalabobModel

/// Contrastes WCAG des jetons de `Surface` qui portent du texte : AA = 4,5 pour du texte de 13 pt.
@Suite("Contrastes des jetons d'interface")
struct SurfaceContrastTests {
    private static func luminance(_ color: RGB) -> Double {
        func linear(_ value: UInt8) -> Double {
            let v = Double(value) / 255
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    private static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (high, low) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (high + 0.05) / (low + 0.05)
    }

    @Test("Le texte blanc de « Tout arrêter » se lit sur son fond rouge (Surface.dangerRGB)")
    func stopAllLabelIsReadable() {
        #expect(Self.contrast(.white, Surface.dangerRGB) >= 4.5)
    }

    @Test("Le rouge d'urgence se détache encore de la barre d'en-tête")
    func stopAllStandsOutFromTheHeader() {
        // Éléments d'interface : 3. Barre d'en-tête = Surface.chrome (#121317).
        #expect(Self.contrast(Surface.dangerRGB, RGB(hex: 0x121317)) >= 3)
    }

    @Test("Le texte tertiaire reste lisible sur la capsule d'état (le plus clair de ses fonds)")
    func tertiaryTextOnCapsule() {
        #expect(Self.contrast(Surface.textTertiaryRGB, Surface.capsuleRGB) >= 4.5)
    }
}
