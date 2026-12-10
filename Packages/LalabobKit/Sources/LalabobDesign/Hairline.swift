import SwiftUI

/// Filets et contours décoratifs (blanc de 5 à 14 % sur le fond sombre) : à 1,1 : 1 à 1,3 : 1 de contraste, ils séparent
/// les cartes sans peser. Avec « Augmenter le contraste » de macOS (Réglages Système › Accessibilité › Affichage), ils
/// deviennent nettement visibles. Les couleurs de la maquette n'utilisent ni matériau ni flou : « Réduire la transparence »
/// n'a donc rien à remplacer.
public enum Hairline {
    /// Opacité d'un filet blanc, selon le réglage d'accessibilité. Un filet déjà marqué (≥ 0,6) reste tel quel.
    public static func opacity(_ base: Double, increasedContrast: Bool) -> Double {
        guard increasedContrast, base < 0.6 else { return base }
        return min(max(base * 3, 0.35), 0.6)
    }
}

/// Contour blanc décoratif qui suit « Augmenter le contraste ».
public struct HairlineBorder<S: InsettableShape>: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let shape: S
    let opacity: Double
    var lineWidth: CGFloat = 1
    var dash: [CGFloat] = []

    public init(_ shape: S, opacity: Double, lineWidth: CGFloat = 1, dash: [CGFloat] = []) {
        self.shape = shape
        self.opacity = opacity
        self.lineWidth = lineWidth
        self.dash = dash
    }

    public var body: some View {
        shape
            .strokeBorder(
                Color.white.opacity(Hairline.opacity(opacity, increasedContrast: contrast == .increased)),
                style: StrokeStyle(lineWidth: lineWidth, dash: dash)
            )
            .allowsHitTesting(false)
    }
}

/// Trait vertical ou horizontal de séparation qui suit « Augmenter le contraste ».
public struct HairlineRule: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let opacity: Double

    public init(opacity: Double) { self.opacity = opacity }

    public var body: some View {
        Rectangle().fill(Color.white.opacity(Hairline.opacity(opacity, increasedContrast: contrast == .increased)))
    }
}

extension Surface {
    /// Opacité du pointillé d'une case vide (`emptyPadStroke` en est la couleur seule, pour ce qui n'a pas de contexte).
    public static let emptyPadStrokeOpacity = 0.11
}
