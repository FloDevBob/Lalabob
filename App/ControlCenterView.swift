import LalabobDesign
import LalabobEngine
import LalabobModel
import SwiftUI

// MARK: - Navigation du Centre de contrôle

/// Ouverture et page du Centre de contrôle d'une fenêtre. Partagée par la capsule de l'en-tête et le menu
/// Spectacle › Réglages lumière…, qui ouvre le même panneau directement sur la bonne page.
@MainActor
@Observable
final class ControlCenterNavigation {
    enum Page { case main, leds, lighting }

    var isPresented = false
    var page: Page = .main

    /// Ouvre le panneau sur une page (sans animation : il apparaît directement dessus).
    func open(_ page: Page) {
        self.page = page
        isPresented = true
    }

    /// Les réglages lumière sont-ils affichés (pour le menu) ?
    var showsLighting: Bool { isPresented && page == .lighting }
}

// MARK: - Capsule d'état de l'en-tête

/// Capsule de l'en-tête (piste B) : sortie audio, contrôleur, lumière et Apple Music, chacun avec un point de couleur
/// (vert = prêt, ambre = à regarder, rouge = problème, gris = inactif). Un clic ouvre le Centre de contrôle.
/// Les règles des couleurs sont dans `HeaderStatus` (testées) ; cette vue ne fait que rassembler l'état et l'afficher.
struct StatusCapsule: View {
    @Environment(ControlCenterNavigation.self) private var navigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ShowController.self) private var controller
    @Environment(DMXSession.self) private var dmx: DMXSession?
    @Environment(LightKeyWatcher.self) private var lightKey: LightKeyWatcher?
    @Environment(RunningAppWatcher.self) private var musicApp: RunningAppWatcher?
    @Environment(MusicPlaybackCoordinator.self) private var musicPlayer: MusicPlaybackCoordinator?
    @Environment(\.midiSession) private var midiSession

    var body: some View {
        let status = currentStatus
        @Bindable var navigation = navigation
        Button {
            if navigation.isPresented { navigation.isPresented = false } else { navigation.open(.main) }
        } label: {
            HStack(spacing: 14) {
                ForEach(status.indicators) { indicator in
                    StatusGlyph(kind: indicator.kind, size: 16)
                        .foregroundStyle(indicator.kind == .music ? Surface.musicAccent : Surface.textSecondary)
                        .overlay(alignment: .bottomTrailing) {
                            StatusMarker(tone: indicator.tone)
                                .offset(x: 5, y: 4)
                        }
                        .help(indicator.statedHelp)
                }
                Chevron()
                    .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 9, height: 5)
                    .foregroundStyle(Surface.textTertiary)
                    .rotationEffect(.degrees(navigation.isPresented ? 180 : 0))
                    // Le chevron se retourne en douceur à l'ouverture et à la fermeture (fixe avec « Réduire les animations »).
                    .animation(reduceMotion ? nil : Motion.value, value: navigation.isPresented)
            }
            .padding(.leading, 13)
            .padding(.trailing, 10)
            .frame(height: 30)
            .background(Surface.capsule, in: .rect(cornerRadius: 9))
            .overlay { HairlineBorder(RoundedRectangle(cornerRadius: 9), opacity: 0.14) }
        }
        .buttonStyle(.plain)
        .hoverHighlight(cornerRadius: 9)
        .interactiveCursor(.link)
        .popover(isPresented: $navigation.isPresented, arrowEdge: .bottom) {
            ControlCenterView(status: status)
        }
        .help("Matériel : sortie audio, contrôleur, lumière, Apple Music — cliquer pour régler")
        .accessibilityLabel(status.accessibilityLabel)
        .accessibilityHint("Ouvre le centre de contrôle")
    }

    /// L'état du matériel, d'après les sessions de l'app (relu à chaque changement observé).
    private var currentStatus: HeaderStatus {
        let output: HeaderStatus.Output =
            if let uid = controller.selectedOutputUID {
                controller.outputDevices.first { $0.uid == uid }.map { .device($0.name) } ?? .disconnected
            } else {
                .systemDefault
            }
        let lightKeyState = lightKey?.state ?? .closed
        let lighting: HeaderStatus.Lighting =
            if controller.isDMXLighting {
                .projectors(
                    dmx?.status ?? .stopped, benchOpen: dmx?.isSuspendedForBench ?? false,
                    lightKeyRunning: lightKeyState == .running)
            } else {
                .lightKey(lightKeyState, lights: controller.show.grids.map { LightingSummary.counts(in: $0).lights }.reduce(0, +))
            }
        return HeaderStatus(
            output: output,
            controllerName: controller.connectedControllerName,
            lighting: lighting,
            music: .init(
                running: musicApp?.isRunning ?? false, access: midiSession?.musicStatus ?? .running,
                playing: musicPlayer?.state == .playing, needsMusic: controller.currentGrid.kind == .appleMusic))
    }
}

