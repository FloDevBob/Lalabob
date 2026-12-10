import LalabobModel
import SwiftUI

extension Color {
    init(_ rgb: RGB) {
        self.init(.sRGB, red: Double(rgb.red) / 255, green: Double(rgb.green) / 255, blue: Double(rgb.blue) / 255)
    }

    init(hex: UInt32) {
        self.init(RGB(hex: hex))
    }
}

extension Tint {
    /// Fond du pad.
    public var surfaceColor: Color { Color(spec.surface) }
    /// Texte du pad.
    public var labelColor: Color { Color(spec.label) }
    /// Couleur vive (états actifs).
    public var vividColor: Color { Color(spec.vivid) }
}

/// Couleurs d'interface de la maquette (mode sombre).
public enum Surface {
    public static let window = Color(hex: 0x0E0F12)
    public static let chrome = Color(hex: 0x121317)
    public static let panel = Color(hex: 0x15161B)
    public static let well = Color(hex: 0x0B0C0F)
    public static let textPrimary = Color(hex: 0xECEDF0)
    public static let textSecondary = Color(hex: 0xAEB2BB)
    public static let textTertiary = Color(hex: 0x8D919B)
    /// Mêmes valeurs en RGB pour les tests de contraste (`Color` ne se lit pas sans SwiftUI).
    public static let textTertiaryRGB = RGB(hex: 0x8D919B)
    public static let emptyPadStroke = Color.white.opacity(0.11)
    public static let lightZone = Color(hex: 0xFFC93D).opacity(0.035)
    public static let lightAccent = Color(hex: 0xFFC93D)
    /// Apple Music : onglets, colonnes et pastilles des grilles Apple Music.
    public static let musicAccent = Color(hex: 0xFF5A8C)
    /// Sortie audio : bleu vif de l'icône dans la capsule d'état (la bleue d'action est trop sombre sur la capsule).
    public static let outputAccent = Color(hex: 0x6FA8FF)
    /// Vue « Pads en cours » (Shift tenu sur l'APC) : barre qui remplace les en-têtes de colonnes, pastilles de grille.
    /// Le vert de la lecture (celui des vumètres) ; `nowPlayingInk` est le texte posé dessus (contraste ≈ 10 : 1).
    public static let nowPlayingAccent = Color(hex: 0x3DDC6E)
    public static let nowPlayingInk = Color(hex: 0x06210F)
    /// Boucle activée (bouton de transport).
    public static let loopAccent = Color(hex: 0x3DDC6E)
    /// Bouton principal (« Nouveau spectacle » de la fenêtre d'accueil) : la couleur d'accent de l'app (#5D80B5) assombrie
    /// pour qu'un texte blanc reste lisible (5,0 : 1 ; l'accent d'origine ne donne que 4,0 : 1).
    public static let primaryAction = Color(hex: 0x4D70A6)
    /// Case libre dans l'aperçu d'un spectacle (fenêtre d'accueil).
    public static let thumbnailEmpty = Color(hex: 0x22252B)
    /// Capsule d'état de l'en-tête (sortie, contrôleur, lumière, Apple Music) : un cran plus clair que la barre.
    public static let capsule = Color(hex: 0x24272E)
    public static let capsuleRGB = RGB(hex: 0x24272E)
    /// « Tout arrêter » : rouge assez profond pour que le texte blanc de 13 pt passe le seuil AA (4,85 : 1 ; l'ancien
    /// #E6474D n'en donnait que 3,91 : 1). Test : `SurfaceContrastTests`.
    public static let danger = Color(RGB(hex: 0xCF3A40))
    public static let dangerRGB = RGB(hex: 0xCF3A40)
}

/// Dimensions de la maquette.
public enum Metrics {
    public static let padCornerRadius: CGFloat = 14
    public static let padHeight: CGFloat = 56
    public static let padSpacing: CGFloat = 6
    public static let columnSpacing: CGFloat = 8
    public static let panelCornerRadius: CGFloat = 18
    /// Hauteur maximale de l'inspecteur (panneau du bas) : environ 1/5 d'une fenêtre de régie.
    public static let inspectorHeight: CGFloat = 196
    /// En-tête de la fenêtre (56) et son filet.
    public static let headerAreaHeight: CGFloat = 57
    /// Barre du bas (196) et son filet : toujours réservée, pour que la grille ne bouge pas quand un son démarre.
    public static let bottomBarAreaHeight: CGFloat = inspectorHeight + 1
    /// Hauteur minimale de la fenêtre : celle où la grille tient en entier avec ses pads et ses faders au minimum.
    /// En dessous, la zone défile et coupe les cartes de faders (bouton ■, filtre) : à 720 pt, 72 pt de la grille
    /// débordaient. Un portable de 13 pouces (≈ 800 pt utiles) la tient.
    public static var minimumWindowHeight: CGFloat {
        headerAreaHeight + bottomBarAreaHeight + GridDensity.minimumGridHeight
    }
}

