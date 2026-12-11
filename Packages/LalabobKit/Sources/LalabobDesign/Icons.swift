import AppKit
import CoreText
import SwiftUI

/// Icônes de l'interface : jeu Iconoir (trait de 1,5, MIT), plus le projecteur et le cadenas ouvert dessinés
/// dans le même style. Ce sont des images « modèles » : elles prennent la couleur de `foregroundStyle`.
/// Voir ADR 0005.
public enum Icon: String, CaseIterable, Sendable {
    case play, pause, stop, restart, loop
    /// Versions pleines (triangle, barres, carré) : plus lisibles dans un bouton rond. Même trait arrondi que les autres.
    case playFill, pauseFill, stopFill, lightbulbFill
    /// Projecteur plein : le bouton lumière des pads (remplace l'ampoule, même dessin que l'en-tête des colonnes lumière).
    case spotlightFill
    /// Colonne son et lumière : une note (`soundLightNote`) et les rayons du projecteur (`soundLightRays`), deux images
    /// superposées pour les teinter chacune (note grise, rayons ambre). Voir `SoundLightIcon`.
    case soundLightNote, soundLightRays
    case cut, copy, duplicate, paste, trash
    case plus, close, folder, search, sidebar
    case sun, music, note, lock, lockOpen, volume, warning, wave, stopAll, spotlight, more, lightbulb
    /// Cartes de fader lumière (mode Projecteurs) : Couleurs, Strobo. Dessinées dans le style Iconoir.
    case palette, flash

    var assetName: String { "icon-\(rawValue)" }

    public var image: Image { Image(assetName, bundle: .module) }

    /// L'icône à une taille donnée (les images d'actifs ne suivent pas la taille de la police).
    public func view(size: CGFloat = 16) -> some View {
        image.resizable().renderingMode(.template).aspectRatio(contentMode: .fit).frame(width: size, height: size)
            // Un triangle plein paraît décentré dans un rond : on le pousse un peu vers la droite (correction optique).
            .offset(x: self == .playFill ? size * 0.07 : 0)
    }
}

/// Icône d'une colonne son et lumière : la note et les rayons du projecteur, en deux tons.
public struct SoundLightIcon: View {
    let size: CGFloat
    let note: Color
    let rays: Color

    public init(size: CGFloat = 16, note: Color, rays: Color) {
        self.size = size
        self.note = note
        self.rays = rays
    }

    public var body: some View {
        ZStack {
            Icon.soundLightNote.view(size: size).foregroundStyle(note)
            Icon.soundLightRays.view(size: size).foregroundStyle(rays)
        }
        .accessibilityHidden(true)
    }
}

/// Étiquette texte + icône Iconoir.
public struct IconLabel: View {
    let title: LocalizedStringKey
    let icon: Icon
    let size: CGFloat

    public init(_ title: LocalizedStringKey, icon: Icon, size: CGFloat = 16) {
        self.title = title
        self.icon = icon
        self.size = size
    }

    public var body: some View {
        Label { Text(title) } icon: { icon.view(size: size) }
    }
}

extension Button where Label == IconLabel {
    /// `Button("Copier", icon: .copy) { … }`
    @MainActor
    public init(_ title: LocalizedStringKey, icon: Icon, size: CGFloat = 16, action: @escaping () -> Void) {
        self.init(action: action) { IconLabel(title, icon: icon, size: size) }
    }
}

/// Polices livrées avec l'app (enregistrées pour le processus, sans toucher à Info.plist).
public enum Fonts {
    /// Famille de la police du logo.
    public static let logoFamily = "Fredoka"

    private static let registration: Void = {
        guard let url = Bundle.module.url(forResource: "Fredoka", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    /// À appeler au lancement ; sans effet après la première fois.
    public static func register() {
        _ = registration
    }
}