/// Repère d'état de la capsule : une forme par état (point = prêt, triangle = à regarder, croix = problème, anneau = inactif),
/// en plus de la couleur. Posé sur un fond de la couleur de la capsule pour rester net sur l'icône.
struct StatusMarker: View {
    let tone: HeaderStatus.Tone
    var size: CGFloat = 9

    var body: some View {
        marker
            .frame(width: size, height: size)
            .padding(2)
            .background(Surface.capsule, in: .circle)
            .accessibilityHidden(true)  // la capsule dit déjà l'état en toutes lettres (`HeaderStatus.accessibilityLabel`)
    }

    @ViewBuilder
    private var marker: some View {
        switch tone.marker {
        case .dot:
            Circle().fill(tone.color)
        case .triangle:
            MarkerTriangle().fill(tone.color)
        case .cross:
            Circle().fill(tone.color)
                .overlay {
                    MarkerCross()
                        .stroke(Surface.capsule, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .padding(size * 0.28)
                }
        case .ring:
            Circle().strokeBorder(tone.color, lineWidth: 1.6)
        }
    }
}

private nonisolated struct MarkerTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private nonisolated struct MarkerCross: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return path
    }
}

extension HeaderStatus.Tone {
    /// Couleur du point.
    var color: Color {
        switch self {
        case .ready: .green
        case .attention: Surface.lightAccent
        case .problem: .red
        case .inactive: Surface.textTertiary
        }
    }
}

/// Icône d'un élément du matériel. Le contrôleur n'a pas d'icône Iconoir : petite grille de 4 pads dessinée.
struct StatusGlyph: View {
    let kind: HeaderStatus.Kind
    var size: CGFloat = 16

    var body: some View {
        switch kind {
        case .output: Icon.volume.view(size: size)
        case .lighting: Icon.spotlight.view(size: size)
        case .music: Icon.music.view(size: size)
        case .controller:
            RoundedRectangle(cornerRadius: size * 0.18)
                .stroke(lineWidth: 1.4)
                .overlay {
                    Grid(horizontalSpacing: size * 0.14, verticalSpacing: size * 0.14) {
                        GridRow { pad; pad }
                        GridRow { pad; pad }
                    }
                }
                .frame(width: size * 0.9, height: size * 0.9)
                .frame(width: size, height: size)
        }
    }

    private var pad: some View {
        RoundedRectangle(cornerRadius: size * 0.05).frame(width: size * 0.2, height: size * 0.2)
    }
}

/// Petit chevron vers le bas, dessiné (aucun symbole système dans l'app, ADR 0005). Aussi utilisé par l'inspecteur.
nonisolated struct Chevron: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

// MARK: - Centre de contrôle

/// Popover de la capsule : une tuile par élément du matériel, avec ses réglages (ce qui était dans l'en-tête).
struct ControlCenterView: View {
    let status: HeaderStatus

    /// Largeur du panneau, la même sur toutes les pages (les réglages lumière ont besoin de place).
    static let width: CGFloat = 520