/// Échelle de texte : six tailles, pas une de plus. Elles remplacent les douze tailles de la première version (10, 10,5,
/// 11, 11,5, 12, 12,5, 13, 13,5, 14, 15, 16, 24). Aucune sous 10 pt (minimum d'Apple sur macOS). Les vues écrivent
/// `.font(.system(size: TextSize.note, …))` : un test (`MinimumFontSizeTests`) refuse toute taille écrite en dur.
public enum TextSize {
    /// Légendes, badges, petites étiquettes (10).
    public static let caption: CGFloat = 10
    /// Notes, sous-titres, détails (11).
    public static let note: CGFloat = 11
    /// Corps de texte (12).
    public static let body: CGFloat = 12
    /// Titres de pads, boutons, titres de section (13).
    public static let label: CGFloat = 13
    /// Titres de cartes et de panneaux (15).
    public static let title: CGFloat = 15
    /// Grand titre d'une fenêtre (24).
    public static let display: CGFloat = 24

    public static let all: [CGFloat] = [caption, note, body, label, title, display]

    /// La taille de l'échelle la plus proche (vers le haut en cas d'égalité) : sert à migrer une ancienne taille.
    public static func nearest(to size: CGFloat) -> CGFloat {
        all.min { abs($0 - size) < abs($1 - size) || (abs($0 - size) == abs($1 - size) && $0 > $1) } ?? size
    }
}

/// Typographie : SF Pro partout, Fredoka pour le logo (appeler `Fonts.register()` au lancement).
public enum Typography {
    public static let logo = Font.custom(Fonts.logoFamily, size: 23).weight(.semibold)
    public static let padTitle = Font.system(size: TextSize.label, weight: .semibold)
    public static let padSubtitle = Font.system(size: TextSize.body)
    public static let mono = Font.system(size: TextSize.note, design: .monospaced)
}

/// Hauteurs de la grille qui s'adaptent à la fenêtre. Les **pads** absorbent toute la hauteur disponible : plus hauts
/// quand la fenêtre l'est (jusqu'à `maximumPadHeight`), plus bas quand elle l'est moins. La **piste des faders** garde
/// sa taille (98 pt) ; elle ne rétrécit qu'en dernier recours, quand les pads ont atteint leur minimum lisible
/// (petite fenêtre, plein écran d'un portable). Sous ce minimum, la zone défile. Pure, donc testable.
public struct GridDensity: Equatable, Sendable {
    public var padHeight: CGFloat
    public var faderTrackHeight: CGFloat

    public init(padHeight: CGFloat, faderTrackHeight: CGFloat) {
        self.padHeight = padHeight
        self.faderTrackHeight = faderTrackHeight
    }

    /// Les dimensions de la maquette (valeur par défaut avant la mesure de la fenêtre).
    public static let regular = GridDensity(padHeight: Metrics.padHeight, faderTrackHeight: 98)

    /// En dessous, le titre et le sous-titre d'un pad ne tiennent plus.
    public static let minimumPadHeight: CGFloat = 38
    /// Au-delà, un pad devient une grande dalle sans intérêt de plus.
    public static let maximumPadHeight: CGFloat = 110
    public static let minimumFaderTrackHeight: CGFloat = 64

    /// Hauteur de la grille quand tout est au minimum : le plus bas que la fenêtre puisse descendre sans défiler.
    public static var minimumGridHeight: CGFloat {
        fixedHeight + 8 * minimumPadHeight + minimumFaderTrackHeight
    }

    /// Hauteur de tout ce qui n'est ni pad ni piste de fader : en-tête de colonne, espaces, carte de fader (titre, caisson, marges,
    /// valeur), marges de la grille.
    public static let fixedHeight: CGFloat = 170

