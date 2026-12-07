import LalabobDesign
import LalabobEngine
import LalabobModel
import SwiftUI

/// Fenêtre principale : en-tête, bibliothèque à gauche, grille au centre, inspecteur en bas.
/// Verrouillé (cadenas), la bibliothèque et l'inspecteur disparaissent : il ne reste que le jeu.
struct ContentView: View {
    @Environment(ShowController.self) private var controller
    @Environment(MusicLibraryController.self) private var musicLibrary: MusicLibraryController?
    @Environment(\.undoManager) private var undoManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsLibrary = true
    /// Centre de contrôle de cette fenêtre (capsule de l'en-tête, et menu Spectacle › Réglages lumière…).
    @State private var controlCenter = ControlCenterNavigation()
    /// Confirmation d'un changement de type qui retire quelque chose (colonne ou pad).
    @State private var prompter = ConversionPrompter()

    /// En-tête de la fenêtre (56) et son filet.
    private static let headerAreaHeight: CGFloat = 57
    /// Barre du bas (196) et son filet : toujours réservée, même sans pad sélectionné, pour que la grille ne se
    /// redimensionne pas quand un son démarre ou qu'on sélectionne un pad.
    private static let inspectorAreaHeight: CGFloat = Metrics.inspectorHeight + 1

    var body: some View {
        GeometryReader { proxy in
            content
                .environment(
                    \.gridDensity,
                    GridDensity.fitting(
                        availableHeight: proxy.size.height - Self.headerAreaHeight - Self.inspectorAreaHeight))
        }
        .environment(prompter)
        // Titre masqué : sans cela, une bande vide (la barre de titre invisible) reste en haut de la fenêtre. L'en-tête
        // remonte jusqu'au bord et les boutons de fenêtre se posent sur sa partie gauche, laissée libre.
        .ignoresSafeArea(.container, edges: .top)
        .background(Surface.window)
        .overlay(alignment: .top) { lockBanner }
        .overlay(alignment: .top) { NowPlayingBanner() }
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: controller.lockNotice)
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: controller.nowPlaying == nil)
        .focusedSceneValue(\.showController, controller)
        .environment(controlCenter)
        .focusedSceneValue(
            \.showSettingsPresented,
            Binding(
                get: { controlCenter.showsLighting },
                set: { if $0 { controlCenter.open(.lighting) } else { controlCenter.isPresented = false } }))
        .sheet(item: Binding(get: { prompter.pending }, set: { prompter.pending = $0 })) { pending in
            ConversionSheet(pending: pending, close: { prompter.pending = nil })
        }
        .alert(
            "Changement impossible",
            isPresented: Binding(get: { controller.conversionNotice != nil }, set: { if !$0 { controller.dismissConversionNotice() } })
        ) {
            Button("OK") { controller.dismissConversionNotice() }
        } message: {
            Text(controller.conversionNotice ?? "")
        }
        .alert(
            "Import impossible",
            isPresented: Binding(get: { controller.importError != nil }, set: { if !$0 { controller.dismissImportError() } })
        ) {
            Button("OK") { controller.dismissImportError() }
        } message: {
            Text(controller.importError ?? "")
        }
        .task(id: controller.lockNotice) {
            guard controller.lockNotice != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            controller.dismissLockNotice()
        }
        .task(id: musicTrackIDs) {
            // Grille Apple Music : quels morceaux des pads sont dans le nuage ou introuvables (☁, « Introuvable »).
            guard !musicTrackIDs.isEmpty else { return }
            await musicLibrary?.refreshAvailability(of: musicTrackIDs)
        }
        .onAppear { controller.undoManager = undoManager }
        .onChange(of: undoManager.map(ObjectIdentifier.init)) { controller.undoManager = undoManager }
    }

    private var content: some View {
        VStack(spacing: 0) {
            HeaderView(showsLibrary: $showsLibrary)
            Divider().overlay(Color.white.opacity(0.06))
            HStack(spacing: 0) {
                if libraryIsVisible {
                    // Un seul bloc (bibliothèque + filet) : il glisse depuis la gauche en entrant et en sortant.
                    HStack(spacing: 0) {
                        Group {
                            if controller.currentGrid.kind == .appleMusic { MusicLibraryView() } else { LibraryView() }
                        }
                        .frame(width: 272)
                        Divider().overlay(Color.white.opacity(0.06))
                    }
                    .transition(.move(edge: .leading).combined(with: .opacity))
                }
                VStack(spacing: 0) {
                    ScrollView {
                        GridView()
                            .padding(.horizontal, 20)
                            .padding(.vertical, 12)
                    }
                    // Déverrouillé : le pad sélectionné. Verrouillé : le son lancé (version en lecture seule).
                    // La barre est toujours là : sans rien à régler, c'est l'écran de repos (`IdleBar`).
                    VStack(spacing: 0) {
                        Divider().overlay(Color.white.opacity(0.06))
                        if controller.isPairingLights, !controller.isLocked {
                            PairingBar()
                        } else if controller.selectedPositions.count > 1, !controller.isLocked {
                            MultiSelectionBar()
                        } else if let selection = controller.selection, showsInspector(for: selection) {
                            InspectorView(position: selection)
                        } else {
                            // Rien à régler : l'écran de repos garde la place (et la grille ne bouge pas).
                            IdleBar(emptyPosition: nil)
                        }
                    }
                }
            }
            .animation(reduceMotion ? nil : Motion.panel, value: libraryIsVisible)
        }
    }
}

