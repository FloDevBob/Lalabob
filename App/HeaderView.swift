import LalabobDesign
import LalabobEngine
import AppKit
import LalabobModel
import SwiftUI

/// Barre d'en-tête (piste B, 29/11/2026) : bibliothèque, logo et nom du spectacle, onglets de grilles (ceux qui ne
/// tiennent pas passent dans « +N »), cadenas, capsule d'état du matériel (qui ouvre le Centre de contrôle), Tout arrêter.
/// Voir `docs/plan-entete-centre-de-controle.md`.
struct HeaderView: View {
    @Environment(ShowController.self) private var controller
    @Environment(PreviewController.self) private var preview
    @Environment(\.documentConfiguration) private var documentConfiguration
    @Binding var showsLibrary: Bool
    @State private var audioUsage = AudioFolderUsage.empty

    /// Nom du fichier du spectacle (sans « .lalabob »), ou « Nouveau spectacle » tant qu'il n'est pas enregistré.
    private var showName: String {
        documentConfiguration?.fileURL?.deletingPathExtension().lastPathComponent ?? controller.show.name
    }

    var body: some View {
        HStack(spacing: 12) {
            // À gauche : bibliothèque, logo, nom du spectacle, onglets de grilles (les onglets prennent la place restante).
            // Verrouillé : pas de bibliothèque, donc pas de bouton (et pas de trou à sa place avant le logo).
            if !controller.isLocked {
                Button(showsLibrary ? "Masquer la bibliothèque" : "Afficher la bibliothèque", icon: .sidebar) {
                    showsLibrary.toggle()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help(HelpText.library(shown: showsLibrary))
            }

            // Logo et nom du spectacle sur la même ligne de base (tailles différentes : centrés, le nom flottait).
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("lalabob")
                    .font(Typography.logo)
                    .foregroundStyle(Surface.textPrimary)
                Text(showName)
                    .font(.system(size: TextSize.body))
                    .foregroundStyle(Surface.textTertiary)
                    .lineLimit(1)
                    .help("Nom du fichier du spectacle\n\(audioUsage.summary)")
                    .task(id: controller.show.usedAudioFileNames) { await refreshAudioUsage() }
            }
            .fixedSize()

            // Séparateur : le spectacle d'un côté, la navigation entre les grilles de l'autre.
            Rectangle()
                .fill(Color.white.opacity(0.12))
                .frame(width: 1, height: 22)
                .accessibilityHidden(true)

            GridTabsView()
                .frame(maxWidth: .infinity, alignment: .leading)

            // À droite : cadenas, état du matériel (sortie, contrôleur, lumière, Apple Music : leurs réglages sont dans le
            // Centre de contrôle), Tout arrêter.
            LockButton()
            StatusCapsule()
            Button {
                controller.stopAll()
                preview.stop()
            } label: {
                // Même hauteur que le cadenas et la capsule (30 pt), et rouge même quand la fenêtre n'est pas au premier plan.
                IconLabel("Tout arrêter", icon: .stop, size: 15)
                    .font(.system(size: TextSize.label, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Surface.danger, in: .rect(cornerRadius: 8))
                    .contentShape(.rect)
            }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
                .hoverHighlight()
                .interactiveCursor(.link)
                .help("Arrêter tous les sons (Échap)")
                .accessibilityLabel("Tout arrêter")
        }
        // Boutons de fenêtre (rouge, jaune, vert : titre masqué) : ils finissent vers 70 pt, plus une marge de 18 pt.
        // En plein écran ils disparaissent : la marge se réduit à celle du bord droit et le contenu glisse vers la gauche.
        .padding(.leading, 88 - (88 - Self.edgePadding) * fullScreenProgress)
        .padding(.trailing, Self.edgePadding)
        .frame(height: 56)
        .background(Surface.chrome)
        .background(WindowReader { found in
            window = found
            fullScreenProgress = (found?.styleMask.contains(.fullScreen) ?? false) ? 1 : 0  // fenêtre rouverte déjà en plein écran : pas d'animation
        })
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willEnterFullScreenNotification)) { note in
            beginTransition(for: note.object as? NSWindow, entering: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willExitFullScreenNotification)) { note in
            beginTransition(for: note.object as? NSWindow, entering: false)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResizeNotification)) { note in
            followResize(of: note.object as? NSWindow)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { note in
            setFullScreen(true, for: note.object as? NSWindow)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { note in
            setFullScreen(false, for: note.object as? NSWindow)
        }
    }

    /// Marge des bords gauche (plein écran) et droit de l'en-tête.
    private static let edgePadding: CGFloat = 20

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 0 = fenêtre (marge de 88 pt), 1 = plein écran. Pendant la transition de macOS elle suit la largeur de la fenêtre.
    @State private var fullScreenProgress: CGFloat = 0
    @State private var isTransitioning = false
    @State private var windowedWidth: CGFloat = 0
    @State private var window: NSWindow?

    /// Début de la transition : retient la largeur « fenêtre » (celle d'avant l'entrée, ou celle où l'on revient à la sortie).
    private func beginTransition(for target: NSWindow?, entering: Bool) {
        guard let target, target === window else { return }
        isTransitioning = true
        if entering { windowedWidth = target.frame.width }
    }

    /// Pendant la transition, la marge suit la largeur de la fenêtre : le glissement accompagne l'agrandissement.
    private func followResize(of target: NSWindow?) {
        guard isTransitioning, let target, target === window, !reduceMotion,
              let screenWidth = target.screen?.frame.width, screenWidth - windowedWidth > 1 else { return }
        fullScreenProgress = min(1, max(0, (target.frame.width - windowedWidth) / (screenWidth - windowedWidth)))
    }

    /// Appelé à la FIN de la transition de macOS : pendant celle-ci, macOS anime une image figée de la fenêtre et le vrai contenu
    /// n'est pas visible, donc un glissement lancé plus tôt se verrait comme un clignotement. Seule notre fenêtre compte.
    private func setFullScreen(_ value: Bool, for target: NSWindow?) {
        guard let target, target === window else { return }
        isTransitioning = false
        withAnimation(reduceMotion ? nil : Motion.fullScreenSlide) { fullScreenProgress = value ? 1 : 0 }
    }

    /// Mesure le dossier de sons hors du fil principal (l'infobulle du nom du spectacle).
    private func refreshAudioUsage() async {
        guard let directory = controller.audioDirectory else { return }
        let used = controller.show.usedAudioFileNames
        audioUsage = await Task.detached { AudioFolderUsage.measure(directory: directory, used: used) }.value
    }

}