    /// Densité qui tient dans `availableHeight` (la zone de la grille, sans l'en-tête de la fenêtre ni la barre du bas).
    public static func fitting(availableHeight: CGFloat) -> GridDensity {
        guard availableHeight.isFinite else { return .regular }
        let rows = CGFloat(8)
        let track = regular.faderTrackHeight
        let free = availableHeight - fixedHeight

        // Cas courant : la piste garde sa taille, les pads prennent le reste.
        let pad = (free - track) / rows
        if pad >= minimumPadHeight {
            return GridDensity(padHeight: min(pad, maximumPadHeight), faderTrackHeight: track)
        }
        // Fenêtre basse : pads au minimum, la piste cède ce qu'il faut (jusqu'à son propre minimum).
        let shrunkTrack = min(max(free - rows * minimumPadHeight, minimumFaderTrackHeight), track)
        return GridDensity(padHeight: minimumPadHeight, faderTrackHeight: shrunkTrack)
    }
}

extension EnvironmentValues {
    /// Hauteurs de la grille adaptées à la fenêtre (posées par la fenêtre principale).
    @Entry public var gridDensity = GridDensity.regular
}

/// Mouvements de l'interface : courts, utiles (ils expliquent un changement), jamais décoratifs. Les vumètres, les
/// faders et tout ce qui doit réagir tout de suite à la main ne sont pas animés. « Réduire les animations » les coupe.
public enum Motion {
    /// Ouverture et fermeture d'un panneau (bibliothèque à gauche, barre du bas).
    public static let panel = Animation.smooth(duration: 0.28)
    /// Changement de grille : la page des pads défile (vers le bas en avançant dans les onglets, vers le haut en reculant).
    public static let pageScroll = Animation.smooth(duration: 0.42)
    /// Pastille de l'onglet actif qui glisse d'un onglet à l'autre.
    public static let tabSelection = Animation.spring(duration: 0.4, bounce: 0.25)
    /// En-tête qui glisse vers la gauche (plein écran) ou revient à droite (fenêtre), une fois la transition de macOS finie.
    public static let fullScreenSlide = Animation.smooth(duration: 0.3)
    /// Bascule du cadenas.
    public static let value = Animation.smooth(duration: 0.3)
    /// Lueur d'un pad qui s'éteint à l'arrêt du son (jamais à l'allumage : l'attaque reste immédiate).
    public static let glowOut = Animation.easeOut(duration: 0.7)
    /// Rafraîchissement des affichages qui suivent le son en continu (barres de progression des pads, tête de lecture de
    /// l'onde, vumètres) : 30 images par seconde suffisent à l'œil et évitent de redessiner à 120 Hz (écran ProMotion)
    /// chaque pad en lecture (audit de performance du 06/12/2026).
    public static let liveDisplayInterval: TimeInterval = 1.0 / 30
    /// Entrée dans un sous-niveau d'un panneau (Centre de contrôle › Couleurs des LED) et retour, comme dans Réglages Système.
    public static let pagePush = Animation.smooth(duration: 0.3)
}

/// Habillage d'un pad : règles pures, que la grille applique et que les tests vérifient.
public enum PadChrome {
    /// Nombre de lignes du titre : deux dès que le pad dépasse 44 pt (titre sur deux lignes + sous-titre tiennent), une
    /// seule en fenêtre basse. Identifier un son est la tâche n° 1 de l'écran : un titre ne se coupe qu'en dernier recours.
    /// Un titre d'un seul mot reste sur une ligne : sur deux, un mot plus large que le pad serait coupé au milieu
    /// (« Applaudissement / s ») ; sur une ligne, il se tronque proprement.
    public static func titleLineLimit(padHeight: CGFloat, title: String) -> Int {
        let words = title.split(whereSeparator: \.isWhitespace)
        return padHeight > 44 && words.count > 1 ? 2 : 1
    }

    /// Le bouton lecture / stop d'un pad qui ne joue pas n'apparaît qu'au survol ou sur le pad sélectionné : il rend sa
    /// place au titre. Un son qui joue ou qui est en pause (`isActive`) le garde, c'est lui qui l'arrête.
    /// Le double-clic et le contrôleur jouent toujours, bouton visible ou non.
    public static func showsTransportButton(isHovered: Bool, isSelected: Bool, isActive: Bool) -> Bool {
        isHovered || isSelected || isActive
    }

    /// Contour et fond d'une case vide. Au repos, discret ; pendant un glisser, celles qui peuvent recevoir le pad se
    /// voient (contour 28 %, fond 4 %) : on sait où déposer avant d'y être.
    public static func emptyPadOutline(isDropCandidate: Bool) -> (strokeOpacity: Double, fillOpacity: Double) {
        isDropCandidate ? (0.28, 0.04) : (Surface.emptyPadStrokeOpacity, 0)
    }
}
