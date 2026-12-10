import LalabobDesign
import LalabobEngine
import LalabobModel
import SwiftUI

/// Vue « Pads en cours » (Shift tenu sur l'APC), piste A de la maquette https://claude.ai/artifact/GoPWqA8kz9E3yimNo7hK6z :
/// une bande verte qui prend **la place exacte des en-têtes de colonnes** (30 pt, la grille ne bouge pas). Rond ▶, un petit
/// vumètre de 4 barres, « Pads en cours de lecture », le compte, et comment en sortir.
struct NowPlayingHeaderBar: View {
    @Environment(ShowController.self) private var controller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let height: CGFloat = 30

    var body: some View {
        let counts = controller.nowPlaying.map {
            Self.counts($0, playback: controller.playback, lights: controller.nowPlayingLightStates)
        } ?? Counts()
        HStack(spacing: 10) {
            // Rond ▶ : même règle que les boutons ronds des pads (icône = moitié du diamètre, correction optique de `Icon`).
            Circle()
                .fill(Surface.nowPlayingInk)
                .frame(width: 20, height: 20)
                .overlay { Icon.playFill.view(size: 10).foregroundStyle(Surface.nowPlayingAccent) }
                .fixedSize()
            MiniMeter(isAnimated: counts.playing > 0 && !reduceMotion)
            Text("Pads en cours de lecture")
                .font(.system(size: TextSize.label, weight: .bold))
            Rectangle().fill(Surface.nowPlayingInk.opacity(0.3)).frame(width: 1, height: 14)
            Text(Self.detail(counts))
                .font(.system(size: TextSize.body, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Text("Relâchez")
                Text("⇧ Shift")
                    .font(.system(size: TextSize.note, weight: .bold))
                    .padding(.horizontal, 4)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Surface.nowPlayingInk.opacity(0.45)))
                Text("pour revenir")
            }
            .font(.system(size: TextSize.body, weight: .semibold))
            .lineLimit(1)
        }
        .foregroundStyle(Surface.nowPlayingInk)
        .padding(.horizontal, 12)
        .frame(height: Self.height)
        .background(Surface.nowPlayingAccent, in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pads en cours de lecture : \(Self.detail(counts)). Relâchez Shift pour revenir à la grille.")
    }

    struct Counts: Equatable { var playing = 0, paused = 0, stopped = 0, lights = 0, grids = 0 }

    static func counts(
        _ view: NowPlayingView, playback: [Pad.ID: PlaybackEvent], lights: [GridPosition: LightState]
    ) -> Counts {
        var counts = Counts()
        for (position, entry) in view.entries {
            if ShowController.isLightOnly(entry.pad) {
                if lights[position] == .on { counts.lights += 1 }
                continue
            }
            switch playback[entry.pad.id]?.state {
            case .playing: counts.playing += 1
            case .paused: counts.paused += 1
            default: counts.stopped += 1
            }
        }
        counts.grids = Set(view.entries.values.map(\.gridIndex)).count
        return counts
    }

    static func detail(_ counts: Counts) -> String {
        guard counts.playing + counts.paused + counts.stopped + counts.lights > 0 else { return "Aucun son en cours" }
        var parts: [String] = []
        if counts.playing > 0 { parts.append("\(counts.playing) en lecture") }
        if counts.paused > 0 { parts.append("\(counts.paused) en pause") }
        if counts.stopped > 0 { parts.append("\(counts.stopped) arrêté\(counts.stopped > 1 ? "s" : "")") }
        if counts.lights > 0 { parts.append("\(counts.lights) lumière\(counts.lights > 1 ? "s" : "") allumée\(counts.lights > 1 ? "s" : "")") }
        let grids = counts.grids > 1 ? " · sur \(counts.grids) grilles" : ""
        return parts.joined(separator: " · ") + grids
    }
}

/// Petit vumètre décoratif de 4 barres (il dit « ça joue », il ne mesure rien). Figé si rien ne joue ou avec « Réduire les animations ».
private struct MiniMeter: View {
    let isAnimated: Bool
    private static let speeds: [Double] = [2.4, 1.7, 2.9, 2.1]
    private static let still: [CGFloat] = [0.45, 0.8, 0.35, 0.6]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isAnimated)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4, id: \.self) { index in
                    let level = isAnimated
                        ? 0.3 + 0.7 * abs(sin(time * Self.speeds[index] + Double(index) * 1.3))
                        : Self.still[index]
                    RoundedRectangle(cornerRadius: 1.5)
                        .frame(width: 3, height: 14 * level)
                }
            }
            .frame(height: 14, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}