extension ContentView {
    /// La bibliothèque est ouverte (et le spectacle déverrouillé : verrouillé, il n'y a pas de bibliothèque).
    /// Les morceaux des pads de la grille affichée (grille Apple Music).
    private var musicTrackIDs: Set<String> {
        Set(controller.currentGrid.columns.flatMap { $0.slots.compactMap { $0?.music?.persistentID } })
    }

    fileprivate var libraryIsVisible: Bool { showsLibrary && !controller.isLocked }

    /// Verrouillé, le panneau ne s'affiche que pour un son (les cases vides et les cues n'ont rien à y piloter).
    fileprivate func showsInspector(for position: GridPosition) -> Bool {
        guard controller.isLocked else { return true }
        guard let pad = controller.pad(at: position), pad.audio != nil || pad.music != nil else { return false }
        return true
    }

    /// Bandeau affiché quand on tente de modifier un spectacle verrouillé.
    @ViewBuilder
    fileprivate var lockBanner: some View {
        if let notice = controller.lockNotice {
            HStack(spacing: 10) {
                Icon.lock.view(size: 15)
                Text(notice)
                    .font(.system(size: 12.5, weight: .medium))
                Button("Déverrouiller") { controller.isLocked = false }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .help("Ouvrir le cadenas pour pouvoir modifier (⌘L)")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Surface.panel, in: .capsule)
            .overlay(Capsule().stroke(Color.white.opacity(0.12)))
            .foregroundStyle(Surface.textPrimary)
            .padding(.top, 64)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityAddTraits(.isStaticText)
        }
    }
}

/// Notification de la vue « En cours » (Shift tenu sur l'APC) : elle descend en haut de la fenêtre, orangée, pour dire
/// qu'on regarde une vue temporaire et comment en sortir.
struct NowPlayingBanner: View {
    @Environment(ShowController.self) private var controller

    var body: some View {
        if let view = controller.nowPlaying {
            let counts = Self.counts(view, playback: controller.playback)
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(Surface.nowPlayingAccent)
                    Icon.playFill.view(size: 14).foregroundStyle(Color.black.opacity(0.85)).offset(x: 1)
                }
                .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pads en cours de lecture")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Surface.textPrimary)
                    Text(Self.detail(counts))
                        .font(.system(size: 11.5))
                        .foregroundStyle(Surface.textSecondary)
                }
                Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pad : relancer ou arrêter · Bouton rouge : arrêter la colonne")
                    Text("Relâchez Shift pour revenir à la grille")
                }
                .font(.system(size: 11.5))
                .foregroundStyle(Surface.textSecondary)
            }
            .padding(.leading, 10)
            .padding(.trailing, 16)
            .padding(.vertical, 9)
            .background(Surface.panel, in: .capsule)
            .background(Surface.nowPlayingAccent.opacity(0.16), in: .capsule)
            .overlay(Capsule().strokeBorder(Surface.nowPlayingAccent.opacity(0.85), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
            .padding(.top, 64)
            .transition(.move(edge: .top).combined(with: .opacity))
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isStaticText)
        }
    }

    struct Counts: Equatable { var playing = 0, paused = 0, stopped = 0, grids = 0 }

    static func counts(_ view: NowPlayingView, playback: [Pad.ID: PlaybackEvent]) -> Counts {
        var counts = Counts()
        for entry in view.entries.values {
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
        guard counts.playing + counts.paused + counts.stopped > 0 else { return "Aucun son en cours" }
        var parts: [String] = []
        if counts.playing > 0 { parts.append("\(counts.playing) en lecture") }
        if counts.paused > 0 { parts.append("\(counts.paused) en pause") }
        if counts.stopped > 0 { parts.append("\(counts.stopped) arrêté\(counts.stopped > 1 ? "s" : "")") }
        let grids = counts.grids > 1 ? " · sur \(counts.grids) grilles" : ""
        return parts.joined(separator: ", ") + grids
    }
}