/// Cadenas : fermé, le spectacle se joue mais ne se modifie pas (⌘L).
struct LockButton: View {
    @Environment(ShowController.self) private var controller
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content.animation(reduceMotion ? nil : Motion.value, value: controller.isLocked)
    }

    private var content: some View {
        let locked = controller.isLocked
        return Button {
            controller.isLocked.toggle()
        } label: {
            // Bouton carré, icône seule (l'état se lit à l'icône et à l'ambre ; le texte reste pour VoiceOver et l'infobulle).
            (locked ? Icon.lock : Icon.lockOpen).view(size: 15)
                .id(locked)
                .transition(.opacity.combined(with: .scale(scale: 0.6)))
                .frame(width: 30, height: 30)
                // Verrouillé (« on joue ») : le fond et le contour de la capsule d'état voisine, l'icône en texte principal ;
                // le panneau, lui, se confondait avec la barre. Déverrouillé (« on modifie ») : l'ambre, comme avant.
                .background(locked ? Surface.capsule : Surface.lightAccent.opacity(0.18), in: .rect(cornerRadius: 8))
                .overlay { if locked { HairlineBorder(RoundedRectangle(cornerRadius: 8), opacity: 0.14) } }
                .foregroundStyle(locked ? Surface.textPrimary : Surface.lightAccent)
        }
        .buttonStyle(.plain)
        .hoverHighlight()
        .interactiveCursor(.link)
        .help(HelpText.lock(locked: locked))
        .accessibilityLabel(locked ? "Spectacle verrouillé" : "Spectacle déverrouillé")
        .accessibilityHint(locked ? "Déverrouille pour modifier" : "Verrouille pour jouer")
    }
}

/// Onglets de grilles : pastille numérotée, nom, nombre de pads. Double-clic pour renommer,
/// glisser pour réordonner, menu contextuel pour le reste ; ⌘1…⌘9 dans le menu Grilles.
struct GridTabsView: View {
    @Environment(ShowController.self) private var controller
    @State private var renaming: PadGrid.ID?
    @Namespace private var tabHighlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Changement de canal LightKey en attente de confirmation (les appairages de la grille sont à refaire).
    @State private var pendingChannel: PendingChannel?
    /// Changement de type de grille qui supprime des pads, en attente de confirmation.
    @State private var pendingKind: PendingKind?