    @Environment(ShowController.self) private var controller
    @Environment(MusicPlaybackCoordinator.self) private var musicPlayer: MusicPlaybackCoordinator?
    @Environment(\.midiSession) private var midiSession
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ControlCenterNavigation.self) private var navigation

    @State private var subpageContentHeight: CGFloat = 400
    /// Hauteur maximale du contenu d'une sous-page : le panneau (retour compris) tient sous l'en-tête dans la fenêtre
    /// la plus basse (720 pt).
    private static let subpageMaxHeight: CGFloat = 560

    private func close() { navigation.isPresented = false }

    var body: some View {
        // Navigation à la macOS (Réglages Système, Centre de contrôle) : le sous-niveau arrive par la droite et pousse le
        // panneau principal vers la gauche ; le retour fait l'inverse. « Réduire les animations » : simple fondu.
        ZStack(alignment: .topLeading) {
            switch navigation.page {
            case .leds:
                if let session = midiSession, let model = controller.connectedController {
                    subpage { LEDCalibrationView(session: session, model: model) }
                } else {
                    // Contrôleur débranché pendant le réglage : retour au panneau principal.
                    mainPage.onAppear { navigation.page = .main }
                }
            case .lighting:
                subpage { ShowSettingsView() }
            case .main:
                mainPage
            }
        }
        .clipped()
        .font(.system(size: TextSize.body))
    }

    private var mainPage: some View {
        VStack(spacing: 10) {
            outputTile
            controllerTile
            lightingTile
            musicTile
        }
        .padding(12)
        .frame(width: Self.width)
        .transition(pageTransition(forward: false))
    }

    /// Une page de second niveau : le bouton de retour, puis le contenu sur toute la largeur du panneau.
    private func subpage(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { navigate(to: .main) } label: {
                HStack(spacing: 5) {
                    Chevron()
                        .stroke(style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                        .frame(width: 9, height: 5)
                        .rotationEffect(.degrees(90))
                    Text("Centre de contrôle")
                }
                .font(.system(size: TextSize.body, weight: .medium))
                .foregroundStyle(Surface.textSecondary)
                .padding(.horizontal, 6)
                .frame(height: 24)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .hoverHighlight(cornerRadius: 6)
            .interactiveCursor(.link)
            .keyboardShortcut("[", modifiers: .command)
            .help("Revenir au Centre de contrôle (⌘[)")
            .padding([.top, .horizontal], 10)
            // Page plus haute que la fenêtre (réglages lumière en mode Projecteurs) : elle défile dans le panneau.
            ScrollView {
                content()
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { subpageContentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(subpageContentHeight, Self.subpageMaxHeight))
        }
        .frame(width: Self.width, alignment: .topLeading)
        .transition(pageTransition(forward: true))
    }

    private func navigate(to page: ControlCenterNavigation.Page) {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : Motion.pagePush) { navigation.page = page }
    }

    /// Le sous-niveau entre et sort par la droite ; le panneau principal par la gauche.
    private func pageTransition(forward: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: forward ? .trailing : .leading).combined(with: .opacity)
    }

    // MARK: Sortie audio

    private var outputTile: some View {
        Tile {
            TileHeader(indicator: status.indicator(.output), title: "Sortie audio", tint: Surface.outputAccent) {
                OutputVolumeControl()
            }
            VStack(spacing: 2) {
                outputRow("Sortie par défaut", uid: nil)
                ForEach(controller.outputDevices) { device in outputRow(device.name, uid: device.uid) }
                if let uid = controller.selectedOutputUID, !controller.outputDevices.contains(where: { $0.uid == uid }) {
                    outputRow("Sortie débranchée", uid: uid, warning: true)
                }
            }
        }
    }

    private func outputRow(_ name: String, uid: String?, warning: Bool = false) -> some View {
        let selected = controller.selectedOutputUID == uid
        return Button { controller.selectOutput(uid: uid) } label: {
            HStack(spacing: 8) {
                Text(selected ? "✓" : "").frame(width: 12)
                Text(name).foregroundStyle(warning ? Color.red : Surface.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(selected ? Surface.primaryAction.opacity(0.28) : .clear, in: .rect(cornerRadius: 7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight(cornerRadius: 7, enabled: !selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(uid == nil ? "La sortie choisie dans Réglages Système › Son" : "Son du spectacle et pré-écoute sur \(name)")
    }

    // MARK: Contrôleur

    private var controllerTile: some View {
        Tile {
            HStack(spacing: 10) {
                TileHeader(indicator: status.indicator(.controller), title: controller.connectedControllerName ?? "Contrôleur", tint: .green)
                if midiSession != nil, controller.connectedController != nil {
                    Button("Couleurs des LED ›") { navigate(to: .leds) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Régler les couleurs des LED du contrôleur")
                }
            }
            if controller.connectedController == nil {
                Text("Branchez un Launchpad ou un APC mini mk2 : il sera reconnu tout seul.")
                    .foregroundStyle(Surface.textTertiary)
                    .padding(.leading, 40)
            }
        }
    }

    // MARK: Lumière

    private var lightingTile: some View {
        let locked = controller.isLocked
        return Tile {
            HStack(alignment: .top, spacing: 10) {
                TileHeader(
                    indicator: status.indicator(.lighting),
                    title: controller.isDMXLighting ? "Projecteurs" : "LightKey", tint: Surface.lightAccent)
                Button("Réglages lumière ›") { navigate(to: .lighting) }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(locked)
                .help(locked ? "Déverrouillez le spectacle (⌘L) pour ouvrir les réglages" : "Logiciel lumière ou projecteurs, adresse, boîtier, mêmes lumières sur toutes les grilles (⌥⌘,)")
            }
            HStack(spacing: 2) {
                if !controller.isDMXLighting {
                    Button(controller.isPairingLights ? "Terminer : relier" : "Relier aux projecteurs") {
                        controller.setPairingLights(!controller.isPairingLights)
                        close()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(locked)
                    .help(locked ? "Déverrouillez pour relier les lumières aux projecteurs" : "Relier les pads lumière aux projecteurs")
                    .padding(.trailing, 6)
                }
                tertiary("Essai MIDI…", help: "Banc d'essai lumière (⌥⌘L) : notes envoyées à LightKey et son retour") {
                    openWindow(id: LalabobCommands.benchWindowID)
                }
                tertiary("Essai DMX…", help: "Banc d'essai DMX : le boîtier USB-DMX canal par canal") {
                    openWindow(id: LalabobCommands.dmxBenchWindowID)
                }
            }
            .padding(.leading, 32)
        }
    }

    private func tertiary(_ title: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Icon.flash.view(size: 12).foregroundStyle(Surface.textTertiary)
                Text(title).foregroundStyle(Surface.textSecondary)
            }
            .padding(.horizontal, 8)
            .frame(height: 24)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHighlight(cornerRadius: 6)
        .interactiveCursor(.link)
        .help(help)
    }

    // MARK: Apple Music

    private var musicTile: some View {
        Tile {
            TileHeader(indicator: status.indicator(.music), title: "Apple Music", tint: Surface.musicAccent) {
                if let session = midiSession, controller.connectedController == .apcMiniMK2,
                    session.isMusicVolumeEnabled, let volume = session.musicVolume
                {
                    VolumeBar(value: Double(volume) / 100, tint: Surface.musicAccent)
                        .help("Volume d'Apple Music (réglé par le 9e fader de l'APC)")
                }
            }
            if let session = midiSession, controller.connectedController == .apcMiniMK2 {
                TrailingSwitch(isOn: Binding(get: { session.isMusicVolumeEnabled }, set: { session.setMusicVolumeEnabled($0) })) {
                    Text("Volume par le 9e fader de l'APC")
                }
                .help("Le 9e fader règle le volume d'Apple Music. N'ouvre jamais Music.")
            }
            if let musicPlayer {
                Divider().overlay(Color.white.opacity(0.08))
                TrailingSwitch(isOn: Binding(get: { musicPlayer.isBridgeEnabled }, set: { musicPlayer.setBridgeEnabled($0) })) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Son de Music par Lalabob").font(.system(size: TextSize.label, weight: .semibold))
                        Text("Fader, vumètre et filtre de la colonne").foregroundStyle(Surface.textSecondary)
                    }
                }
                .help("Le son de Music passe par Lalabob : fader, filtre et vumètre de la colonne, sortie choisie dans Lalabob. macOS demande l'autorisation d'enregistrement audio. Si la capture s'arrête, Music redevient audible tout seul.")
                if musicPlayer.isBridging {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        let glitches = musicPlayer.bridgeGlitches
                        let rate = musicPlayer.bridgeInfo.map { "\(Int($0.sampleRate)) Hz · " } ?? ""
                        Text(rate + "\(glitches.underruns) coupure(s) · \(glitches.skips) saut(s)")
                            .font(Typography.mono)
                            .foregroundStyle(glitches.underruns + glitches.skips > 0 ? Surface.lightAccent : Surface.textTertiary)
                    }
                }
                if musicPlayer.isBridgeEnabled, let warning = musicPlayer.bridgeWarning {
                    Text(warning).foregroundStyle(Surface.lightAccent).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Interrupteur avec son texte à gauche et l'interrupteur collé à droite de la tuile (le `Toggle` de macOS le colle au texte).
private struct TrailingSwitch<Label: View>: View {
    @Binding var isOn: Bool
    @ViewBuilder let label: Label

    var body: some View {
        HStack(spacing: 10) {
            label
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
        .accessibilityElement(children: .combine)
    }
}

/// Une tuile du Centre de contrôle.
private struct Tile<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: .rect(cornerRadius: 12))
    }
}

/// Barre de volume fine, alignée à droite de l'en-tête d'une tuile (même épaisseur que celle d'Apple Music).
/// Réglable à la souris et au clavier si `onChange` est donné ; sinon, simple indicateur.
private struct VolumeBar: View {
    let value: Double
    let tint: Color
    var onChange: ((Double) -> Void)?

    private let width: CGFloat = 104

    var body: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule().fill(tint).frame(width: max(4, width * value))
                if onChange != nil {
                    Circle().fill(Color.white).frame(width: 11, height: 11)
                        .shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
                        .offset(x: (width - 11) * value)
                }
            }
            .frame(width: width, height: 4)
            .frame(height: 20)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    onChange?(min(max(drag.location.x / width, 0), 1))
                },
                including: onChange == nil ? .none : .all
            )
            .interactiveCursor(.grabIdle, enabled: onChange != nil)
            Text("\(Int((value * 100).rounded())) %")
                .font(.system(size: TextSize.note, design: .monospaced))
                .foregroundStyle(Surface.textSecondary)
                .frame(width: 34, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int((value * 100).rounded())) pour cent")
        .accessibilityAdjustableAction { direction in
            guard let onChange else { return }
            onChange(min(max(value + (direction == .increment ? 0.05 : -0.05), 0), 1))
        }
    }
}

/// Volume de la sortie utilisée (le volume général du Mac pour cette sortie), dans l'en-tête de la tuile.
/// Absent quand la sortie n'a pas de réglage de volume (certaines cartes son USB).
private struct OutputVolumeControl: View {
    @Environment(ShowController.self) private var controller
    @State private var level: Double?

    var body: some View {
        // VStack (et non Group) : une vue vide garde ainsi son `.task`, qui lit le volume au départ.
        VStack(spacing: 0) {
            if let level {
                VolumeBar(value: level, tint: Surface.outputAccent) { newValue in
                    self.level = newValue
                    controller.setOutputVolume(Float(newValue))
                }
                .help("Volume de la sortie choisie (le même que dans Réglages Système › Son)")
            }
        }
        .task(id: controller.selectedOutputUID) {
            level = controller.outputVolume().map(Double.init)
            for await _ in controller.outputVolumeChanges() { level = controller.outputVolume().map(Double.init) }
        }
    }
}

/// En-tête d'une tuile : icône dans un rond teinté, titre, état (coloré quand il faut le regarder).
private struct TileHeader<Trailing: View>: View {
    let indicator: HeaderStatus.Indicator?
    let title: String
    let tint: Color
    @ViewBuilder var trailing: Trailing

    init(indicator: HeaderStatus.Indicator?, title: String, tint: Color, @ViewBuilder trailing: () -> Trailing) {
        self.indicator = indicator
        self.title = title
        self.tint = tint
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 10) {
            StatusGlyph(kind: indicator?.kind ?? .output, size: 15)
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.18), in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: TextSize.label, weight: .semibold)).foregroundStyle(Surface.textPrimary).lineLimit(1)
                if let indicator {
                    Text(indicator.detail)
                        .foregroundStyle(indicator.tone >= .attention ? indicator.tone.color : Surface.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            trailing
        }
    }
}

extension TileHeader where Trailing == EmptyView {
    init(indicator: HeaderStatus.Indicator?, title: String, tint: Color) {
        self.init(indicator: indicator, title: title, tint: tint) { EmptyView() }
    }
}