#Preview {
    Fonts.register()
    return ContentView()
        .environment(ShowController())
        .environment(LibraryController(securityScoped: false))
        .environment(PreviewController())
        .frame(width: 1400, height: 900)
        .preferredColorScheme(.dark)
}

#Preview("Colonnes égales : une colonne lumière en position 3") {
    Fonts.register()
    var grid = PadGrid.empty(name: "Essai")
    grid.columns[2] = Column.empty(name: "Éclairage", kind: .light)
    grid.columns[6] = Column.empty(name: "Sons", kind: .audio)
    grid[GridPosition(column: 2, row: 0)] = Pad(
        title: "Plein feu", subtitle: "Lumière", tint: .ambre,
        light: LightCue(output: MIDIMessageSpec(kind: .note, channel: 0, number: 0)))
    grid[GridPosition(column: 6, row: 0)] = Pad(
        title: "Rire", subtitle: "Public", tint: .vert, audio: AudioClip(fileName: "rire.wav"))
    return ContentView()
        .environment(ShowController(show: Show(name: "Essai", grids: [grid])))
        .environment(LibraryController(securityScoped: false))
        .environment(PreviewController())
        .frame(width: 1320, height: 780)
        .preferredColorScheme(.dark)
}

#Preview("Colonne son et lumière : types et états des pads") {
    Fonts.register()
    var grid = PadGrid.empty(name: "Essai")
    grid.columns[0] = Column.empty(name: "Scènes", kind: .mixed)
    grid.columns[1] = Column.empty(name: "Sons", kind: .audio)
    let cue = LightCue(output: MIDIMessageSpec(kind: .note, channel: 0, number: 0), isPaired: true)
    let sound = AudioClip(fileName: "essai.wav")
    // Colonne mixte : son seul, cue seule, son et lumière, « en attente de son », puis deux cases vides (« Son » / « Cue »).
    grid[GridPosition(column: 0, row: 0)] = Pad(title: "Pluie", subtitle: "Son seul", tint: .ciel, audio: sound)
    grid[GridPosition(column: 0, row: 1)] = Pad(title: "Face", subtitle: "Lumière seule", tint: .blanc, light: cue)
    grid[GridPosition(column: 0, row: 2)] = Pad(title: "Aube", subtitle: "Son et lumière", tint: .ambre, audio: sound, light: cue)
    grid[GridPosition(column: 0, row: 3)] = Pad(title: "Orage", subtitle: "Son et lumière", tint: .azur, audio: sound, light: .blank)
    grid[GridPosition(column: 0, row: 4)] = Pad(title: "À venir", subtitle: "En attente de son", tint: .rose, light: cue, awaitsSound: true)
    grid[GridPosition(column: 1, row: 0)] = Pad(title: "Rire", subtitle: "Public", tint: .vert, audio: sound)
    let controller = ShowController(show: Show(name: "Essai", grids: [grid]))
    controller.selection = GridPosition(column: 0, row: 2)
    return ContentView()
        .environment(controller)
        .environment(LibraryController(securityScoped: false))
        .environment(PreviewController())
        .frame(width: 1320, height: 780)
        .preferredColorScheme(.dark)
}

#Preview("Plein écran portable (1440 × 900), pad sélectionné") {
    Fonts.register()
    var grid = PadGrid.empty(name: "Essai")
    let position = GridPosition(column: 1, row: 2)
    grid[position] = Pad(
        title: "Orage lointain", subtitle: "Ambiance", tint: .azur,
        audio: AudioClip(fileName: "essai.wav"))
    grid[GridPosition(column: 0, row: 0)] = Pad(
        title: "Rire", subtitle: "Public", tint: .ambre, audio: AudioClip(fileName: "rire.wav"))
    for (index, title) in ["Plein feu", "Noir", "Ambiance"].enumerated() {
        grid[GridPosition(column: 6, row: index)] = Pad(
            title: title, subtitle: "Lumière", tint: [.orange, .azur, .rose][index],
            light: LightCue(output: MIDIMessageSpec(kind: .note, channel: 0, number: 0)))
    }
    let controller = ShowController(show: Show(name: "Essai", grids: [grid]))
    controller.selection = position
    return ContentView()
        .environment(controller)
        .environment(LibraryController(securityScoped: false))
        .environment(PreviewController())
        .frame(width: 1440, height: 900)
        .preferredColorScheme(.dark)
}