    private struct PendingKind {
        let grid: Int
        let kind: GridKind
        let removed: [Pad]
    }

    private struct PendingChannel {
        let grid: Int
        let channel: Int?
    }

    /// Largeur mesurée de chaque onglet (copie invisible, voir `measuringRow`).
    @State private var tabWidths: [PadGrid.ID: CGFloat] = [:]
    /// Largeur disponible pour les onglets, le bouton « +N » et le bouton « + ».
    @State private var availableWidth: CGFloat = 0

    private static let spacing: CGFloat = 6
    private static let overflowButtonWidth: CGFloat = 46
    private static let addButtonWidth: CGFloat = 30

    /// Onglets visibles : les premiers qui tiennent, l'onglet affiché toujours compris (`TabOverflow`, testé).
    private var visibleIndices: [Int] {
        let grids = controller.show.grids
        let reserved = controller.isLocked ? 0 : Self.addButtonWidth + Self.spacing
        return TabOverflow.visibleIndices(
            widths: grids.map { tabWidths[$0.id] ?? 120 }, spacing: Self.spacing,
            available: availableWidth - reserved - 8, overflowWidth: Self.overflowButtonWidth,
            selected: controller.selectedGridIndex)
    }

    var body: some View {
        let grids = controller.show.grids
        let visible = visibleIndices
        let hidden = grids.indices.filter { !visible.contains($0) }
        HStack(spacing: Self.spacing) {
            ForEach(visible, id: \.self) { index in
                tab(index: index, grid: grids[index])
            }
            if !hidden.isEmpty { overflowMenu(hidden) }
            if !controller.isLocked {
                Menu {
                    Button("Sons et lumière") { controller.addGrid(kind: .standard) }
                    Button("Apple Music") { controller.addGrid(kind: .appleMusic) }
                } label: {
                    Icon.plus.view(size: 14)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Nouvelle grille : sons et lumière (⌘T) ou Apple Music (⌥⌘T)")
                .accessibilityLabel("Nouvelle grille")
            }
        }
        .padding(.horizontal, 4)
        .animation(reduceMotion ? nil : Motion.tabSelection, value: controller.selectedGridIndex)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
        .background(alignment: .leading) { measuringRow }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { availableWidth = $0 }
        .frame(height: 36)
        .alert(
            "Changer le canal des lumières ?",
            isPresented: Binding(get: { pendingChannel != nil }, set: { if !$0 { pendingChannel = nil } }),
            presenting: pendingChannel
        ) { pending in
            Button("Changer") { controller.setLightChannel(grid: pending.grid, channel: pending.channel) }
            Button("Annuler", role: .cancel) {}
        } message: { pending in
            Text(
                pending.channel == nil
                    ? "Sans canal, les lumières et intensités de cette grille ne commanderont plus les projecteurs."
                    : "Les lumières et intensités de cette grille seront à relier de nouveau aux projecteurs (canal \(pending.channel ?? 0))."
            )
        }
        .alert(
            pendingKind.map { "Passer « \(controller.show.grids[safe: $0.grid]?.name ?? "") » en grille \($0.kind.title) ?" } ?? "",
            isPresented: Binding(get: { pendingKind != nil }, set: { if !$0 { pendingKind = nil } }),
            presenting: pendingKind
        ) { pending in
            Button("Convertir", role: .destructive) { controller.setGridKind(at: pending.grid, to: pending.kind) }
            Button("Annuler", role: .cancel) {}
        } message: { pending in
            let names = pending.removed.prefix(5).map(\.title).joined(separator: ", ") + (pending.removed.count > 5 ? "…" : "")
            Text(
                "\(pending.removed.count) \(pending.removed.count == 1 ? "pad sera supprimé" : "pads seront supprimés") : \(names). "
                    + "Les colonnes lumière restent telles quelles. Annulable avec ⌘Z.")
        }
    }

    /// Copie invisible de tous les onglets, à leur taille naturelle : sert seulement à mesurer leur largeur.
    private var measuringRow: some View {
        HStack(spacing: Self.spacing) {
            ForEach(Array(controller.show.grids.enumerated()), id: \.element.id) { index, grid in
                tabLabel(index: index, grid: grid, measuring: true)
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { tabWidths[grid.id] = $0 }
            }
        }
        .fixedSize()
        .hidden()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Bouton « +N » : la liste des grilles qui ne tiennent pas dans l'en-tête.
    private func overflowMenu(_ hidden: [Int]) -> some View {
        let grids = controller.show.grids
        return Menu {
            ForEach(hidden, id: \.self) { index in
                let grid = grids[index]
                Button {
                    controller.selectGrid(at: index)
                } label: {
                    Text("\(index + 1)  " + (grid.kind == .appleMusic ? "♪ " : "") + grid.name + "  ·  \(controller.padCount(inGrid: index))")
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text("+\(hidden.count)").font(.system(size: TextSize.label, weight: .semibold))
                Chevron()
                    .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 8, height: 4.5)
            }
            .foregroundStyle(Surface.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(hidden.count == 1 ? "1 autre grille" : "\(hidden.count) autres grilles")
        .accessibilityLabel(hidden.count == 1 ? "1 autre grille" : "\(hidden.count) autres grilles")
    }

    private func tab(index: Int, grid: PadGrid) -> some View {
        let isSelected = index == controller.selectedGridIndex
        return tabLabel(index: index, grid: grid)
        .contentShape(.rect(cornerRadius: 10))
        .hoverHighlight(cornerRadius: 10, enabled: !isSelected && renaming != grid.id)
        .interactiveCursor(.link, enabled: renaming != grid.id)
        .help(
            (controller.isLocked ? "Grille \(index + 1) : \(grid.name)" : "Grille \(index + 1) : \(grid.name) · Double-cliquer pour renommer, glisser pour réordonner (⌘\(index + 1))")
                + " · \(controller.padCount(inGrid: index)) pads"
                + " · " + (grid.lightChannel.map { "canal des lumières \($0)" } ?? "sans canal des lumières")
                + (controller.isLocked ? "" : " (clic droit pour le changer)"))
        .onTapGesture(count: 2) {
            if controller.isLocked { controller.notifyLocked() } else { startRenaming(grid) }
        }
        .onTapGesture { controller.selectGrid(at: index) }
        .draggable(GridTabsView.dragToken(for: grid))
        .dropDestination(for: String.self) { items, _ in
            guard !controller.isLocked else {
                controller.notifyLocked()
                return false
            }
            guard let token = items.first, let source = sourceIndex(of: token) else { return false }
            controller.moveGrid(from: source, to: index)
            return true
        }
        .contextMenu {
            if controller.isLocked {
                Text("Spectacle verrouillé")
            } else {
                tabMenu(index: index, grid: grid)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(
            "Grille \(index + 1), \(grid.name), \(controller.padCount(inGrid: index)) pads, "
                + (grid.lightChannel.map { "canal des lumières \($0)" } ?? "sans canal des lumières")
                + (grid.kind == .appleMusic ? ", grille Apple Music" : ""))
    }

    /// Ce qu'on voit d'un onglet : pastille, note Apple Music, nom (ou champ de renommage), nombre de pads (onglet affiché seulement).
    /// `measuring` : copie de mesure, sans effet partagé ni champ de saisie (ils n'existent qu'une fois, dans l'onglet réel).
    private func tabLabel(index: Int, grid: PadGrid, measuring: Bool = false) -> some View {
        let isSelected = index == controller.selectedGridIndex
        return HStack(spacing: 6) {
            Text("\(index + 1)")
                .font(.system(size: TextSize.note, weight: .bold, design: .rounded))
                .frame(width: 18, height: 18)
                .background(isSelected ? Surface.textPrimary : Surface.well, in: .circle)
                .foregroundStyle(isSelected ? Surface.window : Surface.textSecondary)
            if grid.kind == .appleMusic {
                Icon.music.view(size: 12).foregroundStyle(Surface.musicAccent).accessibilityHidden(true)
            }
            if renaming == grid.id, !measuring {
                InlineTextField(
                    "Nom de la grille", text: grid.name,
                    font: .system(size: TextSize.label, weight: isSelected ? .semibold : .regular),
                    color: isSelected ? Surface.textPrimary : Surface.textSecondary
                ) { outcome in
                    renaming = nil
                    if case .commit(let newName) = outcome { controller.renameGrid(at: index, to: newName) }
                }
                .frame(width: 110)
            } else {
                Text(grid.name)
                    .font(.system(size: TextSize.label, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Surface.textPrimary : Surface.textSecondary)
                    .lineLimit(1)
            }
            if isSelected {
                Text("\(controller.padCount(inGrid: index))")
                    .font(Typography.mono)
                    .foregroundStyle(Surface.textTertiary)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background {
            if isSelected, !measuring {
                RoundedRectangle(cornerRadius: 10).fill(Surface.panel)
                    .matchedGeometryEffect(id: "selectedTab", in: tabHighlight)
            }
        }
    }

    @ViewBuilder
    private func tabMenu(index: Int, grid: PadGrid) -> some View {
            Button("Renommer") { startRenaming(grid) }
            Button("Déplacer vers la gauche") { controller.moveGrid(from: index, to: index - 1) }
                .disabled(index == 0)
            Button("Déplacer vers la droite") { controller.moveGrid(from: index, to: index + 1) }
                .disabled(index == controller.show.grids.count - 1)
            Divider()
            channelMenu(index: index, grid: grid)
            kindMenu(index: index, grid: grid)
            Divider()
            Button("Supprimer la grille", role: .destructive) { controller.removeGrid(at: index) }
                .disabled(controller.show.grids.count == 1)
    }

    /// Sous-menu « Type de grille » : sans perte, le changement s'applique tout de suite ; sinon une confirmation nomme les pads supprimés.
    private func kindMenu(index: Int, grid: PadGrid) -> some View {
        Menu("Type de grille : \(grid.kind.title)") {
            ForEach([GridKind.standard, .appleMusic], id: \.self) { kind in
                Button {
                    let removed = controller.gridKindRemovedPads(at: index, to: kind)
                    if removed.isEmpty {
                        controller.setGridKind(at: index, to: kind)
                    } else {
                        pendingKind = PendingKind(grid: index, kind: kind, removed: removed)
                    }
                } label: {
                    Text((grid.kind == kind ? "✓ " : "") + kind.title)
                }
                .disabled(grid.kind == kind)
            }
        }
    }

    /// Sous-menu « Canal LightKey » : les 16 canaux (ceux des autres grilles grisés, avec leur nom) et « Sans canal ».
    private func channelMenu(index: Int, grid: PadGrid) -> some View {
        Menu("Canal des lumières : \(grid.lightChannel.map(String.init) ?? "aucun")") {
            ForEach(Array(Show.lightChannels), id: \.self) { channel in
                let owner = controller.gridIndex(usingLightChannel: channel)
                let isShared = controller.show.sharedLight?.channel == channel
                let title = isShared ? "Canal \(channel) — mêmes lumières partout"
                    : owner.flatMap { $0 == index ? nil : "Canal \(channel) — \(controller.show.grids[$0].name)" }
                    ?? "Canal \(channel)"
                Button {
                    pendingChannel = PendingChannel(grid: index, channel: channel)
                } label: {
                    Text(grid.lightChannel == channel ? "✓ " + title : title)
                }
                .disabled(owner != nil || isShared)
            }
            Divider()
            Button {
                pendingChannel = PendingChannel(grid: index, channel: nil)
            } label: {
                Text(grid.lightChannel == nil ? "✓ Sans canal" : "Sans canal")
            }
            .disabled(grid.lightChannel == nil)
        }
    }

    private static let dragPrefix = "lalabob-grid:"

    private static func dragToken(for grid: PadGrid) -> String { dragPrefix + grid.id.uuidString }

    private func sourceIndex(of token: String) -> Int? {
        guard token.hasPrefix(Self.dragPrefix), let id = UUID(uuidString: String(token.dropFirst(Self.dragPrefix.count)))
        else { return nil }
        return controller.show.grids.firstIndex { $0.id == id }
    }

    private func startRenaming(_ grid: PadGrid) {
        renaming = grid.id
    }
}

extension GridKind {
    /// Nom affiché d'un type de grille.
    var title: String { self == .appleMusic ? "Apple Music" : "Sons et lumière" }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// Donne la fenêtre AppKit qui contient la vue (pour reconnaître ses notifications de plein écran).
private struct WindowReader: NSViewRepresentable {
    let onChange: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { [weak view] in onChange(view?.window) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { [weak view] in onChange(view?.window) }
    }
}
